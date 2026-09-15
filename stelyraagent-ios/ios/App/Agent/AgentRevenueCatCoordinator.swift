import Combine
import Foundation
import RevenueCat

@MainActor
final class AgentRevenueCatCoordinator: ObservableObject {
    @Published private(set) var currentOffering: Offering?
    @Published private(set) var isConfigured = false
    @Published private(set) var isLoading = false
    @Published private(set) var activeAccountID: String?
    @Published private(set) var statusMessage: String?
    @Published private(set) var lastError: String?

    private let account: AgentAccountCoordinator
    private let storeKit: AgentStoreKitCoordinator

    init(account: AgentAccountCoordinator, storeKit: AgentStoreKitCoordinator) {
        self.account = account
        self.storeKit = storeKit
    }

    var hasPublicSDKKey: Bool { Self.publicSDKKey != nil }

    /// A local marker for an Apple purchase that still needs completion or
    /// secure Runtime delivery. While this is set, the UI pauses new purchases
    /// to avoid stacking another consumable on top of an unresolved one.
    var hasPendingPurchase: Bool { storeKit.hasPendingPurchase }

    /// RevenueCat is activated only after Runtime has supplied an AstroAccount ID.
    /// No SDK call is made for a guest installation.
    func activate(accountID: String) async {
        guard !accountID.trimmed.isEmpty else {
            clearIdentity()
            return
        }
        guard account.session?.accountID == accountID else {
            lastError = AgentRevenueCatError.accountMismatch.localizedDescription
            return
        }
        guard let apiKey = Self.publicSDKKey else {
            clearIdentity()
            lastError = AgentRevenueCatError.publicKeyMissing.localizedDescription
            return
        }

        isLoading = true
        defer { isLoading = false }
        do {
            if Purchases.isConfigured {
                let purchases = Purchases.shared
                if purchases.appUserID != accountID {
                    // Keep the SDK identified; never log out into an anonymous
                    // purchasing identity. Runtime wallet attribution remains
                    // independent and is supplied by appAccountToken at purchase.
                    _ = try await purchases.logIn(accountID)
                }
                guard purchases.appUserID == accountID, !purchases.isAnonymous else {
                    throw AgentRevenueCatError.identityNotIdentified
                }
            } else {
                let configuration = Configuration.builder(withAPIKey: apiKey)
                    .with(appUserID: accountID)
                    .with(purchasesAreCompletedBy: .myApp, storeKitVersion: .storeKit2)
                    .build()
                _ = Purchases.configure(with: configuration)
            }

            activeAccountID = accountID
            isConfigured = true
            lastError = nil
            await loadCurrentOffering()
        } catch {
            clearIdentity()
            lastError = error.localizedDescription
        }
    }

    func clearIdentity() {
        // Do not call the RevenueCat SDK sign-out method: that would create a new SDK identity
        // for a guest. The next signed-in account is selected explicitly by logIn.
        activeAccountID = nil
        currentOffering = nil
        isConfigured = false
        statusMessage = nil
    }

    func loadCurrentOffering() async {
        guard isConfigured, activeAccountID == account.session?.accountID else { return }
        do {
            let offerings = try await Purchases.shared.offerings()
            guard let current = offerings.current else {
                throw AgentRevenueCatError.currentOfferingMissing
            }
            currentOffering = current
            lastError = nil
        } catch {
            currentOffering = nil
            lastError = error.localizedDescription
        }
    }

    /// This closure is passed directly to RevenueCatUI.PaywallView. The package
    /// remains dynamic; prices and available products come from the current
    /// RevenueCat offering, not from an iOS hard-coded product list.
    func purchase(package: RevenueCat.Package) async -> (userCancelled: Bool, error: Error?) {
        guard isConfigured,
              let activeAccountID,
              activeAccountID == account.session?.accountID,
              let appAccountToken = account.appAccountToken else {
            return (false, AgentRevenueCatError.accountNotReady)
        }

        statusMessage = nil
        do {
            try await account.ensureFreshSession()
            guard account.session?.accountID == activeAccountID,
                  let currentToken = account.appAccountToken,
                  currentToken == appAccountToken else {
                throw AgentRevenueCatError.accountChangedDuringPurchase
            }

            let outcome = try await storeKit.purchase(
                package: package,
                appAccountToken: currentToken
            )
            switch outcome {
            case .credited:
                statusMessage = "Credits delivered"
                await account.refreshCredits()
                return (false, nil)
            case .pending:
                statusMessage = "Purchase is pending with Apple"
                return (false, AgentRevenueCatError.purchasePending)
            case .userCancelled:
                statusMessage = nil
                return (true, nil)
            }
        } catch {
            lastError = error.localizedDescription
            return (false, error)
        }
    }

    /// Consumable Credits are not restored from RevenueCat history. This only
    /// retries verified StoreKit transactions that Runtime has not delivered.
    func reconcilePendingPurchases() async -> (success: Bool, error: Error?) {
        guard isConfigured,
              activeAccountID == account.session?.accountID else {
            return (false, AgentRevenueCatError.accountNotReady)
        }
        let delivered = await storeKit.reconcileUnfinished()
        await account.refreshCredits()
        if delivered {
            return (true, nil)
        }
        let error = AgentRevenueCatError.purchaseStillPending
        lastError = error.localizedDescription
        return (false, error)
    }

    private static var publicSDKKey: String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "REVENUECAT_PUBLIC_SDK_KEY") as? String else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("appl_"), !trimmed.contains("$("), trimmed.count > 5 else {
            return nil
        }
        return trimmed
    }
}

enum AgentRevenueCatError: Error, LocalizedError {
    case publicKeyMissing
    case accountMismatch
    case identityNotIdentified
    case currentOfferingMissing
    case accountNotReady
    case accountChangedDuringPurchase
    case purchasePending
    case purchaseStillPending

    var errorDescription: String? {
        switch self {
        case .publicKeyMissing:
            "RevenueCat public Apple SDK key is not configured locally."
        case .accountMismatch:
            "RevenueCat could not bind to the active Stelyra account."
        case .identityNotIdentified:
            "RevenueCat did not return the active identified Stelyra account."
        case .currentOfferingMissing:
            "RevenueCat has no current Credits offering."
        case .accountNotReady:
            "Sign in with Apple is required before purchasing Credits."
        case .accountChangedDuringPurchase:
            "The active account changed before the purchase could be delivered."
        case .purchasePending:
            "Apple has marked this purchase as pending. Credits will be added after secure delivery."
        case .purchaseStillPending:
            "A purchase is still waiting for secure Runtime wallet delivery."
        }
    }
}
