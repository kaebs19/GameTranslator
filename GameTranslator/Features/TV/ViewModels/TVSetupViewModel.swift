#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import Foundation
import Observation

/// Step 2: find the TV app, pair once, test, and choose how the text looks on the TV.
@Observable
final class TVSetupViewModel {
    let link: TVLink
    private(set) var found: [DiscoveredTV] = []
    /// The TV picked from the list, waiting for its 6 digits.
    var chosen: DiscoveredTV?
    var code = ""
    private(set) var style: TVWire.Style

    private let discovery: any TVDiscovering
    private let settings: any SettingsStoring

    init(link: TVLink, discovery: any TVDiscovering, settings: any SettingsStoring) {
        self.link = link
        self.discovery = discovery
        self.settings = settings
        style = settings.load().tv.style
    }

    func startLooking() {
        discovery.start { [weak self] in self?.found = $0 }
    }

    func stopLooking() {
        discovery.stop()
        link.cancelPairing()
    }

    func scanned(_ text: String) { link.pair(scanned: text) }

    func choose(_ tv: DiscoveredTV) {
        chosen = tv
        code = ""
    }

    func submitCode() {
        guard let chosen else { return }
        link.pair(chosen, code: code)
    }

    func submitLGCode() {
        guard link.pairing != .working else { return }
        link.pairLG(code: code)
    }

    func sendTest(text: String) { link.sendTest(text: text) }

    func forget() { link.forget() }

    // MARK: Look

    func setScale(_ scale: Double) { update { $0.scale = scale } }
    func setMask(_ mask: TVWire.Style.Mask) { update { $0.mask = mask } }
    func setShowsOriginal(_ isOn: Bool) { update { $0.showsOriginal = isOn } }

    private func update(_ change: (inout TVWire.Style) -> Void) {
        var current = settings.load()
        change(&current.tv.style)
        settings.save(current)
        style = current.tv.style
        link.styleDidChange()
    }
}

#endif
