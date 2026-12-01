import CoreGraphics
import Foundation

/// What the broadcast tells the app about remote play to the TV. Written on every change, read by the home screen.
/// Holds the current subtitle only, never a history.
nonisolated struct RemotePlayReport: Codable, Equatable, Sendable {
    enum TVState: String, Codable, Sendable {
        /// No TV is paired; subtitles are read but not shown anywhere but the app.
        case notPaired
        case connecting
        case connected
        /// The TV refused this phone: pair again.
        case refused
        case unreachable
    }

    var tvState = TVState.notPaired
    var tvName: String?
    var original: [String] = []
    var translation: [String] = []
    /// Where the original subtitle is, in the 16:9 game picture (normalized, top-left); for drawing over it.
    var box: CGRect?
    var source: SubtitleTranslator.Source?
    /// The last subtitle could not be translated (no model and not remembered).
    var missedTranslation = false
    /// Milliseconds from reading the change to the TV saying it drew it; median of recent subtitles.
    var latency: Int?
    /// Milliseconds the text reader took, median of recent readings.
    var readTime: Int?
    var updated = Date.now
}

/// Median of the last few values, for numbers that should not jump around on screen.
nonisolated struct RollingMedian: Sendable {
    private var values: [Int] = []
    private let capacity: Int

    init(capacity: Int = 20) { self.capacity = capacity }

    mutating func add(_ value: Int) {
        values.append(value)
        if values.count > capacity { values.removeFirst(values.count - capacity) }
    }

    var median: Int? {
        guard !values.isEmpty else { return nil }
        return values.sorted()[values.count / 2]
    }
}
