#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import SwiftUI

/// Three steps to Arabic subtitles on the TV: connect the console, connect the TV, start.
struct PlayHomeScreen: View {
    let viewModel: PlayHomeViewModel
    let allowance: TranslationAllowance
    let open: (HomeSheet) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                header
                if !viewModel.isConsoleReady { setupCard }
                SubscriptionBanner(allowance: allowance) { open(.subscription) }
                if viewModel.isBroadcasting {
                    LiveTVCard(report: viewModel.tv.report, adjust: { open(.start) })
                }
                languageWarning
                VStack(spacing: AppSpacing.medium) {
                    ForEach(PlayHomeViewModel.Step.allCases) { step in
                        StepCard(
                            number: step.rawValue + 1, icon: step.icon, title: step.title,
                            detail: detail(for: step), isDone: viewModel.isDone(step),
                            isNext: viewModel.nextStep == step && !viewModel.isDone(step)
                        ) {
                            action(for: step)
                        }
                    }
                }
                if !viewModel.translatesNewLinesDuringPlay {
                    Text(.playOlderSystemNote)
                        .font(.footnote)
                        .foregroundStyle(Color.appTextSecondary)
                }
            }
            .frame(maxWidth: AppSpacing.maxContentWidth)
            .padding(AppSpacing.regular)
            .frame(maxWidth: .infinity)
        }
        .statusBarBackground()
        .background(Color.appBackground.ignoresSafeArea())
        .task { await viewModel.didAppear() }
    }

    private var header: some View {
        ScreenHeader(title: .playTitle, subtitle: .playSubtitle) {
            HStack(spacing: AppSpacing.small) {
                HeaderIconButton(icon: "questionmark", label: .guideTitle) { open(.playGuide) }
                HistoryButton { open(.history) }
            }
        }
    }

    /// First thing a beginner sees: what it looks like, and one button into the step-by-step setup.
    private var setupCard: some View {
        VStack(spacing: AppSpacing.medium) {
            LottieView(name: SetupStep.play.animation)
                .frame(maxWidth: .infinity)
            VStack(spacing: 4) {
                Text(.setupHeroTitle)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.appTextPrimary)
                Text(.setupHeroDetail)
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)
            }
            .multilineTextAlignment(.center)
            AppButton(.setupHeroAction, icon: "play.fill", isWide: true) { open(.playGuide) }
                .buttonStyle(.primary)
        }
        .padding(AppSpacing.regular)
        .card()
    }

    @ViewBuilder private var languageWarning: some View {
        switch viewModel.readiness {
        case .downloadable:
            HStack(spacing: AppSpacing.medium) {
                IconTile(icon: "arrow.down.circle.fill", tint: .appWarning)
                Text(.playLanguageMissing)
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextPrimary)
                Spacer(minLength: 0)
                if viewModel.isDownloading {
                    ProgressView()
                } else {
                    AppButton(.readinessDownload) { Task { await viewModel.downloadLanguages() } }
                        .buttonStyle(.secondary)
                        .fixedSize()
                }
            }
            .padding(AppSpacing.regular)
            .card()
        case .unsupported:
            Text(.readinessUnsupported)
                .font(.subheadline)
                .foregroundStyle(Color.appWarning)
        default:
            EmptyView()
        }
    }

    private func detail(for step: PlayHomeViewModel.Step) -> LocalizedStringResource {
        switch step {
        case .console: viewModel.isConsoleReady ? .playConsoleDone : .playConsoleDetail
        case .tv: viewModel.tv.paired.map { .playTvDone($0.name) } ?? .playTvDetail
        case .start: viewModel.isBroadcasting ? .playStartRunning : .playStartDetail
        }
    }

    private func action(for step: PlayHomeViewModel.Step) {
        switch step {
        case .console: open(.console)
        case .tv: open(.tv)
        case .start: open(.start)
        }
    }
}

private extension PlayHomeViewModel.Step {
    var icon: String {
        switch self {
        case .console: "gamecontroller.fill"
        case .tv: "tv.fill"
        case .start: "play.fill"
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .console: .playConsoleTitle
        case .tv: .playTvTitle
        case .start: .playStartTitle
        }
    }
}

/// One numbered step: done, next, or waiting.
private struct StepCard: View {
    let number: Int
    let icon: String
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    let isDone: Bool
    let isNext: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: AppSpacing.regular) {
                badge
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Color.appTextPrimary)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(Color.appTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.appTextSecondary)
                    .accessibilityHidden(true)
            }
            .padding(AppSpacing.regular)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isNext ? Color.appSurfaceRaised : Color.appSurface, in: .rect(cornerRadius: AppRadius.large))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.large)
                    .strokeBorder(
                        isNext ? AnyShapeStyle(AppGradient.brand) : AnyShapeStyle(Color.appOutline),
                        lineWidth: isNext ? 2 : 1
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(isDone ? .playStepDone : .playStepNotDone))
    }

    private var badge: some View {
        ZStack {
            Circle()
                .fill(isDone ? AnyShapeStyle(Color.appSuccess.opacity(0.2)) : AnyShapeStyle(AppGradient.action))
            if isDone {
                Image(systemName: "checkmark")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(Color.appSuccess)
            } else {
                Image(systemName: icon)
                    .font(.headline)
                    .foregroundStyle(.white)
            }
        }
        .frame(width: 48, height: 48)
        .overlay(alignment: .topLeading) {
            Text(number, format: .number)
                .font(.caption2.weight(.bold))
                .foregroundStyle(Color.appTextPrimary)
                .frame(width: 20, height: 20)
                .background(Color.appBackground, in: .circle)
                .offset(x: -4, y: -4)
        }
        .accessibilityHidden(true)
    }
}

/// While remote play runs: the TV's state, the line on screen and how fast it got there.
private struct LiveTVCard: View {
    let report: RemotePlayReport?
    let adjust: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.medium) {
            HStack {
                StatusBadge(title: stateTitle, isActive: report?.tvState == .connected)
                Spacer()
                if let latency = report?.latency {
                    Text(.playLatency(latency))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Color.appTextSecondary)
                }
            }
            if let line = report?.translation.joined(separator: "\n"), !line.isEmpty {
                Text(verbatim: line)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.appTextPrimary)
                    .environment(\.layoutDirection, .rightToLeft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let source = report?.source {
                    Text(source.title)
                        .font(.caption)
                        .foregroundStyle(Color.appTextSecondary)
                }
            } else {
                Text(report?.missedTranslation == true ? .playMissed : .playWaiting)
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)
            }
            AppButton(.playAdjustRegion, icon: "rectangle.dashed", action: adjust)
                .buttonStyle(.secondary)
        }
        .padding(AppSpacing.regular)
        .card()
    }

    private var stateTitle: LocalizedStringResource {
        switch report?.tvState ?? .connecting {
        case .notPaired: .playTvStateNotPaired
        case .connecting: .playTvStateConnecting
        case .connected: .playTvStateConnected
        case .refused: .playTvStateRefused
        case .unreachable: .playTvStateUnreachable
        }
    }
}

extension SubtitleTranslator.Source {
    var title: LocalizedStringResource {
        switch self {
        case .phraseBook: .sourcePhraseBook
        case .memory: .sourceMemory
        case .device: .sourceDevice
        case .server: .sourceServer
        }
    }
}

#endif
