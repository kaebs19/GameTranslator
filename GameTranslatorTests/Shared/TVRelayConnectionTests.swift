import CryptoKit
import Foundation
import Testing
@testable import GameTranslator

/// Answers the relay's requests in place of the server.
private final class RelayStub: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (_ path: String, _ body: [String: Any]) -> (Int, [String: Any])
    nonisolated(unsafe) static var handlers: [String: Handler] = [:]

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, let handler = Self.handlers[url.host() ?? ""] else { return }
        var data = Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { data.append(contentsOf: buffer[..<count]) }
        }
        let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let (status, reply) = handler(url.lastPathComponent, body)
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: reply))
        client?.urlProtocolDidFinishLoading(self)
    }
}

private final class Recorder<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [Value] = []
    var values: [Value] { lock.withLock { stored } }
    func add(_ value: Value) { lock.withLock { stored.append(value) } }
}

@MainActor
struct TVRelayConnectionTests {
    /// The same vector was made with Node's crypto from the page's formula in the site's `lg/tv.js`.
    @Test func keyMatchesTheTVPage() throws {
        let mine = try P256.KeyAgreement.PrivateKey(rawRepresentation: Data(repeating: 1, count: 32))
        let tv = try #require(Data(base64Encoded: "BFUPRxAD89+Xw99QaseX9nIfsaH7e49vg9IkSYplyI4kE2CT1wEuUJpzcVy9CwCjzA/0tcAbP/oZarH7MnA2uOY="))
        #expect(try TVRelayConnection.sharedKey(mine: mine, tv: tv).base64EncodedString() == "2aYS+2dhM9TcyeE5Rtq8PoWV2+2Gr0OgJRmy60Puh2E=")
    }

