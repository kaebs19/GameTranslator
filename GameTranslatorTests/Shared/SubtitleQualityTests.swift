import CoreGraphics
import Foundation
import Testing
@testable import GameTranslator

/// Lines typed letter by letter, read about 15 times a second.
struct SubtitleSettlingTests {
    private let line = "We need to get out of here before they come back"

    /// Feeds one reading per frame and returns what was handed out, with the time.
    private func run(
        _ readings: [[String]], on tracker: inout SubtitleTracker, from start: Double = 0
    ) -> [(time: Double, change: SubtitleTracker.Change)] {
        var result: [(time: Double, change: SubtitleTracker.Change)] = []
        for (index, texts) in readings.enumerated() {
            let now = start + Double(index) / 15
            let change = tracker.update(texts, at: now)
            if change != .none { result.append((now, change)) }
        }
        return result
    }

    private func typed(_ text: String, from first: Int = 2, step: Int = 2) -> [[String]] {
        stride(from: first, to: text.count, by: step).map { [String(text.prefix($0))] } + [[text]]
    }

    private func still(_ text: String, frames: Int = 8) -> [[String]] { Array(repeating: [text], count: frames) }

    @Test func typedLineIsHandedOutOnceAndWhole() {
        var tracker = SubtitleTracker(settles: true)
        let changes = run(typed(line) + still(line), on: &tracker)
        #expect(changes.map(\.change) == [.appeared(generation: 1, texts: [line])])
        #expect(!tracker.isSettling)
    }

    @Test func lastWordIsNotLost() {
        let start = "We need to get out of here before they"
        // Alike enough to pass for a misreading of the same line.
        #expect(SubtitleTracker.isSame([start], [start + " come"]))
        var tracker = SubtitleTracker(settles: true)
        let changes = run(still(start) + still(start + " come"), on: &tracker)
        #expect(changes.last?.change == .appeared(generation: 2, texts: [start + " come"]))
    }

    @Test func finishedSentenceIsNotDelayed() {
        var tracker = SubtitleTracker(settles: true)
        #expect(tracker.update(["Follow me!"], at: 5) == .appeared(generation: 1, texts: ["Follow me!"]))
        #expect(tracker.heldFor == 0)
    }

    @Test func lineWithoutPunctuationWaitsBriefly() throws {
        var tracker = SubtitleTracker(settles: true)
        let changes = run(still("Follow me", frames: 10), on: &tracker)
        #expect(changes.count == 1)
        #expect(try #require(changes.first).time < 0.3)
    }

    @Test func misreadLetterChangesNothing() {
        var tracker = SubtitleTracker(settles: true)
        _ = run(still(line), on: &tracker)
        let misread = line.replacingOccurrences(of: "here", with: "hera")
        #expect(run([[misread], [line], [misread]], on: &tracker, from: 1).isEmpty)
    }

    @Test func oldLineLeavesWhileNewOneIsTyped() {
        var tracker = SubtitleTracker(settles: true)
        _ = tracker.update(["Get in the car."], at: 0)
        let changes = run(typed(line) + still(line), on: &tracker, from: 1)
        #expect(changes.map(\.change) == [.cleared(generation: 2), .appeared(generation: 3, texts: [line])])
    }

    @Test func secondSentenceKeepsTheFirstOnScreen() {
        var tracker = SubtitleTracker(settles: true)
        let first = "Get in the car.", both = "Get in the car. We are leaving now."
        _ = tracker.update([first], at: 0)
        let changes = run(typed(both, from: first.count + 3), on: &tracker, from: 1)
        #expect(changes.map(\.change) == [.appeared(generation: 2, texts: [both])])
    }

    @Test func verySlowTypingIsShownInParts() throws {
        var tracker = SubtitleTracker(settles: true)
        let changes = run(typed(String(repeating: "word and ", count: 20), step: 1), on: &tracker)
        #expect(try #require(changes.first).time <= SubtitleTracker.longestWait + 0.1)
    }

