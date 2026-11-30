import Foundation
import Observation
import StoreKit

/// The weekly, monthly and yearly subscriptions (one App Store group, shared by the iPhone and Mac apps).
@Observable
final class SubscriptionStore {
    enum Outcome: Equatable {
        case purchased, pending, cancelled, failed
    }

    /// Created in App Store Connect under one subscription group; see Docs/SUBSCRIPTIONS.md.
    static let productIDs = [
        "com.gametranslator.pro.weekly", "com.gametranslator.pro.monthly", "com.gametranslator.pro.yearly",
    ]

    /// Cheapest first.
    private(set) var products: [Product] = []
    private(set) var isSubscribed = false
    private(set) var isLoading = false
    /// Told whenever the subscription starts or ends.
    @ObservationIgnored var onChange: ((Bool) -> Void)?
    @ObservationIgnored private var updates: Task<Void, Never>?

    /// Listens for renewals, refunds and purchases made elsewhere (another device, Ask to Buy).
    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task {
            await loadProducts()
            await refresh()
        }
    }

    func loadProducts() async {
        guard products.isEmpty, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        let loaded = (try? await Product.products(for: Self.productIDs)) ?? []
        products = loaded.sorted { $0.price < $1.price }
    }

    func refresh() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if Self.productIDs.contains(transaction.productID), transaction.revocationDate == nil { active = true }
        }
        if active != isSubscribed { isSubscribed = active }
        onChange?(active)
    }

    func purchase(_ product: Product) async -> Outcome {
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
                return .purchased
            case .success(.unverified):
                return .failed
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    /// "Restore purchases": asks the App Store for this account's subscriptions.
    func restore() async -> Bool {
        try? await AppStore.sync()
        await refresh()
        return isSubscribed
    }
}
