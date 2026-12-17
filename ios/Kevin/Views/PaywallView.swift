import SwiftUI
import StoreKit

struct PaywallView: View {
    /// Purpose of the paywall: all plans (default) or business activation
    var purpose: PaywallPurpose = .allPlans
    /// When false (trial expired), the paywall cannot be dismissed without subscribing.
    var canDismiss: Bool = true
    /// When true, shown as the final onboarding step — skip link says "Maybe later"
    var isOnboarding: Bool = false
    /// Optional plan to preselect when the paywall opens from an upgrade path.
    var preferredProductID: String? = nil
    /// Called after a purchase has been verified by the server.
    var onSubscribed: (@MainActor (CallAuthContext) async -> PaywallCompletionResult)? = nil
    /// Whether trial/grace users should see the non-purchase skip link.
    var showsTrialSkip: Bool = true
    /// Set to false when PaywallView is already embedded inside an ancestor NavigationStack.
    var embedInNavigationStack: Bool = true

    @EnvironmentObject var appState: AppState
    @ObservedObject private var subscriptionManager = SubscriptionManager.shared
    @Environment(\.dismiss) var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @StateObject private var coordinator = PaywallFlowCoordinator()
    @State private var isPromoEligible = false
    @State private var isCheckingPromo = true
    @State private var selectedProductID: String?

    private var eligibleProducts: [Product] {
        PaywallPolicy.filterEligibleProducts(subscriptionManager.products, for: purpose)
    }

    private var resolvedSelectedProductID: String? {
        PaywallPolicy.resolveSelectedProductID(
            selectedID: selectedProductID,
            preferredID: preferredProductID,
            eligibleIDs: eligibleProducts.map(\.id)
        )
    }

    /// Promotional offers are intentionally disabled. A server-side expired trial
    /// does not prove that this Apple ID is a current or former subscriber, which is
    /// required for an Apple promotional offer. The backend kill switch protects
    /// already-installed builds; this client-side guard makes the next build safe
    /// even if stale server configuration is re-enabled accidentally.
    private var canShowFoundingMemberPromo: Bool {
        false
    }

    var body: some View {
        if embedInNavigationStack {
            NavigationStack {
                paywallContent
            }
        } else {
            paywallContent
        }
    }

