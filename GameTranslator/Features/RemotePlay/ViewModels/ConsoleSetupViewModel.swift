#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import Foundation
import Observation

/// Step 1: find the PlayStation, sign in with the second account, link with the PIN the console shows.
@Observable
final class ConsoleSetupViewModel {
    enum Stage: Equatable {
        case finding
        case signingIn
        case pin
        case linking
        case done
    }

    enum Failure: Equatable {
        case notFound, signIn, pin, unavailable
    }

    private(set) var stage = Stage.finding
    private(set) var consoles: [DiscoveredConsole] = []
    private(set) var isSearching = false
    private(set) var failure: Failure?
    private(set) var registered: RegisteredConsole?
    var chosen: DiscoveredConsole?
    var manualAddress = ""
    var pin = ""

    private let store: any RegisteredConsoleStoring
    private let search: @Sendable ([String]?) async -> [DiscoveredConsole]
    private let accountID: @Sendable (String) async throws -> Data
    private let link: @Sendable (DiscoveredConsole, Data, UInt32) async throws -> RegisteredConsole
    @ObservationIgnored private var account: Data?

    init(
        store: any RegisteredConsoleStoring,
        search: @escaping @Sendable ([String]?) async -> [DiscoveredConsole] = ConsoleSetupViewModel.systemSearch,
        accountID: @escaping @Sendable (String) async throws -> Data = { try await PSNAccount.accountID(code: $0) },
        link: @escaping @Sendable (DiscoveredConsole, Data, UInt32) async throws -> RegisteredConsole = {
            try await ConsoleRegistration().register($0, accountID: $1, pin: $2)
        }
    ) {
        self.store = store
        self.search = search
        self.accountID = accountID
        self.link = link
        registered = store.load()
        if registered != nil { stage = .done }
    }

    nonisolated static func systemSearch(_ addresses: [String]?) async -> [DiscoveredConsole] {
        await Task.detached(priority: .userInitiated) {
            ConsoleDiscovery.search(addresses: addresses ?? ConsoleDiscovery.candidateAddresses())
        }.value
    }

    // MARK: Finding

    func find() async {
        guard !isSearching else { return }
        isSearching = true
        defer { isSearching = false }
        let typed = manualAddress.trimmingCharacters(in: .whitespaces)
        let found = await search(typed.isEmpty ? nil : [typed])
        consoles = found
        failure = found.isEmpty ? .notFound : nil
        if chosen == nil || !found.contains(where: { $0.id == chosen?.id }) { chosen = found.first }
    }

    func choose(_ console: DiscoveredConsole) {
        chosen = console
        failure = nil
        stage = .signingIn
    }

    // MARK: Signing in

    /// The browser reached Sony's redirect with a one-time code.
    func signedIn(code: String) async {
        do {
            account = try await accountID(code)
            failure = nil
            stage = .pin
        } catch {
            failure = .signIn
            stage = .signingIn
        }
    }

    // MARK: Linking

    var canLink: Bool { pin.count == 8 && account != nil && chosen != nil && stage == .pin }

    func linkConsole() async {
        guard canLink, let console = chosen, let account, let value = UInt32(pin) else { return }
        stage = .linking
        do {
            let result = try await link(console, account, value)
            try store.save(result)
            registered = result
            failure = nil
            stage = .done
        } catch ConsoleRegistration.Failure.libraryUnavailable {
            failure = .unavailable
            stage = .pin
        } catch {
            failure = .pin
            stage = .pin
        }
    }

    func setPIN(_ text: String) { pin = String(text.filter(\.isNumber).prefix(8)) }

    func forget() {
        store.remove()
        registered = nil
        account = nil
        pin = ""
        stage = .finding
    }
}

#endif
