import SwiftUI

/// Opens the translation history from a screen's header.
struct HistoryButton: View {
    let action: () -> Void

    var body: some View {
        HeaderIconButton(icon: "gt.tab-history", label: .historyTitle, action: action)
    }
}
