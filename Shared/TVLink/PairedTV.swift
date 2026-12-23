import Foundation

/// A TV this phone paired with. The secret is in the Keychain, shared with the broadcast extension.
nonisolated struct PairedTV: Codable, Equatable, Identifiable, Sendable {
    /// The TV app's own id, from its `hello`.
    let id: String
    var name: String
    /// Last address that worked. The Bonjour name is tried when it fails (addresses change).
    var host: String
    var port: UInt16
    var serviceName: String?
    /// Only for an LG TV: its page's room on the relay. It has no address.
    var relayRoom: String?

    var isLG: Bool { relayRoom != nil }

    var endpoint: TVConnection.Endpoint {
        TVConnection.Endpoint(host: host, port: port, serviceName: serviceName, relayRoom: relayRoom)
    }
}

/// What a QR code on the TV holds: `gtsub://pair?h=192.168.1.20&p=47810&c=<code>&n=<name>`.
nonisolated struct TVPairingInvite: Equatable, Sendable {
    static let scheme = "gtsub"

    var host: String
    var port: UInt16
    var code: String
    var name: String?

    init(host: String, port: UInt16 = TVWire.port, code: String, name: String? = nil) {
        self.host = host
        self.port = port
        self.code = code
        self.name = name
    }

    init?(url string: String) {
        guard let components = URLComponents(string: string), components.scheme == Self.scheme,
              components.host == "pair" else { return nil }
        let items = Dictionary(
            (components.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first }
        )
        guard let host = items["h"], !host.isEmpty, let code = items["c"], code.count >= 6 else { return nil }
        self.host = host
        port = items["p"].flatMap(UInt16.init) ?? TVWire.port
        self.code = code
        name = items["n"].flatMap { $0.isEmpty ? nil : $0 }
    }
}

/// The one paired TV (the TV app accepts one phone at a time, and one TV is what people have).
nonisolated protocol PairedTVStoring {
    func load() -> (tv: PairedTV, secret: Data)?
    func save(_ tv: PairedTV, secret: Data) throws
    func update(_ tv: PairedTV)
    func remove()
}

nonisolated struct AppGroupPairedTVStore: PairedTVStoring {
    private static let key = "tvLink.pairedTV"
    private let defaults: UserDefaults
    private let secrets: any KeyStoring

    init(
        defaults: UserDefaults = AppGroup.defaults,
        secrets: any KeyStoring = KeychainKeyStore(account: "tvLinkSecret", accessGroup: AppGroup.identifier)
    ) {
        self.defaults = defaults
        self.secrets = secrets
    }

    func load() -> (tv: PairedTV, secret: Data)? {
        guard let data = defaults.data(forKey: Self.key),
              let tv = try? JSONDecoder().decode(PairedTV.self, from: data),
              let secret = secrets.load().flatMap({ Data(base64Encoded: $0) }) else { return nil }
        return (tv, secret)
    }

    func save(_ tv: PairedTV, secret: Data) throws {
        try secrets.save(secret.base64EncodedString())
        update(tv)
    }

    func update(_ tv: PairedTV) {
        defaults.set(try? JSONEncoder().encode(tv), forKey: Self.key)
    }

    func remove() {
        defaults.removeObject(forKey: Self.key)
        secrets.remove()
    }
}

/// This phone's id towards TVs. Random, kept on this device, not tied to any account.
nonisolated enum PhoneIdentity {
    private static let key = "tvLink.phoneID"

    static var id: String {
        let defaults = AppGroup.defaults
        if let id = defaults.string(forKey: key) { return id }
        let id = UUID().uuidString
        defaults.set(id, forKey: key)
        return id
    }
}
