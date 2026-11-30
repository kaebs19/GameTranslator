import SwiftUI

/// The app's own icons (`gt.` names, from the design: 24 pt grid, line and `.fill` variants) or an
/// SF Symbol, drawn at one size and tinted by the foreground style.
struct AppIcon: View {
    let name: String
    var size: CGFloat = 20
    /// Uses the `.fill` variant of an app icon (selected tabs, tiles).
    var filled = false

    nonisolated init(_ name: String, size: CGFloat = 20, filled: Bool = false) {
        self.name = name
        self.size = size
        self.filled = filled
    }

    static func isCustom(_ name: String) -> Bool { name.hasPrefix("gt.") }

    var body: some View {
        if Self.isCustom(name) {
            Image(filled && !name.hasSuffix(".fill") ? name + ".fill" : name)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else {
            Image(systemName: name)
                .font(.system(size: size * 0.82, weight: .semibold))
                .frame(width: size, height: size)
        }
    }
}
