import AuthenticationServices
import SwiftUI
import UIKit

struct StelyraAgentAccountView: View {
    @ObservedObject var account: AgentAccountCoordinator
    @ObservedObject var storeKit: AgentStoreKitCoordinator
    @ObservedObject var revenueCat: AgentRevenueCatCoordinator
    let openCredits: () -> Void
    let canSignOut: Bool
    let onResetLocalData: () -> Void
    let onDeleteLocalData: () -> Void

    @State private var confirmsReset = false
    @State private var confirmsDelete = false

    private var hasPendingPurchase: Bool { storeKit.hasPendingPurchase }

    var body: some View {
        NavigationStack {
            List {
                Section("Account") {
                    if account.isSignedIn {
                        LabeledContent("Credits", value: account.credits.map(String.init) ?? "—")
                        Button("Sign Out") { Task { await account.signOut() } }
                            .disabled(!canSignOut || account.isSigningOut)
                        if !canSignOut {
                            Text("Finish the current analysis or pending purchase before signing out.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        SignInWithAppleButton(.signIn) { request in
                            account.configureAppleRequest(request)
                        } onCompletion: { result in
                            Task { await account.completeAppleAuthorization(result) }
                        }
                        .signInWithAppleButtonStyle(.whiteOutline)
                        .frame(height: 46)
                    }
                }

                Section("Purchases") {
                    Button("Buy Credits") { openCredits() }
                        .disabled(!account.isSignedIn || hasPendingPurchase)
                    NavigationLink("Purchase History") {
                        AgentPurchaseHistoryView(purchases: account.purchaseHistory)
                    }
                    LabeledContent("Subscription", value: subscriptionLabel)
                    Button("Manage Subscription") { openSubscriptions() }
                    if account.isSignedIn && !revenueCat.isConfigured {
                        Text(revenueCat.lastError ?? "RevenueCat Credits purchasing is not configured.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if hasPendingPurchase {
                        Text("An Apple purchase is awaiting completion or secure delivery. New purchases are paused until it is resolved. This app cannot cancel an Apple transaction; Apple controls its final state.")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }

                Section("Account Data") {
                    Button("Reset Account", role: .destructive) { confirmsReset = true }
                        .disabled(!account.isSignedIn)
                    Button("Delete Account", role: .destructive) { confirmsDelete = true }
                        .disabled(!account.isSignedIn)
                }

                if let error = account.errorMessage ?? storeKit.lastError {
                    Section("Status") {
                        Text(error).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Account")
            .task {
                if account.isSignedIn { await account.refreshAccountData() }
            }
            .alert("Reset Account?", isPresented: $confirmsReset) {
                Button("Cancel", role: .cancel) { }
                Button("Reset", role: .destructive) { resetAccount() }
            } message: {
                Text(resetWarning)
            }
            .alert("Delete Account?", isPresented: $confirmsDelete) {
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) { deleteAccount() }
            } message: {
                Text(deleteWarning)
            }
        }
    }

    private var resetWarning: String {
        var value = "Remaining Credits will not be recoverable after reset. A new account generation, wallet and appAccountToken will be created."
        if hasPendingPurchase {
            value += " An Apple purchase is awaiting completion or secure delivery. Resetting the account cannot cancel that App Store transaction."
        }
        return value
    }

    private var deleteWarning: String {
        var value = "Remaining Credits will not be recoverable after account deletion. Your server account and local authentication will be removed."
        if hasPendingPurchase {
            value += " An Apple purchase is awaiting completion or secure delivery. Deleting the account cannot cancel that App Store transaction."
        }
        return value
    }


    private var subscriptionLabel: String {
        guard let status = account.subscriptionStatus?.status else { return "—" }
        switch status {
        case "managed_by_apple": return "Managed by Apple"
        case "active": return "Active"
        case "expired": return "Expired"
        default: return status.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    private func resetAccount() {
        Task {
            let preflight = await storeKit.prepareForAccountDestructiveAction()
            guard preflight.canProceed else { return }
            do {
                try await account.resetAccount()
                onResetLocalData()
            } catch { }
        }
    }

    private func deleteAccount() {
        Task {
            let preflight = await storeKit.prepareForAccountDestructiveAction()
            guard preflight.canProceed else { return }
            do {
                _ = try await account.deleteAccount()
                onDeleteLocalData()
            } catch { }
        }
    }

    private func openSubscriptions() {
        guard let url = URL(string: "https://apps.apple.com/account/subscriptions") else { return }
        UIApplication.shared.open(url)
    }
}


private struct AgentPurchaseHistoryView: View {
    let purchases: [AgentPurchaseRecord]

    var body: some View {
        List {
            if purchases.isEmpty {
                ContentUnavailableView(
                    "No Purchases",
                    systemImage: "creditcard",
                    description: Text("Verified credit purchases for this wallet will appear here.")
                )
            } else {
                ForEach(purchases) { purchase in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("+\(purchase.credits) Credits")
                                .font(.headline)
                            Spacer()
                            Text(purchase.status.capitalized)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(purchase.productId)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(purchase.createdAt)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle("Purchase History")
    }
}
