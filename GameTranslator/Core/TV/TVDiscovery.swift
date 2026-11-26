import Foundation
import Network

/// A TV app found on the home network through Bonjour.
nonisolated struct DiscoveredTV: Equatable, Identifiable, Sendable {
    /// The Bonjour service name; the TV app makes it unique.
    let serviceName: String
    var id: String { serviceName }
    /// Shown to the user. The TV app puts its display name in the service name.
    var name: String { serviceName }
}

protocol TVDiscovering: AnyObject {
    /// Called on the main actor with the full list every time it changes.
    func start(_ update: @escaping @MainActor ([DiscoveredTV]) -> Void)
    func stop()
}

/// Looks for `_gtsub._tcp` services. Asks for local-network permission the first time.
final class BonjourTVDiscovery: TVDiscovering {
    private var browser: NWBrowser?

    func start(_ update: @escaping @MainActor ([DiscoveredTV]) -> Void) {
        stop()
        let browser = NWBrowser(for: .bonjour(type: TVWire.serviceType, domain: "local."), using: .tcp)
        browser.browseResultsChangedHandler = { results, _ in
            let tvs = results.compactMap { result -> DiscoveredTV? in
                guard case .service(let name, _, _, _) = result.endpoint else { return nil }
                return DiscoveredTV(serviceName: name)
            }
            .sorted { $0.name < $1.name }
            Task { @MainActor in update(tvs) }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }
}
