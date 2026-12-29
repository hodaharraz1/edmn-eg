import AzmnCore
import AzmnSessionKit
import SwiftUI

/// A cart line issue is a code from the server; each one has its own sentence.
func issueKey(_ name: String) -> LocalizedStringKey {
    switch name {
    case "INSUFFICIENT_STOCK": return "issueInsufficientStock"
    case "PRICE_CHANGED": return "issuePriceChanged"
    case "SELLER_UNAVAILABLE": return "issueSellerUnavailable"
    case "NO_SHIPPING": return "shippingFee"
    default: return "errorUnknown"
    }
}

/// The cart tab. One card per store, exactly as the server groups it, with that store's own shipping and total; then the
/// coupon box and the cart total. Every change is a round trip, so the numbers here are the numbers checkout will charge.
struct CartView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    @State private var coupon = ""
    @State private var confirmingClear = false
    /// The line whose delete button was tapped, waiting for the buyer to confirm (Flutter's `remove-<variantId>`).
    @State private var removing: CartLineData?
    /// CART-WISHLIST-02: the line being moved to the wishlist, and what the move said when it finished.
    @State private var movingId: UUID?
    @State private var moveNotice: LocalizedStringKey?

    /// CART-TOP-01: the cart and the wishlist share one page, switched by the two tabs under the title.
    @State private var showWishlist = false

    private var store: CartStore { model.cart }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                header
                segments
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.top, AzmnSpacing.xs)
            if showWishlist {
                WishlistView(model: model, router: router, embedded: true)
            } else {
                cartBody
            }
        }
        .background(AzmnColors.background)
    }

    private var segments: some View {
        HStack(spacing: 0) {
            segment(glyph: AzmnIcons.cartRounded, title: cartSegmentTitle, selected: !showWishlist) { showWishlist = false }
            segment(glyph: AzmnIcons.favoriteRounded, title: Text("wishlistTitle"), selected: showWishlist) { showWishlist = true }
        }
        .padding(4)
        .background(AzmnColors.primaryLight)
        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
    }

    private var cartSegmentTitle: Text {
        if let count = store.cart?.itemCount, count > 0 {
            return Text("cartTitle") + Text(verbatim: " (\(count))")
        }
        return Text("cartTitle")
    }

    private func segment(glyph: UInt32, title: Text, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: AzmnSpacing.xxs) {
                AzmnIcons.glyph(glyph, size: 20)
                title.font(AzmnCairo.subheadline(.bold))
            }
            .foregroundStyle(selected ? AzmnColors.primary : AzmnColors.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(
                RoundedRectangle(cornerRadius: AzmnRadii.card - 4)
                    .fill(selected ? AzmnColors.surface : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var cartBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                if let cart = store.cart {
                    if let moveNotice {
                        AzmnNotice(key: moveNotice, tone: .info)
                    }
                    if !cart.groups.isEmpty { clearRow }
                    if cart.hasIssues { issuesCard }
                    ForEach(cart.groups) { group in
                        groupCard(group)
                    }
                    couponBox(cart)
                    totals(cart)
                } else if store.loading {
                    AzmnSpinner().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                } else if let code = store.errorCode {
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(code), actionKey: "retry") {
                        Task { await store.refresh() }
                    }
                } else {
                    AzmnMessageState(titleKey: "cartEmptyTitle", bodyKey: "cartEmptyBody", actionKey: "browseProducts") {
                        router.push(.categories)
                    }
                }
                if let code = store.errorCode, store.cart != nil {
                    AzmnNotice(key: problemKey(code), tone: .danger)
                }
            }
            .padding(AzmnSpacing.screen)
        }
        // CART-CTA-01: the checkout button sat at the end of the scrolling content, so until the buyer scrolled it lay
        // under the floating tab bar, and a tap on its label opened the wallet tab (purchase tour, second checkout). It
        // is the product page's fixed bottom bar now, which the shell's bar clearance keeps above the pill.
        .safeAreaInset(edge: .bottom) {
            if let cart = store.cart, !cart.groups.isEmpty {
                // Not `canCheckout`: this cart is fetched without a place, so the server never prices its shipping and
                // `canCheckout` stays false. The place is picked on the checkout screen this opens, and that screen
                // places nothing until the server's verdict allows it (as the reference app: cart_screen.dart:65).
                AzmnPrimaryButton(key: "checkoutCta", enabled: !cart.hasIssues) {
                    router.push(.feature(feature: "cart", screen: "checkout", args: [:]))
                }
                .accessibilityIdentifier("cart.checkout")
                .padding(.horizontal, AzmnSpacing.screen)
                .padding(.vertical, AzmnSpacing.sm)
                .background(AzmnColors.background)
            }
        }
        .background(AzmnColors.background)
        .task(id: model.session?.userId) {
            if model.session != nil { await store.refresh() }
        }
        .alert("clearCart", isPresented: $confirmingClear) {
            Button("cancel", role: .cancel) {}
            Button("clearCart", role: .destructive) {
                Task { await store.clearCart() }
            }
        } message: {
            Text("clearCartConfirm")
        }
        .alert("remove", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("cancel", role: .cancel) {}
            Button("remove", role: .destructive) {
                if let line = removing {
                    Task { await store.remove(variantId: line.variantId) }
                }
            }
        } message: {
            Text("removeFromCartConfirm")
        }
    }

    /// The Flutter cart's first child: one button above the lines, in the error colour, and it asks first.
    private var clearRow: some View {
        HStack {
            Spacer()
            Button {
                confirmingClear = true
            } label: {
                HStack(spacing: AzmnSpacing.xxs) {
                    Image(systemName: "trash").font(AzmnCairo.footnote(.bold))
                    Text("clearCart").font(AzmnCairo.footnote(.bold))
                }
                .foregroundStyle(AzmnColors.error)
            }
            .buttonStyle(.plain)
        }
    }

    private var header: some View {
        HStack(spacing: AzmnSpacing.xs) {
            Text("cartTitle").font(AzmnCairo.title2(.bold)).foregroundStyle(AzmnColors.textPrimary)
            Spacer()
            AzmnHelpButton(key: "cartTitle")
        }
    }

    private var issuesCard: some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                Text("priceChangedReview").font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.warning)
                AzmnPrimaryButton(key: "acknowledgePrices") {
                    Task { await store.acknowledgePrices() }
                }
            }
        }
    }

    private func groupCard(_ group: CartGroupData) -> some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                Text(group.storeName).font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                ForEach(group.lines) { line in
                    lineRow(line)
                }
                HStack {
                    if group.freeShippingApplied {
                        Text("freeShipping").font(AzmnCairo.footnote).foregroundStyle(AzmnColors.textSecondary)
                    } else {
                        HStack(spacing: AzmnSpacing.xxs) {
                            Text("shippingFee").font(AzmnCairo.footnote).foregroundStyle(AzmnColors.textSecondary)
                            Text(AzmnMoney.egp(group.shippingFeePiastres)).font(AzmnCairo.footnote).foregroundStyle(AzmnColors.textSecondary)
                        }
                    }
                    Spacer()
                    Text(AzmnMoney.egp(group.totalPiastres)).font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                }
            }
        }
    }

    private func lineRow(_ line: CartLineData) -> some View {
        HStack(alignment: .center, spacing: AzmnSpacing.sm) {
            RemoteImage(url: line.imageUrl)
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                Text(line.title).font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.textPrimary).lineLimit(2)
                if !line.variantLabel.isEmpty {
                    Text(line.variantLabel).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                }
                Text(AzmnMoney.egp(line.lineTotalPiastres)).font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                if let issue = line.issue {
                    Text(issueKey(issue)).font(AzmnCairo.caption).foregroundStyle(AzmnColors.error)
                }
                // CART-WISHLIST-02: the line leaves the cart only after the wishlist took it, so a failed save never
                // loses the product.
                Button {
                    moveToWishlist(line)
                } label: {
                    Text("moveToWishlist")
                        .font(AzmnCairo.caption(.bold))
                        .foregroundStyle(AzmnColors.primary)
                }
                .buttonStyle(.plain)
                .disabled(movingId != nil)
            }
            Spacer()
            VStack(spacing: AzmnSpacing.xxs) {
                stepper(line)
                // The stepper stops at 1, so a line leaves the cart only through this button, as in Flutter.
                Button {
                    removing = line
                } label: {
                    Image(systemName: "trash")
                        .font(AzmnCairo.subheadline)
                        .foregroundStyle(AzmnColors.textPrimary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(Text("remove"))
            }
        }
    }

    /// Saves the product to the wishlist first and removes the line only once the save landed: the buyer asked to keep
    /// the product, so a refusal on the wishlist side leaves the cart untouched and says so.
    private func moveToWishlist(_ line: CartLineData) {
        guard movingId == nil else { return }
        movingId = line.variantId
        moveNotice = nil
        Task {
            let saved = await model.wishlist.add(productId: line.productId)
            if saved {
                let removed = await store.remove(variantId: line.variantId)
                moveNotice = removed ? "movedToWishlist" : "moveToWishlistFailed"
            } else {
                moveNotice = "moveToWishlistFailed"
            }
            movingId = nil
        }
    }

    /// Flutter's cart stepper: the shared pill, one server write per tap, the minus dead at the cart's `min: 1`.
    private func stepper(_ line: CartLineData) -> some View {
        AzmnQuantityStepper(value: line.quantity) { next in
            Task { await store.setQuantity(variantId: line.variantId, quantity: next) }
        }
    }

    private func couponBox(_ cart: CartData) -> some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
            AzmnField(key: "couponHint", text: $coupon)
            HStack(spacing: AzmnSpacing.xs) {
                AzmnSecondaryButton(key: "applyCoupon") {
                    Task { await store.applyCoupon(coupon) }
                }
                if cart.couponCode != nil {
                    AzmnSecondaryButton(key: "removeCoupon") {
                        Task { await store.removeCoupon() }
                    }
                }
            }
            if let code = cart.couponCode {
                Text(azmnFormat("couponApplied", code)).font(AzmnCairo.footnote).foregroundStyle(AzmnColors.success)
            }
        }
    }

    private func totals(_ cart: CartData) -> some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
            AzmnSectionHeader(key: "shippingFromStores")
            totalRow("subtotal", cart.merchandiseTotalPiastres)
            totalRow("shippingFee", cart.shippingTotalPiastres)
            if cart.discountTotalPiastres > 0 {
                totalRow("couponCode", -cart.discountTotalPiastres)
            }
            totalRow("total", cart.grandTotalPiastres, strong: true)
        }
    }

    private func totalRow(_ key: LocalizedStringKey, _ piastres: Int, strong: Bool = false) -> some View {
        HStack {
            Text(key)
                .font(strong ? AzmnCairo.subheadline(.semibold) : AzmnCairo.footnote)
                .foregroundStyle(AzmnColors.textPrimary)
            Spacer()
            Text(AzmnMoney.egp(piastres))
                .font(strong ? AzmnCairo.headline(.bold) : AzmnCairo.footnote)
                .foregroundStyle(AzmnColors.textPrimary)
        }
    }
}

