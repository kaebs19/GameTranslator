import SwiftUI

/// Continues the system launch screen, which is the same plain purple: the logo draws itself once
/// (`launch-logo.json`), then the name fades in.
struct SplashView: View {
    /// The logo is complete after 1.5 seconds; the rest is a moment to see it.
    static let duration = Duration.milliseconds(1900)
    static let animation = "launch-logo"
    private static let nameDelay = 1.0

    /// Called when the logo has been shown; not when something else closed this screen first.
    let finished: () -> Void
    @State private var showsName = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color(.launchBackground)
            LottieView(name: Self.animation, loops: false)
                .frame(width: 320, height: 320)
                // An overlay, so the name never moves the logo off the center.
                .overlay(alignment: .bottom) { name }
        }
        .ignoresSafeArea()
        // Dark clock and battery cannot be read on the purple.
        .statusBarHidden()
        .task {
            // Counted from when the app is really on screen, like the logo's own clock: opening takes a moment.
            await LottieView.waitForFirstFrame()
            withAnimation(.easeOut(duration: 0.35).delay(reduceMotion ? 0 : Self.nameDelay)) { showsName = true }
            try? await Task.sleep(for: Self.duration)
            if !Task.isCancelled { finished() }
        }
    }

    private var name: some View {
        Text(.appName)
            .font(.title.bold())
            .foregroundStyle(.white)
            .fixedSize()
            .padding(.bottom, AppSpacing.regular)
            .opacity(showsName ? 1 : 0)
    }
}
