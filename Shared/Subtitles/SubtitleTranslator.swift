import Foundation

/// Translates one subtitle as fast as it can without guessing:
/// phrase book → translation memory → on-device model → (only if the user turned it on) the server.
/// Returns `nil` rather than a partial or made-up translation.
nonisolated final class SubtitleTranslator: Sendable {
    enum Source: String, Codable, Sendable {
        case phraseBook, memory, device, server
    }

    struct Translation: Equatable, Sendable {
        var lines: [String]
        var source: Source
    }

    typealias Translate = @Sendable ([String], LanguagePair) async throws -> [String: String]

    private let phrases: PhraseBook
    private let memory: TranslationCache
    private let device: Translate?
    private let server: Translate?

    /// - Parameters:
    ///   - device: The on-device model; `nil` where it cannot run.
    ///   - server: Only passed when the user enabled server translation.
    init(phrases: PhraseBook, memory: TranslationCache, device: Translate?, server: Translate?) {
        self.phrases = phrases
        self.memory = memory
        self.device = device
        self.server = server
    }

    /// Before iOS 26 there is no on-device model outside a view, so remote play leans on memory and phrases.
    static func systemDevice() -> Translate? {
        guard #available(iOS 26, *) else { return nil }
        return { try await HeadlessTranslation.translate($0, pair: $1) }
    }

    func translate(_ texts: [String], pair: LanguagePair) async -> Translation? {
        var found: [String: String] = [:]
        for text in texts { found[text] = phrases.translation(of: text, pair: pair) }
        if found.count == texts.count { return Translation(lines: texts.compactMap { found[$0] }, source: .phraseBook) }

        let remembered = await memory.translations(for: texts.filter { found[$0] == nil }, pair: pair)
        found.merge(remembered) { first, _ in first }
        if found.count == texts.count {
            return Translation(lines: texts.compactMap { found[$0] }, source: remembered.isEmpty ? .phraseBook : .memory)
        }

        let missing = texts.filter { found[$0] == nil }
        for (source, translate) in [(Source.device, device), (.server, server)] {
            guard let translate, !Task.isCancelled else { continue }
            guard let result = try? await translate(missing, pair), missing.allSatisfy({ result[$0] != nil }) else {
                continue
            }
            await memory.store(result, pair: pair)
            found.merge(result) { first, _ in first }
            return Translation(lines: texts.compactMap { found[$0] }, source: source)
        }
        return nil
    }
}
