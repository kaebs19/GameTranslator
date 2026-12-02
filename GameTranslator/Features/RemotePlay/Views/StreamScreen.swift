#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import AVFoundation
import SwiftUI

/// The game picture from the console, full screen, with the TV status and the current translation on top.
struct StreamScreen: View {
    let viewModel: StreamViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showsAirPlayHelp = false
    @State private var problem: CommonProblem?
    @State private var showsSubscription = false
    private let external = ExternalScreen.shared

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VideoLayerView(layer: viewModel.display.layer)
                .ignoresSafeArea()
                .contentShape(.rect)
                // A tap on the picture hides the buttons, to see the whole game; another brings them back.
                .onTapGesture {
                    guard !viewModel.showsRegion else { return }
                    withAnimation(.easeInOut(duration: 0.2)) { viewModel.showsControls.toggle() }
                }
                .overlay { if viewModel.showsRegion { regionOverlay } }
            stateOverlay
            VStack {
                if viewModel.showsControls || viewModel.showsRegion {
                    topBar.transition(.move(edge: .top).combined(with: .opacity))
                }
                Spacer()
                if viewModel.showsLowTime { lowTimeBanner }
                if viewModel.showsStats { statsPanel }
                // Hidden while the box is edited, so it never covers the bottom of the picture.
                if !viewModel.showsRegion { translationBar }
            }
            .padding(AppSpacing.regular)
            snapshotNotice
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        // The game picture is around everything: always the dark colors.
        .environment(\.colorScheme, .dark)
        .onAppear {
            OrientationLock.set(.landscape, turnTo: .landscapeRight)
            external.stream = viewModel
            viewModel.start()
        }
        .task {
            // The first request can come while the cover is still sliding in; ask once more after it.
            try? await Task.sleep(for: .milliseconds(600))
            if !OrientationLock.isLandscape { OrientationLock.set(.landscape, turnTo: .landscapeRight) }
        }
        .onDisappear {
            viewModel.stop()
            if external.stream === viewModel { external.stream = nil }
            OrientationLock.set(OrientationLock.free, turnTo: .portrait)
        }
        .sheet(isPresented: $showsSubscription) {
            if let make = viewModel.makeSubscription {
                SubscriptionSheet(viewModel: make())
            }
        }
        .onChange(of: showsSubscription) { _, isOpen in
            // Coming back from the offer: if the user subscribed, carry on playing.
            if !isOpen, viewModel.state == .outOfTime, viewModel.freeMinutesLeft == nil { viewModel.start() }
        }
        .sheet(item: $problem) { problem in
            CommonProblemsScreen(isSheet: true, opening: problem)
        }
        .sheet(isPresented: $showsAirPlayHelp) {
            AirPlayHelpSheet()
                .presentationDetents([.medium, .large])
        }
    }

    private var topBar: some View {
        HStack(spacing: AppSpacing.small) {
            AppButton(.commonClose, icon: "xmark") {
                viewModel.stop()
                dismiss()
            }
            .buttonStyle(.icon)
            Spacer()
            Button {
                showsAirPlayHelp = true
            } label: {
                AppLabel(external.isConnected ? .airplayOnTv : .airplayShow, icon: "airplayvideo")
            }
            .buttonStyle(.icon)
            .tint(external.isConnected ? Color.appSuccess : nil)
            if let report = viewModel.report {
                StatusBadge(title: report.tvState.title, isActive: report.tvState == .connected)
                    .padding(.horizontal, AppSpacing.medium)
                    .padding(.vertical, AppSpacing.small)
                    .background(.black.opacity(0.55), in: .capsule)
                if let latency = report.latency {
                    Text(.playLatency(latency))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, AppSpacing.medium)
                        .padding(.vertical, AppSpacing.small)
                        .background(.black.opacity(0.55), in: .capsule)
                }
            }
            if let left = viewModel.freeMinutesLeft, viewModel.makeSubscription != nil {
                upgradeChip(minutesLeft: left)
            }
            Button(action: viewModel.takeSnapshot) {
                AppLabel(.streamSnapshot, icon: "camera")
            }
            .buttonStyle(.icon)
            .disabled(viewModel.state != .streaming || viewModel.snapshot == .saving)
            tools
            Button {
                viewModel.showsRegion.toggle()
            } label: {
                AppLabel(.streamShowRegion, icon: viewModel.showsRegion ? "rectangle.dashed.badge.record" : "rectangle.dashed")
            }
            .buttonStyle(.icon)
        }
    }

    /// Free users see today's minutes; a tap opens the offer.
    private func upgradeChip(minutesLeft: Int) -> some View {
        Button { showsSubscription = true } label: {
            HStack(spacing: AppSpacing.small) {
                AppIcon("gt.pro", size: 14, filled: true)
                Text(.streamUpgradeChip(minutesLeft))
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, AppSpacing.medium)
            .padding(.vertical, AppSpacing.small)
            .background(AppGradient.brand, in: .capsule)
        }
        .buttonStyle(.plain)
    }

    /// Once per play, when a few free minutes are left.
    private var lowTimeBanner: some View {
        HStack(spacing: AppSpacing.medium) {
            AppIcon("gt.pro", size: 20, filled: true)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(AppGradient.brand, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(.streamLowTimeTitle(viewModel.freeMinutesLeft ?? 0))
                    .font(.subheadline.weight(.bold))
                Text(.streamLowTimeDetail)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
            }
            .foregroundStyle(.white)
            Spacer(minLength: AppSpacing.small)
            AppButton(.subscriptionSubscribe) { showsSubscription = true }
                .buttonStyle(.primary)
                .fixedSize()
            Button { withAnimation { viewModel.dismissedLowTime = true } } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel(Text(.commonClose))
        }
        .padding(AppSpacing.medium)
        .background(.black.opacity(0.8), in: .rect(cornerRadius: AppRadius.medium))
        .overlay { RoundedRectangle(cornerRadius: AppRadius.medium).strokeBorder(AppGradient.brand, lineWidth: 1.5) }
        .frame(maxWidth: 620)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    /// The free time is used up: what Pro gives, and the way back tomorrow.
    private var outOfTimePanel: some View {
        VStack(spacing: AppSpacing.medium) {
            AppIcon("gt.pro", size: 30, filled: true)
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(AppGradient.brand, in: .rect(cornerRadius: 18))
            Text(.streamOutOfTimeTitle)
                .font(.title3.weight(.bold))
            VStack(alignment: .leading, spacing: AppSpacing.small) {
                benefit(.subscriptionBenefitUnlimited)
                benefit(.streamBenefitTv)
                benefit(.subscriptionBenefitModes)
                benefit(.subscriptionBenefitCancel)
            }
            if viewModel.makeSubscription != nil {
                AppButton(.subscriptionSubscribe, icon: "sparkles", isWide: true) { showsSubscription = true }
                    .buttonStyle(.primary)
            }
            Text(.streamOutOfTimeTomorrow)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.75))
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .padding(AppSpacing.large)
        .background(.black.opacity(0.8), in: .rect(cornerRadius: AppRadius.large))
        .frame(maxWidth: 460)
    }

    private func benefit(_ text: LocalizedStringResource) -> some View {
        Label {
            Text(text).font(.subheadline)
        } icon: {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.appSuccess)
        }
    }

    /// Less used settings, in one menu so the picture stays clear.
    private var tools: some View {
        Menu {
            Button {
                viewModel.fillsScreen.toggle()
            } label: {
                AppLabel(
                    viewModel.fillsScreen ? .streamFit : .streamFill,
                    icon: viewModel.fillsScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
                )
            }
            Button {
                if OrientationLock.isLandscape {
                    OrientationLock.set(.portrait)
                } else {
                    OrientationLock.set(.landscape, turnTo: .landscapeRight)
                }
            } label: {
                AppLabel(.streamRotate, icon: "rectangle.portrait.rotate")
            }
            Picker(selection: Bindable(viewModel).textSize) {
                Text(.streamTextSmall).tag(StreamViewModel.TextSize.small)
                Text(.streamTextMedium).tag(StreamViewModel.TextSize.medium)
                Text(.streamTextLarge).tag(StreamViewModel.TextSize.large)
            } label: {
                AppLabel(.streamTextSize, icon: "textformat.size")
            }
            .pickerStyle(.menu)
            Button {
                viewModel.showsStats.toggle()
            } label: {
                AppLabel(.streamShowDetails, icon: "info.circle")
            }
        } label: {
            AppLabel(.streamTools, icon: "slider.horizontal.3")
        }
        .buttonStyle(.icon)
    }

    @ViewBuilder private var snapshotNotice: some View {
        switch viewModel.snapshot {
        case .idle, .saving:
            EmptyView()
        case .saved, .failed:
            let saved = viewModel.snapshot == .saved
            AppLabel(saved ? .streamSnapshotSaved : .streamSnapshotFailed, icon: saved ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, AppSpacing.regular)
                .padding(.vertical, AppSpacing.small)
                .background(.black.opacity(0.75), in: .capsule)
                .transition(.opacity)
        }
    }

    private var translationFont: Font {
        switch viewModel.textSize {
        case .small: .subheadline
        case .medium: .headline
        case .large: .title2.weight(.semibold)
        }
    }

    @ViewBuilder private var translationBar: some View {
        if let line = viewModel.report?.translation.joined(separator: "\n"), !line.isEmpty {
            Text(verbatim: line)
                .font(translationFont)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .environment(\.layoutDirection, .rightToLeft)
                .padding(.horizontal, AppSpacing.regular)
                .padding(.vertical, AppSpacing.small)
                .background(.black.opacity(0.6), in: .rect(cornerRadius: AppRadius.small))
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private var stateOverlay: some View {
        switch viewModel.state {
        case .idle, .streaming:
            EmptyView()
        case .waking:
            message(.streamWaking, showsProgress: true)
        case .connecting:
            message(.streamConnecting, showsProgress: true)
        case .notLinked:
            message(.streamNotLinked)
        case .needsLoginPIN:
            message(.streamNeedsLoginPin)
        case .outOfTime:
            outOfTimePanel
        case .ended(let reason):
            message(.streamEnded(reason))
        case .failed(let reason):
            message(.streamFailed(reason))
        }
    }

    private func message(_ text: LocalizedStringResource, showsProgress: Bool = false) -> some View {
        VStack(spacing: AppSpacing.medium) {
            if showsProgress { ProgressView().controlSize(.large).tint(.white) }
            Text(text)
                .font(.headline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            if !showsProgress {
                HStack(spacing: AppSpacing.small) {
                    AppButton(.streamRetry, icon: "arrow.clockwise", action: viewModel.start)
                    AppButton(.problemsShow, icon: "wrench.and.screwdriver") {
                        problem = viewModel.state == .needsLoginPIN ? .passcode : .cannotConnect
                    }
                    if !viewModel.diagnostics.isEmpty {
                        AppButton(.streamCopyLog, icon: "doc.on.doc") {
                            UIPasteboard.general.string = viewModel.detailsText
                        }
                    }
                }
                .buttonStyle(.secondary)
                .fixedSize()
                if !viewModel.diagnostics.isEmpty {
                    ScrollView {
                        Text(verbatim: viewModel.diagnostics.suffix(12).joined(separator: "\n"))
                            .font(.caption2.monospaced())
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .frame(maxHeight: 140)
                }
            }
        }
        .padding(AppSpacing.large)
        .background(.black.opacity(0.7), in: .rect(cornerRadius: AppRadius.large))
        .frame(maxWidth: 520)
    }

    /// What reached the phone, decoded and shown; tells where a black screen comes from.
    private var statsPanel: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            Text(verbatim: viewModel.detailsText.split(separator: "\n").prefix(8).joined(separator: "\n"))
                .font(.caption2.monospaced())
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
            AppButton(.streamCopyLog, icon: "doc.on.doc") { UIPasteboard.general.string = viewModel.detailsText }
                .buttonStyle(.secondary)
                .fixedSize()
        }
        .padding(AppSpacing.medium)
        .background(.black.opacity(0.7), in: .rect(cornerRadius: AppRadius.small))
        .environment(\.layoutDirection, .leftToRight)
    }

    /// Where the 16:9 game picture is on screen. Fill makes it larger than the screen (centered,
    /// edges cut off), so the box over it must follow the same rectangle.
    static func gameRect(in screen: CGSize, fills: Bool) -> CGRect {
        guard fills, screen.width > 0, screen.height > 0 else { return SubtitleReader.fittedGameRect(in: screen) }
        let ratio = SubtitleReader.gameAspectRatio
        if screen.width / screen.height > ratio {
            let height = screen.width / ratio
            return CGRect(x: 0, y: (screen.height - height) / 2, width: screen.width, height: height)
        }
        let width = screen.height * ratio
        return CGRect(x: (screen.width - width) / 2, y: 0, width: width, height: screen.height)
    }

    /// The subtitle area over the real 16:9 picture: drag it onto the English line, drag its corner to resize.
    private var regionOverlay: some View {
        GeometryReader { proxy in
            let picture = Self.gameRect(in: proxy.size, fills: viewModel.fillsScreen)
            @Bindable var model = viewModel
            RegionBox(region: $model.region, size: picture.size)
                .offset(x: picture.minX, y: picture.minY)
        }
        .ignoresSafeArea()
        .environment(\.layoutDirection, .leftToRight)
    }
}

extension RemotePlayReport.TVState {
    var title: LocalizedStringResource {
        switch self {
        case .notPaired: .playTvStateNotPaired
        case .connecting: .playTvStateConnecting
        case .connected: .playTvStateConnected
        case .refused: .playTvStateRefused
        case .unreachable: .playTvStateUnreachable
        }
    }
}

#endif
