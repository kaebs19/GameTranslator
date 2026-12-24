#if REMOTE_PLAY
import Foundation
import Testing
import VideoToolbox
@testable import GameTranslator

/// The small window that keeps the game going outside the app.
@MainActor
struct GameWindowTests {
    final class FakeWindow: GameWindowing {
        var isSupported = true
        var onClose: (() -> Void)?
        var calls: [String] = []
        func prepare() { calls.append("prepare") }
        func open() { calls.append("open") }
        func close() { calls.append("close") }
        func finish() { calls.append("finish") }
    }

    private let window = FakeWindow()

    private func stream() -> StreamViewModel {
        StreamViewModel(
            consoles: StreamUpgradeTests.OneConsole(), settings: InMemorySettingsStore(),
            makeTranslator: { fatalError("not used: the stream never starts here") }, keepScreenOn: { _ in },
            // No time left, so starting again is visible without a console.
            allowance: StreamUpgradeTests.FakeAllowance(hasTime: false, freeMinutesLeft: 0),
            preferences: UserDefaults(suiteName: "GameWindowTests")!, window: window
        )
    }

    @Test func windowIsOnlyOfferedWhilePlaying() {
        let stream = stream()
        #expect(!stream.canOpenWindow)
        stream.handle(.connected, of: stream.playID)
        #expect(stream.canOpenWindow)
        #expect(window.calls == ["prepare"])
        stream.stop()
        #expect(window.calls.last == "finish")
        #expect(!stream.canOpenWindow)
    }

    @Test func comingBackClosesTheWindowAndGoesOn() {
        let stream = stream()
        stream.handle(.connected, of: stream.playID)
        stream.returned()
        #expect(window.calls.last == "close")
        #expect(stream.state == .streaming)
        stream.stop()
    }

    @Test func closingTheWindowEndsAndComingBackStartsAgain() {
        let stream = stream()
        stream.handle(.connected, of: stream.playID)
        window.onClose?()
        #expect(stream.state == .idle)
        #expect(stream.resumesOnReturn)
        stream.returned()
        #expect(stream.state == .outOfTime)
        #expect(!stream.resumesOnReturn)
    }

    @Test func endedGameDoesNotRestartByItself() {
        let stream = stream()
        stream.handle(.connected, of: stream.playID)
        stream.stop()
        stream.returned()
        #expect(stream.state == .idle)
    }

    /// The old session reports its end after it was stopped; it must not end the game that began since.
    @Test func lateEndOfAStoppedGameIsIgnored() {
        let stream = stream()
        let first = stream.playID
        stream.handle(.connected, of: first)
        window.onClose?()
        stream.handle(.connected, of: stream.playID)
        stream.handle(.ended(reason: "stopped", isError: false), of: first)
        #expect(stream.state == .streaming)
        stream.stop()
    }

    @Test func lostDecoderIsRecognized() {
        #expect(H264Decoder.isLost(kVTInvalidSessionErr))
        #expect(!H264Decoder.isLost(noErr))
        #expect(!H264Decoder.isLost(kVTVideoDecoderBadDataErr))
    }
}
#endif
