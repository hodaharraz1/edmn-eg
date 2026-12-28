import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The seller centre. Three honest answers and nothing else: this account has no store (the application is the next
/// screen), the store exists but the server says it cannot operate yet, or the store is open and this is its home.
///
/// The menu is drawn from the membership's own permissions, so a manager without `finance.view` never sees a money row.
/// Rows whose screens land in a later package are not drawn yet rather than opening an empty screen.
struct SellerCenterView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
            LoadView(key: 0, load: { [gateway = model.gateway] in try await gateway.sellerMembership() }) { membership in
                if let membership {
                    if membership.canOperate {
                        SellerHome(model: model, router: router, membership: membership)
                    } else {
                        AzmnMessageState(
                            titleKey: sellerStatusText(membership.status),
                            bodyKey: "sellerNotOperatingBody",
                            actionKey: "continueApplication",
                            action: { router.push(.feature(feature: "seller", screen: "apply", args: [:])) }
                        )
                    }
                } else {
                    AzmnMessageState(
                        titleKey: "notSellerTitle",
                        bodyKey: "becomeSellerBody",
                        actionKey: "becomeSeller",
                        action: { router.push(.feature(feature: "seller", screen: "apply", args: [:])) }
                    )
                }
            }
        }
        .padding(.horizontal, AzmnSpacing.screen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AzmnColors.background)
        .azmnScreen("sellerCenter")
    }
}

/// The store's home: who the store is, the counters, and the rows the permissions allow. The counters are the server's
/// counts; the orders to handle are its own three figures added up, which is the same sum the Flutter board shows.
private struct SellerHome: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter
    let membership: SellerMembershipData

    private var permissions: Set<String> { Set(membership.permissions) }
    /// The store inbox's unread count for the row's badge. Nil draws no badge: a failed read must not turn a menu row
    /// into an error screen.
    @State private var storeUnread: Int?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        HStack {
                            Text(membership.storeName ?? String(localized: "sellerCenter"))
                                .font(AzmnCairo.headline)
                                .foregroundStyle(AzmnColors.textPrimary)
                            Spacer()
                            AzmnStatusChip(key: sellerStatusText(membership.status), tone: sellerStatusTone(membership.status))
                        }
                        (Text("sellerRole") + Text(": ") + Text(sellerRoleText(membership.role)))
                            .font(AzmnCairo.subheadline)
                            .foregroundStyle(AzmnColors.textSecondary)
                    }
                }

                LoadView(key: membership.status, load: { [gateway = model.gateway] in try await gateway.sellerHome() }) { home in
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            if let sales = home.sales {
                                AzmnKeyValue(name: String(localized: "salesToday"), value: AzmnMoney.egp(sales.todayPiastres))
                            } else {
                                AzmnKeyValue(name: String(localized: "ordersLast30"), value: String(home.last30Days))
                            }
                            AzmnKeyValue(
                                name: String(localized: "ordersToHandle"),
                                value: String(home.pendingConfirmation + home.processing + home.readyToShip)
                            )
                            AzmnKeyValue(name: String(localized: "productsLive"), value: String(home.liveProducts))
                            AzmnKeyValue(
                                name: String(localized: "ratingLabel"),
                                value: sellerRating(home.ratingAverage, count: home.ratingCount)
                            )
                        }
                    }
                }

                AzmnSectionHeader(key: "sellerCenter")
                if permissions.contains("products.manage") || permissions.contains("inventory.manage") {
                    SellerMenuRow(key: "manageProducts") {
                        router.push(.feature(feature: "seller", screen: "products", args: [:]))
                    }
                }
                if permissions.contains("orders.manage") {
                    SellerMenuRow(key: "sellerOrders") {
                        router.push(.feature(feature: "seller", screen: "orders", args: [:]))
                    }
                }
                // STOREMSG-01: the inbox where the seller answers buyers. The server gates the store's messaging on
                // `orders.communicate` (messaging/service.ts), so the row appears exactly for the members who may use it.
                // The badge is a second call; a failure there leaves it off and the row still opens.
                if permissions.contains("orders.communicate") {
                    SellerMenuRow(
                        key: "storeMessages",
                        badge: (storeUnread ?? 0) > 0 ? storeUnread : nil
                    ) {
                        router.push(.feature(feature: "seller", screen: "messages", args: [:]))
                    }
                }
                if permissions.contains("finance.view") {
                    SellerMenuRow(key: "earningsBalance") {
                        router.push(.feature(feature: "seller", screen: "funds", args: [:]))
                    }
                    SellerMenuRow(key: "payoutRequests") {
                        router.push(.feature(feature: "seller", screen: "payouts", args: [:]))
                    }
                    SellerMenuRow(key: "financialStatement") {
                        router.push(.feature(feature: "seller", screen: "statement", args: [:]))
                    }
                }
                SellerMenuRow(key: "sellerPromotions") {
                    router.push(.feature(feature: "seller", screen: "promotions", args: [:]))
                }
                SellerMenuRow(key: "dashCsv") {
                    router.push(.feature(feature: "seller", screen: "csv", args: [:]))
                }
                SellerMenuRow(key: "sellerQaTitle") {
                    router.push(.feature(feature: "seller", screen: "questions", args: [:]))
                }
                if permissions.contains("returns.manage") {
                    SellerMenuRow(key: "storeReturnRequests") {
                        router.push(.feature(feature: "seller", screen: "returns", args: [:]))
                    }
                }
                if permissions.contains("orders.manage") || permissions.contains("returns.manage") {
                    SellerMenuRow(key: "storeDisputes") {
                        router.push(.feature(feature: "seller", screen: "disputes", args: [:]))
                    }
                }
                if permissions.contains("store.manage") {
                    SellerMenuRow(key: "shippingRates") {
                        router.push(.feature(feature: "seller", screen: "shipping", args: [:]))
                    }
                    SellerMenuRow(key: "storeSettings") {
                        router.push(.feature(feature: "seller", screen: "store", args: [:]))
                    }
                }
                if let slug = membership.storeSlug {
                    SellerMenuRow(key: "viewMyStore") { router.push(.store(slug: slug)) }
                }
                AzmnPrimaryButton(key: "dashTitle") {
                    router.push(.feature(feature: "seller", screen: "dashboard", args: [:]))
                }
            }
            .padding(.bottom, AzmnSpacing.screen)
        }
        .task {
            guard permissions.contains("orders.communicate") else { return }
            storeUnread = try? await model.gateway.storeUnreadCount()
        }
    }
}

