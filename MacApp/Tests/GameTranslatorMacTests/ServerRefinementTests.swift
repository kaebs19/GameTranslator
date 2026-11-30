import Foundation
import Testing
@testable import GameTranslatorMac

struct ServerRefinementTests {
    let pair = LanguagePair(source: "en", target: "ar")

    static func memory() -> TranslationCache {
        TranslationCache(fileURL: FileManager.default.temporaryDirectory.appending(path: "\(UUID()).json"))
    }

    @Test func serverAnswerIsRememberedAndNotAskedAgain() async {
        let asked = OSAllocatedUnfairLockBox()
        let server = ServerRefinement(ask: { texts, _, _, _ in
            asked.add()
            return [texts[0]: "كان مجرد سوء فهم يا صاحبي."]
        }, memory: Self.memory())
        let line = "Man, that was just a misunderstanding, dog."
        #expect(await server.remembered([line], pair: pair) == nil)
        #expect(await server.refine([line], pair: pair, style: .standard, context: []) == .refined(["كان مجرد سوء فهم يا صاحبي."]))
        #expect(await server.remembered([line], pair: pair) == ["كان مجرد سوء فهم يا صاحبي."])
        #expect(asked.count == 1)
    }

    @Test func partialAnswerIsNotShown() async {
        let server = ServerRefinement(ask: { texts, _, _, _ in [texts[0]: "أ"] }, memory: Self.memory())
        #expect(await server.refine(["One", "Two"], pair: pair, style: .standard, context: []) == .failed(.unreachable))
    }

    @Test func dailyLimitIsReported() async {
        let server = ServerRefinement(ask: { _, _, _, _ in throw SubGGError.dailyLimit }, memory: Self.memory())
        #expect(await server.refine(["Hi"], pair: pair, style: .gulf, context: []) == .failed(.dailyLimit))
    }

    /// The device translation shows first, then the server's replaces it.
    @Test func pipelineShowsDeviceThenServer() async throws {
        let translator = SubtitleTranslator(
            phrases: PhraseBook(entries: [:]), memory: Self.memory(),
            device: { texts, _ in [texts[0]: "ترجمة الجهاز"] }, server: nil
        )
        let updates = AsyncStream<SubtitlePipeline.Update>.makeStream()
        let pipeline = SubtitlePipeline(region: MacTranslatorModel.defaultRegion, translator: translator) {
            updates.continuation.yield($0)
        }
        pipeline.setRefinement(ServerRefinement(ask: { texts, _, style, _ in
            #expect(style == .gulf)
            return [texts[0]: "ترجمة الخادم"]
        }, memory: Self.memory()), style: .gulf)
        nonisolated(unsafe) let frame = SubtitlePipelineTests.frame("Follow me")
        pipeline.queue.async { pipeline.handle(frame) }
        Task {
            try? await Task.sleep(for: .seconds(60))
            updates.continuation.finish()
        }
        var shown: [SubtitlePipeline.Subtitle] = []
        for await update in updates.stream {
            if case .shown(let subtitle) = update { shown.append(subtitle) }
            if shown.count == 2 { break }
        }
        #expect(shown.map(\.arabic) == [["ترجمة الجهاز"], ["ترجمة الخادم"]])
        #expect(shown.map(\.source) == [.device, .server])
        #expect(pipeline.stats.refined == 1)
    }
}

/// A counter the test closures can share.
final class OSAllocatedUnfairLockBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func add() { lock.withLock { value += 1 } }
    var count: Int { lock.withLock { value } }
}
