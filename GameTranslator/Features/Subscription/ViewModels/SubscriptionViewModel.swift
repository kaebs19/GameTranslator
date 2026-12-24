import Foundation
import Observation
import StoreKit

/// The subscription offer: weekly or monthly, restore, and what is left of today's free time.
@Observable
final class SubscriptionViewModel {
    struct Plan: Identifiable, Equatable {
        enum Period {
            case week, month, year, other

            /// How many weeks one period lasts, to compare plans by their weekly cost.
            var weeks: Decimal? {
                switch self {
                case .week: 1
                case .month: Decimal(52) / 12
                case .year: 52
                case .other: nil
                }
            }
        }

        let id: String
        let price: String
        let period: Period
        /// For longer plans: what they cost a week, to compare with the weekly one.
        var perWeek: String?
        /// How much cheaper than paying weekly, in percent.
        var savings: Int?
        /// The plan with the biggest saving.
        var isBestValue = false
        /// Free trial length when this account can still use the introductory offer.
        var trialDays: Int?
    }

    enum Message: Equatable {
        case none, pending, failed, nothingToRestore
    }

    private(set) var plans: [Plan] = []
    var selectedID: String?
    private(set) var isWorking = false
    private(set) var message = Message.none
    /// The App Store could not be reached, or the products are not set up yet.
    private(set) var isUnavailable = false

    private let store: SubscriptionStore
    private let allowance: TranslationAllowance

    init(store: SubscriptionStore, allowance: TranslationAllowance) {
        self.store = store
        self.allowance = allowance
    }

    var isSubscribed: Bool { store.isSubscribed }
    var hasFreeTimeLeft: Bool { allowance.remaining > 0 }
    var freeMinutesLeft: Int { allowance.freeMinutesLeft }
    static let freeMinutes = Int(DailyUsage.freeSeconds / 60)

    func load() async {
        #if DEBUG
        // Screenshots of the offer before the products exist: launch with -demoSubscriptionPlans.
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-demoSubscriptionPlans") || arguments.contains("-screenshotMode") {
            plans = [
                Plan(id: "w", price: "١٤٫٩٩ ر.س", period: .week),
                Plan(id: "m", price: "٣٩٫٩٩ ر.س", period: .month, perWeek: "٩٫٢٠ ر.س", savings: 38),
                Plan(id: "y", price: "٢٤٩٫٩٩ ر.س", period: .year, perWeek: "٤٫٨١ ر.س", savings: 68,
                     isBestValue: true, trialDays: 3),
            ]
            selectedID = selectedID ?? "m"
            return
        }
        #endif
        await store.loadProducts()
        plans = await Self.plans(from: store.products)
        isUnavailable = plans.isEmpty
        // Monthly starts selected: the middle choice, cheaper than weekly without a long commitment.
        if selectedID == nil { selectedID = (plans.first { $0.period == .month } ?? plans.first)?.id }
    }

    /// - Returns: true when subscribed, so the sheet can close.
    func subscribe() async -> Bool {
        guard let product = store.products.first(where: { $0.id == selectedID }), !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        message = .none
        switch await store.purchase(product) {
        case .purchased: return true
        case .pending: message = .pending
        case .failed: message = .failed
        case .cancelled: break
        }
        return false
    }

    func restore() async -> Bool {
        guard !isWorking else { return false }
        isWorking = true
        defer { isWorking = false }
        let restored = await store.restore()
        message = restored ? .none : .nothingToRestore
        return restored
    }

    var selectedPlan: Plan? { plans.first { $0.id == selectedID } }

    private static func period(_ product: Product) -> Plan.Period {
        guard let period = product.subscription?.subscriptionPeriod else { return .other }
        return self.period(period.unit, count: period.value)
    }

    /// The App Store gives a weekly plan as seven days.
    static func period(_ unit: Product.SubscriptionPeriod.Unit, count: Int) -> Plan.Period {
        switch (unit, count) {
        case (.week, 1), (.day, 7): .week
        case (.month, 1): .month
        case (.year, 1), (.month, 12): .year
        default: .other
        }
    }

    /// Longer plans show their weekly cost and saving against the weekly plan; the biggest saving is the best value.
    private static func plans(from products: [Product]) async -> [Plan] {
        let weekly = products.first { period($0) == .week }
        var plans: [Plan] = []
        for product in products {
            var plan = Plan(id: product.id, price: product.displayPrice, period: period(product))
            if let weeks = plan.period.weeks, weeks > 1 {
                let perWeek = product.price / weeks
                plan.perWeek = perWeek.formatted(product.priceFormatStyle)
                plan.savings = savings(perWeek: perWeek, weekly: weekly?.price)
            }
            plan.trialDays = await freeTrialDays(product)
            plans.append(plan)
        }
        if let best = plans.filter({ $0.savings != nil }).max(by: { $0.savings! < $1.savings! }),
           let index = plans.firstIndex(of: best) {
            plans[index].isBestValue = true
        }
        return plans
    }

    static func savings(perWeek: Decimal, weekly: Decimal?) -> Int? {
        guard let weekly, weekly > 0 else { return nil }
        let rounded = NSDecimalNumber(decimal: (1 - perWeek / weekly) * 100).intValue
        return rounded >= 5 ? rounded : nil
    }

    /// Only a free introductory offer the App Store says this account can still use.
    private static func freeTrialDays(_ product: Product) async -> Int? {
        guard let subscription = product.subscription,
              let offer = subscription.introductoryOffer, offer.paymentMode == .freeTrial,
              await subscription.isEligibleForIntroOffer else { return nil }
        let days = switch offer.period.unit {
        case .day: 1
        case .week: 7
        case .month: 30
        case .year: 365
        @unknown default: 0
        }
        let total = days * offer.period.value * max(offer.periodCount, 1)
        return total > 0 ? total : nil
    }
}
