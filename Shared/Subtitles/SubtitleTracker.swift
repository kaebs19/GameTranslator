import Foundation

/// Decides when a subtitle appeared, changed or went away. Pure logic, one queue.
///
/// Every new subtitle gets a higher generation. A translation that finishes for an older generation
/// is thrown away, so delayed work never brings back text that is no longer on screen.
nonisolated struct SubtitleTracker: Sendable {
    enum Change: Equatable, Sendable {
        case none
        case appeared(generation: Int, texts: [String])
        case cleared(generation: Int)
    }

    /// Readings without text before the subtitle counts as gone. Two, so one missed reading does not blink.
    static let emptyReadingsToClear = 2
    /// Two readings this alike (letters, case and punctuation ignored) are the same subtitle.
    static let sameText = 0.85

    private(set) var generation = 0
    private(set) var current: [String] = []
    private var emptyReadings = 0

    mutating func update(_ texts: [String]) -> Change {
        guard !texts.isEmpty else {
            emptyReadings += 1
            guard emptyReadings == Self.emptyReadingsToClear, !current.isEmpty else { return .none }
            current = []
            generation += 1
            return .cleared(generation: generation)
        }
        emptyReadings = 0
        guard !Self.isSame(texts, current) else { return .none }
        current = texts
        generation += 1
        return .appeared(generation: generation, texts: texts)
    }

    func isCurrent(_ generation: Int) -> Bool { generation == self.generation }

    /// One misread letter is not a new subtitle; a word more (typewriter subtitles) is.
    static func isSame(_ a: [String], _ b: [String]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { first, second in
            let (x, y) = (Array(TextNormalizer.comparisonKey(first)), Array(TextNormalizer.comparisonKey(second)))
            let allowed = Int(Double(max(x.count, y.count)) * (1 - sameText))
            return EditDistance.isWithin(allowed, x, y)
        }
    }
}
