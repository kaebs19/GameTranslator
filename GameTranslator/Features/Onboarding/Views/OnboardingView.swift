import SwiftUI

/// First launch: what the app does, the ways to translate (the console on the TV first), and privacy.
struct OnboardingView: View {
    @Bindable var interface: InterfaceLanguageModel
    let finish: () -> Void
    @State private var index = 0
    @Environment(\.colorScheme) private var colorScheme

    private static let pageCount = 3
    private var isLast: Bool { index == Self.pageCount - 1 }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                languageButton
                Spacer()
                Button { finish() } label: { Text(.onboardingSkip).font(.body.weight(.semibold)) }
                    .foregroundStyle(Color.appAccent)
                    .frame(minWidth: 44, minHeight: 44)
                    .opacity(isLast ? 0 : 1)
                    .disabled(isLast)
            }
            .padding(.horizontal, AppSpacing.regular)

            TabView(selection: $index) {
                WhatItDoesPage().tag(0)
                WaysPage().tag(1)
                PrivacyPage().tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            // An existing pager keeps its direction; the page being read stays the same.
            .id(interface.selection.code)

            OnboardingDots(count: Self.pageCount, index: index)
                .padding(.bottom, AppSpacing.large)
            Button(action: advance) {
                HStack(spacing: AppSpacing.small) {
                    Text(isLast ? .onboardingStart : .onboardingNext)
                    if !isLast { Image(systemName: "chevron.forward").font(.body.weight(.bold)) }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .frame(maxWidth: AppSpacing.maxContentWidth)
            .padding(.horizontal, AppSpacing.regular)
            .padding(.bottom, AppSpacing.regular)
        }
        .background { OnboardingGlow(index: index).ignoresSafeArea() }
        .background(Color.appBackground.ignoresSafeArea())
    }

    /// Named in its own language, so anyone can find theirs.
    private var languageButton: some View {
        let other = interface.selection.other
        return Button { interface.selection = other } label: {
            HStack(spacing: 6) {
                Image(systemName: "globe")
                Text(other.title)
            }
            .font(.body.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Color.appSurface, in: .capsule)
            .overlay { Capsule().strokeBorder(Color.appOutline) }
        }
        .foregroundStyle(Color.appTextPrimary)
        .accessibilityHint(Text(.interfaceTitle))
    }

    private func advance() {
        guard !isLast else { return finish() }
        withAnimation { index += 1 }
    }
}

// MARK: Pages

