#if REMOTE_PLAY
import SwiftUI

/// Everything about how the translation and the picture look, beside the game so each change is seen at once.
struct StreamToolsPanel: View {
    @Bindable var viewModel: StreamViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.medium) {
                HStack {
                    Text(.streamTools).font(.headline)
                    Spacer()
                    Button { withAnimation { viewModel.showsTools = false } } label: {
                        Image(systemName: "xmark").font(.caption.weight(.bold)).frame(width: 32, height: 32)
                    }
                    .accessibilityLabel(Text(.commonClose))
                }
                Toggle(isOn: $viewModel.fillsScreen) { Text(.streamFill) }
                Divider()
                look
                Divider()
                picture
            }
            .foregroundStyle(.white)
            .padding(AppSpacing.regular)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 300)
        .background(.black.opacity(0.8), in: .rect(cornerRadius: AppRadius.medium))
        .tint(Color.appAccent)
    }

    @ViewBuilder private var look: some View {
        labeled(.streamTextSize) {
            Slider(value: $viewModel.subtitleStyle.scale, in: 0.7...1.8, step: 0.1) { Text(.streamTextSize) }
        }
        labeled(.streamLookPosition) {
            Picker(selection: $viewModel.subtitlePosition) {
                ForEach(TVSettings.Position.allCases, id: \.self) { Text($0.title).tag($0) }
            } label: {
                Text(.streamLookPosition)
            }
            .pickerStyle(.segmented)
        }
        labeled(.streamLookBackground) {
            Picker(selection: $viewModel.subtitleStyle.mask) {
                ForEach(TVWire.Style.Mask.allCases, id: \.self) { Text($0.shortTitle).tag($0) }
            } label: {
                Text(.streamLookBackground)
            }
            .pickerStyle(.segmented)
        }
        if viewModel.subtitleStyle.mask != .none {
            labeled(.streamLookOpacity) {
                Slider(value: $viewModel.subtitleStyle.maskOpacity, in: 0.3...1, step: 0.05) { Text(.streamLookOpacity) }
            }
        }
    }

    @ViewBuilder private var picture: some View {
        Toggle(isOn: $viewModel.showsStats) { Text(.streamShowDetails) }
        Button {
            if OrientationLock.isLandscape {
                OrientationLock.set(.portrait)
            } else {
                OrientationLock.set(.landscape, turnTo: .landscapeRight)
            }
        } label: {
            AppLabel(.streamRotate, icon: "rectangle.portrait.rotate")
        }
        if viewModel.canOpenWindow {
            Button(action: viewModel.openWindow) { AppLabel(.streamWindow, icon: "pip.enter") }
        }
    }

    private func labeled(_ title: LocalizedStringResource, @ViewBuilder control: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            Text(title).font(.subheadline.weight(.medium))
            control().labelsHidden()
        }
    }
}

private extension TVSettings.Position {
    var title: LocalizedStringResource {
        switch self {
        case .original: .streamPositionOriginal
        case .top: .streamPositionTop
        case .bottom: .streamPositionBottom
        }
    }
}

private extension TVWire.Style.Mask {
    var shortTitle: LocalizedStringResource {
        switch self {
        case .fitted: .streamBackgroundBox
        case .band: .streamBackgroundBand
        case .none: .streamBackgroundNone
        }
    }
}
#endif
