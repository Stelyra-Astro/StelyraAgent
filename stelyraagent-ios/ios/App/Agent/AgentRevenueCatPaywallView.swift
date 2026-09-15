import RevenueCat
import SwiftUI

/// The paywall shell belongs to Stelyra Agent so it can follow the product's
/// visual language. RevenueCat still supplies the current offering, packages,
/// localized product text and prices, while the coordinator owns delivery to
/// the Runtime Credits wallet.
struct AgentRevenueCatPaywallView: View {
    @ObservedObject var revenueCat: AgentRevenueCatCoordinator

    @State private var purchasingPackageID: String?

    var body: some View {
        Group {
            if let offering = revenueCat.currentOffering {
                loadedPaywall(offering: offering)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("agent.paywall.loaded")
            } else if revenueCat.isLoading {
                ProgressView("Loading Credits…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityIdentifier("agent.paywall.loading")
            } else {
                ContentUnavailableView(
                    "Credits unavailable",
                    systemImage: "creditcard.trianglebadge.exclamationmark",
                    description: Text(revenueCat.lastError ?? "The Credits offering is not available right now.")
                )
                .accessibilityIdentifier("agent.paywall.unavailable")
            }
        }
        .navigationTitle("Credits")
        .task {
            await revenueCat.loadCurrentOffering()
        }
    }

    private func loadedPaywall(offering: Offering) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [AppTheme.violet, AppTheme.blue],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(systemName: "sparkles")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Keep the context")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(AppTheme.text)
                    Text("Credits for grounded astrology conversations")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                paywallBenefit("Charts are calculated locally on this iPhone", symbol: "circle.hexagongrid")
                paywallBenefit("Follow-up questions keep the conversation context", symbol: "arrow.triangle.2.circlepath")
                paywallBenefit("A Credit is committed only after a usable result is saved", symbol: "checkmark.shield")
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Choose a Credit pack")
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)

                ForEach(offering.availablePackages) { package in
                    packageButton(package)
                }
            }

            if revenueCat.hasPendingPurchase {
                Label(
                    "An Apple purchase is awaiting completion or secure delivery. New purchases are paused until it is resolved.",
                    systemImage: "clock.badge.exclamationmark"
                )
                .font(.footnote)
                .foregroundStyle(AppTheme.amber)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("agent.paywall.pending-notice")
            }

            if let statusMessage = revenueCat.statusMessage {
                Label(statusMessage, systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(AppTheme.mint)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let lastError = revenueCat.lastError {
                Label(lastError, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.coral)
                    .fixedSize(horizontal: false, vertical: true)
            }

            StelyraAgentLegalLinksView(compact: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(
            LinearGradient(
                colors: [AppTheme.panelRaised.opacity(0.98), AppTheme.panel.opacity(0.94)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AppTheme.line, lineWidth: 1)
        )
    }

    private func paywallBenefit(_ title: String, symbol: String) -> some View {
        Label {
            Text(title)
                .font(.footnote)
                .foregroundStyle(AppTheme.text)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.violet)
                .frame(width: 18)
        }
    }

    private func packageButton(_ package: RevenueCat.Package) -> some View {
        let isPurchasing = purchasingPackageID == package.identifier
        let title = package.storeProduct.localizedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let description = package.storeProduct.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)

        return Button {
            guard purchasingPackageID == nil else { return }
            purchasingPackageID = package.identifier
            Task {
                _ = await revenueCat.purchase(package: package)
                purchasingPackageID = nil
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title.isEmpty ? package.identifier : title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.text)
                        .lineLimit(1)
                    if !description.isEmpty {
                        Text(description)
                            .font(.caption)
                            .foregroundStyle(AppTheme.muted)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 8)

                if isPurchasing {
                    ProgressView()
                        .controlSize(.small)
                        .tint(AppTheme.violet)
                } else {
                    HStack(spacing: 7) {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(package.localizedPriceString)
                                .font(.headline.weight(.bold))
                                .foregroundStyle(AppTheme.violet)
                            Text("Buy")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppTheme.muted)
                        }
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(AppTheme.violet)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .padding(.horizontal, 14)
            .background(AppTheme.panelRaised.opacity(0.72), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isPurchasing ? AppTheme.violet : AppTheme.line, lineWidth: isPurchasing ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(purchasingPackageID != nil || revenueCat.hasPendingPurchase)
        .accessibilityIdentifier("agent.paywall.package")
        .accessibilityLabel(title.isEmpty ? package.identifier : title)
        .accessibilityValue(package.localizedPriceString)
    }
}