/// Page text: large title and a line under it, aligned to the reading side.
private struct PageText: View {
    let title: LocalizedStringResource
    var text: LocalizedStringResource?

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.medium) {
            Text(title)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Color.appTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let text {
                Text(text)
                    .font(.body)
                    .lineSpacing(4)
                    .foregroundStyle(Color.appTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Centered in the height left on tall screens (iPad), scrolling when it does not fit (large text).
private struct PageScroll<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                content
                    .frame(maxWidth: AppSpacing.maxContentWidth)
                    .padding(.horizontal, AppSpacing.regular)
                    .padding(.bottom, AppSpacing.large)
                    // A little larger on iPad, where the phone-sized page looks lost.
                    .scaleEffect(sizeClass == .regular ? 1.25 : 1, anchor: .center)
                    .frame(maxWidth: .infinity, minHeight: sizeClass == .regular ? proxy.size.height : 0)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

private struct WhatItDoesPage: View {
    #if REMOTE_PLAY
    private let text = LocalizedStringResource.onboardingWhatTextTv
    #else
    private let text = LocalizedStringResource.onboardingWhatText
    #endif

    var body: some View {
        PageScroll {
            VStack(spacing: 44) {
                GameSceneIllustration().padding(.top, 36)
                PageText(title: .onboardingWhatTitle, text: text)
            }
        }
    }
}

private struct WaysPage: View {
    #if REMOTE_PLAY
    private let title = LocalizedStringResource.onboardingWaysTitleTv
    #else
    private let title = LocalizedStringResource.onboardingWaysTitle
    #endif

    var body: some View {
        PageScroll {
            VStack(alignment: .leading, spacing: 20) {
                PageText(title: title).padding(.top, AppSpacing.regular)
                VStack(spacing: 12) {
                    #if REMOTE_PLAY
                    WayCard(icon: "gt.tab-home", tint: .green, title: .onboardingWayTv, detail: .onboardingWayTvDetail)
                    #endif
                    WayCard(icon: "gt.snapshot", tint: .blue, title: .instantTabSnapshot, detail: .onboardingWaySnapshotDetail, isFree: true)
                    WayCard(icon: "gt.live-camera", tint: .violet, title: .onboardingWayLive, detail: .onboardingWayLiveDetail)
                    WayCard(icon: "gt.phone-game", tint: .pink, title: .morePhone, detail: .onboardingWayPhoneDetail)
                }
                HStack(spacing: AppSpacing.small) {
                    AppIcon("gt.free-time", size: 18)
                    Text(.onboardingFreeNote(Int(DailyUsage.freeSeconds / 60)))
                }
                .font(.subheadline)
                .foregroundStyle(Color.appTextSecondary)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct PrivacyPage: View {
    var body: some View {
        PageScroll {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                ShieldIllustration().padding(.top, AppSpacing.regular)
                PageText(title: .onboardingPrivacyTitle)
                VStack(alignment: .leading, spacing: AppSpacing.regular) {
                    point(.onboardingPrivacyPoint1)
                    point(.onboardingPrivacyPoint2)
                    point(.onboardingPrivacyPoint3)
                }
            }
        }
    }

    private func point(_ text: LocalizedStringResource) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.medium) {
            AppIcon("gt.ready", size: 24, filled: true)
                .foregroundStyle(Color.appSuccess)
            Text(text)
                .font(.body)
                .foregroundStyle(Color.appTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: Parts

private struct WayCard: View {
    enum Tint {
        case green, blue, violet, pink

        /// Light and dark glyph colors from the design.
        var glyph: AdaptiveColor {
            switch self {
            case .green: AdaptiveColor(light: 0x0B8457, dark: 0x34D399)
            case .blue: AdaptiveColor(light: 0x3D63F5, dark: 0x7B97FF)
            case .violet: AdaptiveColor(light: 0x6D3FD9, dark: 0xA78BFA)
            case .pink: AdaptiveColor(light: 0xDB2777, dark: 0xF472B6)
            }
        }
    }

    let icon: String
    let tint: Tint
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    var isFree = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            AppIcon(icon, size: 20, filled: true)
                .foregroundStyle(tint.glyph.color)
                .frame(width: 34, height: 34)
                .background(tint.glyph.color.opacity(0.16), in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: AppSpacing.small) {
                    Text(title).font(.headline).foregroundStyle(Color.appTextPrimary)
                    if isFree {
                        Text(.instantTabFree)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.appSuccess)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 2)
                            .background(Color.appSuccess.opacity(0.14), in: .capsule)
                    }
                }
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Color.appTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .card()
    }
}

/// An invented night game scene on a screen; its English subtitle comes out in Arabic below it.
private struct GameSceneIllustration: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: -18) {
                Image(.onboardingScene)
                    .resizable()
                    .aspectRatio(324 / 196, contentMode: .fit)
                    .overlay(alignment: .bottom) {
                        Text(verbatim: "Follow me, we're almost there.")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.88))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.5), in: .rect(cornerRadius: 5))
                            .padding(.bottom, 8)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .clipShape(.rect(cornerRadius: 14))
                    .padding(8)
                    .background(Self.frameColor, in: .rect(cornerRadius: 22))
                    .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.08)) }
                    .shadow(color: Self.ink.opacity(0.35), radius: 24, y: 24)
                    .frame(maxWidth: 340)
                arabicBox
            }
            sparkle(size: 18, color: AppPalette.accent.dark.color).offset(x: 150, y: -40)
            sparkle(size: 12, color: AppPalette.brandPink.dark.color).offset(x: -140, y: -2)
            sparkle(size: 9, color: AppPalette.brandBlue.dark.color).offset(x: 120, y: 6)
        }
        // Placed as in the design, whatever the reading direction.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private static let frameColor = ColorToken(0x070A14).color
    private static let ink = ColorToken(0x0A1020).color

    private var arabicBox: some View {
        HStack(spacing: 10) {
            AppIcon("gt.enhanced", size: 20, filled: true).foregroundStyle(AppPalette.pink.dark.color)
            Text(verbatim: "اتبعني، اقتربنا.")
                .font(.title3.weight(.bold))
                .foregroundStyle(AppPalette.textPrimary.dark.color)
        }
        .environment(\.layoutDirection, .rightToLeft)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(ColorToken(0x0B1124).color, in: .rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(AppGradient.brandHorizontal, lineWidth: 1.5) }
        .shadow(color: AppPalette.brandViolet.dark.color.opacity(0.38), radius: 17, y: 14)
    }

    private func sparkle(size: CGFloat, color: Color) -> some View {
        Image(systemName: "sparkle").font(.system(size: size, weight: .bold)).foregroundStyle(color)
    }
}

