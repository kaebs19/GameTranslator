#if REMOTE_PLAY
import CoreGraphics
import Testing
import UIKit
@testable import GameTranslator

@MainActor
struct StreamToolsTests {
    @Test func fitKeepsTheWholePictureOnScreen() {
        let rect = StreamScreen.gameRect(in: CGSize(width: 2000, height: 900), fills: false)
        #expect(rect.height == 900)
        #expect(rect.minX > 0)
    }

    @Test func fillCoversTheScreenAndKeepsTheShape() {
        let screen = CGSize(width: 2000, height: 900)
        let rect = StreamScreen.gameRect(in: screen, fills: true)
        #expect(rect.width == 2000)
        #expect(rect.height > 900)
        #expect(abs(rect.width / rect.height - 16.0 / 9.0) < 0.001)
        #expect(abs(rect.midY - 450) < 0.001)
    }

    @Test func snapshotKeepsThePictureSize() throws {
        let picture = try #require(Self.picture(width: 640, height: 360))
        let data = try #require(StreamSnapshot.jpeg(picture, lines: ["مرحبًا"], box: CGRect(x: 0.2, y: 0.85, width: 0.6, height: 0.1)))
        let image = try #require(UIImage(data: data))
        #expect(image.size == CGSize(width: 640, height: 360))
    }

    @Test func snapshotWithoutTranslationIsStillAPicture() throws {
        let picture = try #require(Self.picture(width: 320, height: 180))
        #expect(StreamSnapshot.jpeg(picture, lines: [], box: nil) != nil)
    }

    @Test func arabicGoesNearTheBottomWithoutABox() {
        let target = StreamSnapshot.target(nil, in: CGSize(width: 1000, height: 1000))
        #expect(target.minY >= 700)
    }

    @Test func lookIsSavedAndKeptForTheNextGame() throws {
        let defaults = try #require(UserDefaults(suiteName: "StreamLook-\(UUID().uuidString)"))
        let settings = UserDefaultsSettingsStore(defaults: defaults)
        let make = {
            StreamViewModel(
                consoles: StreamUpgradeTests.OneConsole(), settings: settings,
                makeTranslator: { fatalError("not used: the stream never starts here") }, keepScreenOn: { _ in },
                preferences: defaults
            )
        }
        let stream = make()
        #expect(stream.subtitlePosition == .original)
        stream.subtitlePosition = .top
        stream.subtitleStyle.mask = .band
        stream.subtitleStyle.maskOpacity = 0.5
        stream.region = CGRect(x: 0.1, y: 0.7, width: 0.5, height: 0.2)
        let next = make()
        #expect(next.subtitlePosition == .top)
        #expect(next.subtitleStyle.mask == .band && next.subtitleStyle.maskOpacity == 0.5)
        #expect(settings.load().tv.position == .top)
    }

    @Test func positionReplacesTheEnglishPlace() {
        let english = CGRect(x: 0.2, y: 0.7, width: 0.6, height: 0.1)
        #expect(TVSettings.Position.original.box(for: english) == english)
        #expect(TVSettings.Position.original.box(for: nil) == nil)
        #expect((TVSettings.Position.top.box(for: english)?.midY ?? 1) < 0.2)
        #expect((TVSettings.Position.bottom.box(for: english)?.midY ?? 0) > 0.8)
    }

    private static func picture(width: Int, height: Int) -> CGImage? {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.setFillColor(CGColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 1))
        context?.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context?.makeImage()
    }
}
#endif

#if REMOTE_PLAY
@MainActor
struct StreamUpgradeTests {
    final class FakeAllowance: TranslationTimeGating {
        var hasTime: Bool
        var isSubscribed: Bool
        var freeMinutesLeft: Int
        init(hasTime: Bool = true, isSubscribed: Bool = false, freeMinutesLeft: Int = 30) {
            self.hasTime = hasTime
            self.isSubscribed = isSubscribed
            self.freeMinutesLeft = freeMinutesLeft
        }
        func begin(_ activity: TranslationActivity, onRunOut: @escaping () -> Void) -> Bool { hasTime }
        func end(_ activity: TranslationActivity) {}
    }

    struct OneConsole: RegisteredConsoleStoring {
        func load() -> RegisteredConsole? {
            RegisteredConsole(id: "1", name: "Console", address: "192.168.1.2", isPS5: true, target: 0, registKey: Data(count: 16), rpKey: Data(count: 16), accountID: Data(count: 8))
        }
        func save(_ console: RegisteredConsole) throws {}
        func remove() {}
    }

    private func model(_ allowance: FakeAllowance) -> StreamViewModel {
        StreamViewModel(
            consoles: OneConsole(), settings: InMemorySettingsStore(),
            makeTranslator: { fatalError("not used: the stream never starts here") },
            keepScreenOn: { _ in }, allowance: allowance,
            preferences: UserDefaults(suiteName: "StreamUpgradeTests")!
        )
    }

    @Test func noFreeTimeShowsTheOfferInsteadOfABlackScreen() {
        let stream = model(FakeAllowance(hasTime: false, freeMinutesLeft: 0))
        stream.start()
        #expect(stream.state == .outOfTime)
    }

    @Test func subscribersSeeNoMinutes() {
        #expect(model(FakeAllowance(isSubscribed: true)).freeMinutesLeft == nil)
        #expect(model(FakeAllowance(freeMinutesLeft: 12)).freeMinutesLeft == 12)
    }

    @Test func lowTimeBannerOnlyWhilePlaying() {
        let stream = model(FakeAllowance(freeMinutesLeft: 3))
        #expect(!stream.showsLowTime)
    }
}
#endif
