import CoreGraphics
import Testing
@testable import GameTranslatorMac

struct OverlayGeometryTests {
    @Test func windowListRectFlipsToAppKit() {
        let rect = OverlayGeometry.appKitRect(fromWindowList: CGRect(x: 100, y: 50, width: 800, height: 450), mainScreenHeight: 1000)
        #expect(rect == CGRect(x: 100, y: 500, width: 800, height: 450))
    }

    @Test func regionIsPlacedInsideTheWindow() {
        let window = CGRect(x: 100, y: 50, width: 1000, height: 500)
        let region = OverlayGeometry.region(CGRect(x: 0.1, y: 0.7, width: 0.8, height: 0.2), in: window)
        #expect(abs(region.minX - 200) < 0.001 && abs(region.minY - 400) < 0.001)
        #expect(abs(region.width - 800) < 0.001 && abs(region.height - 100) < 0.001)
    }

    @Test func boxBecomesAFractionOfTheRegion() {
        let box = OverlayGeometry.box(CGRect(x: 0.3, y: 0.8, width: 0.4, height: 0.05), relativeTo: CGRect(x: 0.1, y: 0.7, width: 0.8, height: 0.2))
        #expect(abs(box.minY - 0.5) < 0.001 && abs(box.width - 0.5) < 0.001)
    }

    @Test func regionStaysInsideTheWindow() {
        let region = OverlayGeometry.clamped(CGRect(x: 0.9, y: -0.2, width: 0.5, height: 0.01))
        #expect(region.maxX <= 1 && region.minY >= 0 && region.height >= 0.05)
    }

    @Test func remotePlayWindowsComeFirst() {
        #expect(GameWindow(id: 1, title: "", app: "PS Remote Play", frame: .zero).isLikelyGame)
        #expect(!GameWindow(id: 2, title: "Inbox", app: "Mail", frame: .zero).isLikelyGame)
    }

    /// The reader's 16:9 identity screen keeps boxes in window coordinates.
    @Test func identityScreenKeepsBoxes() {
        let box = SubtitleReader.gameBox(CGRect(x: 0.25, y: 0.5, width: 0.5, height: 0.2), region: CGRect(x: 0, y: 0.6, width: 1, height: 0.4), screen: CGSize(width: 1600, height: 900))
        #expect(abs(box.minY - 0.8) < 0.001 && abs(box.minX - 0.25) < 0.001)
    }
}
