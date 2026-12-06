import Foundation
import Observation
#if !DIRECT_DISTRIBUTION
import StoreKit
#endif

public struct StoreKitProductInfo: Identifiable, Equatable, Sendable {
    public let id: String
    public let displayName: String
    public let displayPrice: String
    public let description: String

    public init(id: String, displayName: String, displayPrice: String, description: String) {
        self.id = id
        self.displayName = displayName
        self.displayPrice = displayPrice
        self.description = description
    }
}

/// Mac App Store StoreKit 2 billing manager (`#if !DIRECT_DISTRIBUTION`).
/// Keeps `Summon` (Mac App Store) 100% compliant with Apple Guideline 3.1.3(b): native IAP purchase,
/// `Transaction.updates` listener, and JWS verification directly with `api.getsummon.app/v1/billing/apple/verify`.
/// In `SummonDirect`, exposes a clean no-op facade directing billing to `https://account.getsummon.app/billing`.
@MainActor
@Observable
public final class StoreKitBillingManager {
    public static let proLifetimeProductId = "com.summon.pro.lifetime"
    public static let proMonthlyProductId = "com.summon.pro.monthly"
    public static let proAnnualProductId = "com.summon.pro.annual"
    public static let allProductIds: [String] = [proLifetimeProductId, proAnnualProductId, proMonthlyProductId]

    public static var isMacAppStoreEdition: Bool {
        #if DIRECT_DISTRIBUTION
        return false
        #else
        return true
        #endif
    }

    public private(set) var products: [StoreKitProductInfo] = []
    public private(set) var isPurchasing: Bool = false
    public private(set) var lastErrorMessage: String?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored public var onVerifiedTransactionJWS: (@Sendable (String) async throws -> Void)?

    #if !DIRECT_DISTRIBUTION
    @ObservationIgnored private var rawProductsById: [String: Product] = [:]
    #endif

    public init() {}

    deinit {
        updatesTask?.cancel()
    }

    public func startObservingTransactions() {
        #if !DIRECT_DISTRIBUTION
        guard updatesTask == nil else { return }
        updatesTask = Task.detached(priority: .utility) { [weak self] in
            for await verificationResult in Transaction.updates {
                guard let self else { return }
                await self.handleVerificationResult(verificationResult)
            }
        }
        #endif
    }

    public func loadProducts() async {
        #if !DIRECT_DISTRIBUTION
        do {
            let fetched = try await Product.products(for: Self.allProductIds)
            var byId: [String: Product] = [:]
            var infos: [StoreKitProductInfo] = []
            for p in fetched {
                byId[p.id] = p
                infos.append(StoreKitProductInfo(
                    id: p.id,
                    displayName: p.displayName,
                    displayPrice: p.displayPrice,
                    description: p.description
                ))
            }
            self.rawProductsById = byId
            self.products = infos.sorted { $0.id < $1.id }
            self.lastErrorMessage = nil
        } catch {
            self.lastErrorMessage = error.localizedDescription
        }
        #endif
    }

    public func purchase(productId: String, appAccountToken: UUID?) async -> Bool {
        #if !DIRECT_DISTRIBUTION
        isPurchasing = true
        lastErrorMessage = nil
        defer { isPurchasing = false }

        if rawProductsById[productId] == nil {
            await loadProducts()
        }
        guard let product = rawProductsById[productId] else {
            lastErrorMessage = "This App Store product is not available yet in App Store Connect."
            return false
        }

        do {
            var options: Set<Product.PurchaseOption> = []
            if let token = appAccountToken {
                options.insert(.appAccountToken(token))
            }
            let result = try await product.purchase(options: options)
            switch result {
            case .success(let verification):
                return await handleVerificationResult(verification)
            case .userCancelled:
                return false
            case .pending:
                lastErrorMessage = "Purchase is pending approval."
                return false
            @unknown default:
                return false
            }
        } catch {
            lastErrorMessage = error.localizedDescription
            return false
        }
        #else
        return false
        #endif
    }

    public func restorePurchases() async -> Bool {
        #if !DIRECT_DISTRIBUTION
        isPurchasing = true
        lastErrorMessage = nil
        defer { isPurchasing = false }

        do {
            try await AppStore.sync()
            var verifiedAny = false
            for await entitlement in Transaction.currentEntitlements {
                if await handleVerificationResult(entitlement) {
                    verifiedAny = true
                }
            }
            return verifiedAny
        } catch {
            lastErrorMessage = error.localizedDescription
            return false
        }
        #else
        return false
        #endif
    }

    /// Re-verifies any locally active StoreKit 2 entitlements with the backend right after sign-in
    /// (covers users who purchased Pro before signing in or switching Macs).
    public func syncUnfinishedTransactionsIfNeeded() async {
        #if !DIRECT_DISTRIBUTION
        for await result in Transaction.currentEntitlements {
            _ = await handleVerificationResult(result)
        }
        #endif
    }

    #if !DIRECT_DISTRIBUTION
    @discardableResult
    private func handleVerificationResult(_ result: VerificationResult<Transaction>) async -> Bool {
        switch result {
        case .unverified(_, let error):
            self.lastErrorMessage = "Could not verify App Store receipt: \(error.localizedDescription)"
            return false
        case .verified(let transaction):
            let jws = result.jwsRepresentation
            if let handler = onVerifiedTransactionJWS {
                do {
                    try await handler(jws)
                } catch {
                    self.lastErrorMessage = error.localizedDescription
                    return false
                }
            }
            await transaction.finish()
            self.lastErrorMessage = nil
            return true
        }
    }
    #endif
}
