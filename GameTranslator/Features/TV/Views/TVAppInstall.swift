#if REMOTE_PLAY
import SwiftUI

/// How to get the TV app: Google Play first (one tap from the phone installs it on the TV),
/// the Downloader app as a fallback for TVs without the same Google account.
/// Until the TV app is live on Google Play, only the direct download is shown.
struct TVAppInstall: View {
    /// Turn on once the TV app is published on Google Play (even as an internal test only for testers).
    static let isOnGooglePlay = false

    /// Opened only when tapped; the app itself makes no request.
    static let playStoreURL = URL(string: "https://play.google.com/store/apps/details?id=com.gametranslator.tv")!
    static let guideURL = URL(string: "https://subgg.app/tv/")!

    @State private var showsOtherWays = false

    var body: some View {
        if Self.isOnGooglePlay {
            withGooglePlay
        } else {
            directDownload
        }
    }

    private var withGooglePlay: some View {
        VStack(alignment: .leading, spacing: AppSpacing.regular) {
            Link(destination: Self.playStoreURL) {
                AppLabel(.tvInstallPlay, icon: "arrow.down.app", isWide: true)
            }
            .buttonStyle(.primary)
            Text(.tvInstallPlayHint)
                .font(.footnote)
                .foregroundStyle(Color.appTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            DisclosureGroup(isExpanded: $showsOtherWays) {
                directDownload
                    .padding(.top, AppSpacing.small)
            } label: {
                Text(.tvInstallOtherWays)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.appTextPrimary)
            }
            .tint(Color.appAccent)
        }
    }

    /// The Downloader app on the TV fetches the APK from subgg.app.
    private var directDownload: some View {
        VStack(alignment: .leading, spacing: AppSpacing.regular) {
            DownloadAddress()
            StepList(steps: [.tvInstallStep1, .tvInstallStep2, .tvInstallStep3])
            Text(.tvInstallUnknownSources)
                .font(.footnote)
                .foregroundStyle(Color.appTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: Self.guideURL) {
                AppLabel(.tvInstallGuide, icon: "safari")
            }
            .font(.subheadline.weight(.semibold))
        }
    }
}
#endif
