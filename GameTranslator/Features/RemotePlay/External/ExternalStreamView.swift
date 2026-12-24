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
            Image("AppLogo")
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
#endif