    private func link(
        _ mode: TVRelayConnection.Mode, host: String, events: Recorder<TVConnection.Event>,
        handler: @escaping RelayStub.Handler
    ) -> TVRelayConnection {
        RelayStub.handlers[host] = handler
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RelayStub.self]
        return TVRelayConnection(
            mode: mode, baseURL: URL(string: "https://\(host)")!, http: URLSession(configuration: configuration)
        ) { events.add($0) }
    }

    nonisolated private static func open(_ body: [String: Any], key: Data) -> TVWire.Message? {
        guard let data = (body["data"] as? String).flatMap({ Data(base64Encoded: $0) }),
              let box = try? AES.GCM.SealedBox(combined: data),
              let plain = try? AES.GCM.open(box, using: SymmetricKey(data: key), authenticating: TVRelayConnection.label)
        else { return nil }
        return try? TVWire.decode(plain)
    }

    @Test func pairsThenSendsSealedStyleAndNewestText() async throws {
        let tv = P256.KeyAgreement.PrivateKey()
        let events = Recorder<TVConnection.Event>(), keys = Recorder<Data>(), messages = Recorder<TVWire.Message>()
        let link = link(.pair(code: "123456"), host: "pair.test", events: events) { path, body in
            if path == "join" {
                #expect(body["code"] as? String == "123456")
                let phone = Data(base64Encoded: body["key"] as? String ?? "") ?? Data()
                let shared = try! tv.sharedSecretFromKeyAgreement(with: .init(x963Representation: phone)).withUnsafeBytes { Data($0) }
                keys.add(Data(SHA256.hash(data: TVRelayConnection.label + shared + tv.publicKey.x963Representation + phone)))
                return (200, ["room": "room-1", "key": tv.publicKey.x963Representation.base64EncodedString()])
            }
            guard let key = keys.values.first, let message = Self.open(body, key: key) else { return (200, ["listening": true, "ack": "refused"]) }
            messages.add(message)
            return (200, ["listening": true, "ack": "ok"])
        }
        link.send(.style(.init(scale: 1.5)))
        link.start()
        link.send(.show(generation: 1, lines: ["قديم"], originals: nil, box: nil, isRTL: true))
        link.send(.show(generation: 2, lines: ["جديد"], originals: nil, box: nil, isRTL: true))
        #expect(try await eventually { messages.values.contains { $0.t == .show } })
        #expect(messages.values.filter { $0.t == .show }.map(\.lines) == [["جديد"]])
        #expect(messages.values.contains { $0.style?.scale == 1.5 })
        #expect(Set(messages.values.map(\.nonce)).count == 1)
        #expect(events.values.contains { if case .paired("room-1", _, let secret) = $0 { secret == keys.values.first } else { false } })
        link.stop()
        // The TV is not left with old text.
        #expect(try await eventually { messages.values.last?.t == .clear })
    }

    @Test func wrongCodeAndUnknownKeyAreRefused() async throws {
        let events = Recorder<TVConnection.Event>()
        let pairing = link(.pair(code: "000000"), host: "wrong.test", events: events) { _, _ in (403, [:]) }
        pairing.start()
        let other = link(.auth(room: "r", key: Data(repeating: 1, count: 32)), host: "other.test", events: events) { _, _ in
            (200, ["listening": true, "ack": "refused"])
        }
        other.start()
        #expect(try await eventually {
            events.values.filter { if case .failed(.refused(.auth)) = $0 { true } else { false } }.count == 2
        })
    }

    @Test func textWaitsUntilThePageIsOpen() async throws {
        let key = Data(repeating: 3, count: 32)
        let events = Recorder<TVConnection.Event>(), shown = Recorder<TVWire.Message>(), pings = Recorder<Int>()
        let link = link(.auth(room: "r", key: key), host: "late.test", events: events) { _, body in
            let message = Self.open(body, key: key)
            if message?.t == .ping { pings.add(1) }
            guard pings.values.count > 1 else { return (200, ["listening": false, "ack": NSNull()]) }
            if let message, message.t == .show { shown.add(message) }
            return (200, ["listening": true, "ack": "ok"])
        }
        link.start()
        link.send(.show(generation: 1, lines: ["اذهب"], originals: nil, box: nil, isRTL: true))
        #expect(try await eventually { shown.values.first?.lines == ["اذهب"] })
        #expect(events.values.contains { if case .failed(.unreachable) = $0 { true } else { false } })
        link.stop()
    }

    /// One late answer used to hold every line back until the next ping, up to 3 seconds.
    @Test func oneSlowAnswerDoesNotStopTheLines() async throws {
        let key = Data(repeating: 4, count: 32)
        let events = Recorder<TVConnection.Event>(), shown = Recorder<TVWire.Message>()
        let link = link(.auth(room: "r", key: key), host: "slow.test", events: events) { _, body in
            guard let message = Self.open(body, key: key), message.t == .show else { return (200, ["listening": true, "ack": "ok"]) }
            shown.add(message)
            return (200, ["listening": true, "ack": shown.values.count == 1 ? NSNull() : "ok"])
        }
        link.start()
        #expect(try await eventually { events.values.contains { if case .ready = $0 { true } else { false } } })
        link.send(.show(generation: 1, lines: ["أول"], originals: nil, box: nil, isRTL: true))
        #expect(try await eventually { shown.values.count == 2 })
        link.send(.show(generation: 2, lines: ["ثان"], originals: nil, box: nil, isRTL: true))
        #expect(try await eventually { shown.values.last?.lines == ["ثان"] })
        #expect(!events.values.contains { if case .failed = $0 { true } else { false } })
        link.stop()
    }

    @Test func pairedLGTVKeepsItsRoomAndOldTVsStillLoad() throws {
        let lg = PairedTV(id: "r", name: "LG TV", host: "", port: 0, relayRoom: "r")
        #expect(lg.isLG)
        #expect(lg.endpoint.connection(mode: .auth(secret: Data(repeating: 1, count: 32))) { _ in } is TVRelayConnection)
        let old = try JSONDecoder().decode(PairedTV.self, from: Data(#"{"id":"a","name":"TV","host":"10.0.0.5","port":47810}"#.utf8))
        #expect(!old.isLG)
        #expect(old.endpoint.connection(mode: .auth(secret: Data())) { _ in } is TVConnection)
    }
}
