import SwiftUI

/// Round icon button for a screen header (history, help).
struct HeaderIconButton: View {
    let icon: String
    let label: LocalizedStringResource
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            AppIcon(icon, size: 22)
                .foregroundStyle(Color.appTextPrimary)
                .frame(width: 44, height: 44)
                .background(Color.appSurfaceRaised, in: .circle)
                .overlay { Circle().strokeBorder(Color.appOutline) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}