/// One menu row: the label the permission gate allowed, and a chevron that says it opens something.
private struct SellerMenuRow: View {
    let key: LocalizedStringKey
    /// A count to show before the chevron: the store inbox's unread messages. Nil draws no badge, so every other row
    /// reads exactly as it did.
    var badge: Int? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(key)
                    .font(AzmnCairo.body)
                    .foregroundStyle(AzmnColors.textPrimary)
                if let badge {
                    Text("\(badge)")
                        .font(AzmnCairo.caption)
                        .foregroundStyle(AzmnColors.onPrimary)
                        .padding(.horizontal, AzmnSpacing.xs)
                        .padding(.vertical, 2)
                        .background(AzmnColors.primary, in: Capsule())
                }
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(AzmnCairo.caption)
                    .foregroundStyle(AzmnColors.textSecondary)
            }
            .padding(.vertical, AzmnSpacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The store's orders: the server's pages, newest first, each with what the buyer paid. A short page ends the list.
struct SellerOrdersView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var items: [SellerOrderRowData] = []
    @State private var page = 1
    @State private var more = true
    @State private var loading = true
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
            if loading && items.isEmpty {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let failure, items.isEmpty {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load(1) } }
                )
            } else if items.isEmpty {
                AzmnMessageState(titleKey: "ordersEmptyTitle")
            } else {
                ScrollView {
                    VStack(spacing: AzmnSpacing.sm) {
                        ForEach(items) { order in
                            Button {
                                router.push(.feature(
                                    feature: "seller",
                                    screen: "order",
                                    args: ["sellerOrderId": order.id]
                                ))
                            } label: {
                                SellerOrderRow(order: order)
                            }
                            .buttonStyle(.plain)
                        }
                        if more {
                            AzmnSecondaryButton(key: "loadMore") { Task { await load(page + 1) } }
                        }
                    }
                    .padding(.bottom, AzmnSpacing.screen)
                }
            }
        }
        .padding(.horizontal, AzmnSpacing.screen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AzmnColors.background)
        .azmnScreen("sellerOrders")
        .task { await load(1) }
    }

    private func load(_ next: Int) async {
        // PAGING-01: a second tap while the first page was in flight asked for the same page again, so the same rows
        // were appended twice.
        if loading && next > 1 { return }
        loading = true

        failure = nil
        do {
            let result = try await model.gateway.sellerOrders(page: next)
            items = next == 1 ? result.items : items + result.items
            page = next
            more = result.items.count >= result.pageSize
        } catch is CancellationError {
            return
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
        loading = false
    }
}

