import SwiftUI

/// Opens the translation history from a screen's header.
struct HistoryButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            AppIcon("gt.tab-history", size: 22)
                .foregroundStyle(Color.appTextPrimary)
                .frame(width: 44, height: 44)
                .background(Color.appSurfaceRaised, in: .circle)
                .overlay { Circle().strokeBorder(Color.appOutline) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(.historyTitle))
    }
}
