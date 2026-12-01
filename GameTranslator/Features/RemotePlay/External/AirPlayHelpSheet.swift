#if REMOTE_PLAY
import SwiftUI

/// How to put the game and its translation on any AirPlay TV (Samsung, LG and others), with no TV app.
struct AirPlayHelpSheet: View {
    @Environment(\.dismiss) private var dismiss
    private let external = ExternalScreen.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.large) {
                    if external.isConnected {
                        StatusBadge(title: .airplayOnTv, isActive: true)
                    }
                    Text(.airplayIntro)
                        .foregroundStyle(Color.appTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: AppSpacing.regular) {
                        StepList(steps: AirPlayHelpSheet.steps)
                            .foregroundStyle(Color.appTextPrimary)
                            .tint(Color.appAccent)
                        Text(.airplayNote)
                            .font(.footnote)
                            .foregroundStyle(Color.appTextSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(AppSpacing.regular)
                    .card()
                }
                .padding(AppSpacing.regular)
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(Text(.airplayTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    AppButton(.commonDone) { dismiss() }
                }
            }
        }
    }

    static let steps: [LocalizedStringResource] = [.airplayStep1, .airplayStep2, .airplayStep3]
}
#endif
