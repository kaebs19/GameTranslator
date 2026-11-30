import SwiftUI

/// Live translation while playing: the phone camera on any screen, and games on this phone.
/// Uses today's free time (30 minutes) unless subscribed.
struct LiveModesSection: View {
    let open: (HomeSheet) -> Void
    let openCamera: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.large) {
            SectionHeading(title: .translateLive, note: .translateLiveNote(Int(DailyUsage.freeSeconds / 60)))
            card(icon: "gt.live-camera", tint: .appAccent, title: .moreCamera, detail: .moreCameraDetail) {
                AppButton(.moreOpenCamera, icon: "gt.live-camera", isWide: true, action: openCamera)
                    .buttonStyle(.primary)
            }
            card(icon: "gt.phone-game", tint: .appSuccess, title: .morePhone, detail: .morePhoneDetail) {
                AppButton(.moreOpenPhone, icon: "gt.phone-game", isWide: true) { open(.live) }
                    .buttonStyle(.secondary)
            }
        }
    }

    private func card(
        icon: String, tint: Color, title: LocalizedStringResource, detail: LocalizedStringResource,
        @ViewBuilder actions: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.medium) {
            HStack(alignment: .top, spacing: AppSpacing.medium) {
                IconTile(icon: icon, tint: tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Color.appTextPrimary)
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(Color.appTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            actions()
        }
        .padding(AppSpacing.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
