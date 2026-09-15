import Foundation
import RevenueCat
import StoreKit

struct AgentStoreKitDestructiveActionPreflight: Equatable, Sendable {
    let unresolvedVerifiedTransactionIDs: [UInt64]

    var canProceed: Bool { unresolvedVerifiedTransactionIDs.isEmpty }
}

@MainActor
final class AgentStoreKitCoordinator: ObservableObject {
    typealias ReconcileHandler = @MainActor @Sendable (Transaction, String) async throws -> Bool

    enum PurchaseOutcome: Sendable {
        case credited
        case pending
        case userCancelled
    }

    @Published private(set) var pendingProductIDs: Set<String>
    @Published private(set) var lastError: String?

    private let reconcileHandler: ReconcileHandler
    private let defaults: UserDefaults
    private let pendingKey = "stelyraagent.storekit.pending-products.v1"

    init(defaults: UserDefaults = .standard, reconcile: @escaping ReconcileHandler) {
        self.defaults = defaults
        self.reconcileHandler = reconcile
        self.pendingProductIDs = Set(defaults.stringArray(forKey: pendingKey) ?? [])
    }

    var hasPendingPurchase: Bool { !pendingProductIDs.isEmpty }

    /// RevenueCat owns the StoreKit transaction listener. This coordinator is the
    /// single app-owned bridge used by RevenueCat's `.myApp` completion mode:
    /// StoreKit 2 purchase -> RevenueCat recordPurchase -> Runtime JWS reconcile
    /// -> finish only after the Runtime confirms wallet delivery.
    func purchase(package: RevenueCat.Package, appAccountToken: UUID) async throws -> PurchaseOutcome {
        guard Purchases.isConfigured else { throw StoreError.revenueCatNotConfigured }

        let productID = package.storeProduct.productIdentifier
        let products = try await Product.products(for: [productID])
        guard let product = products.first else {
            throw StoreError.productUnavailable(productID)
        }

        let result = try await product.purchase(options: [.appAccountToken(appAccountToken)])
        switch result {
        case let .success(verification):
            switch verification {
            case let .verified(transaction):
                // RevenueCat is the catalog/purchase SDK, but Runtime remains the
                // financial authority. In observer mode record the same verified
                // StoreKit result without allowing RevenueCat to finish it.
                do {
                    _ = try await Purchases.shared.recordPurchase(result)
                } catch {
                    // Runtime reconciliation below still uses Apple's verified JWS.
                    // RevenueCat's own transaction listener can retry its telemetry.
                }
                guard await reconcileAndFinishIfDelivered(
                    transaction,
                    jwsRepresentation: verification.jwsRepresentation
                ) else {
                    throw StoreError.runtimeDidNotCredit
                }
                return .credited
            case let .unverified(transaction, error):
                lastError = "Unverified StoreKit transaction \(transaction.id): \(error.localizedDescription)"
                throw StoreError.unverifiedTransaction(transaction.id)
            }
        case .pending:
            markPending(productID)
            return .pending
        case .userCancelled:
            return .userCancelled
        @unknown default:
            throw StoreError.purchaseUnavailable(productID)
        }
    }

    @discardableResult
    func reconcileUnfinished() async -> Bool {
        var allDelivered = true
        for await verification in Transaction.unfinished {
            if !(await handle(verification)) { allDelivered = false }
        }
        return allDelivered
    }

    func prepareForAccountDestructiveAction() async -> AgentStoreKitDestructiveActionPreflight {
        var unresolved: [UInt64] = []
        for await verification in Transaction.unfinished {
            switch verification {
            case let .verified(transaction):
                let delivered = await reconcileAndFinishIfDelivered(
                    transaction,
                    jwsRepresentation: verification.jwsRepresentation
                )
                if !delivered { unresolved.append(transaction.id) }
            case let .unverified(transaction, error):
                lastError = "Unverified StoreKit transaction \(transaction.id): \(error.localizedDescription)"
                unresolved.append(transaction.id)
            }
        }
        if !unresolved.isEmpty {
            lastError = "A verified App Store purchase has not been delivered to the current wallet yet. Reconnect and reconcile purchases before resetting or deleting this account."
        }
        return AgentStoreKitDestructiveActionPreflight(
            unresolvedVerifiedTransactionIDs: unresolved
        )
    }

    private func handle(_ verification: StoreKit.VerificationResult<Transaction>) async -> Bool {
        switch verification {
        case let .verified(transaction):
            return await reconcileAndFinishIfDelivered(transaction, jwsRepresentation: verification.jwsRepresentation)
        case let .unverified(transaction, error):
            lastError = "Unverified StoreKit transaction \(transaction.id): \(error.localizedDescription)"
            return false
        }
    }

    @discardableResult
    private func reconcileAndFinishIfDelivered(_ transaction: Transaction, jwsRepresentation: String) async -> Bool {
        do {
            // Apple recommends sending VerificationResult.jwsRepresentation to the server.
            // Server acknowledgement is the delivery boundary: never finish before this returns true.
            if try await reconcileHandler(transaction, jwsRepresentation) {
                clearPending(transaction.productID)
                await transaction.finish()
                return true
            }
            return false
        } catch {
            lastError = error.localizedDescription
            // Leave the verified transaction unfinished; app launch/updates will retry.
            return false
        }
    }

    private func markPending(_ productID: String) {
        pendingProductIDs.insert(productID)
        persistPending()
    }

    private func clearPending(_ productID: String) {
        pendingProductIDs.remove(productID)
        persistPending()
    }

    private func persistPending() {
        defaults.set(Array(pendingProductIDs).sorted(), forKey: pendingKey)
    }
}

extension AgentStoreKitCoordinator {
    enum StoreError: Error, LocalizedError {
        case productUnavailable(String)
        case purchaseUnavailable(String)
        case revenueCatNotConfigured
        case runtimeDidNotCredit
        case unverifiedTransaction(UInt64)

        var errorDescription: String? {
            switch self {
            case let .productUnavailable(productID): "The App Store product \(productID) is unavailable."
            case let .purchaseUnavailable(productID): "The App Store purchase for \(productID) could not be completed."
            case .revenueCatNotConfigured: "Credits purchasing is not configured until an identified Stelyra account is active."
            case .runtimeDidNotCredit: "The purchase is still waiting for secure Runtime wallet delivery."
            case let .unverifiedTransaction(transactionID): "The App Store transaction \(transactionID) could not be verified."
            }
        }
    }
}
