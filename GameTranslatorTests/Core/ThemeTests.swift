import Testing
@testable import GameTranslator

struct ThemeTests {
    @Test func knownContrast() {
        #expect(abs(ColorToken(0xFFFFFF).contrast(with: ColorToken(0x000000)) - 21) < 0.01)
    }

    /// WCAG AA for normal text, in light mode and in dark mode.
    @Test(arguments: AppPalette.surfaces)
    func textIsReadableOnEverySurface(surface: AdaptiveColor) {
        for text in AppPalette.textColors {
            #expect(text.light.contrast(with: surface.light) >= 4.5, "light: \(text.light) on \(surface.light)")
            #expect(text.dark.contrast(with: surface.dark) >= 4.5, "dark: \(text.dark) on \(surface.dark)")
        }
    }

    @Test(arguments: [AppPalette.brandBlue, AppPalette.brandViolet])
    func whiteIsReadableOnTheActionGradient(color: AdaptiveColor) {
        #expect(ColorToken(0xFFFFFF).contrast(with: color.light) >= 4.5)
        #expect(ColorToken(0xFFFFFF).contrast(with: color.dark) >= 4.5)
    }
}
