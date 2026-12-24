#if REMOTE_PLAY
import SwiftUI

/// The Arabic over the game, the way the TV app draws it: a dark box fitted to the original, a full-width
/// band, or outlined text, at the user's size. Used on the phone and on an AirPlay TV.
struct SubtitleOverlay: View {
    let lines: [String]
    let box: CGRect?
    /// Where the 16:9 game picture is in this view; larger than the view when it fills the screen.
    let picture: CGRect
    let style: TVWire.Style

    var body: some View {
        let size = picture.height * 0.045 * style.scale
        // Without a box (not read yet) the line sits where subtitles usually are.
        let target = box ?? CGRect(x: 0.1, y: 0.82, width: 0.8, height: 0.1)
        let frame = CGRect(
            x: picture.minX + target.minX * picture.width, y: picture.minY + target.minY * picture.height,
            width: target.width * picture.width, height: target.height * picture.height
        )
        let isBand = style.mask == .band
        KeptInside(center: CGPoint(x: isBand ? picture.midX : frame.midX, y: frame.midY)) {
            Text(verbatim: lines.joined(separator: "\n"))
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .shadow(color: .black, radius: style.mask == .none ? 3 : 0)
                .padding(.horizontal, size * 0.6)
                .padding(.vertical, size * 0.3)
                .frame(minWidth: isBand ? picture.width : frame.width, minHeight: frame.height)
                .background {
                    if style.mask != .none {
                        RoundedRectangle(cornerRadius: isBand ? 0 : size * 0.3)
                            .fill(.black.opacity(style.maskOpacity))
                    }
                }
                .frame(maxWidth: isBand ? picture.width : max(frame.width, picture.width * 0.6))
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.layoutDirection, .rightToLeft)
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
    }
}

/// Centers its view on a point, moved as little as needed to stay whole on screen.
private struct KeptInside: Layout {
    let center: CGPoint

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            let size = view.sizeThatFits(.init(width: bounds.width, height: nil))
            let x = min(max(center.x - size.width / 2, 0), max(bounds.width - size.width, 0))
            let y = min(max(center.y - size.height / 2, 0), max(bounds.height - size.height, 0))
            view.place(
                at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: .init(width: size.width, height: size.height)
            )
        }
    }
}
#endif
