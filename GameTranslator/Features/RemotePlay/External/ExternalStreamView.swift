#if REMOTE_PLAY
import AVFoundation
import SwiftUI

/// What the TV shows over AirPlay: the game, full screen, with the translation over the English subtitle.
/// Nothing to touch: the phone stays the remote.
struct ExternalStreamView: View {
    let screen: ExternalScreen

    var body: some View {
        ZStack {
            Color.black
            if let stream = screen.stream {
                ExternalGameView(stream: stream)
            } else {
                idle
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }

    private var idle: some View {
        VStack(spacing: 24) {
            Image("LaunchLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 120, height: 120)
                .clipShape(.rect(cornerRadius: 28))
                .accessibilityHidden(true)
            Text(.appName)
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(.white)
            Text(.externalIdle)
                .font(.title2)
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
        }
        .padding(60)
    }
}

private struct ExternalGameView: View {
    let stream: StreamViewModel
    @State private var layer: AVSampleBufferDisplayLayer?

    var body: some View {
        GeometryReader { proxy in
            let picture = SubtitleReader.fittedGameRect(in: proxy.size)
            ZStack(alignment: .topLeading) {
                if let layer { VideoLayerView(layer: layer) }
                if let report = stream.report, !report.translation.isEmpty {
                    SubtitleOverlay(
                        lines: report.translation, box: report.box, picture: picture, style: stream.subtitleStyle
                    )
                }
            }
        }
        .onAppear { layer = stream.display.makeMirrorLayer() }
        .onDisappear {
            stream.display.removeMirrorLayer()
            layer = nil
        }
    }
}

/// The Arabic over the English, the way the TV app draws it: a dark box fitted to the original,
/// a full-width band, or outlined text, at the user's size.
struct SubtitleOverlay: View {
    let lines: [String]
    let box: CGRect?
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
        let width = style.mask == .band ? picture.width : max(frame.width, picture.width * 0.5)
        Text(verbatim: lines.joined(separator: "\n"))
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .shadow(color: .black, radius: style.mask == .none ? 3 : 0)
            .padding(.horizontal, size * 0.6)
            .padding(.vertical, size * 0.3)
            .frame(minWidth: style.mask == .band ? width : frame.width, minHeight: frame.height)
            .background {
                if style.mask != .none {
                    RoundedRectangle(cornerRadius: size * 0.3)
                        .fill(.black.opacity(style.maskOpacity))
                }
            }
            .frame(maxWidth: width)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.layoutDirection, .rightToLeft)
            .position(x: style.mask == .band ? picture.midX : frame.midX, y: frame.midY)
            .environment(\.layoutDirection, .leftToRight)
            .allowsHitTesting(false)
    }
}
#endif
