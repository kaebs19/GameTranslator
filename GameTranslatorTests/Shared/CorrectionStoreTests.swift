import Foundation
import Testing
@testable import GameTranslator

@MainActor
struct CorrectionStoreTests {
    private let pair = LanguagePair(source: "en", target: "ar")
    private func tempURL() -> URL { URL.temporaryDirectory.appending(path: "corrections-\(UUID().uuidString).json") }

    @Test func savesAndKeepsAcrossLaunches() async {
        let url = tempURL()
        await CorrectionStore(fileURL: url).save(" ماريو ", for: "Mario", pair: pair)
        let reopened = CorrectionStore(fileURL: url)
        #expect(await reopened.translations(for: ["Mario", "Luigi"], pair: pair) == ["Mario": "ماريو"])
        #expect(await reopened.translations(for: ["Mario"], pair: LanguagePair(source: "en", target: "fr")).isEmpty)
    }

    @Test func emptyTextOrRemoveDeletes() async {
        let store = CorrectionStore(fileURL: tempURL())
        await store.save("أ", for: "A", pair: pair)
        await store.save("ب", for: "B", pair: pair)
        await store.save("  ", for: "A", pair: pair)
        #expect(await store.all().map(\.original) == ["B"])
        await store.remove(Correction(original: "B", translation: "ب", source: "en", target: "ar").id)
        #expect(await store.all().isEmpty)
    }

    @Test func correctionWinsOverCacheAndEngine() async throws {
        let cache = TranslationCache(fileURL: tempURL())
        await cache.store(["Start": "ابدأ"], pair: pair)
        let corrections = CorrectionStore(fileURL: tempURL())
        await corrections.save("ابدأ اللعب", for: "Start", pair: pair)
        let service = TranslationService(
            cache: cache, isSupported: { _ in true }, isHostActive: false,
            headlessSession: { _ in { texts in Dictionary(uniqueKeysWithValues: texts.map { ($0, "engine") }) } },
            corrections: corrections
        )
        let result = try await service.translations(for: ["Start", "Quit"], pair: pair)
        #expect(result == ["Start": "ابدأ اللعب", "Quit": "engine"])
    }
}
