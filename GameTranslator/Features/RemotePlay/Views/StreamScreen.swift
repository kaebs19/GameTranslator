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
    private let external = ExternalScreen.shared

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VideoLayerView(layer: viewModel.display.layer)
                .ignoresSafeArea()
                .overlay { if viewModel.showsRegion { regionOverlay } }
            stateOverlay
            VStack {
                topBar
                Spacer()
                if viewModel.showsStats { statsPanel }
                // Hidden while the box is edited, so it never covers the bottom of the picture.
                if !viewModel.showsRegion { translationBar }
            }
            .padding(AppSpacing.regular)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        // The game picture is around everything: always the dark colors.
        .environment(\.colorScheme, .dark)
        .onAppear {
            Self.rotate(to: .landscape)
            external.stream = viewModel
            viewModel.start()
        }
        .onDisappear {
            viewModel.stop()
            if external.stream === viewModel { external.stream = nil }
            Self.rotate(to: .portrait)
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
            Button {
                viewModel.showsStats.toggle()
            } label: {
                AppLabel(.streamShowDetails, icon: "info.circle")
            }
            .buttonStyle(.icon)
            Button {
                viewModel.showsRegion.toggle()
            } label: {
                AppLabel(.streamShowRegion, icon: viewModel.showsRegion ? "rectangle.dashed.badge.record" : "rectangle.dashed")
            }
            .buttonStyle(.icon)
        }
    }

    @ViewBuilder private var translationBar: some View {
        if let line = viewModel.report?.translation.joined(separator: "\n"), !line.isEmpty {
            Text(verbatim: line)
                .font(.headline)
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

    /// The game is wide: the screen turns sideways while it shows, and back afterwards.
    private static func rotate(to orientations: UIInterfaceOrientationMask) {
        guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene
        else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientations)) { _ in }
        scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }

    /// The subtitle area over the real 16:9 picture: drag it onto the English line, drag its corner to resize.
    private var regionOverlay: some View {
        GeometryReader { proxy in
            let picture = SubtitleReader.fittedGameRect(in: proxy.size)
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
