import CoreGraphics
import Foundation
import Testing
@testable import GameTranslator

struct SubtitleStayTests {
    @Test func shortLineCanStillBeRead() {
        // The English was up for a second and the Arabic came 0.9 s late: it used to show for 0.1 s.
        let end = SubtitleStay.end(lines: ["اركض الآن!"], shownAt: 0.9, appearedAt: 0, goneAt: 1)
        #expect(end - 0.9 >= SubtitleStay.shortest)
    }

    @Test func longLineStaysAsLongAsTheEnglish() {
        #expect(SubtitleStay.end(lines: ["نعم"], shownAt: 1, appearedAt: 0.25, goneAt: 6) == 6.75)
    }

    @Test func neverStaysForLong() {
        let long = [String(repeating: "كلمة ", count: 60)]
        #expect(SubtitleStay.end(lines: long, shownAt: 1, appearedAt: 0, goneAt: 1) == 7)
        #expect(SubtitleStay.end(lines: ["نعم"], shownAt: 50, appearedAt: 0, goneAt: 60) == 62)
    }
}

struct DialogueLinesTests {
    private func line(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat) -> RecognizedLine {
        RecognizedLine(text: text, boundingBox: CGRect(x: x, y: y, width: width, height: 0.12), confidence: 0.9)
    }

    @Test func buttonNamesAreNotRead() {
        let buttons = [
            line("PHOTO STUDIO", x: 0.5, y: 0.8, width: 0.12), line("SELECT", x: 0.7, y: 0.8, width: 0.06),
            line("BACK O", x: 0.85, y: 0.8, width: 0.06)
        ]
        let subtitle = line("We should go now", x: 0.3, y: 0.4, width: 0.4)
        #expect(SubtitleReader.withoutButtons([subtitle] + buttons, aspectRatio: 5).map(\.text) == ["We should go now"])
        // A short subtitle, alone or on two lines, is not a button.
        let two = [line("Get down", x: 0.4, y: 0.4, width: 0.2), line("Now", x: 0.45, y: 0.6, width: 0.1)]
        #expect(SubtitleReader.withoutButtons(two, aspectRatio: 5).count == 2)
        // One line that was read in two pieces.
        let pieces = [line("I think", x: 0.3, y: 0.4, width: 0.1), line("you know", x: 0.45, y: 0.4, width: 0.1)]
        #expect(SubtitleReader.withoutButtons(pieces, aspectRatio: 5).count == 2)
    }

    @Test func secondSubtitleLineGoesOnWithTheFirst() {
        #expect(LineMerger.readsOn(from: "I already told you", to: "Jason is not coming", isDialogue: true))
        #expect(!LineMerger.readsOn(from: "I already told you", to: "Jason is not coming"))
        #expect(!LineMerger.readsOn(from: "I already told you", to: "- He is not coming", isDialogue: true))
        #expect(!LineMerger.readsOn(from: "I already told you", to: "ANNA: He left", isDialogue: true))
        #expect(!LineMerger.readsOn(from: "I already told you.", to: "He left", isDialogue: true))
    }

    @Test func longTextIsWiderAndStaysOnScreen() throws {
        let box = CGRect(x: 0.4, y: 0.8, width: 0.5, height: 0.1)
        #expect(SubtitleStay.widened(box, letters: 40) == box)
        let wide = try #require(SubtitleStay.widened(box, letters: 120))
        #expect(wide.width >= 0.86 && wide.maxX <= 1.0001 && wide.minY == 0.8)
    }

    @Test func grownOrCorrectedLineIsARevision() {
        #expect(SubtitleTracker.isRevision("We have to leave now", of: "We have to"))
        #expect(SubtitleTracker.isRevision("We have to leave now", of: "We havo to leave mow"))
        #expect(!SubtitleTracker.isRevision("They are at the door", of: "We have to leave now"))
    }
}

