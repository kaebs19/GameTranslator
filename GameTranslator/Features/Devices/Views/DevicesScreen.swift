import SwiftUI
import UIKit

/// This phone's readiness, the subscription, and (in Remote Play builds) the PlayStation and TV.
struct DevicesScreen: View {
    let viewModel: DevicesViewModel
    let isActive: Bool
    let open: (HomeSheet) -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                header
                phone
                subscription
                #if REMOTE_PLAY
                consoles
                #endif
            }
            .frame(maxWidth: AppSpacing.maxContentWidth)
            .padding(AppSpacing.regular)
            .frame(maxWidth: .infinity)
        }
        .statusBarBackground()
        .background(Color.appBackground.ignoresSafeArea())
        .task(id: isActive) { if isActive { await viewModel.refresh() } }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            Text(.devicesTitle)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Color.appTextPrimary)
            StatusBadge(title: viewModel.isReady ? .devicesReady : .devicesNeedsAttention, isActive: viewModel.isReady)
        }
        .padding(.top, AppSpacing.regular)
    }

    // MARK: This phone

    private var phone: some View {
        Panel(title: .devicesPhone) {
            PanelRow(icon: "gt.languages", tint: .appAccent, title: .devicesLanguages) {
                switch viewModel.languages {
                case .ready: state(.devicesLanguagesReady, good: true)
                case .downloadable:
                    if viewModel.isDownloading {
                        ProgressView()
                    } else {
                        AppButton(.devicesDownload) { Task { await viewModel.downloadLanguages() } }
                            .buttonStyle(.secondary)
                            .controlSize(.small)
                    }
                case .unsupported: state(.devicesLanguagesUnsupported, good: false)
                case .unknown: ProgressView()
                }
            }
            PanelDivider()
            PanelRow(icon: "gt.snapshot", tint: .appPink, title: .devicesCamera) {
                switch viewModel.camera {
                case .allowed: state(.devicesAllowed, good: true)
                case .notAsked: state(.devicesNotAsked, good: nil)
                case .denied:
                    Button { openSettings() } label: { PanelValue(text: Text(.devicesDenied), style: .link) }
                        .buttonStyle(.plain)
                }
            }
            PanelDivider()
            Button { open(.live) } label: {
                PanelRow(icon: "gt.phone-game", tint: .appSuccess, title: .devicesBroadcast) {
                    StatusBadge(title: viewModel.isBroadcasting ? .devicesRunning : .devicesStopped, isActive: viewModel.isBroadcasting)
                }
            }
            .buttonStyle(.plain)
            PanelDivider()
            PanelRow(icon: "gt.enhanced", tint: .appAccent, title: .serverTitle) {
                state(viewModel.usesEnhanced ? .commonOn : .commonOff, good: viewModel.usesEnhanced ? true : nil)
            }
        }
    }

    // MARK: Subscription

    private var subscription: some View {
        Panel(title: .devicesSubscription) {
            Button { open(.subscription) } label: {
                PanelRow(
                    icon: viewModel.allowance.isSubscribed ? "gt.pro" : "gt.free-time",
                    tint: viewModel.allowance.hasTime ? .appAccent : .appWarning,
                    title: viewModel.allowance.isSubscribed ? .subscriptionTitle : .devicesFreeTime
                ) {
                    PanelValue(
                        text: Text(viewModel.allowance.isSubscribed ? .morePro
                                   : viewModel.allowance.hasTime ? .moreFreeLeft(viewModel.allowance.freeMinutesLeft) : .moreFreeUsed),
                        style: .link
                    )
                }
            }
            .buttonStyle(.plain)
        }
    }

    #if REMOTE_PLAY
    private var consoles: some View {
        Panel(title: .devicesConsoles) {
            Button { open(.console) } label: {
                PanelRow(icon: "gamecontroller", tint: .appAccent, title: .devicesPlaystation) {
                    PanelValue(text: viewModel.consoleName.map { Text(verbatim: $0) } ?? Text(.devicesNotLinked), style: .link)
                }
            }
            .buttonStyle(.plain)
            PanelDivider()
            Button { open(.tv) } label: {
                PanelRow(icon: "tv", tint: .appPink, title: .devicesTv) {
                    PanelValue(text: viewModel.tvName.map { Text(verbatim: $0) } ?? Text(.devicesNotLinked), style: .link)
                }
            }
            .buttonStyle(.plain)
        }
    }
    #endif

    /// `good`: green, warning, or neutral (nil).
    private func state(_ text: LocalizedStringResource, good: Bool?) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(good == true ? Color.appSuccess : good == false ? Color.appWarning : Color.appTextSecondary)
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
}
