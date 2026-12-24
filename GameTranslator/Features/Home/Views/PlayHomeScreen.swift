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
                if viewModel.isBroadcasting {
                    LiveTVCard(report: viewModel.tv.report, adjust: { open(.start) })
                } else {
                    hero
                }
                languageWarning
                steps
                SubscriptionBanner(allowance: allowance) { open(.subscription) }
                shareCard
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
                ProCrownButton(isSubscribed: allowance.isSubscribed) { open(.subscription) }
                HeaderIconButton(icon: "questionmark", label: .guideTitle) { open(.playGuide) }
                HistoryButton { open(.history) }
            }
        }
    }

    /// Where the player stands: an animation, the steps done so far and one button for what comes next.
    private var hero: some View {
        let isReady = viewModel.isConsoleReady
        let done = [PlayHomeViewModel.Step.console, .tv].filter(viewModel.isDone).count
        return VStack(alignment: .leading, spacing: AppSpacing.regular) {
            HStack(alignment: .center, spacing: AppSpacing.regular) {
                VStack(alignment: .leading, spacing: AppSpacing.small) {
                    Text(isReady ? .playHeroReadyTitle : .playHeroStartTitle)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color.appTextPrimary)
                    Text(isReady ? .playHeroReadyDetail : .playHeroStartDetail)
                        .font(.subheadline)
                        .foregroundStyle(Color.appTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                LottieView(name: SetupStep.play.animation)
                    .frame(width: 104, height: 70)
                    .background(Color.appSurfaceRaised, in: .rect(cornerRadius: AppRadius.small))
                    .accessibilityHidden(true)
            }
            HStack(spacing: AppSpacing.small) {
                ForEach(0..<2, id: \.self) { index in
                    Capsule()
                        .fill(index < done ? AnyShapeStyle(AppGradient.brand) : AnyShapeStyle(Color.appOutline))
                        .frame(height: 6)
                }
                Text(verbatim: "\(done)/2")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color.appTextSecondary)
                    .environment(\.locale, Locale(identifier: "en"))
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(done)/2"))
            AppButton(heroAction.title, icon: heroAction.icon, isWide: true) { open(heroAction.sheet) }
                .buttonStyle(.primary)
            if !isReady {
                Button { open(.playGuide) } label: {
                    AppLabel(.playHeroGuide, icon: "play.rectangle")
                }
                .font(.subheadline.weight(.semibold))
                .tint(Color.appAccent)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(AppSpacing.regular)
        .background(Color.appSurface, in: .rect(cornerRadius: AppRadius.large))
        .overlay { RoundedRectangle(cornerRadius: AppRadius.large).strokeBorder(AppGradient.brand, lineWidth: 1.5) }
    }

    private var heroAction: (title: LocalizedStringResource, icon: String, sheet: HomeSheet) {
        if !viewModel.isConsoleReady { return (.setupLinkAction, "gamecontroller.fill", .console) }
        return (.setupPlayAction, "play.fill", .start)
    }

    /// The three steps as one timeline, numbered 1-2-3.
    private var steps: some View {
        VStack(spacing: 0) {
            ForEach(PlayHomeViewModel.Step.allCases) { step in
                StepRow(
                    number: step.rawValue + 1, icon: step.icon, title: step.title,
                    detail: detail(for: step), isDone: viewModel.isDone(step),
                    isNext: viewModel.nextStep == step && !viewModel.isDone(step),
                    isLast: step == PlayHomeViewModel.Step.allCases.last
                ) {
                    action(for: step)
                }
            }
        }
        .padding(.vertical, AppSpacing.small)
        .card()
    }

    private var shareCard: some View {
        ShareLink(item: SupportContact.appStore, subject: Text(.shareAppSubject), message: Text(.shareAppMessage)) {
            HStack(spacing: AppSpacing.medium) {
                AppIcon("gt.share", size: 22)
                    .foregroundStyle(Color.appAccent)
                    .frame(width: 44, height: 44)
                    .background(Color.appAccent.opacity(0.15), in: .rect(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 2) {
                    Text(.shareAppTitle)
                        .font(.headline)
                        .foregroundStyle(Color.appTextPrimary)
                    Text(.shareAppDetail)
                        .font(.subheadline)
                        .foregroundStyle(Color.appTextSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.appTextSecondary)
            }
            .padding(AppSpacing.regular)
            .card()
        }
        .buttonStyle(.plain)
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
        case .console: "gt.tab-home"
        case .tv: "gt.tab-devices"
        case .start: "gt.subtitles-box"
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

/// One step of the timeline: an icon tile with its number, a line down to the next step.
private struct StepRow: View {
    let number: Int
    let icon: String
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    let isDone: Bool
    let isNext: Bool
    let isLast: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: AppSpacing.regular) {
                VStack(spacing: 0) {
                    tile
                    if !isLast {
                        Rectangle()
                            .fill(isDone ? AnyShapeStyle(Color.appSuccess.opacity(0.6)) : AnyShapeStyle(Color.appOutline))
                            .frame(width: 2)
                            .frame(maxHeight: .infinity)
                            .padding(.vertical, 4)
                    }
                }
                .frame(width: 52)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: AppSpacing.small) {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(Color.appTextPrimary)
                        if isDone {
                            Text(.playStepDone)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.appSuccess)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.appSuccess.opacity(0.15), in: .capsule)
                        } else if isNext {
                            Text(.playStepNext)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(AppGradient.action, in: .capsule)
                        }
                    }
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(Color.appTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                .padding(.bottom, isLast ? 0 : AppSpacing.regular)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.appTextSecondary)
                    .padding(.top, 16)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, AppSpacing.regular)
            .padding(.top, AppSpacing.small)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(isDone ? .playStepDone : .playStepNotDone))
    }

    private var tile: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 15)
                .fill(isDone ? AnyShapeStyle(Color.appSuccess.opacity(0.18))
                      : isNext ? AnyShapeStyle(AppGradient.action) : AnyShapeStyle(Color.appSurfaceRaised))
            if isDone {
                AppIcon("gt.ready", size: 24, filled: true)
                    .foregroundStyle(Color.appSuccess)
            } else {
                AppIcon(icon, size: 24, filled: true)
                    .foregroundStyle(isNext ? Color.white : Color.appAccent)
            }
        }
        .frame(width: 52, height: 52)
        .overlay(alignment: .topLeading) {
            // Western digits on purpose, as on the console and the TV.
            Text(verbatim: String(number))
                .font(.caption2.weight(.heavy))
                .foregroundStyle(Color.appTextPrimary)
                .frame(width: 20, height: 20)
                .background(Color.appBackground, in: .circle)
                .overlay { Circle().strokeBorder(Color.appOutline, lineWidth: 1) }
                .offset(x: -6, y: -6)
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
        case .correction: .sourceCorrection
        case .phraseBook: .sourcePhraseBook
        case .memory: .sourceMemory
        case .device: .sourceDevice
        case .server: .sourceServer
        }
    }
}

#endif