/// Lines that leave the game before or soon after their translation is ready.
@MainActor
struct SubtitleTimingTests {
    private nonisolated final class Screen: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [String] = []
        private var times: [TimeInterval] = []
        private var english = ""
        private var boxes: [CGRect] = []
        var lastBox: CGRect? { lock.withLock { boxes.last } }
        /// How long the first line was up.
        var firstStay: TimeInterval { lock.withLock { times.count > 1 ? times[1] - times[0] : 0 } }
        /// What was shown, in order; "" is a cleared screen.
        var shown: [String] { lock.withLock { stored } }
        var game: String {
            get { lock.withLock { english } }
            set { lock.withLock { english = newValue } }
        }
        func add(_ report: RemotePlayReport) {
            let line = report.translation.joined()
            lock.withLock {
                if let box = report.box { boxes.append(box) }
                guard line != stored.last ?? "" else { return }
                stored.append(line)
                times.append(ProcessInfo.processInfo.systemUptime)
            }
        }
    }

    private struct Setup {
        let queue = DispatchQueue(label: "test.timing")
        let screen = Screen()
        let settings = InMemorySettingsStore()
        let session: SubtitleSession

        init(delay: Duration) {
            let screen = screen
            let read: SubtitleReader.Recognize = { _, _, _ in
                guard !screen.game.isEmpty else { return [] }
                return [RecognizedLine(
                    text: screen.game, boundingBox: CGRect(x: 0.1, y: 0.3, width: 0.5, height: 0.3), confidence: 0.9
                )]
            }
            session = SubtitleSession(
                queue: queue, reader: SubtitleReader(fast: read, careful: read),
                translator: SubtitleTranslator(
                    phrases: PhraseBook(entries: [:]),
                    memory: TranslationCache(fileURL: URL.temporaryDirectory.appending(path: "timing-\(UUID().uuidString).json")),
                    device: { texts, _ in
                        try await Task.sleep(for: delay)
                        return Dictionary(uniqueKeysWithValues: texts.map { ($0, "ع:" + $0) })
                    }, server: nil
                ),
                settings: settings, pairs: MemoryPairedTVStore(), report: { screen.add($0) }
            )
        }

        /// The game shows this for a few frames (nothing: an empty screen).
        func show(_ text: String, frames: Int = 3) {
            screen.game = text
            let shade = UInt8(truncatingIfNeeded: 60 + text.count * 7)
            for index in 0..<frames {
                // Different pictures, so each one is read.
                var pixels = [UInt8](repeating: shade, count: 64 * 16)
                for i in pixels.indices where (i / 8 + index) % 2 == 0 { pixels[i] = 255 }
                let crop = LumaImage(width: 64, height: 16, pixels: pixels)
                queue.sync { session.handle(crop, screen: CGSize(width: 1920, height: 1080), orientation: .up) }
            }
        }
    }

    @Test func lineGoneBeforeItsTranslationIsStillShownThenCleared() async throws {
        let setup = Setup(delay: .milliseconds(300))
        setup.show("Get down now!")
        setup.show("")
        #expect(setup.screen.shown.isEmpty)
        #expect(try await eventually { setup.screen.shown == ["ع:Get down now!", ""] })
        #expect(setup.screen.firstStay >= SubtitleStay.shortest)
    }

    @Test func unreadLineStaysAboveTheNextOne() async throws {
        let setup = Setup(delay: .milliseconds(50))
        // Long enough to stay over 4 seconds, so a busy machine does not clear it before the next one is ready.
        let first = "Get down now, they are coming from the north side of the old bridge!"
        setup.show(first)
        #expect(try await eventually { setup.screen.shown.count == 1 })
        setup.show("")
        setup.show("They saw us, run!")
        #expect(try await eventually { setup.screen.shown.count >= 2 })
        // Not read yet, so it stays above the new one for a while; its clearing must not remove the new one.
        try await Task.sleep(for: .seconds(4.5))
        let next = "ع:They saw us, run!"
        #expect(setup.screen.shown == ["ع:" + first, "ع:" + first + next, next])
    }

    @Test func lineThatGrewReplacesItself() async throws {
        let setup = Setup(delay: .milliseconds(20))
        setup.show("Get down now!")
        #expect(try await eventually { setup.screen.shown.count == 1 })
        setup.show("Get down now! They are coming.")
        #expect(try await eventually { setup.screen.shown.count == 2 })
        #expect(setup.screen.shown.last == "ع:Get down now! They are coming.")
    }

    @Test func lineOnScreenMovesWhenAnotherPlaceIsPicked() async throws {
        let setup = Setup(delay: .milliseconds(20))
        setup.show("Get down now!")
        #expect(try await eventually { setup.screen.lastBox != nil })
        #expect((setup.screen.lastBox?.midY ?? 0) > 0.6)
        var settings = setup.settings.load()
        settings.tv.position = .top
        setup.settings.save(settings)
        setup.show("Get down now!", frames: 1)
        #expect(try await eventually { setup.screen.lastBox == TVSettings.Position.top.box(for: nil) })
        #expect(setup.screen.shown == ["ع:Get down now!"])
    }

    @Test func pausingClearsAtOnceAndNothingComesBack() async throws {
        let setup = Setup(delay: .milliseconds(200))
        setup.show("Get down now!")
        setup.queue.sync { setup.session.reset() }
        try await Task.sleep(for: .milliseconds(500))
        #expect(setup.screen.shown.isEmpty)
    }
}
