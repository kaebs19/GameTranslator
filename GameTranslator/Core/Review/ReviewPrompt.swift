import Foundation

/// Decides when to ask for an App Store rating, so it comes after the app helped and not on first launch.
protocol ReviewPrompting: AnyObject {
    /// Counts one successful translation.
    /// - Returns: true when this is a good moment to ask.
    func recordSuccess() -> Bool
}

/// Asks after the 3rd successful translation, then after every 30 more, at most once per app version.
/// iOS itself still limits the prompt to three times a year and may show nothing.
final class ReviewPrompt: ReviewPrompting {
    static let firstAsk = 3
    static let laterAsk = 30

    private enum Key {
        static let count = "review.successCount"
        static let askedAt = "review.askedAtCount"
        static let askedVersion = "review.askedVersion"
    }

    private let defaults: UserDefaults
    private let version: String

    init(
        defaults: UserDefaults = .standard,
        version: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    ) {
        self.defaults = defaults
        self.version = version
    }

    func recordSuccess() -> Bool {
        let count = defaults.integer(forKey: Key.count) + 1
        defaults.set(count, forKey: Key.count)
        guard defaults.string(forKey: Key.askedVersion) != version else { return false }
        let askedAt = defaults.integer(forKey: Key.askedAt)
        let isDue = askedAt == 0 ? count >= Self.firstAsk : count - askedAt >= Self.laterAsk
        guard isDue else { return false }
        defaults.set(count, forKey: Key.askedAt)
        defaults.set(version, forKey: Key.askedVersion)
        return true
    }
}
