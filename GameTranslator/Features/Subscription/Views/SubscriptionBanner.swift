import SwiftUI

/// Pro at a glance, on Home and in Settings: today's free time with a bar and a Subscribe button,
/// or that the subscription is on. Tapping opens the offer.
struct SubscriptionBanner: View {
    let allowance: TranslationAllowance
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: AppSpacing.medium) {
                AppIcon("gt.pro", size: 22, filled: true)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(AppGradient.brand, in: .rect(cornerRadius: 13))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(.subscriptionTitle)
                        .font(.headline)
                        .foregroundStyle(Color.appTextPrimary)
                    if allowance.isSubscribed {
                        Text(.subscriptionBannerActive)
                            .font(.subheadline)
                            .foregroundStyle(Color.appSuccess)
                    } else {
                        Text(allowance.hasTime
                             ? .subscriptionBannerFree(allowance.freeMinutesLeft, Self.freeMinutes)
                             : .subscriptionBannerUsed)
                            .font(.subheadline)
                            .foregroundStyle(allowance.hasTime ? Color.appTextSecondary : Color.appWarning)
                            .fixedSize(horizontal: false, vertical: true)
                        ProgressView(value: allowance.remaining, total: DailyUsage.freeSeconds)
                            .tint(allowance.hasTime ? Color.appAccent : Color.appWarning)
                    }
                }
                Spacer(minLength: 0)
                if allowance.isSubscribed {
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.appTextSecondary)
                } else {
                    Text(.subscriptionSubscribe)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, AppSpacing.regular)
                        .padding(.vertical, AppSpacing.small)
                        .background(AppGradient.action, in: .capsule)
                }
            }
            .padding(AppSpacing.regular)
            .background(Color.appSurface, in: .rect(cornerRadius: AppRadius.medium))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.medium)
                    .strokeBorder(AppGradient.brand.opacity(0.7), lineWidth: 1.5)
            }
        }
        .buttonStyle(.plain)
    }

    private static let freeMinutes = Int(DailyUsage.freeSeconds / 60)
}
