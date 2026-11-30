import AppKit
import CoreVideo
import Foundation
import Testing
@testable import GameTranslatorMac

struct SubtitlePipelineTests {
    /// A 1280×720 window frame with a white subtitle near the bottom, like a game.
    static func frame(_ text: String) -> CVPixelBuffer {
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 1280, 720, kCVPixelFormatType_32BGRA, [kCVPixelBufferCGImageCompatibilityKey: true] as CFDictionary, &buffer)
        let pixels = buffer!
        CVPixelBufferLockBaseAddress(pixels, [])
        let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pixels), width: 1280, height: 720, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixels), space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        )!
        context.setFillColor(CGColor(red: 0.1, green: 0.15, blue: 0.2, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1280, height: 720))
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 40), .foregroundColor: NSColor.white]
        let line = NSAttributedString(string: text, attributes: attributes)
        line.draw(at: CGPoint(x: (1280 - line.size().width) / 2, y: 90))
        NSGraphicsContext.current = nil
        CVPixelBufferUnlockBaseAddress(pixels, [])
        return pixels
    }

    @Test func subtitleInTheWindowComesOutInArabic() async throws {
        let cache = TranslationCache(fileURL: FileManager.default.temporaryDirectory.appending(path: "\(UUID()).json"))
        let translator = SubtitleTranslator(
            phrases: PhraseBook(entries: ["Follow me": "اتبعني"]), memory: cache, device: nil, server: nil
        )
        let updates = AsyncStream<SubtitlePipeline.Update>.makeStream()
        let pipeline = SubtitlePipeline(region: MacTranslatorModel.defaultRegion, translator: translator) {
            updates.continuation.yield($0)
        }
        let frame = Self.frame("Follow me")
        nonisolated(unsafe) let sent = frame
        pipeline.queue.async { pipeline.handle(sent) }
        // Ends the wait if nothing is read, so a failure cannot hang the run.
        Task {
            try? await Task.sleep(for: .seconds(60)) // the first careful reading loads its model
            updates.continuation.finish()
        }
        var iterator = updates.stream.makeAsyncIterator()
        let update = await iterator.next()
        guard case .shown(let subtitle) = update else {
            Issue.record("expected a subtitle, got \(String(describing: update)), \(pipeline.stats)")
            return
        }
        #expect(subtitle.arabic == ["اتبعني"])
        // The box is in window coordinates and lies near the bottom, where the text was drawn.
        let box = try #require(subtitle.box)
        #expect(box.midY > 0.8 && box.midY < 0.95)
    }
}
