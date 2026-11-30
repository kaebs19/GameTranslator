import Foundation

/// The optional better translation from the SubGG server (a language model that understands slang and
/// context). Only used when the user turned it on. The on-device translation is shown first; the
/// server's replaces it about a second later. Server answers are remembered on the Mac, so a line
/// is sent once.
nonisolated final class ServerRefinement: Sendable {
    typealias Ask = @Sendable (_ texts: [String], _ pair: LanguagePair, _ style: ServerSettings.Style, _ context: [String]) async throws -> [String: String]

    enum Outcome: Equatable, Sendable {
        case refined([String])
        case failed(SubGGError)
    }

    private let ask: Ask
    /// Server answers only, apart from the on-device memory: a hit here needs no request.
    private let memory: TranslationCache

    init(ask: @escaping Ask, memory: TranslationCache) {
        self.ask = ask
        self.memory = memory
    }

    /// The real server, with an anonymous device token kept in this Mac's Keychain.
    static func subgg(memory: TranslationCache) -> ServerRefinement {
        let client = SubGGClient(tokens: KeychainKeyStore(account: "subggDevice"))
        return ServerRefinement(ask: { try await client.translate($0, pair: $1, style: $2, context: $3) }, memory: memory)
    }

    /// Every line, if the server already translated all of them before.
    func remembered(_ texts: [String], pair: LanguagePair) async -> [String]? {
        let known = await memory.translations(for: texts, pair: pair)
        let lines = texts.compactMap { known[$0] }
        return lines.count == texts.count ? lines : nil
    }

    func refine(_ texts: [String], pair: LanguagePair, style: ServerSettings.Style, context: [String]) async -> Outcome {
        let lines = texts.map { String($0.prefix(SubGGClient.maximumLength)) }
        do {
            let answer = try await ask(Array(lines.prefix(SubGGClient.maximumLines)), pair, style, context)
            let translated = lines.compactMap { answer[$0] }
            guard translated.count == texts.count else { return .failed(.unreachable) }
            await memory.store(Dictionary(zip(texts, translated)) { first, _ in first }, pair: pair)
            return .refined(translated)
        } catch let error as SubGGError {
            return .failed(error)
        } catch {
            return .failed(.unreachable)
        }
    }
}