/// The privacy shield with Arabic and Latin letters floating around it.
private struct ShieldIllustration: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(
                    colors: [AppPalette.brandPink.dark.color.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 100
                ))
                .frame(width: 200, height: 200)
            Image(.onboardingShield)
                .resizable()
                .scaledToFit()
                .frame(width: 176, height: 194)
            letter("ع", size: 46, x: 115, y: -100, angle: 10, color: AppPalette.accent)
            letter("A", size: 44, x: -110, y: -92, angle: -12, color: AppPalette.pink)
            letter("ب", size: 36, x: -150, y: 9, angle: 8, color: AdaptiveColor(light: 0x3D63F5, dark: 0x7B97FF))
            letter("T", size: 36, x: 145, y: -7, angle: -8, color: AppPalette.accent)
            letter("ض", size: 40, x: -105, y: 101, angle: -6, color: AppPalette.accent)
            letter("g", size: 40, x: 105, y: 97, angle: 12, color: AdaptiveColor(light: 0x3D63F5, dark: 0x7B97FF))
        }
        .frame(height: 290)
        .frame(maxWidth: .infinity)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func letter(_ text: String, size: CGFloat, x: CGFloat, y: CGFloat, angle: Double, color: AdaptiveColor) -> some View {
        Text(verbatim: text)
            .font(.system(size: size * 0.48, weight: .heavy, design: .rounded))
            .foregroundStyle(color.color)
            .frame(width: size, height: size)
            .background(Color.appSurfaceRaised, in: .rect(cornerRadius: size * 0.29))
            .overlay { RoundedRectangle(cornerRadius: size * 0.29).strokeBorder(Color.appOutline) }
            .rotationEffect(.degrees(angle))
            .offset(x: x, y: y)
    }
}

/// Active page as a gradient pill, the others as small dots.
private struct OnboardingDots: View {
    let count: Int
    let index: Int

    var body: some View {
        HStack(spacing: AppSpacing.small) {
            ForEach(0..<count, id: \.self) { position in
                Capsule()
                    .fill(position == index ? AnyShapeStyle(AppGradient.brandHorizontal) : AnyShapeStyle(Self.inactive.color))
                    .frame(width: position == index ? 24 : 8, height: 8)
            }
        }
        .animation(.snappy, value: index)
        .accessibilityHidden(true)
    }

    private static let inactive = AdaptiveColor(light: 0xC9D0E2, dark: 0x2C385A)
}

/// The soft violet light behind the top of each page.
private struct OnboardingGlow: View {
    let index: Int
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let strength = colorScheme == .dark ? 0.34 : 0.18
        GeometryReader { proxy in
            RadialGradient(
                colors: [AppPalette.brandViolet.dark.color.opacity(strength), .clear],
                center: UnitPoint(x: index == 1 ? 0.82 : 0.5, y: index == 1 ? 0.12 : 0.3),
                startRadius: 0, endRadius: proxy.size.width * 0.7
            )
        }
    }
}
