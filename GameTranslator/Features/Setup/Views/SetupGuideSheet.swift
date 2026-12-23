#if REMOTE_PLAY
import SwiftUI

/// Setup for a beginner, one step per screen: an animation of what to do, one line that says it,
/// and the button that does it. It remembers the TV choice and the step, so it continues where it was.
struct SetupGuideSheet: View {
    let isConsoleReady: Bool
    let isTVPaired: Bool
    /// Opens another screen (link the console, the TV, start). The guide resumes from this step.
    let open: (HomeSheet) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("setup.tv") private var tvChoice = ""
    @AppStorage("setup.step") private var stepName = SetupStep.chooseTV.rawValue
    @State private var showsTVHelp = false
    @State private var showsExamples = false
    @State private var zoomed: String?
    // A full-screen cover does not inherit the chosen interface language: pass it on.
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var layoutDirection

    private var tv: SetupTV? { SetupTV(rawValue: tvChoice) }
    private var steps: [SetupStep] { SetupStep.steps(for: tv) }
    private var step: SetupStep {
        let current = SetupStep(rawValue: stepName) ?? .chooseTV
        return steps.contains(current) ? current : .chooseTV
    }
    private var index: Int { steps.firstIndex(of: step) ?? 0 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if step != .chooseTV { progress }
                ScrollView {
                    VStack(spacing: AppSpacing.large) {
                        LottieView(name: step.animation)
                            .frame(maxWidth: .infinity)
                            .padding(AppSpacing.medium)
                            .background(Color.appSurface, in: .rect(cornerRadius: AppRadius.large))
                            .id(step)
                        text
                        if step == .chooseTV { choices } else { extra }
                    }
                    .frame(maxWidth: AppSpacing.maxContentWidth)
                    .padding(AppSpacing.regular)
                    .frame(maxWidth: .infinity)
                    .animation(.snappy, value: step)
                }
                if step != .chooseTV { buttons }
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(Text(.setupTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    AppButton(.commonClose) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink {
                        CommonProblemsScreen()
                    } label: {
                        AppLabel(.problemsShow, icon: "wrench.and.screwdriver")
                    }
                }
            }
        }
    }

    // MARK: Parts

    private var progress: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            ProgressView(value: Double(index), total: Double(max(steps.count - 1, 1)))
                .tint(Color.appAccent)
            Text(.setupStepOf(index, steps.count - 1))
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.appTextSecondary)
        }
        .padding(.horizontal, AppSpacing.regular)
        .padding(.top, AppSpacing.small)
    }

    private var text: some View {
        VStack(spacing: AppSpacing.small) {
            HStack(spacing: AppSpacing.small) {
                Text(step.title)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color.appTextPrimary)
                if isDone(step) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.appSuccess)
                        .accessibilityLabel(Text(.playStepDone))
                }
            }
            Text(step == .testOnTV && tv == .lg ? .setupLgTestDetail : step.detail)
                .font(.body)
                .foregroundStyle(Color.appTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var extra: some View {
        if step == .installTVApp {
            TVAppInstall()
        }
        if step == .openLGPage {
            LGPageAddress()
        }
        if !step.examples.isEmpty {
            examples
        }
    }

    /// Real screens, hidden until asked for: the animation explains, the photo shows exactly what appears.
    private var examples: some View {
        VStack(spacing: AppSpacing.medium) {
            Button {
                withAnimation(.snappy) { showsExamples.toggle() }
            } label: {
                AppLabel(showsExamples ? .setupExamplesHide : .setupExamplesShow, icon: "photo.on.rectangle")
            }
            .font(.subheadline.weight(.semibold))
            .tint(Color.appAccent)
            if showsExamples {
                ForEach(step.examples, id: \.self) { name in
                    VStack(spacing: AppSpacing.small) {
                        if let image = UIImage(named: "example-\(name).jpg") {
                            Button { zoomed = name } label: {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxHeight: 260)
                                    .clipShape(.rect(cornerRadius: AppRadius.medium))
                                    .overlay { RoundedRectangle(cornerRadius: AppRadius.medium).strokeBorder(Color.appOutline, lineWidth: 1) }
                                    .overlay(alignment: .bottomLeading) {
                                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(.white)
                                            .padding(6)
                                            .background(.black.opacity(0.55), in: .circle)
                                            .padding(6)
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(.setupExampleZoom))
                        }
                        Text(Self.caption(name))
                            .font(.footnote)
                            .foregroundStyle(Color.appTextSecondary)
                            .multilineTextAlignment(.center)
                    }
                }
            }
        }
        .onChange(of: step) { showsExamples = false }
        .fullScreenCover(item: Binding(get: { zoomed.map(ZoomTarget.init) }, set: { zoomed = $0?.name })) { target in
            if let image = UIImage(named: "example-\(target.name).jpg") {
                ZoomableImageView(image: image, caption: Self.caption(target.name))
                    .environment(\.locale, locale)
                    .environment(\.layoutDirection, layoutDirection)
            }
        }
    }

    private static func caption(_ name: String) -> LocalizedStringResource {
        switch name {
        case "remote-play": .setupExampleRemotePlay
        case "rest-mode": .setupExampleRestMode
        case "add-user": .setupExampleAddUser
        case "tv-downloader": .setupExampleTvDownloader
        case "tv-allow-button": .setupExampleTvAllowButton
        case "tv-overlay-switch": .setupExampleTvOverlaySwitch
        case "tv-ready": .setupExampleTvReady
        case "tv-test-line": .setupExampleTvTestLine
        default: .setupExampleLinkConsole
        }
    }

    private var choices: some View {
        VStack(spacing: AppSpacing.medium) {
            choice(.android, icon: "tv", title: .setupTvAndroid, detail: .setupTvAndroidDetail)
            choice(.lg, icon: "tv", title: .setupTvLg, detail: .setupTvLgDetail)
            choice(.airplay, icon: "airplayvideo", title: .setupTvAirplay, detail: .setupTvAirplayDetail)
            choice(.none, icon: "iphone", title: .setupTvNone, detail: .setupTvNoneDetail)
            Button { showsTVHelp.toggle() } label: {
                AppLabel(.setupTvUnsure, icon: "questionmark.circle")
            }
            .font(.subheadline.weight(.semibold))
            .tint(Color.appAccent)
            if showsTVHelp {
                Text(.setupTvUnsureHelp)
                    .font(.footnote)
                    .foregroundStyle(Color.appTextSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func choice(_ value: SetupTV, icon: String, title: LocalizedStringResource, detail: LocalizedStringResource) -> some View {
        Button {
            tvChoice = value.rawValue
            go(to: 1)
        } label: {
            HStack(spacing: AppSpacing.medium) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(AppGradient.action, in: .rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Color.appTextPrimary)
                    Text(detail).font(.subheadline).foregroundStyle(Color.appTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.appTextSecondary)
            }
            .padding(AppSpacing.regular)
            .background(tv == value ? Color.appSurfaceRaised : Color.appSurface, in: .rect(cornerRadius: AppRadius.large))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.large)
                    .strokeBorder(tv == value ? AnyShapeStyle(AppGradient.brand) : AnyShapeStyle(Color.appOutline), lineWidth: tv == value ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
    }

    private var buttons: some View {
        VStack(spacing: AppSpacing.small) {
            if let action = step.action, !isDone(step) || step == .play || step == .testOnTV {
                AppButton(action.title, icon: action.icon, isWide: true) { open(action.sheet) }
                    .buttonStyle(.primary)
            }
            HStack(spacing: AppSpacing.small) {
                AppButton(.setupBack, icon: "chevron.backward", isWide: true) { go(to: index - 1) }
                    .buttonStyle(.secondary)
                if step == .play {
                    AppButton(.commonDone, icon: "checkmark", isWide: true) { dismiss() }
                        .buttonStyle(.secondary)
                } else if step.action == nil || isDone(step) {
                    AppButton(.setupNext, icon: "chevron.forward", isWide: true) { go(to: index + 1) }
                        .buttonStyle(.primary)
                } else {
                    AppButton(.setupNext, icon: "chevron.forward", isWide: true) { go(to: index + 1) }
                        .buttonStyle(.secondary)
                }
            }
        }
        .padding(AppSpacing.regular)
        .background(Color.appBackground)
    }

    private func go(to target: Int) {
        guard steps.indices.contains(target) else { return }
        withAnimation(.snappy) { stepName = steps[target].rawValue }
    }

    private func isDone(_ step: SetupStep) -> Bool {
        switch step {
        case .linkConsole: isConsoleReady
        case .scanCode, .enterLGCode: isTVPaired
        default: false
        }
    }
}

private struct ZoomTarget: Identifiable {
    let name: String
    var id: String { name }
}

private struct SetupAction {
    let title: LocalizedStringResource
    let icon: String
    let sheet: HomeSheet
}

private extension SetupStep {
    var title: LocalizedStringResource {
        switch self {
        case .chooseTV: .setupChooseTitle
        case .remotePlay: .setupRemotePlayTitle
        case .secondAccount: .setupAccountTitle
        case .linkConsole: .setupLinkTitle
        case .installTVApp: .setupInstallTitle
        case .allowOverlay: .setupOverlayTitle
        case .scanCode: .setupScanTitle
        case .testOnTV: .setupTestTitle
        case .openLGPage: .setupLgPageTitle
        case .enterLGCode: .setupLgCodeTitle
        case .airplay: .setupAirplayTitle
        case .subtitles: .setupSubtitlesTitle
        case .subtitleBox: .setupBoxTitle
        case .play: .setupPlayTitle
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .chooseTV: .setupChooseDetail
        case .remotePlay: .setupRemotePlayDetail
        case .secondAccount: .setupAccountDetail
        case .linkConsole: .setupLinkDetail
        case .installTVApp: .setupInstallDetail
        case .allowOverlay: .setupOverlayDetail
        case .scanCode: .setupScanDetail
        case .testOnTV: .setupTestDetail
        case .openLGPage: .setupLgPageDetail
        case .enterLGCode: .setupLgCodeDetail
        case .airplay: .setupAirplayDetail
        case .subtitles: .setupSubtitlesDetail
        case .subtitleBox: .setupBoxDetail
        case .play: .setupPlayDetail
        }
    }

    var action: SetupAction? {
        switch self {
        case .linkConsole: SetupAction(title: .setupLinkAction, icon: "gamecontroller.fill", sheet: .console)
        case .scanCode: SetupAction(title: .setupScanAction, icon: "qrcode.viewfinder", sheet: .tv)
        case .enterLGCode: SetupAction(title: .setupLgCodeAction, icon: "tv", sheet: .tv)
        case .testOnTV: SetupAction(title: .setupTestAction, icon: "tv", sheet: .tv)
        case .subtitleBox: SetupAction(title: .setupBoxAction, icon: "rectangle.dashed", sheet: .start)
        case .play: SetupAction(title: .setupPlayAction, icon: "play.fill", sheet: .start)
        default: nil
        }
    }
}
#endif
