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

    private var store: CartStore { model.cart }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                header
                if let cart = store.cart {
                    if !cart.groups.isEmpty { clearRow }
                    if cart.hasIssues { issuesCard }
                    ForEach(cart.groups) { group in
                        groupCard(group)
                    }
                    couponBox(cart)
                    totals(cart)
                    AzmnPrimaryButton(key: "checkoutCta", enabled: cart.canCheckout) {
                        router.push(.feature(feature: "cart", screen: "checkout", args: [:]))
                    }
                } else if store.loading {
                    ProgressView().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                } else if let code = store.errorCode {
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(code), actionKey: "retry") {
                        Task { await store.refresh() }
                    }
                } else {
                    AzmnMessageState(titleKey: "cartEmptyTitle", bodyKey: "cartEmptyBody", actionKey: "browseProducts") {
                        router.select(.categories, signedIn: model.session != nil)
                    }
                }
                if let code = store.errorCode, store.cart != nil {
                    AzmnNotice(key: problemKey(code), tone: .danger)
                }
            }
            .padding(AzmnSpacing.screen)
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
            if let count = store.cart?.itemCount, count > 0 {
                Text("cartCount \(count)").font(AzmnCairo.subheadline).foregroundStyle(AzmnColors.textSecondary)
            }
            Spacer()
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
            }
            Spacer()
            stepper(line)
        }
    }

    /// Flutter's cart stepper (`packages/edmn_design/lib/src/motion/motion_quantity_stepper.dart:32-133`): a `surface`
    /// pill with a 1pt `border` and the chip radius, `[+] 28-wide value [-]`, 36pt buttons with the
    /// `add_rounded`/`remove_rounded` glyphs at 18, and the minus disabled at the cart's `min: 1`. The version this
    /// replaces was `[-] value [+]` with 32pt subtle circles and plain "-"/"+" text.
    private func stepper(_ line: CartLineData) -> some View {
        HStack(spacing: 0) {
            stepperButton(AzmnIcons.addRounded, enabled: true) {
                Task { await store.setQuantity(variantId: line.variantId, quantity: line.quantity + 1) }
            }
            Text(String(line.quantity))
                .font(AzmnCairo.font(size: 14, weight: .semibold))
                .foregroundStyle(AzmnColors.textPrimary)
                .frame(width: 28)
            stepperButton(AzmnIcons.removeRounded, enabled: line.quantity > 1) {
                Task { await store.setQuantity(variantId: line.variantId, quantity: line.quantity - 1) }
            }
        }
        .background(AzmnColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.chip))
        .overlay(
            RoundedRectangle(cornerRadius: AzmnRadii.chip).stroke(AzmnColors.border, lineWidth: 1)
        )
    }

    private func stepperButton(_ glyph: UInt32, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            AzmnIcons.glyph(glyph, size: AzmnSizes.iconSm)
                .foregroundStyle(enabled ? AzmnColors.textPrimary : AzmnColors.disabled)
                .frame(width: 36, height: 36)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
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
                Text("couponApplied \(code)").font(AzmnCairo.footnote).foregroundStyle(AzmnColors.success)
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
struct CheckoutView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    @State private var checkout: CheckoutData?
    @State private var failure: String?
    @State private var loading = true
    @State private var addressId: UUID?
    @State private var method: String?
    @State private var placedOrderId: UUID?
    // One key for this checkout, not one per tap: a retry after a lost response must not become a second order.
    @State private var intent = CheckoutIntent()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                if let checkout {
                    if CheckoutMoney.showsTestMoneyNotice(realMoneyEnabled: checkout.realMoneyEnabled) {
                        AzmnNotice(key: "testPaymentNotice", tone: .danger)
                    }
                    addresses(checkout)
                    methods(checkout)
                    totals(checkout)
                    AzmnPrimaryButton(
                        key: "placeOrder",
                        loading: false,
                        enabled: addressId != nil && method != nil
                    ) {
                        Task { await place(checkout) }
                    }
                    if let failure {
                        AzmnNotice(key: problemKey(failure), tone: .danger)
                    }
                } else if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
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
                            router.push(.feature(feature: "orders", screen: "detail", args: ["orderId": id.uuidString]))
                        }
                    }
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("checkoutTitle")
        .task { await load() }
    }

    private func addresses(_ checkout: CheckoutData) -> some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
            AzmnSectionHeader(key: "shippingAddress")
            if checkout.addresses.isEmpty {
                Text("checkoutLocationMissing").font(AzmnCairo.footnote).foregroundStyle(AzmnColors.error)
            }
            ForEach(checkout.addresses) { address in
                Button {
                    addressId = address.id
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            Text(address.recipientName).font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                            Text([address.label, address.city, address.street].compactMap { $0 }.joined(separator: " - "))
                                .font(AzmnCairo.caption)
                                .foregroundStyle(AzmnColors.textSecondary)
                            Text(address.phone).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                        }
                        Spacer()
                        if address.id == addressId {
                            Circle().fill(AzmnColors.primary).frame(width: 10, height: 10)
                        }
                    }
                    .padding(AzmnSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(address.id == addressId ? AzmnColors.primaryLight : AzmnColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
                }
                .buttonStyle(.plain)
            }
            AzmnSecondaryButton(key: "addAddress") {
                router.push(.feature(feature: "cart", screen: "address", args: [:]))
            }
        }
    }

    private func methods(_ checkout: CheckoutData) -> some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
            AzmnSectionHeader(key: "paymentMethod")
            ForEach(checkout.methods) { option in
                Button {
                    method = option.code
                } label: {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        Text(option.nameAr).font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                        if let instructions = option.instructionsAr, !instructions.isEmpty {
                            Text(instructions).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                        }
                    }
                    .padding(AzmnSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(option.code == method ? AzmnColors.primaryLight : AzmnColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func totals(_ checkout: CheckoutData) -> some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                if CheckoutMoney.showsCodFee(method: method, codFeePiastres: checkout.codFeePiastres) {
                    HStack {
                        Text("codFee").font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                        Spacer()
                        Text(AzmnMoney.egp(checkout.codFeePiastres)).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                    }
                }
                Text(AzmnMoney.egp(CheckoutMoney.totalPiastres(
                    grandTotalPiastres: checkout.cart.grandTotalPiastres,
                    codFeePiastres: checkout.codFeePiastres,
                    method: method
                )))
                    .font(AzmnCairo.title3(.bold))
                    .foregroundStyle(AzmnColors.textPrimary)
                Text("paymentWindow \(checkout.paymentWindowHours)")
                    .font(AzmnCairo.caption)
                    .foregroundStyle(AzmnColors.textSecondary)
            }
        }
    }

    private func load() async {
        loading = true
        failure = nil
        do {
            let data = try await model.gateway.checkout(addressId: addressId)
            checkout = data
            if addressId == nil {
                addressId = AddressHandoff.createdId ?? data.selectedAddressId
            }
            AddressHandoff.createdId = nil
            if method == nil { method = data.methods.first?.code }
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
        loading = false
    }

    private func place(_ checkout: CheckoutData) async {
        guard let addressId, let method else { return }
        failure = nil
        do {
            placedOrderId = try await model.gateway.placeOrder(
                addressId: addressId,
                paymentMethod: method,
                checkoutKey: intent.key,
                expectedTotalPiastres: CheckoutMoney.totalPiastres(
                    grandTotalPiastres: checkout.cart.grandTotalPiastres,
                    codFeePiastres: checkout.codFeePiastres,
                    method: method
                ),
                pricingVersionId: checkout.cart.pricingVersionId,
                couponCode: checkout.cart.couponCode
            )
            await model.cart.refresh()
        } catch let failureCode as AuthFailure {
            // A moved quote renews the key; a network failure keeps it so the retry replays the same attempt.
            intent.onFailure(code: AppModel.problemCode(failureCode))
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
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
                    ProgressView()
                } else {
                    ForEach(provinces) { province in
                        Button {
                            provinceId = province.id
                        } label: {
                            Text(province.nameAr)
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
