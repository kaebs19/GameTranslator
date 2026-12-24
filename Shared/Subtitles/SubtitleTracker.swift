import Foundation

/// Decides when a subtitle appeared, changed or went away. Pure logic, one queue.
///
/// Every new subtitle gets a higher generation. A translation that finishes for an older generation
/// is thrown away, so delayed work never brings back text that is no longer on screen.
///
/// With `settles`, a line that is still being typed letter by letter is held back until it is finished,
/// so half a sentence is never translated. A line that already ends like a sentence is not delayed.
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
    /// A line that has not grown for this long is finished.
    static let settleTime: TimeInterval = 0.2
    /// Very slow typing is shown in parts rather than kept waiting longer than this.
    static let longestWait: TimeInterval = 3
    /// Fewer new letters than this at the end of a shown line are a misreading, not typing.
    static let grownLetters = 3

    /// A line on screen that is not handed out yet.
    private struct Pending: Sendable {
        var texts: [String]
        var key: [Character]
        let started: TimeInterval
        var changed: TimeInterval
        var hasGrown = false
    }

    private(set) var generation = 0
    private(set) var current: [String] = []
    /// How long the newest subtitle was complete on screen before it was handed out.
    private(set) var heldFor: TimeInterval = 0
    private var emptyReadings = 0
    private var pending: Pending?
    private let settles: Bool

    /// - Parameter settles: Needs `update` to be called for every frame, also unchanged ones.
    init(settles: Bool = false) { self.settles = settles }

    /// A line is waiting to be finished: read every frame, however little it changed.
    var isSettling: Bool { pending != nil }

    /// A line just seen and not growing so far, while it is held back: likely the finished one.
    var startedLine: [String]? { pending.flatMap { $0.hasGrown ? nil : $0.texts } }

    /// - Parameter now: Any steadily growing clock, in seconds. Only used with `settles`.
    mutating func update(_ texts: [String], at now: TimeInterval = 0) -> Change {
        guard !texts.isEmpty else {
            emptyReadings += 1
            guard emptyReadings == Self.emptyReadingsToClear else { return .none }
            pending = nil
            return clear()
        }
        emptyReadings = 0
        guard settles else {
            guard !Self.isSame(texts, current) else { return .none }
            return show(texts)
        }
        if Self.isSame(texts, current), !Self.hasGrown(from: Self.key(current), to: Self.key(texts)) {
            pending = nil
            return .none
        }
        return settle(texts, at: now)
    }

    func isCurrent(_ generation: Int) -> Bool { generation == self.generation }

    // MARK: Typed lines

    private mutating func settle(_ texts: [String], at now: TimeInterval) -> Change {
        let key = Self.key(texts)
        var line = pending ?? Pending(texts: texts, key: key, started: now, changed: now)
        if key != line.key {
            if key.count > line.key.count, Self.isStart(line.key, of: key) {
                line.texts = texts
                line.key = key
                line.changed = now
                line.hasGrown = true
            } else if !Self.isSame(texts, line.texts) {
                line = Pending(texts: texts, key: key, started: now, changed: now)
            }
        } else {
            // Same letters: the newest reading may have the punctuation that ends the sentence.
            line.texts = texts
        }
        let isFinished = Self.endsSentence(line.texts) || now - line.changed >= Self.settleTime
        guard isFinished || now - line.started >= Self.longestWait else {
            pending = line
            // The line before it must not stay over a new one that takes seconds to type.
            let continuesShown = Self.isStart(Self.key(current), of: line.key)
            return line.hasGrown && !continuesShown ? clear() : .none
        }
        pending = nil
        heldFor = now - line.changed
        return show(line.texts)
    }

    private mutating func show(_ texts: [String]) -> Change {
        current = texts
        generation += 1
        return .appeared(generation: generation, texts: texts)
    }

    private mutating func clear() -> Change {
        guard !current.isEmpty else { return .none }
        current = []
        generation += 1
        return .cleared(generation: generation)
    }

    // MARK: Comparing

    /// The same line read better, or with more of it on screen: it replaces the old one instead of following it.
    static func isRevision(_ new: String, of old: String) -> Bool {
        let (a, b) = (key([old]), key([new]))
        return isStart(a, of: b) || isStart(b, of: a) || EditDistance.isWithin(max(a.count, b.count) / 4, a, b)
    }

    /// One misread letter is not a new subtitle; a word more (typewriter subtitles) is.
    static func isSame(_ a: [String], _ b: [String]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { first, second in
            let (x, y) = (Array(TextNormalizer.comparisonKey(first)), Array(TextNormalizer.comparisonKey(second)))
            let allowed = Int(Double(max(x.count, y.count)) * (1 - sameText))
            return EditDistance.isWithin(allowed, x, y)
        }
    }

    /// Ends like a sentence, so nothing more is expected. One word alone could be "Mr." or "Wait...".
    static func endsSentence(_ texts: [String]) -> Bool {
        let text = texts.joined(separator: " ")
        let words = text.split(whereSeparator: \.isWhitespace)
        guard words.count >= 2, let last = words.last, !titles.contains(last.lowercased()) else { return false }
        return text.last { !"\"'”’»)]".contains($0) && !$0.isWhitespace }.map { ".!?…".contains($0) } ?? false
    }

    private static let titles: Set<String> = ["mr.", "mrs.", "ms.", "dr.", "st.", "sgt.", "lt.", "capt.", "no."]

    private static func key(_ texts: [String]) -> [Character] {
        Array(TextNormalizer.comparisonKey(texts.joined(separator: " ")))
    }

    private static func hasGrown(from old: [Character], to new: [Character]) -> Bool {
        new.count >= old.count + grownLetters && isStart(old, of: new)
    }

    /// Whether `new` begins with `old`, allowing for a few misread letters.
    private static func isStart(_ old: [Character], of new: [Character]) -> Bool {
        guard !old.isEmpty, new.count >= old.count else { return false }
        return EditDistance.isWithin(old.count / 10, old, Array(new.prefix(old.count)))
    }
}