/// Checkout: the address, the payment method, the totals, then one button that creates the order.
///
/// The order carries the total the buyer saw (`expectedTotalPiastres`): if the server's price moved between the screen and
/// the tap, it refuses instead of charging a different number, and the screen shows the price-change notice.
/// Checkout in Flutter's three steps (`checkout_screen.dart:29-451`): where it goes, how it is paid, then one screen that
/// confirms both and places the order. One button sits under the steps: it moves to the next step, and on the last step it
/// places the order.
///
/// The order carries the total the buyer saw (`expectedTotalPiastres`): if the server's price moved between the screen and
/// the tap, it refuses instead of charging a different number, and the screen shows the price-change notice.
///
/// A buyer with no saved address types the delivery details at the last step, and those details become the order's address
/// (`_ensureAddress`, `checkout_screen.dart:395-424`). If that address cannot be created, the order is not placed and the
/// screen says so: a half-placed order is worse than a clear failure.
///
/// The quote is keyed by where the order goes, exactly as Flutter's is: a saved address, or a governorate alone, so the
/// shipping is priced before a name and a phone are typed (`checkout_screen.dart:22-24`). Flutter picks that governorate
/// on the location card, which is the next package; until it lands the governorate is picked on the first step here, and
/// the address creation and the confirmation step are Flutter's own.
struct CheckoutView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    @State private var checkout: CheckoutData?
    @State private var failure: String?
    @State private var loading = true
    @State private var addressId: UUID?
    @State private var method: String?
    @State private var placedOrderId: UUID?
    @State private var step = 0
    @State private var placing = false
    @State private var placeError: String?
    // One key for this checkout, not one per tap: a retry after a lost response must not become a second order.
    @State private var intent = CheckoutIntent()
    // One key for the address this checkout creates, for the same reason.
    @State private var addressIntent = IdempotencyIntent()
    // The recipient details Flutter collects at the last step (`checkout_screen.dart:308-390`).
    @State private var recipient = ""
    @State private var phone = ""
    @State private var street = ""
    @State private var city = ""
    @State private var building = ""
    @State private var floor = ""
    @State private var apartment = ""
    @State private var landmark = ""
    @State private var moreOpen = false
    @State private var formErrors: Set<String> = []
    @State private var prefilled = false
    // The governorate the order is priced on: Flutter's quick location, until the location card is built.
    @State private var provinces: [GovernorateData] = []
    @State private var provinceId: Int?
    @Environment(\.dismiss) private var dismiss

    /// Where the order goes: the address the buyer picked, or the governorate they picked. Never an invented place.
    private var hasPlace: Bool { addressId != nil || provinceId != nil }

    /// The quote is read again whenever the place changes, the same rule Flutter's provider key applies.
    private var quoteKey: String {
        "\(addressId?.apiString ?? "none")|\(provinceId.map(String.init) ?? "none")"
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                    if let current = checkout {
                        AzmnStepper(labels: ["stepDelivery", "stepPayment", "stepConfirm"], current: step)
                        if CheckoutMoney.showsTestMoneyNotice(realMoneyEnabled: current.realMoneyEnabled) {
                            AzmnNotice(key: "testPaymentNotice", tone: .danger)
                        }
                        switch step {
                        case 0:
                            locationStep(current)
                            deliveryStep(current)
                        case 1:
                            paymentStep(current)
                        default:
                            confirmStep(current)
                        }
                        if hasPlace {
                            summary(current)
                        }
                        if let placeError {
                            AzmnNotice(key: placeErrorKey(placeError), tone: .danger)
                            // The order is refused until the National ID is approved; the way there is one tap away.
                            if placeError == "identity_required" {
                                AzmnSecondaryButton(key: "identityTitle") {
                                    dismiss()
                                    // Pushed while the sheet was still closing, the identity screen was drawn but its
                                    // contents never reached the accessibility tree (no title, no fields: VoiceOver and
                                    // UI tests saw an empty screen). The push waits for the sheet to finish closing.
                                    Task { @MainActor in
                                        try? await Task.sleep(nanoseconds: 600_000_000)
                                        router.push(.feature(feature: "account", screen: "identity", args: [:]))
                                    }
                                }
                                .accessibilityIdentifier("checkout.verifyIdentity")
                            }
                        }
                    } else if loading {
                        AzmnSpinner().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                    } else if let failure {
                        AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                            Task { await load() }
                        }
                    }
                    if placedOrderId != nil {
                        AzmnNotice(key: "orderPlacedBody", tone: .success)
                        AzmnSecondaryButton(key: "orderDetails") {
                            if let id = placedOrderId {
                                dismiss()
                                // Same as the identity button: pushed after the sheet has closed, or the order's
                                // screen is drawn without its accessibility contents.
                                Task { @MainActor in
                                    try? await Task.sleep(nanoseconds: 600_000_000)
                                    router.push(.feature(feature: "orders", screen: "detail", args: ["orderId": id.apiString]))
                                }
                            }
                        }
                        .accessibilityIdentifier("checkout.orderDetails")
                    }
                }
                .padding(AzmnSpacing.screen)
            }
            if let current = checkout, placedOrderId == nil {
                AzmnPrimaryButton(
                    key: step < 2 ? "continueLabel" : "placeOrder",
                    loading: placing,
                    enabled: canContinue(current),
                    icon: step < 2 ? nil : AzmnIcons.checkRounded
                ) {
                    advance(current)
                }
                .accessibilityIdentifier("checkout.continue")
                .padding(.horizontal, AzmnSpacing.screen)
                .padding(.vertical, AzmnSpacing.sm)
            }
        }
        .background(AzmnColors.background)
        .azmnScreen("checkoutTitle")
        .task { await loadProvinces() }
        .task(id: quoteKey) { await load() }
    }

    /// Step one, first half: where the order goes (`_locationStep`, `checkout_screen.dart:155-213`). The governorate prices
    /// the shipping, a saved address switches the quote to that address, and a new one is the account's own form.
    @ViewBuilder
    private func locationStep(_ current: CheckoutData) -> some View {
        AzmnSectionHeader(key: "governorate")
        if provinces.isEmpty {
            AzmnSpinner()
        } else {
            VStack(spacing: AzmnSpacing.xxs) {
                ForEach(provinces) { province in
                    Button {
                        provinceId = province.id
                        // A governorate is what this order is priced on now, so a saved address stops applying.
                        addressId = nil
                    } label: {
                        Text(verbatim: province.displayName)
                            .font(AzmnType.body.font)
                            .foregroundStyle(AzmnColors.textPrimary)
                            .padding(AzmnSpacing.sm)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(province.id == provinceId ? AzmnColors.primaryLight : AzmnColors.surface)
                            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("checkout.governorate")
                }
            }
        }
        if !current.cart.shippingResolved {
            AzmnNotice(key: "checkoutLocationMissing", tone: .warning)
        }
        if !current.addresses.isEmpty {
            AzmnSectionHeader(key: "shippingAddress")
            ForEach(current.addresses) { address in
                Button {
                    addressId = address.id
                    provinceId = nil
                } label: {
                    addressRow(address)
                }
                .buttonStyle(.plain)
            }
        }
        AzmnSecondaryButton(key: "addAddress", icon: AzmnIcons.addLocationAltOutlined) {
            router.push(.feature(feature: "cart", screen: "address", args: [:]))
        }
    }

    /// Step one, second half: where the parcels come from, with each store's shipping (`_deliveryStep`, `:231-263`).
    @ViewBuilder
    private func deliveryStep(_ current: CheckoutData) -> some View {
        AzmnSectionHeader(key: "shippingFromStores")
        ForEach(current.cart.groups) { group in
            AzmnCard {
                HStack(spacing: AzmnSpacing.sm) {
                    AzmnIcons.glyph(AzmnIcons.localShippingOutlined, size: AzmnSizes.icon)
                        .foregroundStyle(AzmnColors.primary)
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        Text(group.storeName)
                            .font(AzmnType.bodyStrong.font)
                            .fontWeight(.bold)
                            .foregroundStyle(AzmnColors.textPrimary)
                        Text(group.shippingFeePiastres == nil ? LocalizedStringKey("noShippingToArea") : etaKey(group))
                            .font(AzmnType.secondary.font)
                            .foregroundStyle(group.shippingFeePiastres == nil ? AzmnColors.error : AzmnColors.textSecondary)
                    }
                    Spacer()
                    if group.shippingFeePiastres == 0 {
                        Text("freeShipping")
                            .font(AzmnType.bodyStrong.font)
                            .fontWeight(.heavy)
                            .foregroundStyle(AzmnColors.success)
                    } else {
                        Text(AzmnMoney.egp(group.shippingFeePiastres))
                            .font(AzmnType.bodyStrong.font)
                            .fontWeight(.bold)
                            .foregroundStyle(AzmnColors.textPrimary)
                    }
                }
            }
        }
        if current.cart.hasIssues {
            AzmnNotice(key: "priceChangedReview", tone: .warning)
        }
    }

    private func etaKey(_ group: CartGroupData) -> LocalizedStringKey {
        guard let min = group.etaMinDays, let max = group.etaMaxDays else { return "" }
        return azmnFormatKey("deliveryEta", min, max)
    }

    /// Step two: only the methods the server enables, each with its own mark (`_paymentStep`, `:265-301`).
    @ViewBuilder
    private func paymentStep(_ current: CheckoutData) -> some View {
        AzmnSectionHeader(key: "paymentMethod")
        VStack(spacing: AzmnSpacing.xxs) {
            ForEach(current.methods) { option in
                Button {
                    method = option.code
                } label: {
                    methodRow(option)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("checkout.method.\(option.code)")
            }
        }
        if method == "COD" {
            // Flutter prints the cash total inside a sentence that is not in the ARB. Under the "codFee" label only the fee
            // itself is right; the total with the fee is already in the summary rows below.
            AzmnNoticeBox(
                tone: .info,
                icon: AzmnIcons.paymentsOutlined,
                content: Text("codFee") + Text(": ")
                    + Text(AzmnMoney.egp(current.codFeePiastres))
            )
        } else {
            AzmnNoticeBox(
                tone: .info,
                icon: AzmnIcons.scheduleRounded,
                content: Text(azmnFormat("paymentWindow", current.paymentWindowHours))
            )
        }
    }

    /// Step three: the address and the method, or the recipient form that becomes the address (`_confirmStep`, `:303-393`).
    @ViewBuilder
    private func confirmStep(_ current: CheckoutData) -> some View {
        if let saved = current.addresses.first(where: { $0.id == addressId }) {
            AzmnCard {
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    Text("shippingAddress")
                        .font(AzmnType.secondary.font)
                        .foregroundStyle(AzmnColors.textSecondary)
                    Text(verbatim: "\(saved.recipientName) - \(saved.street), \(saved.city)")
                        .font(AzmnType.bodyStrong.font)
                        .foregroundStyle(AzmnColors.textPrimary)
                    Text("paymentMethod")
                        .font(AzmnType.secondary.font)
                        .foregroundStyle(AzmnColors.textSecondary)
                    Text(methodName(current))
                        .font(AzmnType.bodyStrong.font)
                        .foregroundStyle(AzmnColors.textPrimary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            recipientForm(current)
        }
        AzmnNoticeBox(tone: .info, icon: AzmnIcons.gavelRounded, content: Text(current.mandatoryRightsNoticeAr))
    }

    @ViewBuilder
    private func recipientForm(_ current: CheckoutData) -> some View {
        AzmnSectionHeader(key: "recipientDetailsTitle")
        AzmnNotice(key: "recipientDetailsHint", tone: .info, icon: AzmnIcons.badgeOutlined)
        VStack(spacing: AzmnSpacing.sm) {
            AzmnField(
                key: "recipientHint",
                text: $recipient,
                isError: formErrors.contains("recipient"),
                supporting: formErrors.contains("recipient") ? "nameTooShort" : nil
            )
            AzmnField(
                key: "phoneOnlyHint",
                text: $phone,
                isError: formErrors.contains("phone"),
                supporting: formErrors.contains("phone") ? "invalidPhone" : nil,
                keyboard: .phonePad
            )
            AzmnField(
                key: "streetHint",
                text: $street,
                isError: formErrors.contains("street"),
                supporting: formErrors.contains("street") ? "fieldRequired" : nil,
                identifier: "checkout.street"
            )
            AzmnField(
                key: "cityHint",
                text: $city,
                isError: formErrors.contains("city"),
                supporting: formErrors.contains("city") ? "fieldRequired" : nil,
                identifier: "checkout.city"
            )
            Button {
                moreOpen.toggle()
            } label: {
                HStack(spacing: AzmnSpacing.xs) {
                    AzmnIcons.glyph(moreOpen ? AzmnIcons.expandLessRounded : AzmnIcons.expandMoreRounded, size: AzmnSizes.iconSm)
                    Text(moreOpen ? "checkoutHideExtra" : "checkoutExtraDetails")
                        .font(AzmnCairo.font(size: 14, weight: .semibold))
                }
            }
            .foregroundStyle(AzmnColors.primary)
            if moreOpen {
                HStack(spacing: AzmnSpacing.xs) {
                    AzmnField(key: "buildingHint", text: $building)
                    AzmnField(key: "floorHint", text: $floor)
                    AzmnField(key: "apartmentHint", text: $apartment)
                }
                AzmnField(key: "landmarkHint", text: $landmark)
            }
        }
        if provinceId == nil {
            AzmnNotice(key: "checkoutLocationMissing", tone: .warning)
        }
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                Text("paymentMethod")
                    .font(AzmnType.secondary.font)
                    .foregroundStyle(AzmnColors.textSecondary)
                Text(methodName(current))
                    .font(AzmnType.bodyStrong.font)
                    .foregroundStyle(AzmnColors.textPrimary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Flutter's order summary (`checkout_screen.dart:129-146`): the server's figures, then the total the order carries.
    @ViewBuilder
    private func summary(_ current: CheckoutData) -> some View {
        Text("orderSummary")
            .font(AzmnType.cardTitle.font)
            .fontWeight(.heavy)
            .foregroundStyle(AzmnColors.primaryDark)
        AzmnAmountSummary(
            rows: summaryRows(current),
            totalLabel: "total",
            totalPiastres: CheckoutMoney.totalPiastres(
                grandTotalPiastres: current.cart.grandTotalPiastres,
                codFeePiastres: current.codFeePiastres,
                method: method
            )
        )
        InstallmentLineView(model: model, amountPiastres: current.cart.grandTotalPiastres)
    }

    private func summaryRows(_ current: CheckoutData) -> [(LocalizedStringKey, Int?)] {
        var rows: [(LocalizedStringKey, Int?)] = [
            ("itemsTotal", current.cart.merchandiseTotalPiastres),
            ("shippingFee", current.cart.shippingResolved ? current.cart.shippingTotalPiastres : nil),
        ]
        if current.cart.buyerFeeTotalPiastres > 0 {
            rows.append(("buyerFee", current.cart.buyerFeeTotalPiastres))
        }
        if current.cart.discountTotalPiastres > 0 {
            rows.append(("discount", -current.cart.discountTotalPiastres))
        }
        if CheckoutMoney.showsCodFee(method: method, codFeePiastres: current.codFeePiastres) {
            rows.append(("codFee", current.codFeePiastres))
        }
        return rows
    }

    private func addressRow(_ address: AddressData) -> some View {
        HStack(spacing: AzmnSpacing.sm) {
            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                Text(address.recipientName)
                    .font(AzmnType.bodyStrong.font)
                    .foregroundStyle(AzmnColors.textPrimary)
                Text(verbatim: [address.label, address.city, address.street].compactMap { $0 }.joined(separator: " - "))
                    .font(AzmnType.caption.font)
                    .foregroundStyle(AzmnColors.textSecondary)
                Text(address.phone)
                    .font(AzmnType.caption.font)
                    .foregroundStyle(AzmnColors.textSecondary)
            }
            Spacer()
            if address.id == addressId {
                RoundedRectangle(cornerRadius: 2)
                    .fill(AzmnColors.primary)
                    .frame(width: 4, height: 24)
            }
        }
        .padding(AzmnSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(address.id == addressId ? AzmnColors.primaryLight : AzmnColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
    }

    private func methodRow(_ option: PaymentMethodData) -> some View {
        HStack(spacing: AzmnSpacing.sm) {
            // Flutter's mark per method (`checkout_screen.dart:271-278`).
            AzmnIcons.glyph(paymentMethodIcon(option.code), size: AzmnSizes.icon)
                .foregroundStyle(AzmnColors.primary)
            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                Text(AppLanguage.current == AppLanguage.english ? option.nameEn : option.nameAr)
                    .font(AzmnType.bodyStrong.font)
                    .foregroundStyle(AzmnColors.textPrimary)
                if let instructions = option.instructionsAr, !instructions.isEmpty {
                    Text(instructions)
                        .font(AzmnType.caption.font)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
            }
            Spacer()
        }
        .padding(AzmnSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(option.code == method ? AzmnColors.primaryLight : AzmnColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
    }

    /// Flutter's icon per payment method (`checkout_screen.dart:271-278`), read from the bundled face.
    private func paymentMethodIcon(_ code: String) -> UInt32 {
        switch code {
        case "INSTAPAY": return AzmnIcons.boltRounded
        case "VODAFONE_CASH", "ORANGE_CASH", "ETISALAT_CASH", "WE_PAY", "BM_WALLET": return AzmnIcons.phoneIphoneRounded
        case "COD": return AzmnIcons.paymentsOutlined
        default: return AzmnIcons.accountBalanceOutlined
        }
    }

    private func methodName(_ current: CheckoutData) -> String {
        guard let option = current.methods.first(where: { $0.code == method }) else { return "" }
        return AppLanguage.current == AppLanguage.english ? option.nameEn : option.nameAr
    }

    /// No address, no order: the address step is where the buyer has to fix it. The wording is the app's own location
    /// message because there is no key for "we could not save your address", and this build adds no copy of its own.
    private func placeErrorKey(_ code: String) -> LocalizedStringKey {
        code == "checkout_location_missing" ? "checkoutLocationMissing" : problemKey(code)
    }

    private func canContinue(_ current: CheckoutData) -> Bool {
        switch step {
        case 0: return hasPlace && current.cart.shippingResolved && !current.cart.hasIssues
        case 1: return method != nil
        default: return current.cart.canCheckout && method != nil && hasPlace
        }
    }

    private func advance(_ current: CheckoutData) {
        if step < 2 {
            step += 1
            return
        }
        if addressId != nil {
            Task { await place(current) }
        } else if validate() {
            Task { await place(current) }
        }
    }

    private func loadProvinces() async {
        provinces = (try? await model.gateway.governorates(installationId: await model.installationId())) ?? []
        prefill()
    }

    private func load() async {
        loading = true
        failure = nil
        do {
            let data = try await model.gateway.checkout(
                addressId: addressId,
                governorateId: addressId == nil ? provinceId : nil
            )
            checkout = data
            // A form that just created an address hands it over here, so the buyer sees the address they typed selected.
            if let created = AddressHandoff.createdId {
                addressId = created
                AddressHandoff.createdId = nil
            } else if addressId == nil && provinceId == nil {
                addressId = data.selectedAddressId
            }
            if method == nil { method = data.methods.first?.code }
            prefill()
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
        loading = false
    }

    /// Name, phone and city come from the profile and the picked governorate so the normal case is two fields, and they
    /// stay editable because the recipient is not the account (`_prefill`, `checkout_screen.dart:66-74`).
    private func prefill() {
        guard !prefilled, let profile = model.profile else { return }
        prefilled = true
        recipient = profile.fullName
        phone = profile.phone ?? ""
        if city.isEmpty, let provinceId, let province = provinces.first(where: { $0.id == provinceId }) {
            city = province.nameAr
        }
    }

    private func validate() -> Bool {
        var errors: Set<String> = []
        if recipient.trimmingCharacters(in: .whitespaces).count < 3 { errors.insert("recipient") }
        if !phoneOk { errors.insert("phone") }
        if street.trimmingCharacters(in: .whitespaces).count < 3 { errors.insert("street") }
        if city.trimmingCharacters(in: .whitespaces).count < 2 { errors.insert("city") }
        formErrors = errors
        return errors.isEmpty
    }

    /// Flutter's phone rule (`checkout_screen.dart:335`): an Egyptian mobile, with or without the country code.
    private var phoneOk: Bool {
        phone.trimmingCharacters(in: .whitespaces)
            .range(of: "^(?:\\+?20|0)?1[0125][0-9]{8}$", options: .regularExpression) != nil
    }

    /// Whether two Egyptian mobiles are the same line. The server stores +201012345678 while the buyer types
    /// 01012345678, so a plain comparison never matched and every order saved a duplicate address; the national
    /// number (the last ten digits) is compared instead.
    static func samePhone(_ a: String?, _ b: String?) -> Bool {
        func national(_ phone: String?) -> String? {
            let digits = (phone ?? "").filter(\.isNumber)
            return digits.count >= 10 ? String(digits.suffix(10)) : nil
        }
        guard let left = national(a) else { return false }
        return left == national(b)
    }

    /// Turns the recipient typed at confirmation into the delivery address of THIS order. An address the buyer already
    /// saved for the same governorate, street and phone is reused instead of saving a duplicate. Nil means no address, and
    /// then nothing is ordered.
    private func ensureAddress(_ current: CheckoutData) async -> UUID? {
        guard let provinceId else { return nil }
        let typedPhone = phone.trimmingCharacters(in: .whitespaces)
        let typedStreet = street.trimmingCharacters(in: .whitespaces)
        if let existing = current.addresses.first(where: {
            $0.governorateId == provinceId
                && $0.street.trimmingCharacters(in: .whitespaces) == typedStreet
                && Self.samePhone($0.phone, typedPhone)
        }) {
            return existing.id
        }
        let typedCity = city.trimmingCharacters(in: .whitespaces)
        let fallbackCity = provinces.first(where: { $0.id == provinceId })?.nameAr ?? ""
        do {
            return try await model.gateway.createAddress(
                recipientName: recipient.trimmingCharacters(in: .whitespaces),
                phone: typedPhone,
                governorateId: provinceId,
                city: typedCity.isEmpty ? fallbackCity : typedCity,
                street: typedStreet,
                label: nil,
                district: nil,
                building: building.trimmingCharacters(in: .whitespaces),
                floor: optionalText(floor),
                apartment: optionalText(apartment),
                landmark: optionalText(landmark),
                isDefault: current.addresses.isEmpty,
                idempotencyKey: addressIntent.key
            )
        } catch {
            return nil
        }
    }

    private func optionalText(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func place(_ current: CheckoutData) async {
        placing = true
        placeError = nil
        defer { placing = false }
        guard let method else { return }
        var target = addressId
        if target == nil {
            target = await ensureAddress(current)
        }
        guard let target else {
            // Nothing was ordered: say why, and leave the buyer on the form with the key untouched.
            placeError = "checkout_location_missing"
            return
        }
        do {
            placedOrderId = try await model.gateway.placeOrder(
                addressId: target,
                paymentMethod: method,
                checkoutKey: intent.key,
                expectedTotalPiastres: CheckoutMoney.totalPiastres(
                    grandTotalPiastres: current.cart.grandTotalPiastres,
                    codFeePiastres: current.codFeePiastres,
                    method: method
                ),
                pricingVersionId: current.cart.pricingVersionId,
                couponCode: current.cart.couponCode
            )
            await model.cart.refresh()
        } catch let failureCode as AuthFailure {
            let code = AppModel.problemCode(failureCode)
            // A moved quote renews the key; a network failure keeps it so the retry replays the same attempt.
            intent.onFailure(code: code)
            placeError = code
            if code == "conflict" || code == "invalid_state" {
                // The quote moved: show the new one before the buyer tries again.
                await load()
            }
        } catch {
            placeError = "network"
        }
    }
}

/// A new delivery address. The governorate is a picker, not free text: shipping is priced by its id. Everything the server
/// needs is validated here first, so a save either works or says which field to fix.
///
/// Editing and deleting a saved address live in the account package; this screen exists because checkout cannot be a dead
/// end for a buyer who has no address yet.
struct AddressFormView: View {
    @ObservedObject var model: AppModel
    /// The saved address this form is editing, or nil for a new one. Checkout passes nothing.
    var editing: AccountAddressData? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var provinces: [GovernorateData] = []
    @State private var provinceId: Int?
    @State private var label = ""
    @State private var recipient = ""
    @State private var phone = ""
    @State private var city = ""
    @State private var district = ""
    @State private var street = ""
    @State private var building = ""
    @State private var floor = ""
    @State private var apartment = ""
    @State private var landmark = ""
    @State private var isDefault = false
    @State private var saving = false
    @State private var tried = false
    @State private var failure: String?
    @State private var addressIntent = IdempotencyIntent()

    private var phoneOk: Bool { phone.trimmingCharacters(in: .whitespaces).range(of: "^01[0125][0-9]{8}$", options: .regularExpression) != nil }
    private var streetOk: Bool { street.trimmingCharacters(in: .whitespaces).count >= 3 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                AzmnField(key: "addressLabelHint", text: $label)
                AzmnField(key: "recipientHint", text: $recipient, isError: tried && recipient.trimmingCharacters(in: .whitespaces).isEmpty, supporting: tried && recipient.trimmingCharacters(in: .whitespaces).isEmpty ? "fieldRequired" : nil)
                AzmnField(key: "phoneOnlyHint", text: $phone, isError: tried && !phoneOk, supporting: tried && !phoneOk ? "invalidPhone" : nil, keyboard: .phonePad)
                AzmnSectionHeader(key: "governorate")
                if provinces.isEmpty {
                    AzmnSpinner()
                } else {
                    ForEach(provinces) { province in
                        Button {
                            provinceId = province.id
                        } label: {
                            Text(verbatim: province.displayName)
                                .font(AzmnCairo.subheadline)
                                .foregroundStyle(AzmnColors.textPrimary)
                                .padding(AzmnSpacing.sm)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(province.id == provinceId ? AzmnColors.primaryLight : AzmnColors.surface)
                                .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
                        }
                        .buttonStyle(.plain)
                    }
                    if tried && provinceId == nil {
                        Text("fieldRequired").font(AzmnCairo.caption).foregroundStyle(AzmnColors.error)
                    }
                }
                AzmnField(key: "cityHint", text: $city, isError: tried && city.trimmingCharacters(in: .whitespaces).isEmpty, supporting: tried && city.trimmingCharacters(in: .whitespaces).isEmpty ? "fieldRequired" : nil)
                AzmnField(key: "districtHint", text: $district)
                AzmnField(key: "streetHint", text: $street, isError: tried && !streetOk, supporting: tried && !streetOk ? "fieldRequired" : nil)
                AzmnField(key: "buildingHint", text: $building)
                AzmnField(key: "floorHint", text: $floor)
                AzmnField(key: "apartmentHint", text: $apartment)
                AzmnField(key: "landmarkHint", text: $landmark)
                Toggle(isOn: $isDefault) {
                    Text("defaultAddress").font(AzmnCairo.subheadline).foregroundStyle(AzmnColors.textPrimary)
                }
                if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                }
                AzmnPrimaryButton(key: "save", loading: saving) {
                    Task { await save() }
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle(editing == nil ? LocalizedStringKey("addAddress") : LocalizedStringKey("edit"))
        .toolbar { ToolbarItem(placement: .topBarTrailing) { AzmnHelpButton(key: "addAddress") } }
        .task {
            provinces = (try? await model.gateway.governorates(installationId: await model.installationId())) ?? []
            if let editing {
                label = editing.rawLabel
                recipient = editing.recipientName
                phone = editing.phone
                provinceId = editing.governorateId
                city = editing.city
                district = editing.district
                street = editing.street
                building = editing.building
                floor = editing.floor
                apartment = editing.apartment
                landmark = editing.landmark
                isDefault = editing.isDefault
            }
        }
    }

    private func save() async {
        tried = true
        guard let provinceId, !recipient.trimmingCharacters(in: .whitespaces).isEmpty, phoneOk,
              !city.trimmingCharacters(in: .whitespaces).isEmpty, streetOk else { return }
        saving = true
        failure = nil
        do {
            let name = recipient.trimmingCharacters(in: .whitespaces)
            let number = phone.trimmingCharacters(in: .whitespaces)
            let town = city.trimmingCharacters(in: .whitespaces)
            let line = street.trimmingCharacters(in: .whitespaces)
            if let editing {
                // A saved address always carries a uuid; if it does not, say so instead of quietly creating a second one.
                guard let addressId = UUID(uuidString: editing.id) else {
                    saving = false
                    failure = "validation"
                    return
                }
                try await model.gateway.updateAddress(
                    addressId,
                    recipientName: name,
                    phone: number,
                    governorateId: provinceId,
                    city: town,
                    street: line,
                    label: label.isEmpty ? nil : label,
                    district: district.isEmpty ? nil : district,
                    building: building,
                    floor: floor.isEmpty ? nil : floor,
                    apartment: apartment.isEmpty ? nil : apartment,
                    landmark: landmark.isEmpty ? nil : landmark,
                    isDefault: isDefault
                )
            } else {
                AddressHandoff.createdId = try await model.gateway.createAddress(
                    recipientName: name,
                    phone: number,
                    governorateId: provinceId,
                    city: town,
                    street: line,
                    label: label.isEmpty ? nil : label,
                    district: district.isEmpty ? nil : district,
                    building: building,
                    floor: floor.isEmpty ? nil : floor,
                    apartment: apartment.isEmpty ? nil : apartment,
                    landmark: landmark.isEmpty ? nil : landmark,
                    isDefault: isDefault,
                    idempotencyKey: addressIntent.key
                )
            }
            addressIntent.onSuccess()
            dismiss()
        } catch let failureCode as AuthFailure {
            addressIntent.onFailure(code: AppModel.problemCode(failureCode))
            failure = AppModel.problemCode(failureCode)
        } catch {
            addressIntent.onFailure(code: nil)
            failure = "network"
        }
        saving = false
    }
}