    private var paywallContent: some View {
        DuoSplitContainer(horizontalRatio: 0.45, verticalRatio: 0.45) { isSplit in
            if isSplit {
                ScrollView {
                    VStack(spacing: 20) {
                        headerSection
                            .padding(.top, HKSpace.sm)

                        if appState.subscriptionStatus == "expired" {
                            expiredBanner
                        }

                        if !eligibleProducts.isEmpty {
                            purchaseButton
                        }

                        secondaryPaywallActions
                        legalFootnote
                    }
                    .padding(20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 24) {
                        // Header
                        headerSection
                            .padding(.top, HKSpace.sm)

                        // Trial status banner (if expired)
                        if appState.subscriptionStatus == "expired" {
                            expiredBanner
                        }

                        // Tier cards
                        tierCardsSection

                        // CTA Button
                        if !eligibleProducts.isEmpty {
                            purchaseButton
                        }

                        secondaryPaywallActions
                        legalFootnote
                    }
                    .padding()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } secondary: { isSplit in
            if isSplit {
                ScrollView {
                    VStack(spacing: 16) {
                        tierCardsSection
                    }
                    .padding(20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.hkSurface.opacity(0.35))
            } else {
                EmptyView()
            }
        }
        .background(Color.hkWarmCanvas.ignoresSafeArea())
        .preferredColorScheme(.light)
        .navigationTitle("Hey Kevin")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if canDismiss {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "Done")) {
                        if isOnboarding {
                            appState.isOnboarded = true
                        }
                        dismiss()
                    }
                    .foregroundStyle(Color.hkInk)
                    .disabled(coordinator.isBusy)
                }
            }
        }
        .task {
            coordinator.configure(
                purpose: purpose,
                activationHandler: onSubscribed,
                onComplete: {
                    if isOnboarding {
                        appState.isOnboarded = true
                    }
                    dismiss()
                }
            )
            await loadData()
        }
        .interactiveDismissDisabled(!canDismiss || coordinator.isBusy)
    }

    // MARK: - Sections

    @ViewBuilder
    private var tierCardsSection: some View {
        if subscriptionManager.isLoading {
            ProgressView(String(localized: "Loading plans..."))
                .padding(.vertical, 40)
        } else if eligibleProducts.isEmpty {
            VStack(spacing: 12) {
                Text(String(localized: "Could not load plans."))
                    .foregroundStyle(.secondary)
                if let err = subscriptionManager.fetchError {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                Button(String(localized: "Try Again")) {
                    Task { await loadData() }
                }
            }
            .padding(.vertical, 40)
        } else {
            ForEach(eligibleProducts, id: \.id) { product in
                TierCard(
                    product: product,
                    showFoundingMemberPromo: canShowFoundingMemberPromo,
                    isSelected: resolvedSelectedProductID == product.id,
                    onSelect: { selectedProductID = product.id }
                )
            }
        }
    }

    @ViewBuilder
    private var secondaryPaywallActions: some View {
        // Skip — only during active trial/grace period
        if canDismiss && showsTrialSkip && appState.subscriptionStatus == "trial" {
            Button(isOnboarding
                   ? String(localized: "Maybe later")
                   : String(localized: "Continue without subscribing")) {
                if isOnboarding {
                    appState.isOnboarded = true
                }
                dismiss()
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .disabled(coordinator.isBusy)
        }

        // Cancel Forwarding
        cancelForwardingButton

        // Restore Purchases
        Button {
            Task {
                await coordinator.restorePurchases()
            }
        } label: {
            if coordinator.isRestoring {
                ProgressView().scaleEffect(0.8)
            } else {
                Text(String(localized: "Restore Purchases"))
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .disabled(coordinator.isBusy)

        if let msg = coordinator.restoreMessage {
            Text(msg)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }

        if let error = coordinator.purchaseError {
            Text(error)
                .font(.caption)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
        }
    }

    private var legalFootnote: some View {
        VStack(spacing: 6) {
            Text("All plans are auto-renewing monthly subscriptions. Eligible new subscribers may receive a 2-week free trial, and are not charged until it ends. Payment is charged to your Apple ID at the end of the free trial (or at confirmation of purchase if no trial applies). Subscriptions automatically renew unless cancelled at least 24 hours before the end of the current period. Manage or cancel in Settings > Apple ID > Subscriptions.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)

            HStack(spacing: 16) {
                Link("Privacy Policy", destination: URL(string: "https://heykevin.one/privacy")!)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Link("Terms of Use", destination: URL(string: "https://heykevin.one/terms")!)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal)
    }

    private var headerSection: some View {
        VStack(spacing: HKSpace.md) {
            KevinMark(size: 64)
                .padding(.bottom, 4)

            if canShowFoundingMemberPromo {
                HStack(spacing: 6) {
                    HKStatusDot(color: .hkOrange)
                    Text(String(localized: "Founding member · limited"))
                        .font(.system(size: 11, weight: .bold))
                        .tracking(0.5)
                        .textCase(.uppercase)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.hkOrange.opacity(0.10), in: Capsule())
                .foregroundStyle(.hkOrange)
            }

            Text(isOnboarding ? String(localized: "Pick the plan\nthat fits.") : String(localized: "Stop missing\nreal leads."))
                .font(.system(size: 30, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(Color.hkInk)
                .multilineTextAlignment(.center)
                .lineSpacing(1)

            Text(isOnboarding
                 ? String(localized: "14-day free trial. You will not be charged until the trial ends. Cancel anytime.")
                 : String(localized: "Cancel anytime, no questions asked."))
                .font(.system(size: 14))
                .foregroundStyle(Color.hkInkSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .padding(.horizontal, HKSpace.sm)
        }
    }

    private var expiredBanner: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color.hkOrange)
            Text("Your trial has expired. Subscribe to restore AI screening.")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.hkInk)
        }
        .padding()
        .background(Color.hkOrange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var promoBadge: some View {
        HStack {
            Image(systemName: "tag.fill")
                .foregroundStyle(Color.hkGreen)
            VStack(alignment: .leading, spacing: 2) {
                Text("Founding Member Offer")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.hkInk)
                Text("75% off for 3 months — first 1,000 users only")
                    .font(.caption)
                    .foregroundStyle(Color.hkInkSecondary)
            }
            Spacer()
        }
        .padding()
        .background(Color.hkSageTint)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var purchaseButton: some View {
        Button {
            guard let productID = resolvedSelectedProductID else { return }
            guard let product = eligibleProducts.first(where: { $0.id == productID }) else { return }
            let offerID = canShowFoundingMemberPromo ? promoOfferID(for: product.id) : nil
            Task {
                await coordinator.purchase(product: product, offerID: offerID)
            }
        } label: {
            if coordinator.isPurchasing {
                ProgressView().tint(.white)
            } else {
                let product = eligibleProducts.first(where: { $0.id == (resolvedSelectedProductID ?? "") })
                Text(purchaseButtonTitle(for: product))
            }
        }
        .buttonStyle(HKDarkPrimaryButtonStyle())
        .disabled(coordinator.isBusy || eligibleProducts.isEmpty)
    }

    private func purchaseButtonTitle(for product: Product?) -> String {
        guard let product else { return String(localized: "Subscribe") }
        let price = product.displayPrice

        // Expired/cancelled user eligible for founding-member promo: apply the
        // 75%-off-for-3-months promotional offer at purchase time.
        if canShowFoundingMemberPromo {
            let discounted = (product.price / 4).rounded(toPlaces: 2)
            let discountedStr = discounted.formatted(product.priceFormatStyle)
            return String(
                format: String(localized: "Subscribe — %1$@/mo for 3 months, then %2$@/mo"),
                discountedStr, price
            )
        }

        // Trial / new users: Apple's configured introductory offer (2-week free
        // trial) is presented by StoreKit at purchase confirmation.
        if appState.subscriptionStatus == "trial" || appState.subscriptionStatus.isEmpty || isOnboarding {
            return String(
                format: String(localized: "Try Free for 2 Weeks — then %@/mo"),
                price
            )
        }

        return String(format: String(localized: "Subscribe — %@/mo"), price)
    }

    @ViewBuilder
    private var cancelForwardingButton: some View {
        let country = ForwardingCountry.resolve(
            serviceBinding: appState.serviceBinding,
            accountCountry: appState.countryCode,
            assignedNumber: appState.kevinNumber,
            hasAssignedNumber: !appState.kevinNumber.isEmpty
        )
        let codes = ForwardingDialCodes.codes(
            countryCode: country,
            instructions: nil,
            number: appState.kevinNumber,
            isVerizon: appState.isVerizonCarrier
        )
        if let codes, let url = ForwardingDialCodes.telURL(codes.deactivate) {
            Button {
                UIApplication.shared.open(url)
            } label: {
                HStack {
                    Image(systemName: "phone.slash")
                        .foregroundStyle(Color.hkRed)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "Cancel Forwarding"))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.hkRed)
                        Text(String(localized: "Stop routing calls through Kevin"))
                            .font(.caption)
                            .foregroundStyle(Color.hkInkSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(Color.hkInkMuted)
                        .font(.caption)
                }
                .padding()
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.hkDivider, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Helpers

    private func promoOfferID(for productID: String) -> String {
        switch productID {
        case "com.kevin.callscreen.personal.monthly":    return "founding_member_75off_personal"
        case "com.kevin.callscreen.business.monthly":   return "founding_member_75off_business"
        case "com.kevin.callscreen.businesspro.monthly": return "founding_member_75off"
        default: return "founding_member_75off"
        }
    }

    // MARK: - Load Data

    private func loadData() async {
        await subscriptionManager.fetchProducts()
        selectedProductID = PaywallPolicy.resolveSelectedProductID(
            selectedID: selectedProductID,
            preferredID: preferredProductID,
            eligibleIDs: eligibleProducts.map(\.id)
        )

        // Promotional offers remain fail-closed until eligibility comes from
        // verified Apple subscription history rather than server trial state.
        isPromoEligible = false
        isCheckingPromo = false
    }
}

// MARK: - Tier Card

private struct TierCard: View {
    let product: Product
    let showFoundingMemberPromo: Bool
    let isSelected: Bool
    let onSelect: () -> Void

    private var tierName: String {
        switch product.id {
        case "com.kevin.callscreen.personal.monthly":    return String(localized: "Personal")
        case "com.kevin.callscreen.business.monthly":    return String(localized: "Business")
        case "com.kevin.callscreen.businesspro.monthly": return String(localized: "Business Pro")
        default: return product.displayName
        }
    }

    private var tierTagline: String {
        switch product.id {
        case "com.kevin.callscreen.personal.monthly":    return String(localized: "For your personal line")
        case "com.kevin.callscreen.business.monthly":    return String(localized: "A full AI receptionist")
        case "com.kevin.callscreen.businesspro.monthly": return String(localized: "Connects to Jobber and Google Calendar")
        default: return ""
        }
    }

    private var tierFeatures: [String] {
        switch product.id {
        case "com.kevin.callscreen.personal.monthly":
            return [
                String(localized: "Screen unknown callers, contacts ring through"),
                String(localized: "Live transcripts and call summaries"),
                String(localized: "Text replies in one tap"),
            ]
        case "com.kevin.callscreen.business.monthly":
            return [
                String(localized: "Everything in Personal"),
                String(localized: "Smart intake questions for every call"),
                String(localized: "Business hours and after-hours mode"),
                String(localized: "Knowledge base for pricing and FAQs"),
            ]
        case "com.kevin.callscreen.businesspro.monthly":
            return [
                String(localized: "Everything in Business"),
                String(localized: "Jobber + Google Calendar integration"),
                String(localized: "AI call tags and filters in Recents"),
            ]
        default:
            return []
        }
    }

    private var isRecommended: Bool {
        product.id == "com.kevin.callscreen.business.monthly"
    }

    private var promoPrice: String {
        let price = product.price
        let discounted = (price / 4).rounded(toPlaces: 2)
        return discounted.formatted(product.priceFormatStyle)
    }

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: HKSpace.md) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tierName)
                            .font(.system(size: 17, weight: .bold))
                            .tracking(-0.3)
                            .foregroundStyle(Color.hkInk)
                        Text(tierTagline)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.hkInkSecondary)
                    }
                    Spacer(minLength: HKSpace.md)
                    priceColumn
                }

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(tierFeatures, id: \.self) { feature in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(isSelected ? Color.hkGreen : Color.hkInkMuted)
                                .frame(width: 14, alignment: .leading)
                                .padding(.top, 3)
                            Text(feature)
                                .font(.system(size: 13))
                                .foregroundStyle(Color.hkInk)
                                .lineSpacing(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(HKSpace.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isSelected ? Color.hkInk : Color.hkDivider, lineWidth: isSelected ? 2 : 1)
            )
            .shadow(color: Color.black.opacity(isSelected ? 0.06 : 0.02), radius: isSelected ? 10 : 4, x: 0, y: 3)
            .overlay(alignment: .topTrailing) {
                if isRecommended {
                    Text(String(localized: "Most popular").uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.hkGreen))
                        .offset(x: -16, y: -10)
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var priceColumn: some View {
        VStack(alignment: .trailing, spacing: 1) {
            if showFoundingMemberPromo {
                Text(product.displayPrice)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tertiary)
                    .strikethrough()
                Text(promoPrice)
                    .font(.system(size: 22, weight: .bold))
                    .tracking(-0.4)
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                Text(String(localized: "per mo, first 3 mo"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            } else {
                Text(product.displayPrice)
                    .font(.system(size: 22, weight: .bold))
                    .tracking(-0.4)
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                Text(String(localized: "per month"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Decimal rounding helper

private extension Decimal {
    func rounded(toPlaces places: Int) -> Decimal {
        var result = Decimal()
        var copy = self
        NSDecimalRound(&result, &copy, places, .plain)
        return result
    }
}