    @Test func lineThatVanishesIsCleared() {
        var tracker = SubtitleTracker(settles: true)
        _ = tracker.update(["Get in the car."], at: 0)
        #expect(run([[], [], []], on: &tracker, from: 1).map(\.change) == [.cleared(generation: 2)])
    }

    @Test func sentenceEndings() {
        #expect(SubtitleTracker.endsSentence(["He said \"run!\""]))
        #expect(!SubtitleTracker.endsSentence(["Hello, Mr."]))
        #expect(!SubtitleTracker.endsSentence(["Wait..."]))
        #expect(!SubtitleTracker.endsSentence(["We need to"]))
    }
}

struct NameShieldTests {
    private let pair = LanguagePair(source: "en", target: "ar")

    @Test(arguments: [
        ("Tell Hope I'll be back.", "Tell X1 I'll be back."), ("Hope, get down!", "X1, get down!"),
        ("HOPE: We need to leave.", "X1: We need to leave."), ("I saw Hope and Wolf.", "I saw X1 and X2."),
        ("Hope! Where is Hope?", "X1! Where is X1?"), ("Quiet. Tell Dawn now.", "Quiet. Tell X1 now."),
        ("That's Hunter's car.", "That's X1's car.")
    ])
    func namesBecomeCodes(text: String, expected: String) {
        #expect(NameShield(pair: pair).shield(text).text == expected)
    }

    @Test(arguments: [
        "I hope you're right.", "Hope you're ready.", "Will you help me?", "I hope Grace is safe.", "We came from Hope Harbor.",
        "New Hope Mission", "WHERE IS THE HUNTER", "Press X1 to call Hope."
    ])
    func ordinaryWordsStay(text: String) {
        #expect(NameShield(pair: pair).shield(text) == .init(text: text, names: []))
    }

    @Test func namesComeBackInArabic() {
        let shielded = NameShield(pair: pair).shield("I saw Hope and Wolf.")
        #expect(NameShield.restore("رأيت X1 مع X2.", shielded) == "رأيت هوب مع وولف.")
        #expect(NameShield.restore("رأيت X1.", shielded) == nil)
    }

    @Test func otherLanguagesAreLeftAlone() {
        let shield = NameShield(pair: LanguagePair(source: "en", target: "fr"))
        #expect(shield.shield("Hope, get down!").names.isEmpty)
    }

    @Test func correctedNameWorksInsideSentences() {
        let fix = Correction(original: "Viper", translation: "فايبر", source: "en", target: "ar")
        let shield = NameShield(corrections: [fix], pair: pair)
        #expect(shield.shield("Where is Viper?") == .init(text: "Where is X1?", names: ["فايبر"]))
    }
}

struct SubtitleTranslatorQualityTests {
    private let pair = LanguagePair(source: "en", target: "ar")
    private let memory = TranslationCache(fileURL: temporaryFile())

    @Test func correctionWinsOverPhrasesAndMemory() async {
        let fixes = CorrectionStore(fileURL: temporaryFile())
        await fixes.save("الحقني", for: "Follow me", pair: pair)
        await fixes.save("تفرّقوا", for: "Split up now", pair: pair)
        await memory.store(["Split up now": "قديم"], pair: pair)
        let translator = SubtitleTranslator(
            phrases: PhraseBook(entries: ["Follow me": "اتبعني"]), corrections: fixes, memory: memory, device: nil, server: nil
        )
        #expect(await translator.translate(["Follow me"], pair: pair) == .init(lines: ["الحقني"], source: .correction))
        #expect(await translator.translate(["Split up now"], pair: pair)?.lines == ["تفرّقوا"])
        #expect(await translator.corrected(["x", "y"], of: ["Follow me", "Other"], pair: pair) == ["الحقني", "y"])
    }

    @Test func nameIsNotTranslatedAsAWord() async {
        // Remembered from before names were kept.
        await memory.store(["Hope, get down!": "أمل، انزل!"], pair: pair)
        let translator = SubtitleTranslator(
            phrases: PhraseBook(entries: [:]), memory: memory,
            device: { texts, _ in
                #expect(texts == ["X1, get down!"])
                return [texts[0]: "X1، انزل!"]
            }, server: nil
        )
        #expect(await translator.translate(["Hope, get down!"], pair: pair) == .init(lines: ["هوب، انزل!"], source: .device))
        #expect(await translator.translate(["Hope, get down!"], pair: pair) == .init(lines: ["هوب، انزل!"], source: .memory))
    }

