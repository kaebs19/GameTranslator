#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import CoreGraphics
import Foundation
import Observation

/// The three steps on the home screen: console, TV, start. Each says whether it is done.
@Observable
final class PlayHomeViewModel {
    enum Step: Int, CaseIterable, Identifiable {
        case console, tv, start
        var id: Self { self }
    }

    private(set) var isConsoleReady: Bool
    private(set) var readiness = LanguageReadiness.unknown
    private(set) var isDownloading = false
    private(set) var pair: LanguagePair
    /// Where the broadcast reads subtitles. Saved at once: a running broadcast picks it up on the next frame.
    var region: CGRect {
        get { storedRegion }
        set {
            storedRegion = RemotePlaySettings.clamped(newValue)
            var current = settings.load()
            current.remotePlay.region = storedRegion
            settings.save(current)
        }
    }
    private var storedRegion: CGRect

    let tv: TVLink
    private let consoles: any RegisteredConsoleStoring
    private let settings: any SettingsStoring
    private let languages: any LanguagePreparing
    private let isBroadcastRunning: () -> Bool

    init(
        tv: TVLink, consoles: any RegisteredConsoleStoring, settings: any SettingsStoring,
        languages: any LanguagePreparing, isBroadcastRunning: @escaping () -> Bool
    ) {
        self.tv = tv
        self.consoles = consoles
        self.settings = settings
        self.languages = languages
        self.isBroadcastRunning = isBroadcastRunning
        let current = settings.load()
        isConsoleReady = consoles.load() != nil
        pair = current.pair
        storedRegion = current.remotePlay.region
    }

    /// Bottom third, most games; a lower, narrower box, for games with small subtitles.
    static let regionPresets: [CGRect] = [RemotePlaySettings.subtitles, CGRect(x: 0.15, y: 0.78, width: 0.7, height: 0.2)]

    var isBroadcasting: Bool { isBroadcastRunning() }

    func isDone(_ step: Step) -> Bool {
        switch step {
        case .console: isConsoleReady
        case .tv: tv.isPaired
        case .start: isBroadcasting
        }
    }

    /// The first step not done yet; the screen highlights it.
    var nextStep: Step { Step.allCases.first { !isDone($0) } ?? .start }

    /// On iOS 26+ new lines are translated during play; before that only remembered ones.
    var translatesNewLinesDuringPlay: Bool {
        if #available(iOS 26, *) { return true }
        return false
    }

    /// The home screen is where remote play starts, so a broadcast started from here reads subtitles for the TV.
    func didAppear() async {
        var current = settings.load()
        if !current.remotePlay.sendsToTV, !isBroadcasting {
            current.remotePlay.sendsToTV = true
            settings.save(current)
        }
        isConsoleReady = consoles.load() != nil
        pair = current.pair
        tv.startObserving()
        readiness = await languages.readiness(of: current.pair)
    }

    /// After the console sheet closes.
    func consoleDidChange() { isConsoleReady = consoles.load() != nil }

    func downloadLanguages() async {
        isDownloading = true
        defer { isDownloading = false }
        try? await languages.prepare(pair)
        readiness = await languages.readiness(of: pair)
    }
}

#endif