private struct SellerOrderRow: View {
    let order: SellerOrderRowData

    var body: some View {
        AzmnCard {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    Text(String(format: String(localized: "orderRef"), order.number))
                        .font(AzmnCairo.subheadline(.semibold))
                        .foregroundStyle(AzmnColors.textPrimary)
                    Text(sellerOrderStatusText(order.status))
                        .font(AzmnCairo.caption)
                        .foregroundStyle(AzmnColors.textSecondary)
                    Text(AzmnDate.dateTime(order.paidAt))
                        .font(AzmnCairo.caption)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                Spacer()
                Text(AzmnMoney.egp(order.merchandiseSubtotalPiastres))
                    .font(AzmnCairo.subheadline(.semibold))
                    .foregroundStyle(AzmnColors.textPrimary)
            }
        }
    }
}

/// One order as the store sees it: the buyer's address, the lines, what the store keeps after the commission, the
/// shipment, and only the steps the server put in `allowedActions`.
struct SellerOrderView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter
    let sellerOrderId: String

    @State private var order: SellerOrderData?
    @State private var failure: String?
    @State private var busy: String?
    @State private var showShipment = false
    /// Set while the seller is typing the reason an accepted cancellation needs.
    @State private var askCancelReason = false
    @State private var notice: LocalizedStringKey?
    /// One key per step, so a retried step keeps its key and a different step does not borrow it.
    @State private var stepIntents: [String: IdempotencyIntent] = [:]
    @State private var shipmentIntent = IdempotencyIntent()

    private var id: UUID? { UUID(uuidString: sellerOrderId) }

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
            if let failure, order == nil {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if let order {
                content(order)
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.horizontal, AzmnSpacing.screen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AzmnColors.background)
        .azmnScreen("orderDetails")
        .task { await load() }
    }

    @ViewBuilder
    private func content(_ order: SellerOrderData) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                HStack {
                    Text(String(format: String(localized: "orderRef"), order.number))
                        .font(AzmnCairo.subheadline(.semibold))
                        .foregroundStyle(AzmnColors.textPrimary)
                    Spacer()
                    AzmnStatusChip(key: sellerOrderStatusText(order.status), tone: sellerOrderStatusTone(order.status))
                }

                AzmnSectionHeader(key: "recipientDetailsTitle")
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        if let name = order.recipientName {
                            AzmnKeyValue(name: String(localized: "recipientHint"), value: name)
                        }
                        if let phone = order.phone {
                            Text(phone)
                                .font(AzmnCairo.subheadline(.semibold))
                                .foregroundStyle(AzmnColors.textPrimary)
                        }
                        if !order.place.isEmpty {
                            AzmnKeyValue(name: String(localized: "shippingAddress"), value: order.place)
                        }
                    }
                }

                AzmnSectionHeader(key: "itemsTotal")
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                        ForEach(order.items) { line in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(line.title)
                                        .font(AzmnCairo.subheadline(.semibold))
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    Text(String(line.quantity) + " x " + line.variantLabel)
                                        .font(AzmnCairo.subheadline)
                                        .foregroundStyle(AzmnColors.textSecondary)
                                }
                                Spacer()
                                Text(AzmnMoney.egp(line.lineTotalPiastres))
                                    .font(AzmnCairo.subheadline(.semibold))
                                    .foregroundStyle(AzmnColors.textPrimary)
                            }
                        }
                        AzmnKeyValue(name: String(localized: "itemsTotal"), value: AzmnMoney.egp(order.merchandiseSubtotalPiastres))
                        AzmnKeyValue(name: String(localized: "shippingFee"), value: AzmnMoney.egp(order.shippingFeePiastres))
                    }
                }

                if let commission = order.commissionPiastres, let net = order.sellerNetPiastres {
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            AzmnKeyValue(name: String(localized: "commission"), value: AzmnMoney.egp(-commission))
                            AzmnKeyValue(name: String(localized: "sellerNet"), value: AzmnMoney.egp(net))
                            Text("sellerNetNote")
                                .font(AzmnCairo.subheadline)
                                .foregroundStyle(AzmnColors.textSecondary)
                        }
                    }
                }

                if let note = order.cancellationNote {
                    AzmnNotice(key: "cancellationRequested", tone: .warning)
                    Text(note)
                        .font(AzmnCairo.subheadline)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                if order.openDispute {
                    AzmnNotice(key: "disputeOpen", tone: .warning)
                }
                if let notice {
                    AzmnNotice(key: notice, tone: .info)
                }

                if let shipment = order.shipment {
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            Text(shipment.carrierName)
                                .font(AzmnCairo.subheadline(.semibold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            if let tracking = shipment.trackingNumber {
                                Text(String(format: String(localized: "trackingNumber"), tracking))
                                    .font(AzmnCairo.subheadline)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                            if shipment.hasWaybill {
                                Text("waybillAttached")
                                    .font(AzmnCairo.subheadline)
                                    .foregroundStyle(AzmnColors.success)
                            }
                        }
                    }
                }

                if showShipment {
                    SellerShipmentForm(
                        carrier: order.shipment?.carrierName ?? "",
                        tracking: order.shipment?.trackingNumber ?? "",
                        busy: busy == "SHIPMENT",
                        onCancel: { showShipment = false },
                        onSave: { carrier, tracking, shippedAt in
                            Task { await saveShipment(carrier: carrier, tracking: tracking, shippedAt: shippedAt) }
                        }
                    )
                }

                ForEach(SellerSteps.offered(order.allowedActions), id: \.self) { step in
                    AzmnPrimaryButton(key: sellerStepText(step), loading: busy == step, enabled: busy == nil) {
                        // FIX-CANCELREASON-01: accepting a cancellation needs the seller's own reason, so it opens the
                        // form instead of running straight away.
                        if step == "ACCEPT_CANCELLATION" {
                            askCancelReason = true
                        } else {
                            Task { await run(step) }
                        }
                    }
                }
                if askCancelReason {
                    CancellationReasonForm(
                        busy: busy == "ACCEPT_CANCELLATION",
                        onCancel: { askCancelReason = false },
                        onConfirm: { reason in Task { await run("ACCEPT_CANCELLATION", note: reason) } }
                    )
                }
                if order.allowedActions.contains("SAVE_SHIPMENT") && !showShipment {
                    AzmnSecondaryButton(key: order.shipment == nil ? "addShipment" : "editShipment") {
                        showShipment = true
                    }
                }
                if order.allowedActions.contains("MESSAGE_BUYER") {
                    // The server opens (or reuses) the conversation for this order and hands back its id, so the button
                    // lands on the real thread instead of a screen that has to guess it.
                    AzmnSecondaryButton(key: "messageBuyer") {
                        Task {
                            // The gateway takes the order's uuid; `order.id` is the server's text id. The view already
                            // parses the uuid once (`id`), so a malformed id stops here instead of at the gateway.
                            guard let orderId = id else {
                                failure = "not_found"
                                return
                            }
                            do {
                                let threadId = try await model.gateway.openStoreOrderConversation(orderId)
                                router.push(.feature(
                                    feature: "messaging",
                                    screen: "thread",
                                    args: ["threadId": threadId]
                                ))
                            } catch let refused as AuthFailure {
                                failure = AppModel.problemCode(refused)
                            } catch {
                                failure = "network"
                            }
                        }
                    }
                }
            }
            .padding(.bottom, AzmnSpacing.screen)
        }
    }

    private func load() async {
        guard let id else {
            failure = "not_found"
            return
        }
        failure = nil
        do {
            order = try await model.gateway.sellerOrder(id)
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }

    private func intent(_ step: String) -> IdempotencyIntent {
        if let existing = stepIntents[step] { return existing }
        let made = IdempotencyIntent()
        stepIntents[step] = made
        return made
    }

    private func run(_ step: String, note: String? = nil) async {
        guard let id else { return }
        let intent = intent(step)
        busy = step
        notice = nil
        do {
            order = try await model.gateway.runSellerOrderStep(id, step: step, note: note, idempotencyKey: intent.key)
            intent.onSuccess()
            if step == "ACCEPT_CANCELLATION" { askCancelReason = false }
            notice = "sellerStepConfirm"
        } catch let refused as AuthFailure {
            intent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            intent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = nil
    }

    private func saveShipment(carrier: String, tracking: String, shippedAt: Date) async {
        guard let id else { return }
        busy = "SHIPMENT"
        notice = nil
        do {
            order = try await model.gateway.saveSellerShipment(
                id,
                carrier: carrier,
                tracking: tracking.isEmpty ? nil : tracking,
                shippedAt: shippedAt,
                idempotencyKey: shipmentIntent.key
            )
            shipmentIntent.onSuccess()
            showShipment = false
        } catch let refused as AuthFailure {
            shipmentIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            shipmentIntent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = nil
    }
}

/// The shipment fields: who carried it, the number the carrier gave, and the day it went out. The day used to be whatever
/// the device clock said; it is now the seller's own choice, defaulting to today.
private struct SellerShipmentForm: View {
    let carrier: String
    let tracking: String
    let busy: Bool
    let onCancel: () -> Void
    let onSave: (String, String, Date) -> Void

    @State private var carrierName = ""
    @State private var trackingNumber = ""
    @State private var shippedAt = Date()

    var body: some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                AzmnSectionHeader(key: "shipmentDetails")
                AzmnField(key: "carrierHint", text: $carrierName)
                AzmnField(key: "trackingHint", text: $trackingNumber)
                DatePicker(
                    "dateLabel",
                    selection: $shippedAt,
                    in: ...AzmnShipDate.latest(today: Date()),
                    displayedComponents: .date
                )
                .datePickerStyle(.compact)
                .font(AzmnCairo.body(.regular))
                HStack(spacing: AzmnSpacing.sm) {
                    AzmnSecondaryButton(key: "cancel", action: onCancel)
                    AzmnPrimaryButton(
                        key: "save",
                        loading: busy,
                        enabled: carrierName.trimmingCharacters(in: .whitespaces).count >= 2 && !busy
                    ) {
                        onSave(
                            carrierName.trimmingCharacters(in: .whitespaces),
                            trackingNumber.trimmingCharacters(in: .whitespaces),
                            shippedAt
                        )
                    }
                }
            }
        }
        .onAppear {
            carrierName = carrier
            trackingNumber = tracking
        }
    }
}

