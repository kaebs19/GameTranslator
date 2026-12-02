import Foundation

/// Decides when to ask for an App Store rating, so it comes after the app helped and not on first launch.
protocol ReviewPrompting: AnyObject {
    /// Counts one success: a translated picture, or a game session that showed translations.
    /// - Returns: true when this is a good moment to ask.
    func recordSuccess() -> Bool
}

/// Asks once the app has been used for a day and helped at least twice, then again every 30 days
/// at the next success. iOS itself still limits the prompt to three times a year and may show nothing.
final class ReviewPrompt: ReviewPrompting {
    static let minimumSuccesses = 2
    static let firstDelay: TimeInterval = 24 * 60 * 60
    static let repeatInterval: TimeInterval = 30 * 24 * 60 * 60

    private enum Key {
        static let count = "review.successCount"
        static let firstSeen = "review.firstSeen"
        static let lastAsked = "review.lastAsked"
    }

    private let defaults: UserDefaults
    private let now: () -> Date

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
        if defaults.object(forKey: Key.firstSeen) == nil { defaults.set(now(), forKey: Key.firstSeen) }
    }

    func recordSuccess() -> Bool {
        let count = defaults.integer(forKey: Key.count) + 1
        defaults.set(count, forKey: Key.count)
        let date = now()
        let firstSeen = defaults.object(forKey: Key.firstSeen) as? Date ?? date
        guard count >= Self.minimumSuccesses, date.timeIntervalSince(firstSeen) >= Self.firstDelay else { return false }
        if let lastAsked = defaults.object(forKey: Key.lastAsked) as? Date,
           date.timeIntervalSince(lastAsked) < Self.repeatInterval { return false }
        defaults.set(date, forKey: Key.lastAsked)
        return true
    }
}
