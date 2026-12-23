import Foundation
import Network

/// What the app needs from a link to the TV; `TVConnection` in the app, a fake in tests.
nonisolated protocol TVLinking: AnyObject, Sendable {
    func start()
    func stop()
    func send(_ message: TVWire.Message)
}

/// One persistent, authenticated TCP link to the TV app. Used by the broadcast extension while
/// remote play runs, and by the app for the camera and for pairing.
///
/// Latest wins: while not connected only the newest `show`/`clear` is kept, and it is sent the
/// moment the link is ready. Every frame gets a higher sequence so the TV can drop older ones.
/// `@unchecked`: all mutable state is used on `queue` only.
nonisolated final class TVConnection: TVLinking, @unchecked Sendable {
    enum Mode: Sendable {
        /// A paired TV.
        case auth(secret: Data)
        /// First contact: the code from the TV's QR or screen.
        case pair(code: String)
    }

    enum Failure: Equatable, Sendable {
        case refused(TVWire.Refusal)
        case unreachable
        case invalidReply
    }

    enum Event: Sendable {
        case connecting
        case ready(tvID: String, name: String)
        /// The address the TV was reached at, for a TV found through Bonjour.
        case resolved(host: String, port: UInt16)
        /// Only in pairing mode, once: keep this secret for later connections.
        case paired(tvID: String, name: String, secret: Data)
        case failed(Failure)
        /// Round trip in milliseconds, from `pong`.
        case roundTrip(Int)
        /// The TV drew generation `g`; milliseconds since it was sent.
        case shown(generation: Int, milliseconds: Int)
    }

    struct Endpoint: Equatable, Sendable {
        var host: String
        var port: UInt16
        var serviceName: String?
        /// Set for an LG TV, reached through `TVRelayConnection` instead of an address.
        var relayRoom: String?
    }

    private enum Phase {
        case idle, waitingForHello, waitingForReply(nonce: Data), ready
    }

    private let endpoint: Endpoint
    private let mode: Mode
    private let phoneID: String
    private let phoneName: String
    private let queue: DispatchQueue
    private let onEvent: @Sendable (Event) -> Void

    private var connection: NWConnection?
    private var phase = Phase.idle
    private var isStopped = true
    private var attempt = 0
    private var sequence = 0
    private var pending: TVWire.Message?
    private var style: TVWire.Message?
    private var lastHeard = Date.distantPast
    private var heartbeat: (any DispatchSourceTimer)?
    /// Send times of `show` frames by generation, to measure when the TV drew them.
    private var sentShows: [Int: Int] = [:]

    init(
        endpoint: Endpoint, mode: Mode, phoneID: String, phoneName: String,
        queue: DispatchQueue = DispatchQueue(label: "tv.link", qos: .userInitiated),
        onEvent: @escaping @Sendable (Event) -> Void
    ) {
        self.endpoint = endpoint
        self.mode = mode
        self.phoneID = phoneID
        self.phoneName = phoneName
        self.queue = queue
        self.onEvent = onEvent
    }

    // MARK: Public

    func start() {
        queue.async { [self] in
            guard isStopped else { return }
            isStopped = false
            attempt = 0
            open()
        }
    }

    /// The TV clears the screen when the link closes.
    func stop() {
        queue.async { [self] in
            isStopped = true
            close()
        }
    }

    /// `show` and `clear` replace each other; `style` is kept and re-sent after every reconnect.
    func send(_ message: TVWire.Message) {
        queue.async { [self] in
            if message.t == .style { style = message }
            if case .ready = phase {
                write(message)
            } else if message.t != .style {
                pending = message
            }
        }
    }

    // MARK: Connecting

    private func open() {
        close()
        onEvent(.connecting)
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.connectionTimeout = 4
        tcp.enableKeepalive = true
        let parameters = NWParameters(tls: nil, tcp: tcp)
        // Local network only: never through mobile data.
        parameters.prohibitedInterfaceTypes = [.cellular]
        let connection = NWConnection(to: nextEndpoint(), using: parameters)
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection else { return }
            self.connection(connection, didChange: state)
        }
        self.connection = connection
        phase = .waitingForHello
        connection.start(queue: queue)
        receive(on: connection)
        // Finding a Bonjour name can wait forever; the whole handshake gets a few seconds.
        queue.asyncAfter(deadline: .now() + Self.handshakeLimit) { [weak self, weak connection] in
            guard let self, let connection, connection === self.connection else { return }
            if case .ready = self.phase { return }
            self.fail(.unreachable)
        }
    }

    static let handshakeLimit: TimeInterval = 8

    /// Alternates between the last address and the Bonjour name, which follows address changes.
    private func nextEndpoint() -> NWEndpoint {
        if let name = endpoint.serviceName, attempt % 2 == 1 || endpoint.host.isEmpty {
            return .service(name: name, type: TVWire.serviceType, domain: "local.", interface: nil)
        }
        return .hostPort(host: NWEndpoint.Host(endpoint.host), port: NWEndpoint.Port(rawValue: endpoint.port) ?? 47_810)
    }

    private func connection(_ connection: NWConnection, didChange state: NWConnection.State) {
        guard connection === self.connection else { return }
        switch state {
        case .ready:
            lastHeard = .now
            startHeartbeat()
            if case .hostPort(let host, let port) = connection.currentPath?.remoteEndpoint {
                let address = switch host {
                case .ipv4(let ip): "\(ip)"
                case .ipv6(let ip): "\(ip)"
                case .name(let name, _): name
                @unknown default: ""
                }
                // An IPv6 address with its interface ("%en0") is only good on this phone.
                let clean = address.split(separator: "%").first.map(String.init) ?? address
                if !clean.isEmpty { onEvent(.resolved(host: clean, port: port.rawValue)) }
            }
        case .failed, .waiting:
            fail(.unreachable)
        default:
            break
        }
    }

    private func close() {
        heartbeat?.cancel()
        heartbeat = nil
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        phase = .idle
        sentShows = [:]
    }

    private func fail(_ failure: Failure) {
        guard !isStopped else { return }
        close()
        onEvent(.failed(failure))
        // A wrong code will not get better by trying again; pairing is tried once.
        guard case .auth = mode, failure == .unreachable || failure == .invalidReply else {
            isStopped = true
            return
        }
        attempt += 1
        let delay = min(0.5 * pow(2, Double(min(attempt, 4))), 5)
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.isStopped, self.connection == nil else { return }
            self.open()
        }
    }

    // MARK: Reading

    private func receive(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] header, _, isComplete, error in
            guard let self, connection === self.connection else { return }
            guard error == nil, !isComplete, let header, let length = try? TVWire.bodyLength(header) else {
                return self.fail(error == nil && !isComplete ? .invalidReply : .unreachable)
            }
            connection.receive(minimumIncompleteLength: length, maximumLength: length) { body, _, isComplete, error in
                guard connection === self.connection else { return }
                guard error == nil, let body, body.count == length, let message = try? TVWire.decode(body) else {
                    return self.fail(isComplete || error != nil ? .unreachable : .invalidReply)
                }
                self.lastHeard = .now
                self.handle(message)
                if self.connection === connection { self.receive(on: connection) }
            }
        }
    }

    private func handle(_ message: TVWire.Message) {
        switch (phase, message.t) {
        case (.waitingForHello, .hello):
            guard message.v == TVWire.version else { return fail(.refused(.version)) }
            guard let nonce = message.nonce.flatMap({ Data(base64Encoded: $0) }), nonce.count >= 16 else {
                return fail(.invalidReply)
            }
            answer(nonce: nonce)
        case (.waitingForReply(let nonce), .ok):
            let tvID = message.id ?? "", name = message.name ?? ""
            phase = .ready
            attempt = 0
            if case .pair(let code) = mode {
                onEvent(.paired(tvID: tvID, name: name, secret: TVCrypto.sharedSecret(code: code, nonce: nonce, phoneID: phoneID)))
            }
            onEvent(.ready(tvID: tvID, name: name))
            if let style { write(style) }
            if let pending { write(pending) }
            pending = nil
        case (.waitingForReply, .err):
            fail(.refused(message.code ?? .auth))
        case (.ready, .pong):
            if let ts = message.ts { onEvent(.roundTrip(max(0, Self.now - ts))) }
        case (.ready, .shown):
            if let g = message.g, let sent = sentShows.removeValue(forKey: g) {
                onEvent(.shown(generation: g, milliseconds: max(0, Self.now - sent)))
            }
        default:
            break
        }
    }

    private func answer(nonce: Data) {
        var reply: TVWire.Message
        switch mode {
        case .auth(let secret):
            reply = TVWire.Message(.auth)
            reply.mac = TVCrypto.authProof(secret: secret, nonce: nonce, phoneID: phoneID).base64EncodedString()
        case .pair(let code):
            reply = TVWire.Message(.pair)
            reply.mac = TVCrypto.pairingProof(code: code, nonce: nonce, phoneID: phoneID).base64EncodedString()
        }
        reply.v = TVWire.version
        reply.id = phoneID
        reply.name = phoneName
        phase = .waitingForReply(nonce: nonce)
        write(reply, numbered: false)
    }

    // MARK: Writing

    private func write(_ message: TVWire.Message, numbered: Bool = true) {
        guard let connection else { return }
        var message = message
        if numbered {
            sequence += 1
            message.s = sequence
            message.ts = Self.now
            if message.t == .show, let g = message.g {
                sentShows[g] = Self.now
                if sentShows.count > 16 { sentShows = sentShows.filter { $0.key >= g - 8 } }
            }
        }
        guard let data = try? TVWire.encode(message) else { return }
        connection.send(content: data, completion: .contentProcessed { [weak self] error in
            if error != nil { self?.fail(.unreachable) }
        })
    }

    private func startHeartbeat() {
        heartbeat?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + TVWire.pingInterval, repeating: TVWire.pingInterval)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            if Date.now.timeIntervalSince(self.lastHeard) > TVWire.silenceLimit { return self.fail(.unreachable) }
            if case .ready = self.phase { self.write(TVWire.Message(.ping)) }
        }
        timer.resume()
        heartbeat = timer
    }

    /// Monotonic milliseconds; never wall-clock time, which can jump.
    static var now: Int { Int(DispatchTime.now().uptimeNanoseconds / 1_000_000) }
}