/// FIX-CANCELREASON-01: the seller types the reason the server requires, in the same card the shipment form uses. The
/// confirm button stays disabled until the text passes `AzmnCancellationReason`, so the app can never send a note the
/// server would refuse, and it never invents one.
private struct CancellationReasonForm: View {
    let busy: Bool
    let onCancel: () -> Void
    let onConfirm: (String) -> Void
    @State private var reason = ""

    private var note: String? { AzmnCancellationReason.note(reason) }

    var body: some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                AzmnSectionHeader(key: "stepAcceptCancellation")
                Text("acceptCancellationConfirm")
                    .font(AzmnCairo.body(.regular))
                    .foregroundStyle(AzmnColors.textSecondary)
                AzmnField(key: "cancellationReasonHint", text: $reason)
                if !reason.isEmpty && note == nil {
                    Text("fieldRequired")
                        .font(AzmnCairo.caption(.regular))
                        .foregroundStyle(AzmnColors.error)
                }
                HStack(spacing: AzmnSpacing.sm) {
                    AzmnSecondaryButton(key: "cancel", action: onCancel)
                    AzmnPrimaryButton(key: "stepAcceptCancellation", loading: busy, enabled: note != nil && !busy) {
                        if let note { onConfirm(note) }
                    }
                }
            }
        }
    }
}
