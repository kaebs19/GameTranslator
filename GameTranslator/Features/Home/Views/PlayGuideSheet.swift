#if REMOTE_PLAY
import SwiftUI

/// The "?" on Play: what is needed, then each step (console, TV, start) and tips, in one place.
struct PlayGuideSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.large) {
                    Text(.guideIntro)
                        .font(.body)
                        .foregroundStyle(Color.appTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    section(icon: "checklist", title: .guideNeedTitle, isNumbered: false, steps: [
                        .guideNeedConsole, .guideNeedTv, .guideNeedNetwork,
                    ])
                    section(icon: "gamecontroller.fill", title: .playConsoleTitle, number: 1, steps: [
                        .consoleStepEnable, .consoleStepAccount, .consoleStepSameNetwork,
                        .guideConsoleLink, .consolePinStep1, .consolePinStep2,
                    ])
                    section(icon: "tv.fill", title: .playTvTitle, number: 2, note: .tvInstallNote, steps: [
                        .tvInstallStep4, .guideTvPair, .tvTestNote,
                    ]) {
                        TVAppInstall()
                        Divider().overlay(Color.appOutline)
                        Text(.tvInstallAfter)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.appTextSecondary)
                    }
                    section(icon: "airplayvideo", title: .guideAirplayTitle, note: .airplayNote, steps: AirPlayHelpSheet.steps)
                    section(icon: "play.fill", title: .playStartTitle, number: 3, steps: [
                        .consoleStepSubtitles, .startRegionNote, .startStepOpen, .startStepPlay,
                    ])
                    section(icon: "lightbulb.fill", title: .guideTipsTitle, isNumbered: false, steps: [
                        .consoleNoteNetwork, .consoleNoteInput, .guideTipTvOnly,
                    ])
                }
                .frame(maxWidth: AppSpacing.maxContentWidth)
                .padding(AppSpacing.regular)
                .frame(maxWidth: .infinity)
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(Text(.guideTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    AppButton(.commonClose) { dismiss() }
                }
            }
        }
    }

    private func section(
        icon: String, title: LocalizedStringResource, number: Int? = nil, note: LocalizedStringResource? = nil,
        isNumbered: Bool = true, steps: [LocalizedStringResource]
    ) -> some View {
        section(icon: icon, title: title, number: number, note: note, isNumbered: isNumbered, steps: steps) { EmptyView() }
    }

    private func section(
        icon: String, title: LocalizedStringResource, number: Int? = nil, note: LocalizedStringResource? = nil,
        isNumbered: Bool = true, steps: [LocalizedStringResource], @ViewBuilder top: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.medium) {
            HStack(spacing: AppSpacing.medium) {
                Image(systemName: icon)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(AppGradient.action, in: .circle)
                    .accessibilityHidden(true)
                if let number {
                    Text(.guideStep(number))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.appAccent)
                }
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Color.appTextPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            top()
            StepList(steps: steps, isNumbered: isNumbered)
                .font(.subheadline)
                .foregroundStyle(Color.appTextPrimary)
                .tint(Color.appAccent)
            if let note {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Color.appTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AppSpacing.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
#endif
