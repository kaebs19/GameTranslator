import Foundation
import Observation
import StoreKit

/// The subscription offer: weekly or monthly, restore, and what is left of today's free time.
@Observable
final class SubscriptionViewModel {
    struct Plan: Identifiable, Equatable {
        enum Period { case week, month, other }
        let id: String
        let price: String
        let period: Period
        /// For the monthly plan: what it costs a week, to compare with the weekly one.
        var perWeek: String?
        /// For the monthly plan: how much cheaper it is than paying weekly, in percent.
        var savings: Int?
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
            ]
            selectedID = selectedID ?? "m"
            return
        }
        #endif
        await store.loadProducts()
        plans = Self.plans(from: store.products)
        isUnavailable = plans.isEmpty
        // Monthly is the better deal, so it starts selected.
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
        switch product.subscription?.subscriptionPeriod.unit {
        case .week: .week
        case .month: .month
        default: .other
        }
    }

    /// The monthly plan shows its weekly cost and saving against the weekly plan.
    private static func plans(from products: [Product]) -> [Plan] {
        let weekly = products.first { period($0) == .week }
        return products.map { product in
            var plan = Plan(id: product.id, price: product.displayPrice, period: period(product))
            if plan.period == .month {
                let perWeek = product.price * 12 / 52
                plan.perWeek = perWeek.formatted(product.priceFormatStyle)
                if let weekly, weekly.price > 0 {
                    let saving = (1 - perWeek / weekly.price) * 100
                    let rounded = NSDecimalNumber(decimal: saving).intValue
                    if rounded >= 5 { plan.savings = rounded }
                }
            }
            return plan
        }
    }
}
