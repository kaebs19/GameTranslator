import CryptoKit
import Foundation

/// The link to an LG TV, whose browser shows the game and the Arabic on `subgg.app/lg`.
///
/// A web page cannot accept connections, so the messages go through the SubGG server, sealed: the phone
/// and the page agree on a key (P-256) while pairing, and the server only passes sealed bytes on. It
/// keeps nothing. The server does carry the two public keys, so it is trusted not to swap them.
///
/// The messages are `TVWire.Message`, as for the Android TV app. Mirrored in the site's `lg/tv.js`:
/// change both together. `@unchecked`: all mutable state is used on `queue` only.
nonisolated final class TVRelayConnection: TVLinking, @unchecked Sendable {
    enum Mode: Sendable {
        case auth(room: String, key: Data)
        /// The 6 digits on the TV.
        case pair(code: String)
    }

    static let displayName = "LG TV"
    /// The page clears the text after 10 seconds of silence.
    static let pingInterval: TimeInterval = 3

    /// Ephemeral: no cookies and nothing written to disk.
    static let sharedHTTP = URLSession(configuration: .ephemeral)

    static var defaultURL: URL {
        #if DEBUG && targetEnvironment(simulator)
        // A server running on this Mac.
        URL(string: "http://localhost:8080")!
        #else
        URL(string: "https://api.subgg.app")!
        #endif
    }

    private let baseURL: URL
    private let http: URLSession
    private let queue: DispatchQueue
    private let onEvent: @Sendable (TVConnection.Event) -> Void
    private let mode: Mode
    /// Random per connection: the page starts counting again when it changes.
    private let nonce = UUID().uuidString

    private var room: String?
    private var key: SymmetricKey?
    private var isStopped = true
    private var isReady = false
    private var sequence = 0
    private var style: TVWire.Message?
    private var pending: TVWire.Message?
    /// The newest text handed to the server, to send again when it did not arrive.
    private var lastText: TVWire.Message?
    /// Answers that did not come, in a row. One is a slow moment; the link is only given up on the second.
    private var misses = 0
    /// Whether this connection has text on the TV, to clear when it stops.
    private var hasText = false
    private var heartbeat: (any DispatchSourceTimer)?
    private var isPinging = false

    init(
        mode: Mode, baseURL: URL = TVRelayConnection.defaultURL,
        http: URLSession = TVRelayConnection.sharedHTTP,
        queue: DispatchQueue = DispatchQueue(label: "tv.relay", qos: .userInitiated),
        onEvent: @escaping @Sendable (TVConnection.Event) -> Void
    ) {
        self.mode = mode
        self.baseURL = baseURL
        self.http = http
        self.queue = queue
        self.onEvent = onEvent
    }

    // MARK: Public

    func start() {
        queue.async { [self] in
            guard isStopped else { return }
            isStopped = false
            onEvent(.connecting)
            switch mode {
            case .auth(let room, let key):
                self.room = room
                self.key = SymmetricKey(data: key)
                startHeartbeat()
            case .pair(let code):
                join(code)
            }
        }
    }

    func stop() {
        queue.async { [self] in
            if hasText { write(TVWire.Message(.clear)) }
            close()
        }
    }

    /// Latest wins, as in `TVConnection`: until the TV answers only the newest text is kept.
    func send(_ message: TVWire.Message) {
        queue.async { [self] in
            guard !isStopped else {
                if message.t == .style { style = message }
                return
            }
            if message.t == .style { style = message }
            if isReady {
                write(message)
            } else if message.t != .style {
                pending = message
            }
        }
    }

    // MARK: Pairing

    private struct JoinRequest: Encodable {
        let code: String
        let key: Data
    }

    private struct JoinReply: Decodable {
        let room: String
        let key: Data
    }

    private func join(_ code: String) {
        let mine = P256.KeyAgreement.PrivateKey()
        let publicKey = mine.publicKey.x963Representation
        post("join", JoinRequest(code: code, key: publicKey)) { [weak self] status, data in
            guard let self, !self.isStopped else { return }
            switch status {
            case 200: break
            case 403, 400: return self.refuse(.auth)
            case 429: return self.refuse(.locked)
            default: return self.giveUp()
            }
            guard let data, let reply = try? JSONDecoder().decode(JoinReply.self, from: data),
                  let key = try? Self.sharedKey(mine: mine, tv: reply.key) else { return self.giveUp() }
            self.room = reply.room
            self.key = SymmetricKey(data: key)
            self.onEvent(.paired(tvID: reply.room, name: Self.displayName, secret: key))
            self.startHeartbeat()
        }
    }

    /// SHA-256(label, shared point, the TV's public key, this phone's).
    static func sharedKey(mine: P256.KeyAgreement.PrivateKey, tv: Data) throws -> Data {
        let theirs = try P256.KeyAgreement.PublicKey(x963Representation: tv)
        let shared = try mine.sharedSecretFromKeyAgreement(with: theirs).withUnsafeBytes { Data($0) }
        return Data(SHA256.hash(data: label + shared + tv + mine.publicKey.x963Representation))
    }

    static let label = Data("gtsub-relay-v1".utf8)

    // MARK: Messages

    private struct SendRequest: Encodable {
        let room: String
        let data: Data
    }

    private struct SendReply: Decodable {
        let listening: Bool
        let ack: String?
    }

    /// 12-byte nonce, ciphertext, 16-byte tag.
    static func seal(_ message: TVWire.Message, key: SymmetricKey) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let body = try encoder.encode(message)
        guard body.count <= TVWire.maximumFrame else { throw TVWire.FramingError.tooLarge }
        guard let sealed = try AES.GCM.seal(body, using: key, authenticating: label).combined else {
            throw TVWire.FramingError.malformed
        }
        return sealed
    }

    private func write(_ message: TVWire.Message) {
        guard let room, let key else { return }
        var message = message
        sequence += 1
        message.s = sequence
        message.nonce = nonce
        if message.t == .show || message.t == .clear { lastText = message }
        if message.t == .show { hasText = true }
        if message.t == .clear { hasText = false }
        guard let sealed = try? Self.seal(message, key: key) else { return }
        let sent = message, kind = message.t, generation = message.g, sentAt = TVConnection.now
        if kind == .ping { isPinging = true }
        post("send", SendRequest(room: room, data: sealed)) { [weak self] status, data in
            guard let self else { return }
            if kind == .ping { self.isPinging = false }
            guard !self.isStopped else { return }
            let reply = status == 200 ? data.flatMap { try? JSONDecoder().decode(SendReply.self, from: $0) } : nil
            switch reply?.ack {
            case "ok":
                let elapsed = TVConnection.now - sentAt
                self.misses = 0
                self.becomeReady()
                if kind == .ping { self.onEvent(.roundTrip(elapsed)) }
                if kind == .show, let generation { self.onEvent(.shown(generation: generation, milliseconds: elapsed)) }
            case "refused":
                // The page was linked to another phone, or its data was cleared.
                self.refuse(.auth)
            default:
                self.missed(sent, isListening: reply?.listening == true && reply?.ack == nil)
            }
        }
    }

    /// Holding every line back until the next ping would delay them by seconds, so one slow answer from
    /// a page that is there changes nothing, and a lost link is tried again at once.
    private func missed(_ message: TVWire.Message, isListening: Bool) {
        misses += 1
        if isReady, isListening, misses < 2 {
            // The page ignores a line older than the one it has, so sending again is safe.
            if message.s == lastText?.s { write(message) }
            return
        }
        if isReady {
            pending = pending ?? lastText
            queue.asyncAfter(deadline: .now() + Self.retryDelay) { [weak self] in
                guard let self, !self.isStopped, !self.isReady, !self.isPinging else { return }
                self.write(TVWire.Message(.ping))
            }
        }
        isReady = false
        onEvent(.failed(.unreachable))
    }

    static let retryDelay: TimeInterval = 0.3

    private func becomeReady() {
        guard !isReady, let room else { return }
        isReady = true
        onEvent(.ready(tvID: room, name: Self.displayName))
        if let style { write(style) }
        if let pending { write(pending) }
        pending = nil
    }

    // MARK: Ending

    private func close() {
        isStopped = true
        isReady = false
        hasText = false
        heartbeat?.cancel()
        heartbeat = nil
    }

    private func refuse(_ reason: TVWire.Refusal) {
        close()
        onEvent(.failed(.refused(reason)))
    }

    private func giveUp() {
        close()
        onEvent(.failed(.unreachable))
    }

    private func startHeartbeat() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: Self.pingInterval)
        timer.setEventHandler { [weak self] in
            guard let self, !self.isPinging else { return }
            self.write(TVWire.Message(.ping))
        }
        timer.resume()
        heartbeat = timer
    }

    // MARK: Server

    private func post(_ path: String, _ body: some Encodable, done: @escaping @Sendable (Int?, Data?) -> Void) {
        var request = URLRequest(url: baseURL.appending(path: "v1/tv/relay/\(path)"), timeoutInterval: 6)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(body)
        http.dataTask(with: request) { [queue] data, response, _ in
            queue.async { done((response as? HTTPURLResponse)?.statusCode, data) }
        }.resume()
    }
}

nonisolated extension TVConnection.Endpoint {
    /// An LG TV; the room is empty before pairing.
    static func relay(room: String = "") -> Self {
        var endpoint = Self(host: "", port: 0, serviceName: nil)
        endpoint.relayRoom = room
        return endpoint
    }

    /// The right link for this TV: direct inside the home, or sealed through the server for an LG page.
    func connection(
        mode: TVConnection.Mode, onEvent: @escaping @Sendable (TVConnection.Event) -> Void
    ) -> any TVLinking {
        guard let relayRoom else {
            return TVConnection(
                endpoint: self, mode: mode, phoneID: PhoneIdentity.id, phoneName: "iPhone", onEvent: onEvent
            )
        }
        let relayMode: TVRelayConnection.Mode = switch mode {
        case .auth(let secret): .auth(room: relayRoom, key: secret)
        case .pair(let code): .pair(code: code)
        }
        return TVRelayConnection(mode: relayMode, onEvent: onEvent)
    }
}
