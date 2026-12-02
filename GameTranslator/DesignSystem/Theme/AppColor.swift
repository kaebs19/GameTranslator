import SwiftUI
import UIKit

/// One color as sRGB bytes, so contrast can be checked in tests.
nonisolated struct ColorToken: Equatable, Sendable {
    let red: UInt8
    let green: UInt8
    let blue: UInt8

    init(_ hex: UInt32) {
        red = UInt8(hex >> 16 & 0xFF)
        green = UInt8(hex >> 8 & 0xFF)
        blue = UInt8(hex & 0xFF)
    }

    var color: Color {
        Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255)
    }

    /// WCAG contrast, 1 to 21.
    func contrast(with other: ColorToken) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private var luminance: Double {
        func linear(_ value: UInt8) -> Double {
            let v = Double(value) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

/// A color for light mode and one for dark mode; the app follows the system setting.
nonisolated struct AdaptiveColor: Equatable, Sendable {
    let light: ColorToken
    let dark: ColorToken

    init(light: UInt32, dark: UInt32) {
        self.light = ColorToken(light)
        self.dark = ColorToken(dark)
    }

    /// The same in both modes (brand colors behind white text).
    init(_ both: UInt32) { self.init(light: both, dark: both) }

    var color: Color {
        let (light, dark) = (light, dark)
        return Color(uiColor: UIColor { traits in
            let token = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(token.red) / 255, green: CGFloat(token.green) / 255, blue: CGFloat(token.blue) / 255, alpha: 1)
        })
    }
}

/// Palette taken from the icon: navy ground in dark mode, near-white in light mode, and
/// blue → violet → pink for what matters. Views use these names only, never raw colors.
nonisolated enum AppPalette {
    static let background = AdaptiveColor(light: 0xF4F6FB, dark: 0x0A1020)
    static let surface = AdaptiveColor(light: 0xFFFFFF, dark: 0x131B30)
    static let surfaceRaised = AdaptiveColor(light: 0xECEFF7, dark: 0x1D2743)
    static let outline = AdaptiveColor(light: 0xD5DBEA, dark: 0x2C385A)
    static let textPrimary = AdaptiveColor(light: 0x0F1529, dark: 0xF4F6FF)
    static let textSecondary = AdaptiveColor(light: 0x4A5472, dark: 0xA7B1CF)
    static let accent = AdaptiveColor(light: 0x5541D9, dark: 0x9A8CFF)
    static let brandBlue = AdaptiveColor(0x3D63F5)
    static let brandViolet = AdaptiveColor(0x7C4DEB)
    static let brandPink = AdaptiveColor(0xEC4899)
    /// Pink readable as symbols and text on the surfaces.
    static let pink = AdaptiveColor(light: 0xBE185D, dark: 0xF472B6)
    static let success = AdaptiveColor(light: 0x047857, dark: 0x34D399)
    static let warning = AdaptiveColor(light: 0x9A4A06, dark: 0xFBBF24)
    /// Pro crown only (a symbol, never text): light and deep gold.
    static let goldLight = AdaptiveColor(light: 0xF5B301, dark: 0xFFD66B)
    static let goldDeep = AdaptiveColor(light: 0xC77700, dark: 0xF59E0B)

    static let textColors = [textPrimary, textSecondary, accent, pink, success, warning]
    static let surfaces = [background, surface, surfaceRaised]
}

extension Color {
    static let appBackground = AppPalette.background.color
    static let appSurface = AppPalette.surface.color
    static let appSurfaceRaised = AppPalette.surfaceRaised.color
    static let appOutline = AppPalette.outline.color
    static let appTextPrimary = AppPalette.textPrimary.color
    static let appTextSecondary = AppPalette.textSecondary.color
    static let appAccent = AppPalette.accent.color
    static let appPink = AppPalette.pink.color
    static let appSuccess = AppPalette.success.color
    static let appWarning = AppPalette.warning.color
}

enum AppGradient {
    /// Primary actions. White text stays readable across all of it.
    static let action = LinearGradient(
        colors: [AppPalette.brandBlue.color, AppPalette.brandViolet.color], startPoint: .leading, endPoint: .trailing
    )
    /// Left to right, for borders and the current page dot.
    static let brandHorizontal = LinearGradient(
        colors: [AppPalette.brandBlue.color, AppPalette.brandViolet.color, AppPalette.brandPink.color],
        startPoint: .leading, endPoint: .trailing
    )
    /// Decoration only: outlines and highlights, never behind text.
    static let brand = LinearGradient(
        colors: [AppPalette.brandBlue.color, AppPalette.brandViolet.color, AppPalette.brandPink.color],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

extension AppGradient {
    /// The Pro crown.
    static let gold = LinearGradient(
        colors: [AppPalette.goldLight.color, AppPalette.goldDeep.color], startPoint: .top, endPoint: .bottom
    )
}

enum AppRadius {
    static let small: CGFloat = 12
    static let medium: CGFloat = 18
    static let large: CGFloat = 26
}
