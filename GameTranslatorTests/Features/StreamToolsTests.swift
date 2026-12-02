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
