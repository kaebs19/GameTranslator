import CoreGraphics
import CoreVideo
import Foundation
import ImageIO

/// Reads the subtitle region of one frame: crop → change check → fast OCR → careful OCR only when unsure.
/// Never looks at the rest of the picture. Not thread-safe: use from one queue.
nonisolated final class SubtitleReader {
    typealias Recognize = (CGImage, CGImagePropertyOrientation, AppLanguage) throws -> [RecognizedLine]

    struct Reading: Equatable, Sendable {
        /// One entry per sentence (wrapped lines joined).
        var texts: [String]
        /// Where the subtitle is in the game picture: normalized, top-left origin. `nil` when empty.
        var box: CGRect?
        var milliseconds: Int
        /// The careful reader was needed.
        var usedRecovery: Bool
    }

    enum Result: Equatable, Sendable {
        /// The region looks like the last one read; nothing to do.
        case unchanged
        case read(Reading)
    }

    enum Limits {
        /// Enough for 1080p subtitles; a 1600-pixel crop is under 0.5 MB.
        static let cropDimension = 1600
        /// Below this average the fast reader is not trusted and the careful one reads again.
        static let trustedConfidence: Float = 0.6
        /// Lines shorter than this (in region height) are HUD noise, not subtitles.
        static let minimumLineHeight: CGFloat = 0.06
    }

    /// Remote-play apps show the 16:9 console picture fitted inside the phone screen.
    static let gameAspectRatio: CGFloat = 16 / 9

    private let fast: Recognize
    private let careful: Recognize
    private var lastFingerprint: FrameFingerprint?

    init(fast: @escaping Recognize, careful: @escaping Recognize) {
        self.fast = fast
        self.careful = careful
    }

    /// Forget the last picture, so the next frame is read even when it looks the same.
    func reset() { lastFingerprint = nil }

    /// A small copy of the subtitle region, taken right away so the system buffer is released.
    /// - Parameter region: Where subtitles are, in the screen as the user sees it (normalized, top-left).
    /// - Returns: The crop and the upright screen size it came from.
    static func crop(
        _ buffer: CVPixelBuffer, orientation: CGImagePropertyOrientation, region: CGRect
    ) -> (image: LumaImage, screen: CGSize)? {
        let rect = bufferRect(for: region, orientation: orientation)
        let crop = LumaImage.downscaled(from: buffer, region: rect, maxDimension: Limits.cropDimension)
            ?? LumaImage.downscaled(from: buffer, maxDimension: 2400)?.cropped(to: rect, maxDimension: Limits.cropDimension)
        guard let crop else { return nil }
        let screen = uprightSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer), orientation)
        return (crop, screen)
    }

    /// - Parameters:
    ///   - crop: From `crop(_:orientation:region:)`, still in the buffer's orientation.
    ///   - screen: Upright size of the whole picture.
    func read(
        _ crop: LumaImage, orientation: CGImagePropertyOrientation, region: CGRect, screen: CGSize, language: AppLanguage
    ) throws -> Result {
        if let fingerprint = FrameFingerprint(crop) {
            if let lastFingerprint, lastFingerprint.isSimilar(to: fingerprint) { return .unchanged }
            lastFingerprint = fingerprint
        }
        guard let image = crop.makeCGImage() else { return .unchanged }
        let start = DispatchTime.now().uptimeNanoseconds
        var lines = try fast(image, orientation, language)
        var usedRecovery = false
        if !lines.isEmpty, Self.averageConfidence(lines) < Limits.trustedConfidence {
            lines = try careful(image, orientation, language)
            usedRecovery = true
        }
        let milliseconds = Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
        let kept = lines.filter { TextNormalizer.looksLikeText($0.text) && $0.boundingBox.height >= Limits.minimumLineHeight }
        let isSideways = orientation == .left || orientation == .right
        let ratio = CGFloat(crop.width) / CGFloat(max(crop.height, 1))
        let aspect = isSideways ? 1 / ratio : ratio
        let blocks = LineMerger.blocks(from: Self.withoutButtons(kept, aspectRatio: aspect), aspectRatio: aspect, isDialogue: true)
        let box = blocks.isEmpty ? nil : blocks.dropFirst().reduce(blocks[0].boundingBox) { $0.union($1.boundingBox) }
        return .read(Reading(
            texts: blocks.map(\.text),
            box: box.map { Self.gameBox($0, region: region, screen: screen) },
            milliseconds: milliseconds, usedRecovery: usedRecovery
        ))
    }

    // MARK: Buttons

    /// Removes the row of button names games put at the bottom ("SELECT ✕   BACK ○"): several short pieces
    /// beside each other. A subtitle never has a gap in the middle.
    static func withoutButtons(_ lines: [RecognizedLine], aspectRatio: CGFloat) -> [RecognizedLine] {
        func isShort(_ line: RecognizedLine) -> Bool {
            let start = line.text.first(where: \.isLetter)
            return line.text.split(separator: " ").count <= 3 && start?.isLowercase != true
                && !(line.text.last.map { ".!?…,".contains($0) } ?? false)
        }
        func isBeside(_ a: CGRect, _ b: CGRect) -> Bool {
            let height = min(a.height, b.height)
            let gap = max(a.minX, b.minX) - min(a.maxX, b.maxX)
            return abs(a.midY - b.midY) < height * 0.5 && gap * aspectRatio > height * 0.5
        }
        return lines.filter { line in
            guard isShort(line) else { return true }
            return !lines.contains { $0.id != line.id && isShort($0) && isBeside($0.boundingBox, line.boundingBox) }
        }
    }

    // MARK: Geometry

    /// The region is given as the picture is seen; buffers can arrive turned.
    static func bufferRect(for region: CGRect, orientation: CGImagePropertyOrientation) -> CGRect {
        let (x, y, w, h) = (region.minX, region.minY, region.width, region.height)
        return switch orientation {
        case .right, .rightMirrored: CGRect(x: y, y: 1 - x - w, width: h, height: w)
        case .left, .leftMirrored: CGRect(x: 1 - y - h, y: x, width: h, height: w)
        case .down, .downMirrored: CGRect(x: 1 - x - w, y: 1 - y - h, width: w, height: h)
        default: region
        }
    }

    static func uprightSize(width: Int, height: Int, _ orientation: CGImagePropertyOrientation) -> CGSize {
        switch orientation {
        case .left, .right, .leftMirrored, .rightMirrored: CGSize(width: height, height: width)
        default: CGSize(width: width, height: height)
        }
    }

    /// From a box inside the region to the console picture, which is fitted 16:9 inside the screen.
    static func gameBox(_ box: CGRect, region: CGRect, screen: CGSize) -> CGRect {
        let onScreen = CGRect(
            x: region.minX + box.minX * region.width, y: region.minY + box.minY * region.height,
            width: box.width * region.width, height: box.height * region.height
        )
        let game = fittedGameRect(in: screen)
        guard game.width > 0, game.height > 0 else { return onScreen }
        let x = (onScreen.minX * screen.width - game.minX) / game.width
        let y = (onScreen.minY * screen.height - game.minY) / game.height
        let mapped = CGRect(
            x: x, y: y, width: onScreen.width * screen.width / game.width, height: onScreen.height * screen.height / game.height
        )
        return mapped.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    static func fittedGameRect(in screen: CGSize) -> CGRect {
        guard screen.width > 0, screen.height > 0 else { return .zero }
        if screen.width / screen.height > gameAspectRatio {
            let width = screen.height * gameAspectRatio
            return CGRect(x: (screen.width - width) / 2, y: 0, width: width, height: screen.height)
        }
        let height = screen.width / gameAspectRatio
        return CGRect(x: 0, y: (screen.height - height) / 2, width: screen.width, height: height)
    }

    private static func averageConfidence(_ lines: [RecognizedLine]) -> Float {
        lines.map(\.confidence).reduce(0, +) / Float(max(lines.count, 1))
    }
}
