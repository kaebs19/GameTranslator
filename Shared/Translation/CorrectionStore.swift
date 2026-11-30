import Foundation

/// A translation the user fixed by hand. It wins over every engine and the cache.
nonisolated struct Correction: Codable, Hashable, Identifiable, Sendable {
    let original: String
    let translation: String
    let source: String
    let target: String

    var id: String { CorrectionStore.key(original, LanguagePair(source: source, target: target)) }
    var pair: LanguagePair { LanguagePair(source: source, target: target) }
}

/// The user's own glossary: names, terms and lines they corrected, kept on the device only.
/// Unlike `TranslationCache` it never evicts, and clearing the cache leaves it alone.
actor CorrectionStore {
    private let fileURL: URL
    private var corrections: [String: Correction] = [:]
    private var isLoaded = false

    init(fileURL: URL = CorrectionStore.defaultFileURL) {
        self.fileURL = fileURL
    }

    static var defaultFileURL: URL {
        (AppGroup.containerURL ?? URL.applicationSupportDirectory).appending(path: "corrections.json")
    }

    /// Sorted by the original text, for a stable list.
    func all() -> [Correction] {
        loadIfNeeded()
        return corrections.values.sorted { $0.original.localizedStandardCompare($1.original) == .orderedAscending }
    }

    func translations(for texts: [String], pair: LanguagePair) -> [String: String] {
        loadIfNeeded()
        guard !corrections.isEmpty else { return [:] }
        var found: [String: String] = [:]
        for text in texts {
            if let correction = corrections[Self.key(text, pair)] { found[text] = correction.translation }
        }
        return found
    }

    /// An empty translation removes the correction.
    func save(_ translation: String, for original: String, pair: LanguagePair) {
        loadIfNeeded()
        let key = Self.key(original, pair)
        let trimmed = translation.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            corrections[key] = nil
        } else {
            corrections[key] = Correction(original: original, translation: trimmed, source: pair.source, target: pair.target)
        }
        persist()
    }

    func remove(_ id: Correction.ID) {
        loadIfNeeded()
        corrections[id] = nil
        persist()
    }

    /// Same rule as the cache: spacing is ignored, case is kept.
    nonisolated static func key(_ text: String, _ pair: LanguagePair) -> String {
        "\(pair.source)>\(pair.target)|\(TextNormalizer.collapsingWhitespace(text))"
    }

    private func loadIfNeeded() {
        guard !isLoaded else { return }
        isLoaded = true
        guard let data = try? Data(contentsOf: fileURL),
              let list = try? JSONDecoder().decode([Correction].self, from: data) else { return }
        corrections = Dictionary(list.map { ($0.id, $0) }) { _, new in new }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(Array(corrections.values)) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
