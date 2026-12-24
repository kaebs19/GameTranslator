#if REMOTE_PLAY
import UIKit

/// A picture of the game with the Arabic drawn where the TV shows it, for saving to Photos.
/// Saved only when the user asks; nothing is kept in the app.
nonisolated enum StreamSnapshot {
    /// - Parameters:
    ///   - box: where the English is, normalized in the picture (top-left); the Arabic covers it.
    ///     Without one, the Arabic goes near the bottom, like most games.
    static func jpeg(_ picture: CGImage, lines: [String], box: CGRect?, style: TVWire.Style = .init()) -> Data? {
        let size = CGSize(width: picture.width, height: picture.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIImage(cgImage: picture).draw(in: CGRect(origin: .zero, size: size))
            let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            drawArabic(text, over: target(box, in: size), in: size, style: style)
        }
        return image.jpegData(compressionQuality: 0.9)
    }

    static func target(_ box: CGRect?, in size: CGSize) -> CGRect {
        let normalized = box ?? CGRect(x: 0.1, y: 0.8, width: 0.8, height: 0.12)
        return CGRect(
            x: normalized.minX * size.width, y: normalized.minY * size.height,
            width: normalized.width * size.width, height: normalized.height * size.height
        )
    }

    private static func drawArabic(_ text: String, over target: CGRect, in size: CGSize, style: TVWire.Style) {
        let padding = max(10, size.height * 0.015)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.baseWritingDirection = .rightToLeft
        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black
        shadow.shadowBlurRadius = style.mask == .none ? 6 : 0
        let attributed = NSAttributedString(string: text, attributes: [
            .shadow: shadow,
            .font: UIFont.systemFont(ofSize: max(18, size.height * 0.042 * style.scale), weight: .semibold),
            .foregroundColor: UIColor.white,
            .paragraphStyle: paragraph
        ])
        // Arabic is often longer than the English: allow a wider box than the original line.
        let maxWidth = min(size.width * 0.94, max(target.width, size.width * 0.6))
        let measured = attributed.boundingRect(
            with: CGSize(width: maxWidth - 2 * padding, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil
        ).integral
        let width = min(maxWidth, measured.width + 2 * padding)
        let height = measured.height + 2 * padding
        var rect = CGRect(x: target.midX - width / 2, y: target.midY - height / 2, width: width, height: height)
        rect.origin.x = min(max(rect.minX, 0), size.width - width)
        rect.origin.y = min(max(rect.minY, 0), size.height - height)
        if style.mask != .none {
            UIColor(white: 0, alpha: style.maskOpacity).setFill()
            let band = CGRect(x: 0, y: rect.minY, width: size.width, height: rect.height)
            UIBezierPath(roundedRect: style.mask == .band ? band : rect, cornerRadius: style.mask == .band ? 0 : padding).fill()
        }
        attributed.draw(with: rect.insetBy(dx: padding, dy: padding), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
    }
}
#endif
