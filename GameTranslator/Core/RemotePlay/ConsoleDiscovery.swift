#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import Darwin
import Foundation

/// A PlayStation that answered on the home network.
nonisolated struct DiscoveredConsole: Equatable, Identifiable, Sendable {
    enum State: Equatable, Sendable {
        case ready
        /// Rest mode: it can be woken once this phone is registered.
        case standby
    }

    let id: String
    var name: String
    var address: String
    var isPS5: Bool
    var state: State
    var systemVersion: String?
    var runningApp: String?
}

/// Finds consoles by asking every address of this phone's subnet directly.
///
/// iOS needs a special Apple entitlement to send network broadcasts, so the usual broadcast search is
/// replaced by one small unicast packet per address (a /24 is 254 packets, under 20 KB). The console's
/// reply is plain text in the same format as the official discovery protocol.
nonisolated enum ConsoleDiscovery {
    static let ps5Port: UInt16 = 9302
    static let ps4Port: UInt16 = 987
    static let ps5Protocol = "00030010"
    static let ps4Protocol = "00020020"

    static func searchPacket(ps5: Bool) -> Data {
        Data("SRCH * HTTP/1.1\ndevice-discovery-protocol-version:\(ps5 ? ps5Protocol : ps4Protocol)\n".utf8)
    }

    /// The number a registered phone proves itself with when waking the console: its regist key
    /// (text up to the first zero byte, at most 8 characters) read as hexadecimal.
    static func wakeCredential(registKey: Data) -> UInt64? {
        let text = String(decoding: registKey.prefix { $0 != 0 }, as: UTF8.self)
        guard !text.isEmpty, text.count <= 8 else { return nil }
        return UInt64(text, radix: 16)
    }

    static func wakePacket(credential: UInt64, ps5: Bool) -> Data {
        Data(("WAKEUP * HTTP/1.1\nclient-type:vr\nauth-type:R\nmodel:w\napp-type:r\n"
            + "user-credential:\(credential)\ndevice-discovery-protocol-version:\(ps5 ? ps5Protocol : ps4Protocol)\n").utf8)
    }

    /// Wakes a registered console from rest mode. It takes 10–20 seconds to be ready.
    static func wake(_ console: RegisteredConsole) -> Bool {
        guard let credential = wakeCredential(registKey: console.registKey) else { return false }
        return send(wakePacket(credential: credential, ps5: console.isPS5), to: console.address, port: console.isPS5 ? ps5Port : ps4Port)
    }

    /// Asks one console whether it is on (blocking, about a second).
    static func state(of console: RegisteredConsole) -> DiscoveredConsole.State? {
        search(addresses: [console.address], seconds: 1).first { $0.id == console.id || $0.address == console.address }?.state
    }

    private static func send(_ packet: Data, to address: String, port: UInt16) -> Bool {
        let socket = Darwin.socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard socket >= 0 else { return false }
        defer { close(socket) }
        var target = sockaddr_in()
        target.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        target.sin_family = sa_family_t(AF_INET)
        target.sin_port = port.bigEndian
        guard inet_pton(AF_INET, address, &target.sin_addr) == 1 else { return false }
        let sent = packet.withUnsafeBytes { bytes in
            withUnsafePointer(to: &target) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(socket, bytes.baseAddress, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        return sent == packet.count
    }

    /// Parses a console's answer. `nil` for anything that is not one.
    static func parse(_ data: Data, from address: String) -> DiscoveredConsole? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        guard let status = lines.first, status.hasPrefix("HTTP/1.1 ") else { return nil }
        let code = status.dropFirst("HTTP/1.1 ".count).prefix(3)
        let state: DiscoveredConsole.State
        switch code {
        case "200": state = .ready
        case "620": state = .standby
        default: return nil
        }
        var fields: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            fields[String(line[..<colon]).lowercased()] = String(line[line.index(after: colon)...])
        }
        guard let id = fields["host-id"], !id.isEmpty else { return nil }
        let protocolVersion = fields["device-discovery-protocol-version"]
        let isPS5 = fields["host-type"]?.uppercased() == "PS5" || protocolVersion == ps5Protocol
        return DiscoveredConsole(
            id: id, name: fields["host-name"] ?? (isPS5 ? "PS5" : "PS4"), address: address, isPS5: isPS5,
            state: state, systemVersion: fields["system-version"], runningApp: fields["running-app-name"]
        )
    }

    /// Every host address of the subnets this phone is on (Wi-Fi or Ethernet, IPv4, at most a /22).
    static func candidateAddresses() -> [String] {
        var result: [String] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = pointer.pointee
            let flags = Int32(entry.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0,
                  let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  let mask = entry.ifa_netmask else { continue }
            let name = String(cString: entry.ifa_name)
            guard name.hasPrefix("en") else { continue }
            let ip = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            let netmask = mask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            result += hosts(ip: ip, mask: netmask)
        }
        return Array(NSOrderedSet(array: result)) as? [String] ?? result
    }

    /// The host addresses of a subnet, without network, broadcast and the phone's own address.
    static func hosts(ip: UInt32, mask: UInt32) -> [String] {
        // Large office networks: only the phone's own /22 is searched.
        let effective = mask.nonzeroBitCount < 22 ? UInt32(0xFFFF_FC00) : mask
        let network = ip & effective
        let broadcast = network | ~effective
        guard broadcast > network + 1 else { return [] }
        return (network + 1..<broadcast).filter { $0 != ip }.map(dotted)
    }

    static func dotted(_ value: UInt32) -> String {
        "\(value >> 24 & 0xFF).\(value >> 16 & 0xFF).\(value >> 8 & 0xFF).\(value & 0xFF)"
    }

    /// Sends the search to every address and collects answers for `seconds`. Blocking: call off the main thread.
    static func search(addresses: [String], seconds: TimeInterval = 1.5) -> [DiscoveredConsole] {
        let socket = Darwin.socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard socket >= 0 else { return [] }
        defer { close(socket) }
        var timeout = timeval(tv_sec: 0, tv_usec: 200_000)
        setsockopt(socket, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

        for address in addresses {
            for (port, ps5) in [(ps5Port, true), (ps4Port, false)] {
                var target = sockaddr_in()
                target.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                target.sin_family = sa_family_t(AF_INET)
                target.sin_port = port.bigEndian
                guard inet_pton(AF_INET, address, &target.sin_addr) == 1 else { continue }
                let packet = searchPacket(ps5: ps5)
                _ = packet.withUnsafeBytes { bytes in
                    withUnsafePointer(to: &target) {
                        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                            sendto(socket, bytes.baseAddress, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                        }
                    }
                }
            }
        }

        var found: [String: DiscoveredConsole] = [:]
        let deadline = Date.now.addingTimeInterval(seconds)
        var buffer = [UInt8](repeating: 0, count: 2048)
        while Date.now < deadline {
            var from = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let count = withUnsafeMutablePointer(to: &from) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(socket, &buffer, buffer.count, 0, $0, &length) }
            }
            guard count > 0 else { continue }
            var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            inet_ntop(AF_INET, &from.sin_addr, &text, socklen_t(INET_ADDRSTRLEN))
            let address = String(decoding: text.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            if let console = parse(Data(buffer[0..<count]), from: address) { found[console.id] = console }
        }
        return found.values.sorted { $0.name < $1.name }
    }
}

#endif
