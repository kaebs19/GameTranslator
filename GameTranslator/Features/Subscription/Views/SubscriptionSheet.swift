import StoreKit
import SwiftUI

/// "Game Translator Pro": unlimited live translation, weekly, monthly or yearly, with a free trial when offered.
struct SubscriptionSheet: View {
    let viewModel: SubscriptionViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var managesSubscription = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: AppSpacing.large) {
                    hero
                    benefits
                    if viewModel.isSubscribed {
                        active
                    } else {
                        plans
                        subscribeButton
                    }
                    footer
                }
                .frame(maxWidth: AppSpacing.maxContentWidth)
                .padding(.horizontal, AppSpacing.regular)
                .padding(.bottom, AppSpacing.large)
                .frame(maxWidth: .infinity)
            }
            .background { SubscriptionGlow().ignoresSafeArea() }
            .background(Color.appBackground.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(Text(.commonClose))
                }
            }
            .task { await viewModel.load() }
            .manageSubscriptionsSheet(isPresented: $managesSubscription)
        }
    }

    // MARK: Top

    private var hero: some View {
        VStack(spacing: AppSpacing.medium) {
            AppIcon("gt.pro", size: 40, filled: true)
                .foregroundStyle(.white)
                .frame(width: 84, height: 84)
                .background(AppGradient.brand, in: .rect(cornerRadius: 24))
                .shadow(color: AppPalette.brandViolet.dark.color.opacity(0.45), radius: 20, y: 10)
                .accessibilityHidden(true)
            Text(.subscriptionTitle)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Color.appTextPrimary)
                .multilineTextAlignment(.center)
            statusPill
        }
        .padding(.top, AppSpacing.small)
    }

    @ViewBuilder private var statusPill: some View {
        let (text, color): (LocalizedStringResource, Color) =
            viewModel.isSubscribed ? (.subscriptionActive, .appSuccess)
            : viewModel.hasFreeTimeLeft ? (.subscriptionFreeLeft(viewModel.freeMinutesLeft), .appAccent)
            : (.subscriptionFreeUsed(SubscriptionViewModel.freeMinutes), .appWarning)
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .padding(.horizontal, AppSpacing.regular)
            .padding(.vertical, AppSpacing.small)
            .background(color.opacity(0.12), in: .capsule)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: AppSpacing.regular) {
            benefit("infinity", .subscriptionBenefitUnlimited)
            benefit("gt.live-camera", .subscriptionBenefitModes)
            benefit("gt.ready", .subscriptionBenefitCancel)
        }
        .padding(AppSpacing.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func benefit(_ icon: String, _ text: LocalizedStringResource) -> some View {
        HStack(spacing: AppSpacing.medium) {
            AppIcon(icon, size: 18, filled: true)
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(AppGradient.brand, in: .rect(cornerRadius: 10))
                .accessibilityHidden(true)
            Text(text)
                .font(.body.weight(.medium))
                .foregroundStyle(Color.appTextPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Plans

    @ViewBuilder private var plans: some View {
        if viewModel.isUnavailable {
            Text(.subscriptionUnavailable)
                .font(.subheadline)
                .foregroundStyle(Color.appTextSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        } else if viewModel.plans.isEmpty {
            ProgressView().frame(maxWidth: .infinity, minHeight: 120)
        } else {
            VStack(spacing: AppSpacing.medium) {
                ForEach(viewModel.plans) { plan in
                    PlanCard(plan: plan, isSelected: viewModel.selectedID == plan.id) {
                        withAnimation(.snappy) { viewModel.selectedID = plan.id }
                    }
                }
            }
        }
    }

    private var subscribeButton: some View {
        VStack(spacing: AppSpacing.small) {
            Button {
                Task { if await viewModel.subscribe() { dismiss() } }
            } label: {
                HStack(spacing: AppSpacing.small) {
                    if viewModel.isWorking { ProgressView().tint(.white) }
                    Text(viewModel.selectedPlan?.trialDays == nil ? .subscriptionContinue : .subscriptionStartTrial)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .disabled(viewModel.selectedID == nil || viewModel.isWorking)
            Text(renewalNote)
                .font(.footnote)
                .foregroundStyle(Color.appTextSecondary)
                .multilineTextAlignment(.center)
            if let message {
                Text(message).font(.footnote.weight(.medium)).foregroundStyle(Color.appWarning)
            }
        }
    }

    /// With a free trial, says plainly what is charged when it ends (App Review asks for this).
    private var renewalNote: LocalizedStringResource {
        guard let plan = viewModel.selectedPlan, plan.trialDays != nil else { return .subscriptionRenewsNote }
        // Each part isolated, so an Arabic price inside an English sentence (or the reverse) keeps its order.
        let price = "\u{2068}\(plan.price)\u{2069} \u{2068}\(String(localized: plan.period.everyPeriod))\u{2069}"
        return .subscriptionTrialNote(price)
    }

    private var active: some View {
        AppButton(.subscriptionManage, icon: "gt.tab-settings", isWide: true) { managesSubscription = true }
            .buttonStyle(.secondary)
    }

    private var message: LocalizedStringResource? {
        switch viewModel.message {
        case .none: nil
        case .pending: .subscriptionPending
        case .failed: .subscriptionFailed
        case .nothingToRestore: .subscriptionNothingToRestore
        }
    }

    // MARK: Bottom

    /// Restore, terms and privacy: what App Review asks to see next to a subscription offer.
    private var footer: some View {
        VStack(spacing: AppSpacing.medium) {
            HStack(spacing: AppSpacing.regular) {
                if !viewModel.isSubscribed {
                    Button(String(localized: .subscriptionRestore)) {
                        Task { if await viewModel.restore() { dismiss() } }
                    }
                    .disabled(viewModel.isWorking)
                    dot
                }
                Link(String(localized: .subscriptionTermsLink), destination: Self.terms)
                dot
                Link(String(localized: .subscriptionPrivacyLink), destination: Self.privacy)
            }
            .font(.footnote.weight(.semibold))
            .tint(Color.appAccent)
            Text(.subscriptionTerms)
                .font(.caption)
                .foregroundStyle(Color.appTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, AppSpacing.small)
    }

    private var dot: some View {
        Text(verbatim: "·").foregroundStyle(Color.appTextSecondary)
    }

    private static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    private static let privacy = URL(string: "https://subgg.app/privacy/")!
}

/// One plan: selection mark, name, price, free trial; longer plans show their weekly cost and saving.
private struct PlanCard: View {
    let plan: SubscriptionViewModel.Plan
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: AppSpacing.medium) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? AnyShapeStyle(AppGradient.brand) : AnyShapeStyle(Color.appOutline))
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: AppSpacing.small) {
                        Text(plan.period.name)
                            .font(.headline)
                            .foregroundStyle(Color.appTextPrimary)
                        if plan.isBestValue {
                            Text(.subscriptionBestValue)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3)
                                .background(AppGradient.brandHorizontal, in: .capsule)
                        }
                    }
                    if let days = plan.trialDays {
                        Text(.subscriptionFreeTrialDays(days))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.appSuccess)
                    }
                    if let perWeek = plan.perWeek {
                        Text(.subscriptionPerWeekEquivalent(perWeek))
                            .font(.subheadline)
                            .foregroundStyle(Color.appTextSecondary)
                    }
                }
                Spacer(minLength: AppSpacing.small)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(verbatim: plan.price)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color.appTextPrimary)
                    Text(plan.period.everyPeriod)
                        .font(.caption)
                        .foregroundStyle(Color.appTextSecondary)
                    if let savings = plan.savings {
                        Text(.subscriptionSave(savings))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.appSuccess)
                    }
                }
            }
            .padding(AppSpacing.regular)
            .background(isSelected ? Color.appSurfaceRaised : Color.appSurface, in: .rect(cornerRadius: AppRadius.medium))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.medium)
                    .strokeBorder(
                        isSelected ? AnyShapeStyle(AppGradient.brand) : AnyShapeStyle(Color.appOutline),
                        lineWidth: isSelected ? 2 : 1
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SubscriptionGlow: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            RadialGradient(
                colors: [AppPalette.brandViolet.dark.color.opacity(colorScheme == .dark ? 0.38 : 0.2), .clear],
                center: UnitPoint(x: 0.5, y: 0.08), startRadius: 0, endRadius: proxy.size.width * 0.75
            )
        }
    }
}

private extension SubscriptionViewModel.Plan.Period {
    var name: LocalizedStringResource {
        switch self {
        case .week: .subscriptionWeekly
        case .year: .subscriptionYearly
        case .month, .other: .subscriptionMonthly
        }
    }

    var everyPeriod: LocalizedStringResource {
        switch self {
        case .week: .subscriptionEveryWeek
        case .year: .subscriptionEveryYear
        case .month, .other: .subscriptionEveryMonth
        }
    }
}
