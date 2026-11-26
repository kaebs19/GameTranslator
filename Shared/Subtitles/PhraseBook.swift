import Foundation

/// Short lines every game says, translated ahead of time (written for this app, not taken from any game).
/// English → Arabic only. Matching ignores case and punctuation, but the line must be the whole phrase:
/// "Go" is in the book, "Go home" is not, so a sentence is never half-translated from here.
nonisolated struct PhraseBook: Sendable {
    /// Case and spacing ignored, punctuation kept: "Go!" and "Go" can differ.
    private let exact: [String: String]
    /// Punctuation ignored too, for what the reader misses or adds.
    private let loose: [String: String]

    init(entries: [String: String]) {
        var exact: [String: String] = [:], loose: [String: String] = [:]
        // Sorted so the same book always gives the same answer when two lines differ only in punctuation.
        for (english, arabic) in entries.sorted(by: { $0.key < $1.key }) {
            exact[Self.exactKey(english)] = arabic
            if loose[Self.key(english)] == nil { loose[Self.key(english)] = arabic }
        }
        self.exact = exact
        self.loose = loose
    }

    /// The book shipped in `GamePhrases.json`, in whichever bundle runs this code.
    static let bundled: PhraseBook = {
        guard let url = Bundle.main.url(forResource: "GamePhrases", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([String: String].self, from: data) else {
            return PhraseBook(entries: [:])
        }
        return PhraseBook(entries: entries)
    }()

    var count: Int { exact.count }

    func translation(of text: String, pair: LanguagePair) -> String? {
        guard pair.source.hasPrefix("en"), pair.target.hasPrefix("ar") else { return nil }
        return exact[Self.exactKey(text)] ?? loose[Self.key(text)]
    }

    private static func key(_ text: String) -> String { TextNormalizer.comparisonKey(text) }

    private static func exactKey(_ text: String) -> String { TextNormalizer.collapsingWhitespace(text).lowercased() }
}
