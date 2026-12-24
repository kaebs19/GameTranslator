import CoreGraphics
import Foundation

/// How long an Arabic line stays after its English left the screen. Pure.
///
/// Reading, translating and sending take time, so the Arabic starts late. Clearing it together with the
/// English would cut that time from it: a short line would only flash. The next line replaces it at once.
nonisolated enum SubtitleStay {
    /// A comfortable subtitle reading speed.
    static let lettersPerSecond = 16.0
    static let shortest: TimeInterval = 1.5
    static let longest: TimeInterval = 6
    /// The most an unread line stays above the next one.
    static let longestCarry: TimeInterval = 3
    /// Less than this left to read is not worth two lines.
    static let shortestCarry: TimeInterval = 0.4
    /// The most a line is moved later to make up for its late start.
    static let mostDelay: TimeInterval = 2
    /// A translation ready this long after the English left is not shown any more.
    static let latest: TimeInterval = 2.5

    static func readingTime(_ lines: [String]) -> TimeInterval {
        min(max(0.8 + Double(lines.joined(separator: " ").count) / lettersPerSecond, shortest), longest)
    }

    /// As long as the English was there, and never less than it takes to read. All on one clock, in seconds.
    /// - Parameter readFrom: Later than `shownAt` when an unread line was still above it.
    static func end(
        lines: [String], shownAt: TimeInterval, readFrom: TimeInterval? = nil, appearedAt: TimeInterval, goneAt: TimeInterval
    ) -> TimeInterval {
        let delay = min(max(shownAt - appearedAt, 0), mostDelay)
        return max(goneAt + delay, (readFrom ?? shownAt) + readingTime(lines))
    }

    /// Until when the line before stays above the new one; `nil` when it was up long enough to be read.
    static func carryEnd(readFrom: TimeInterval, lines: [String], now: TimeInterval) -> TimeInterval? {
        let end = min(readFrom + readingTime(lines), now + longestCarry)
        return end - now > shortestCarry ? end : nil
    }

    /// Long text gets more width, so it needs fewer lines (the Android TV app draws at most four).
    static func widened(_ box: CGRect?, letters: Int) -> CGRect? {
        guard letters > wideFrom else { return box }
        let box = box ?? CGRect(x: 0.1, y: 0.82, width: 0.8, height: 0.1)
        let width = max(box.width, 0.86)
        return CGRect(x: min(max(box.midX - width / 2, 0), 1 - width), y: box.minY, width: width, height: box.height)
    }

    /// About two lines at the normal width.
    static let wideFrom = 85
    /// About four lines at the full width: more would be cut off.
    static let mostLetters = 210
}
