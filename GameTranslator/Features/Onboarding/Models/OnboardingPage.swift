import Foundation

struct OnboardingPage: Identifiable {
    let id: String
    let icon: String
    let title: LocalizedStringResource
    let points: [LocalizedStringResource]

    static let all = [
        OnboardingPage(
            id: "how", icon: "tv.and.mediabox", title: .onboardingHowTitle,
            points: [.onboardingHowPoint1, .onboardingHowPoint2, .onboardingHowPoint3]
        ),
        OnboardingPage(
            id: "privacy", icon: "lock.shield", title: .onboardingPrivacyTitle,
            points: [.onboardingPrivacyPoint1, .onboardingPrivacyPoint2, .onboardingPrivacyPoint3]
        )
    ]
}
