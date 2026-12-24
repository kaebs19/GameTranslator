import Foundation

/// Translates one subtitle as fast as it can without guessing:
/// the user's corrections → phrase book → translation memory → on-device model
/// → (only if the user turned it on) the server.
/// Returns `nil` rather than a partial or made-up translation.
nonisolated final class SubtitleTranslator: Sendable {
    enum Source: String, Codable, Sendable {
        case correction, phraseBook, memory, device, server
    }

    struct Translation: Equatable, Sendable {
        var lines: [String]
        var source: Source
    }

    typealias Translate = @Sendable ([String], LanguagePair) async throws -> [String: String]

    private let phrases: PhraseBook
    private let corrections: CorrectionStore?
    private let memory: TranslationCache
    private let device: Translate?
    private let server: Translate?

    /// - Parameters:
    ///   - corrections: The user's own fixes; they win over everything.
    ///   - device: The on-device model; `nil` where it cannot run.
    ///   - server: Only passed when the user enabled server translation.
    init(
        phrases: PhraseBook, corrections: CorrectionStore? = nil, memory: TranslationCache,
        device: Translate?, server: Translate?
    ) {
        self.phrases = phrases
        self.corrections = corrections
        self.memory = memory
        self.device = device
        self.server = server
    }

    /// Before iOS 26 there is no on-device model outside a view, so remote play leans on memory and phrases.
    static func systemDevice() -> Translate? {
        guard #available(iOS 26, *) else { return nil }
        return { try await HeadlessTranslation.translate($0, pair: $1) }
    }

    /// The first translation loads the model, which takes about a second: done before the first subtitle.
    func warmUp(pair: LanguagePair) async { _ = try? await device?(["Let's go."], pair) }

    /// Lines nothing can improve: every one is the user's correction or in the phrase book.
    func settled(_ texts: [String], pair: LanguagePair) async -> Translation? {
        Self.complete(texts, await written(texts, pair: pair))
    }

    /// Puts the user's corrections over a translation that came from somewhere else.
    func corrected(_ lines: [String], of texts: [String], pair: LanguagePair) async -> [String] {
        guard lines.count == texts.count, let corrections else { return lines }
        let fixed = await corrections.translations(for: texts, pair: pair)
        return zip(texts, lines).map { fixed[$0] ?? $1 }
    }

    func translate(_ texts: [String], pair: LanguagePair) async -> Translation? {
        let written = await written(texts, pair: pair)
        if let settled = Self.complete(texts, written) { return settled }
        var found = written.mapValues(\.line)

        // Remembered under the text with codes, so a name translated as a word before is not repeated.
        let shield = NameShield(corrections: await corrections?.all() ?? [], pair: pair)
        let shielded = Dictionary(texts.filter { found[$0] == nil }.map { ($0, shield.shield($0)) }) { first, _ in first }
        let remembered = await memory.translations(for: shielded.values.map(\.text), pair: pair)
        found.merge(Self.restored(remembered, shielded)) { first, _ in first }
        if found.count == Set(texts).count { return Translation(lines: texts.compactMap { found[$0] }, source: .memory) }

        let missing = texts.filter { found[$0] == nil }
        if let device, !Task.isCancelled, let result = await translate(missing, shielded, with: device, pair: pair) {
            found.merge(result) { first, _ in first }
            return Translation(lines: texts.compactMap { found[$0] }, source: .device)
        }
        if let server, !Task.isCancelled, let result = try? await server(missing, pair),
           missing.allSatisfy({ result[$0] != nil }) {
            await memory.store(result, pair: pair)
            found.merge(result) { first, _ in first }
            return Translation(lines: texts.compactMap { found[$0] }, source: .server)
        }
        return nil
    }

    // MARK: Steps

    private func written(_ texts: [String], pair: LanguagePair) async -> [String: (line: String, source: Source)] {
        let fixed = await corrections?.translations(for: texts, pair: pair) ?? [:]
        var found: [String: (line: String, source: Source)] = [:]
        for text in texts {
            if let line = fixed[text] {
                found[text] = (line, .correction)
            } else if let line = phrases.translation(of: text, pair: pair) {
                found[text] = (line, .phraseBook)
            }
        }
        return found
    }

    private static func complete(_ texts: [String], _ found: [String: (line: String, source: Source)]) -> Translation? {
        let lines = texts.compactMap { found[$0] }
        guard !lines.isEmpty, lines.count == texts.count else { return nil }
        return Translation(
            lines: lines.map(\.line), source: lines.contains { $0.source == .correction } ? .correction : .phraseBook
        )
    }

    private func translate(
        _ texts: [String], _ shielded: [String: NameShield.Shielded], with device: Translate, pair: LanguagePair
    ) async -> [String: String]? {
        let requests = texts.compactMap { shielded[$0]?.text }
        guard let answer = try? await device(requests, pair) else { return nil }
        var result = Self.restored(answer, shielded.filter { texts.contains($0.key) })
        // The model lost a code: better a name translated as a word than no line at all.
        let lost = texts.filter { result[$0] == nil && shielded[$0]?.names.isEmpty == false }
        if !lost.isEmpty, let plain = try? await device(lost, pair) { result.merge(plain) { first, _ in first } }
        guard texts.allSatisfy({ result[$0] != nil }) else { return nil }
        await memory.store(answer, pair: pair)
        return result
    }

    private static func restored(
        _ answer: [String: String], _ shielded: [String: NameShield.Shielded]
    ) -> [String: String] {
        var result: [String: String] = [:]
        for (text, shield) in shielded {
            result[text] = answer[shield.text].flatMap { NameShield.restore($0, shield) }
        }
        return result
    }
}
