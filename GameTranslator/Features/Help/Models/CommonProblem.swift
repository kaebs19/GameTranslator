#if REMOTE_PLAY
import Foundation

/// A problem people meet while setting up or playing, with what fixes it.
/// The same list is on the website (subgg.app/problems): change both together.
nonisolated enum CommonProblem: String, CaseIterable, Identifiable, Sendable {
    // The console
    case signIn, consoleNotFound, linkCode, cannotConnect, passcode
    // The TV
    case tvNotFound, notOverGame
    // Playing
    case wrongPlace, noTranslation, slow, stopped

    enum Group: CaseIterable, Sendable {
        case console, tv, playing
    }

    var id: String { rawValue }

    var group: Group {
        switch self {
        case .signIn, .consoleNotFound, .linkCode, .cannotConnect, .passcode: .console
        case .tvNotFound, .notOverGame: .tv
        case .wrongPlace, .noTranslation, .slow, .stopped: .playing
        }
    }

    static func problems(in group: Group) -> [CommonProblem] {
        allCases.filter { $0.group == group }
    }

    var title: LocalizedStringResource {
        switch self {
        case .signIn: .problemsSignInTitle
        case .consoleNotFound: .problemsConsoleNotFoundTitle
        case .linkCode: .problemsLinkCodeTitle
        case .cannotConnect: .problemsCannotConnectTitle
        case .passcode: .problemsPasscodeTitle
        case .tvNotFound: .problemsTvNotFoundTitle
        case .notOverGame: .problemsNotOverGameTitle
        case .wrongPlace: .problemsWrongPlaceTitle
        case .noTranslation: .problemsNoTranslationTitle
        case .slow: .problemsSlowTitle
        case .stopped: .problemsStoppedTitle
        }
    }

    var fix: LocalizedStringResource {
        switch self {
        case .signIn: .problemsSignInFix
        case .consoleNotFound: .problemsConsoleNotFoundFix
        case .linkCode: .problemsLinkCodeFix
        case .cannotConnect: .problemsCannotConnectFix
        case .passcode: .problemsPasscodeFix
        case .tvNotFound: .problemsTvNotFoundFix
        case .notOverGame: .problemsNotOverGameFix
        case .wrongPlace: .problemsWrongPlaceFix
        case .noTranslation: .problemsNoTranslationFix
        case .slow: .problemsSlowFix
        case .stopped: .problemsStoppedFix
        }
    }
}

extension CommonProblem.Group {
    var title: LocalizedStringResource {
        switch self {
        case .console: .problemsGroupConsole
        case .tv: .problemsGroupTv
        case .playing: .problemsGroupPlaying
        }
    }
}
#endif