    @Test func lostCodeFallsBackToThePlainLine() async {
        let translator = SubtitleTranslator(
            phrases: PhraseBook(entries: [:]), memory: memory,
            device: { texts, _ in [texts[0]: texts[0].contains("X1") ? "انزل!" : "أمل، انزل!"] }, server: nil
        )
        #expect(await translator.translate(["Hope, get down!"], pair: pair)?.lines == ["أمل، انزل!"])
    }
}

/// The whole way from a frame to what the phone reports (and sends to the TV).
@MainActor
struct SubtitleSessionTests {
    private nonisolated final class Reports: @unchecked Sendable {
        private let lock = NSLock()
        private var lines: [String] = []

        /// Different translations, in the order they were shown.
        var shown: [String] { lock.withLock { lines } }

        func add(_ report: RemotePlayReport) {
            lock.withLock {
                for line in report.translation where lines.last != line { lines.append(line) }
            }
        }
    }

    private struct Setup {
        let queue = DispatchQueue(label: "test.session")
        let reports = Reports()
        let session: SubtitleSession

        init(_ text: String, ask: @escaping ServerRefinement.Ask) {
            let line = RecognizedLine(
                text: text, boundingBox: CGRect(x: 0.1, y: 0.3, width: 0.5, height: 0.3), confidence: 0.9
            )
            let reports = reports
            session = SubtitleSession(
                queue: queue,
                reader: SubtitleReader(fast: { _, _, _ in [line] }, careful: { _, _, _ in [line] }),
                translator: SubtitleTranslator(
                    phrases: PhraseBook(entries: [:]), memory: TranslationCache(fileURL: temporaryFile()),
                    device: { texts, _ in [texts[0]: "فورية"] }, server: nil
                ),
                settings: InMemorySettingsStore(), pairs: MemoryPairedTVStore(),
                refinement: .init(
                    server: ServerRefinement(ask: ask, memory: TranslationCache(fileURL: temporaryFile())), style: .standard
                ),
                report: { reports.add($0) }
            )
        }

        func frame() {
            let crop = LumaImage(width: 64, height: 16, pixels: [UInt8](repeating: 90, count: 64 * 16))
            queue.sync { session.handle(crop, screen: CGSize(width: 1920, height: 1080), orientation: .up) }
        }

        func wait(for count: Int, tries: Int = 100) async throws {
            for _ in 0..<tries where reports.shown.count < count { try await Task.sleep(for: .milliseconds(20)) }
        }
    }

    @Test func serverTranslationReplacesTheInstantOne() async throws {
        let setup = Setup("We should go now.") { texts, _, _, _ in
            try await Task.sleep(for: .milliseconds(100))
            return [texts[0]: "أدق"]
        }
        setup.frame()
        try await setup.wait(for: 2)
        #expect(setup.reports.shown == ["فورية", "أدق"])
    }

    @Test func instantTranslationStaysWhenTheServerFails() async throws {
        let setup = Setup("We should go now.") { _, _, _, _ in throw SubGGError.unreachable }
        setup.frame()
        try await setup.wait(for: 2, tries: 25)
        #expect(setup.reports.shown == ["فورية"])
    }

    /// Nothing moves on screen, but the line without punctuation must still be handed out.
    @Test func stillPictureSettles() async throws {
        let setup = Setup("We should go") { _, _, _, _ in throw SubGGError.unreachable }
        for _ in 0..<6 {
            setup.frame()
            try await Task.sleep(for: .milliseconds(66))
        }
        try await setup.wait(for: 1)
        #expect(setup.reports.shown == ["فورية"])
    }
}

private nonisolated func temporaryFile() -> URL {
    URL.temporaryDirectory.appending(path: "quality-\(UUID().uuidString).json")
}
