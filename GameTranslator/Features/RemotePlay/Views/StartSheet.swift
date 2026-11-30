#if REMOTE_PLAY
// Remote Play builds only (Debug, TestFlight). The App Store build has no PlayStation
// or TV-setup code and does not link chiaki (AGPL): see Docs/APP_STORE_BUILD.md.

import SwiftUI

/// Step 3: where the subtitles are, then the broadcast that reads them.
struct StartSheet: View {
    @Bindable var viewModel: PlayHomeViewModel
    let stream: StreamViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showsStream = false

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
                        StepList(steps: [.startStepOpen, .startStepTV, .startStepPlay])
                            .padding(AppSpacing.regular)
                    }
                    if !viewModel.isConsoleReady {
                        Text(.startNoConsole)
                            .font(.footnote)
                            .foregroundStyle(Color.appWarning)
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
                AppButton(.startPlay, icon: "play.fill", isWide: true) { showsStream = true }
                    .buttonStyle(.primary)
                    .disabled(!viewModel.isConsoleReady)
            }
            .fullScreenCover(isPresented: $showsStream) {
                StreamScreen(viewModel: stream)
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

#endif
