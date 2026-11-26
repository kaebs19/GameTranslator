import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import GameTranslator

struct SubtitleTrackerTests {
    @Test func newSubtitleGetsHigherGeneration() {
        var tracker = SubtitleTracker()
        #expect(tracker.update(["Follow me"]) == .appeared(generation: 1, texts: ["Follow me"]))
        #expect(tracker.update(["Where are we going?"]) == .appeared(generation: 2, texts: ["Where are we going?"]))
    }

    @Test func misreadLetterIsSameSubtitle() {
        var tracker = SubtitleTracker()
        _ = tracker.update(["We need to get out of here before they come back"])
        #expect(tracker.update(["We need to get out of hera before they come back"]) == .none)
    }

    @Test func typewriterGrowthIsNewSubtitle() {
        var tracker = SubtitleTracker()
        _ = tracker.update(["We need"])
        #expect(tracker.update(["We need to get out of here"]) == .appeared(generation: 2, texts: ["We need to get out of here"]))
    }

    @Test func clearsOnlyAfterTwoEmptyReadings() {
        var tracker = SubtitleTracker()
        _ = tracker.update(["Take cover!"])
        #expect(tracker.update([]) == .none)
        #expect(tracker.update([]) == .cleared(generation: 2))
        #expect(tracker.update([]) == .none)
    }

    @Test func oneMissedReadingDoesNotBlink() {
        var tracker = SubtitleTracker()
        _ = tracker.update(["Take cover!"])
        _ = tracker.update([])
        #expect(tracker.update(["Take cover!"]) == .none)
        #expect(tracker.isCurrent(1))
    }

    @Test func olderGenerationIsNotCurrent() {
        var tracker = SubtitleTracker()
        _ = tracker.update(["One"])
        _ = tracker.update(["Two lines later"])
        #expect(!tracker.isCurrent(1))
        #expect(tracker.isCurrent(2))
    }
}

struct SubtitleReaderGeometryTests {
    @Test func gamePictureIsFittedSixteenByNine() {
        // An iPhone in landscape is wider than 16:9: bars on both sides.
        let rect = SubtitleReader.fittedGameRect(in: CGSize(width: 2556, height: 1179))
        #expect(abs(rect.height - 1179) < 0.5)
        #expect(abs(rect.width - 1179 * 16 / 9) < 0.5)
        #expect(abs(rect.midX - 1278) < 0.5)
    }

    @Test func boxOnScreenMapsToGamePicture() {
        let screen = CGSize(width: 2556, height: 1179)
        // The whole region, on a screen exactly 16:9, maps to itself.
        let exact = SubtitleReader.gameBox(
            CGRect(x: 0, y: 0, width: 1, height: 1), region: CGRect(x: 0.1, y: 0.7, width: 0.8, height: 0.3),
            screen: CGSize(width: 1920, height: 1080)
        )
        #expect(abs(exact.minX - 0.1) < 0.0001 && abs(exact.minY - 0.7) < 0.0001)
        // The centre of a wide screen stays the centre of the game picture.
        let centre = SubtitleReader.gameBox(
            CGRect(x: 0.5, y: 0.5, width: 0, height: 0), region: CGRect(x: 0, y: 0, width: 1, height: 1), screen: screen
        )
        #expect(abs(centre.minX - 0.5) < 0.001)
    }

    @Test func regionTurnsWithBuffer() {
        let region = CGRect(x: 0.1, y: 0.7, width: 0.8, height: 0.2)
        #expect(SubtitleReader.bufferRect(for: region, orientation: .up) == region)
        let turned = SubtitleReader.bufferRect(for: region, orientation: .right)
        #expect(abs(turned.width - 0.2) < 0.0001 && abs(turned.height - 0.8) < 0.0001)
    }

    @Test func unchangedRegionIsNotReadTwice() throws {
        var reads = 0
        let reader = SubtitleReader(
            fast: { _, _, _ in reads += 1; return [RecognizedLine(text: "Follow me", boundingBox: CGRect(x: 0.1, y: 0.3, width: 0.5, height: 0.3), confidence: 0.9)] },
            careful: { _, _, _ in Issue.record("careful reader used"); return [] }
        )
        let crop = LumaImage(width: 64, height: 16, pixels: [UInt8](repeating: 30, count: 64 * 16))
        let first = try reader.read(crop, orientation: .up, region: RemotePlaySettings.subtitles, screen: CGSize(width: 1920, height: 1080), language: .english)
        let second = try reader.read(crop, orientation: .up, region: RemotePlaySettings.subtitles, screen: CGSize(width: 1920, height: 1080), language: .english)
        guard case .read(let reading) = first else { Issue.record("not read"); return }
        #expect(reading.texts == ["Follow me"])
        #expect(reading.box != nil)
        #expect(second == .unchanged)
        #expect(reads == 1)
    }

