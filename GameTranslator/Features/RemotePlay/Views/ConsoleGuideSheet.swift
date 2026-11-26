import SwiftUI

/// Step 1: what to do on the console and in the official remote-play app. The app cannot see these happen,
/// so the user says when they are done.
struct ConsoleGuideSheet: View {
    let isReady: Bool
    let setReady: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    private static let steps: [LocalizedStringResource] = [
        .consoleStepEnable, .consoleStepAccount, .consoleStepApp, .consoleStepConnect, .consoleStepSubtitles
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.large) {
                    HeroHeader(icon: "gamecontroller.fill", message: .consoleIntro)
                        .frame(maxWidth: .infinity)
                    StepList(steps: Self.steps)
                        .padding(AppSpacing.regular)
                        .card()
                    note(icon: "hand.raised.fill", .consoleNoteInput)
                    note(icon: "wifi", .consoleNoteNetwork)
                }
                .frame(maxWidth: AppSpacing.maxContentWidth)
                .padding(AppSpacing.regular)
                .frame(maxWidth: .infinity)
            }
            .bottomActionBar {
                AppButton(isReady ? .commonDone : .consoleConfirm, isWide: true) {
                    setReady(true)
                    dismiss()
                }
                .buttonStyle(.primary)
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(Text(.playConsoleTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    AppButton(.commonClose) { dismiss() }
                }
            }
        }
    }

    private func note(icon: String, _ text: LocalizedStringResource) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            IconTile(icon: icon, tint: .appAccent)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Color.appTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
