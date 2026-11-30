#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import CChiaki
import Foundation

/// A console this phone registered with. The two keys let it start Remote Play later without a PIN.
nonisolated struct RegisteredConsole: Codable, Equatable, Sendable {
    var id: String
    var name: String
    var address: String
    var isPS5: Bool
    /// `ChiakiTarget` raw value.
    var target: Int32
    /// 16 bytes, zero padded.
    var registKey: Data
    /// 16 bytes ("morning" in chiaki).
    var rpKey: Data
    var accountID: Data
}

nonisolated protocol RegisteredConsoleStoring: Sendable {
    func load() -> RegisteredConsole?
    func save(_ console: RegisteredConsole) throws
    func remove()
}

/// One console, in the Keychain of this device only.
nonisolated struct KeychainConsoleStore: RegisteredConsoleStoring {
    private let keys: any KeyStoring

    init(keys: any KeyStoring = KeychainKeyStore(account: "registeredConsole")) {
        self.keys = keys
    }

    func load() -> RegisteredConsole? {
        keys.load().flatMap { try? JSONDecoder().decode(RegisteredConsole.self, from: Data($0.utf8)) }
    }

    func save(_ console: RegisteredConsole) throws {
        let data = try JSONEncoder().encode(console)
        try keys.save(String(decoding: data, as: UTF8.self))
    }

    func remove() { keys.remove() }
}

/// Registers this phone with a console, using the 8-digit PIN the console shows under
/// Settings → System → Remote Play → Link Device.
nonisolated final class ConsoleRegistration: @unchecked Sendable {
    enum Failure: Error, Equatable {
        case libraryUnavailable
        case couldNotStart(String)
        /// Usually a wrong or expired PIN, or the account is not on that console.
        case refused
        case canceled
    }

    /// Fixed memory: chiaki's registration thread keeps these addresses (see RemotePlaySession).
    private let regist = UnsafeMutablePointer<ChiakiRegist>.allocate(capacity: 1)
    private let log = UnsafeMutablePointer<ChiakiLog>.allocate(capacity: 1)

    init() {
        regist.initialize(to: ChiakiRegist())
        log.initialize(to: ChiakiLog())
    }

    deinit {
        regist.deinitialize(count: 1)
        regist.deallocate()
        log.deinitialize(count: 1)
        log.deallocate()
    }
    private var continuation: CheckedContinuation<RegisteredConsole, any Error>?
    private var console: DiscoveredConsole?
    private var accountID = Data()
    private let lock = NSLock()

    /// Chiaki's numeric version of the console, from the system version it reported.
    static func target(isPS5: Bool, systemVersion: String?) -> ChiakiTarget {
        let version = Int(systemVersion ?? "") ?? 0
        if isPS5 { return version == 8_050_000 ? CHIAKI_TARGET_PS5_UNKNOWN : CHIAKI_TARGET_PS5_1 }
        if version >= 8_000_000 { return CHIAKI_TARGET_PS4_10 }
        if version >= 7_000_000 { return CHIAKI_TARGET_PS4_9 }
        return CHIAKI_TARGET_PS4_8
    }

    func register(_ console: DiscoveredConsole, accountID: Data, pin: UInt32) async throws -> RegisteredConsole {
        guard ChiakiLibrary.isReady else { throw Failure.libraryUnavailable }
        self.console = console
        self.accountID = accountID
        return try await withCheckedThrowingContinuation { continuation in
            lock.withLock { self.continuation = continuation }
            start(pin: pin)
        }
    }

    func cancel() { chiaki_regist_stop(regist) }

    private func start(pin: UInt32) {
        guard let console else { return }
        chiaki_log_init(log, UInt32(CHIAKI_LOG_ERROR.rawValue | CHIAKI_LOG_WARNING.rawValue), nil, nil)
        var info = ChiakiRegistInfo()
        info.target = Self.target(isPS5: console.isPS5, systemVersion: console.systemVersion)
        info.broadcast = false
        info.pin = pin
        withUnsafeMutableBytes(of: &info.psn_account_id) { buffer in
            _ = accountID.prefix(buffer.count).copyBytes(to: buffer.bindMemory(to: UInt8.self))
        }
        let user = Unmanaged.passRetained(self).toOpaque()
        let error = console.address.withCString { host -> ChiakiErrorCode in
            info.host = host
            // chiaki copies the host string before chiaki_regist_start returns.
            return chiaki_regist_start(regist, log, &info, { event, user in
                guard let event, let user else { return }
                Unmanaged<ConsoleRegistration>.fromOpaque(user).takeRetainedValue().finish(event.pointee)
            }, user)
        }
        if error != CHIAKI_ERR_SUCCESS {
            Unmanaged<ConsoleRegistration>.fromOpaque(user).release()
            resume(.failure(Failure.couldNotStart(ChiakiLibrary.message(error))))
        }
    }

    private func finish(_ event: ChiakiRegistEvent) {
        switch event.type {
        case CHIAKI_REGIST_EVENT_TYPE_FINISHED_SUCCESS:
            guard let host = event.registered_host?.pointee, let console else { return resume(.failure(Failure.refused)) }
            let registKey = withUnsafeBytes(of: host.rp_regist_key) { Data($0) }
            let rpKey = withUnsafeBytes(of: host.rp_key) { Data($0) }
            let nickname = withUnsafeBytes(of: host.server_nickname) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            resume(.success(RegisteredConsole(
                id: console.id, name: nickname.isEmpty ? console.name : nickname, address: console.address,
                isPS5: console.isPS5, target: Int32(host.target.rawValue), registKey: registKey, rpKey: rpKey,
                accountID: accountID
            )))
        case CHIAKI_REGIST_EVENT_TYPE_FINISHED_CANCELED:
            resume(.failure(Failure.canceled))
        default:
            resume(.failure(Failure.refused))
        }
    }

    private func resume(_ result: Result<RegisteredConsole, any Error>) {
        let continuation = lock.withLock { () -> CheckedContinuation<RegisteredConsole, any Error>? in
            defer { self.continuation = nil }
            return self.continuation
        }
        continuation?.resume(with: result)
        // The regist thread ends after its callback; join it off that thread.
        DispatchQueue.global().async { [self] in chiaki_regist_fini(regist) }
    }
}

#endif