    @Test func lowConfidenceUsesCarefulReader() throws {
        let reader = SubtitleReader(
            fast: { _, _, _ in [RecognizedLine(text: "Fo1low rne", boundingBox: CGRect(x: 0.1, y: 0.3, width: 0.5, height: 0.3), confidence: 0.35)] },
            careful: { _, _, _ in [RecognizedLine(text: "Follow me", boundingBox: CGRect(x: 0.1, y: 0.3, width: 0.5, height: 0.3), confidence: 0.95)] }
        )
        let crop = LumaImage(width: 64, height: 16, pixels: [UInt8](repeating: 90, count: 64 * 16))
        let result = try reader.read(crop, orientation: .up, region: RemotePlaySettings.subtitles, screen: CGSize(width: 1920, height: 1080), language: .english)
        guard case .read(let reading) = result else { Issue.record("not read"); return }
        #expect(reading.texts == ["Follow me"])
        #expect(reading.usedRecovery)
    }
}

struct SubtitleTranslatorTests {
    private let pair = LanguagePair(source: "en", target: "ar")
    private let memory = TranslationCache(fileURL: URL.temporaryDirectory.appending(path: "subtitles-\(UUID().uuidString).json"))

    @Test func phraseBookIgnoresCaseAndPunctuation() {
        let book = PhraseBook(entries: ["Take cover!": "احتمِ!"])
        #expect(book.translation(of: "TAKE COVER", pair: pair) == "احتمِ!")
        #expect(book.translation(of: "Take cover behind the car", pair: pair) == nil)
        #expect(book.translation(of: "Take cover", pair: LanguagePair(source: "en", target: "fr")) == nil)
    }

    @Test func bundledPhraseBookLoads() throws {
        let url = try #require(Bundle.main.url(forResource: "GamePhrases", withExtension: "json"))
        let entries = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
        #expect(entries.count > 150)
        #expect(PhraseBook.bundled.translation(of: "Follow me", pair: pair) == "اتبعني")
        #expect(PhraseBook.bundled.translation(of: "Follow me!", pair: pair) == "اتبعني!")
        #expect(PhraseBook.bundled.translation(of: "follow  me", pair: pair) == "اتبعني")
    }

    @Test func memoryBeforeModel() async {
        await memory.store(["We should split up.": "علينا أن نتفرق."], pair: pair)
        let translator = SubtitleTranslator(
            phrases: PhraseBook(entries: [:]), memory: memory,
            device: { _, _ in Issue.record("model used"); return [:] }, server: nil
        )
        let result = await translator.translate(["We should split up."], pair: pair)
        #expect(result == .init(lines: ["علينا أن نتفرق."], source: .memory))
    }

    @Test func modelResultIsRemembered() async {
        let translator = SubtitleTranslator(
            phrases: PhraseBook(entries: [:]), memory: memory, device: { texts, _ in [texts[0]: "ترجمة"] }, server: nil
        )
        #expect(await translator.translate(["A new line"], pair: pair)?.source == .device)
        #expect(await memory.translation(for: "A new line", pair: pair) == "ترجمة")
    }

    @Test func serverOnlyWhenModelFails() async {
        struct Failure: Error {}
        let translator = SubtitleTranslator(
            phrases: PhraseBook(entries: [:]), memory: memory,
            device: { _, _ in throw Failure() }, server: { texts, _ in [texts[0]: "من الخادم"] }
        )
        #expect(await translator.translate(["Another line"], pair: pair) == .init(lines: ["من الخادم"], source: .server))
    }

    @Test func nothingRatherThanPartial() async {
        let translator = SubtitleTranslator(
            phrases: PhraseBook(entries: ["Go!": "انطلق!"]), memory: memory, device: nil, server: nil
        )
        #expect(await translator.translate(["Go!", "Unknown second sentence"], pair: pair) == nil)
    }
}

struct RollingMedianTests {
    @Test func keepsRecentValues() {
        var median = RollingMedian(capacity: 3)
        #expect(median.median == nil)
        for value in [500, 40, 50, 60] { median.add(value) }
        #expect(median.median == 50)
    }
}
