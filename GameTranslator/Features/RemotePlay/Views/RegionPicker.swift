#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import SwiftUI

/// Where in the game picture the subtitles are, on a drawn example picture (before playing).
struct RegionPicker: View {
    @Binding var region: CGRect

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                screen
                RegionBox(region: $region, size: proxy.size)
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        // Drag offsets mean the same thing in both directions.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(.remoteRegionTitle))
    }

    /// A plain picture of a game: dark scene, a line of subtitle near the bottom.
    private var screen: some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.12)], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .bottom) {
                Capsule().fill(.white.opacity(0.55)).frame(width: 160, height: 6).padding(.bottom, 26)
            }
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.appOutline, lineWidth: 1) }
    }
}

/// The subtitle box itself: drag it to move, drag its corner to resize. Drawn in a picture of `size`,
/// top-left aligned. Used on the example picture and over the real game while streaming.
struct RegionBox: View {
    @Binding var region: CGRect
    let size: CGSize
    @State private var start: CGRect?

    var body: some View {
        let frame = CGRect(
            x: region.minX * size.width, y: region.minY * size.height,
            width: region.width * size.width, height: region.height * size.height
        )
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.appAccent.opacity(0.18))
                .strokeBorder(Color.appAccent, style: StrokeStyle(lineWidth: 2.5, dash: [8, 6]))
                .overlay {
                    Text(verbatim: "Subtitles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                        .environment(\.layoutDirection, .leftToRight)
                }
                .frame(width: frame.width, height: frame.height)
                .contentShape(.rect)
                .offset(x: frame.minX, y: frame.minY)
                // High priority: inside a scroll view or a sheet, a downward drag must move the box, not the page.
                .highPriorityGesture(drag { origin, move in origin.offsetBy(dx: move.width, dy: move.height) })
            Circle()
                .fill(.white)
                .frame(width: 22, height: 22)
                .shadow(radius: 2)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
                .offset(x: frame.maxX - 22, y: frame.maxY - 22)
                .highPriorityGesture(drag { origin, move in
                    CGRect(x: origin.minX, y: origin.minY, width: origin.width + move.width, height: origin.height + move.height)
                })
                .accessibilityHidden(true)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    /// Moves in points, converted to the picture's 0...1 space.
    private func drag(_ change: @escaping (CGRect, CGSize) -> CGRect) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                let origin = start ?? region
                start = origin
                let move = CGSize(width: value.translation.width / size.width, height: value.translation.height / size.height)
                region = RemotePlaySettings.clamped(change(origin, move))
            }
            .onEnded { _ in start = nil }
    }
}

#endif
