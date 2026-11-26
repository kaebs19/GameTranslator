import SwiftUI

/// Step 3: where the subtitles are, then the broadcast that reads them.
struct StartSheet: View {
    @Bindable var viewModel: PlayHomeViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.large) {
                    Panel(title: .startRegionTitle, note: .startRegionNote) {
                        VStack(spacing: AppSpacing.medium) {
                            RegionPicker(region: $viewModel.region)
                            HStack(spacing: AppSpacing.small) {
                                AppButton(.startPresetBottom) { viewModel.region = PlayHomeViewModel.regionPresets[0] }
                                AppButton(.startPresetLow) { viewModel.region = PlayHomeViewModel.regionPresets[1] }
                            }
                            .buttonStyle(.secondary)
                        }
                        .padding(AppSpacing.regular)
                    }
                    Panel(title: .startHowTitle) {
                        StepList(steps: [.startStepBroadcast, .startStepSwitch, .startStepPlay])
                            .padding(AppSpacing.regular)
                    }
                    if !viewModel.tv.isPaired {
                        Text(.startNoTV)
                            .font(.footnote)
                            .foregroundStyle(Color.appWarning)
                    }
                }
                .frame(maxWidth: AppSpacing.maxContentWidth)
                .padding(AppSpacing.regular)
                .frame(maxWidth: .infinity)
            }
            .bottomActionBar {
                BroadcastButton(title: viewModel.isBroadcasting ? .startStop : .startBroadcast)
            }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationTitle(Text(.playStartTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    AppButton(.commonClose) { dismiss() }
                }
            }
        }
    }
}
