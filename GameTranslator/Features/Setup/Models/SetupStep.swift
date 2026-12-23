import Foundation

/// The kind of TV, chosen first: it decides which steps a beginner sees.
nonisolated enum SetupTV: String, CaseIterable, Sendable {
    /// Google TV / Android TV: our TV app draws the Arabic over the game.
    case android
    /// LG: our page in the TV's browser shows the HDMI picture with the Arabic over it.
    case lg
    /// Samsung and any other AirPlay TV: the phone sends the game and the Arabic.
    case airplay
    /// No TV: the game and the Arabic on the phone.
    case none
}

/// One screen of the setup guide, with its animation (`Resources/Animations`).
nonisolated enum SetupStep: String, CaseIterable, Sendable {
    case chooseTV, remotePlay, secondAccount, linkConsole
    case installTVApp, allowOverlay, scanCode, testOnTV
    case openLGPage, enterLGCode
    case airplay
    case subtitles, subtitleBox, play

    var animation: String {
        switch self {
        case .chooseTV: "01-choose-tv"
        case .remotePlay: "02-console-remote-play"
        case .secondAccount: "03-second-account"
        case .linkConsole: "04-link-console"
        case .installTVApp: "05-install-tv-app"
        case .allowOverlay: "06-allow-overlay"
        case .scanCode: "07-scan-tv-code"
        // Generic pictures (a TV being chosen, a phone linking to it) until LG has its own.
        case .openLGPage: "01-choose-tv"
        case .enterLGCode: "07-scan-tv-code"
        case .airplay: "08-airplay-mirror"
        case .subtitles: "09-turn-on-subtitles"
        case .subtitleBox: "10-set-subtitle-box"
        case .play: "11-arabic-on-tv"
        case .testOnTV: "12-test-on-tv"
        }
    }

    /// Photos of the real screens for this step (`Resources/Examples/example-<name>.jpg`), names
    /// and accounts hidden. The same pictures are on the website's guide.
    var examples: [String] {
        switch self {
        case .remotePlay: ["remote-play", "rest-mode"]
        case .secondAccount: ["add-user"]
        case .linkConsole: ["link-console"]
        case .installTVApp: ["tv-downloader"]
        case .allowOverlay: ["tv-allow-button", "tv-overlay-switch", "tv-ready"]
        case .testOnTV: ["tv-test-line"]
        default: []
        }
    }

    /// Only the steps for this TV, in order. Before a TV is chosen, only the first one.
    static func steps(for tv: SetupTV?) -> [SetupStep] {
        guard let tv else { return [.chooseTV] }
        let console: [SetupStep] = [.chooseTV, .remotePlay, .secondAccount, .linkConsole]
        let game: [SetupStep] = [.subtitles, .subtitleBox, .play]
        switch tv {
        case .android: return console + [.installTVApp, .allowOverlay, .scanCode, .testOnTV] + game
        case .lg: return console + [.openLGPage, .enterLGCode, .testOnTV] + game
        case .airplay: return console + [.airplay] + game
        case .none: return console + game
        }
    }
}
