import SwiftUI

/// A gold crown beside the header buttons that opens the Pro offer. For free users a light sweeps
/// across it every few seconds; subscribers see it still. Reduce Motion turns the light off.
struct ProCrownButton: View {
    let isSubscribed: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Seconds between two sweeps, and how long one sweep takes.
    private static let period = 3.2
    private static let sweep = 1.1

    var body: some View {
        Button(action: action) {
            crown
                .frame(width: 44, height: 44)
                .background(Color.appSurfaceRaised, in: .circle)
                .overlay { Circle().strokeBorder(AppGradient.gold, lineWidth: 1.5) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(.subscriptionTitle))
    }

    @ViewBuilder private var crown: some View {
        let symbol = Image(systemName: "crown.fill").font(.system(size: 19, weight: .semibold))
        if isSubscribed || reduceMotion {
            symbol.foregroundStyle(AppGradient.gold)
        } else {
            TimelineView(.animation) { context in
                let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.period)
                let progress = min(phase / Self.sweep, 1)
                symbol
                    .foregroundStyle(AppGradient.gold)
                    .overlay {
                        GeometryReader { proxy in
                            LinearGradient(
                                colors: [.clear, .white.opacity(0.6), .white, .white.opacity(0.6), .clear],
                                startPoint: .leading, endPoint: .trailing
                            )
                            .frame(width: proxy.size.width * 0.75)
                            .rotationEffect(.degrees(20))
                            .offset(x: (progress * 2.2 - 0.8) * proxy.size.width)
                            .opacity(progress < 1 ? 1 : 0)
                        }
                        .mask(symbol)
                    }
                    .scaleEffect(progress < 1 ? 1 + 0.1 * sin(progress * .pi) : 1)
                    .shadow(color: AppPalette.goldLight.color.opacity(progress < 1 ? 0.7 * sin(progress * .pi) : 0), radius: 6)
            }
        }
    }
}
