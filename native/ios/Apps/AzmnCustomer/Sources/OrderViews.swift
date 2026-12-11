import AzmnCore
import UIKit
import AzmnSessionKit
import SwiftUI

/// The server's order status, in the app's own words. An unknown status shows as the server sent it.
func orderStatusKey(_ status: String) -> LocalizedStringKey? {
    switch status.uppercased() {
    case "PENDING_PAYMENT": return "statusPendingPayment"
    case "PAYMENT_UNDER_REVIEW": return "statusPaymentUnderReview"
    // Flutter's map (`common/status.dart:8-17`) has no `PROCESSING` case and words `PAID` as "in progress"; a status
    // the map does not know is drawn as the server sent it, in the neutral tone.
    case "PAID": return "statusProcessing"
    case "PARTIALLY_COMPLETED": return "statusPartiallyCompleted"
    case "COMPLETED": return "statusCompleted"
    case "CANCELLED": return "statusCancelled"
    case "CLOSED_UNFULFILLED": return "statusClosedUnfulfilled"
    default: return nil
    }
}

/// The tone each order status carries (`common/status.dart:8-17`). An unknown status is neutral.
func orderStatusTone(_ status: String) -> AzmnStatusChip.Tone {
    switch status.uppercased() {
    case "PENDING_PAYMENT", "PAYMENT_UNDER_REVIEW": return .warning
    case "PAID": return .info
    case "COMPLETED", "PARTIALLY_COMPLETED": return .success
    case "CANCELLED", "CLOSED_UNFULFILLED": return .danger
    default: return .neutral
    }
}

/// One store's part of the order in Flutter's words (`common/status.dart:19-31`): the steps as the buyer meets them,
/// not the server's own words. An unknown status is neutral.
func sellerOrderStatusChip(_ status: String) -> (LocalizedStringKey?, AzmnStatusChip.Tone) {
    switch status.uppercased() {
    case "PENDING_PAYMENT": return ("statusPendingPayment", .warning)
    case "PAYMENT_UNDER_REVIEW": return ("statusPaymentUnderReview", .warning)
    case "PAID": return ("stepPaymentConfirmed", .info)
    case "SELLER_CONFIRMED": return ("stepOrderConfirmed", .info)
    case "PROCESSING", "READY_TO_SHIP": return ("stepPreparing", .info)
    case "SHIPPED": return ("stepOnTheWay", .info)
    case "AWAITING_BUYER_RESPONSE", "DELIVERED": return ("stepDelivered", .success)
    case "COMPLETED": return ("statusCompleted", .success)
    case "DELIVERY_FAILED": return ("deliveryFailed", .danger)
    case "CANCELLED": return ("statusCancelled", .danger)
    default: return (nil, .neutral)
    }
}

/// Which refund state the chip words and tones (`common/status.dart:77-83`).
func refundStatusChip(_ status: String) -> (LocalizedStringKey, AzmnStatusChip.Tone) {
    switch status.uppercased() {
    // Neither paid nor failed: shown as "being verified", never as success or failure.
    case "TRANSFER_UNCERTAIN": return ("refundUncertain", .warning)
    case "COMPLETED", "PAID": return ("refundCompleted", .success)
    case "REJECTED", "FAILED", "CANCELLED": return ("refundNotPaid", .danger)
    default: return ("refundInProgress", .info)
    }
}

/// Where each server status sits on the buyer's timeline (`common/status.dart:95-105`).
private let orderRank: [String: Int] = [
    "PENDING_PAYMENT": 0,
    "PAYMENT_UNDER_REVIEW": 0,
    "PAID": 1,
    "SELLER_CONFIRMED": 2,
    "PROCESSING": 3,
    "READY_TO_SHIP": 3,
    "SHIPPED": 4,
    "AWAITING_BUYER_RESPONSE": 5,
    "DELIVERED": 5,
    "COMPLETED": 6,
]

/// Flutter's `trackingSteps` (`common/status.dart:111-141`): a step is done only when the server's status has reached
/// it, the next one is current and the rest wait. A cancelled order or a failed delivery ends the timeline with one
/// failed step carrying the reason. A step with no server time carries no time line.
func trackingSteps(order: OrderData, row: BuyerSellerOrderRowData) -> [AzmnTimelineStep] {
    if row.status == "CANCELLED" || row.status == "DELIVERY_FAILED" {
        return [
            AzmnTimelineStep(
                title: String(localized: "stepOrderPlaced"),
                state: .done,
                time: AzmnDate.dateTime(order.placedAt)
            ),
            AzmnTimelineStep(
                title: String(localized: row.status == "CANCELLED" ? "statusCancelled" : "deliveryFailed"),
                state: .failed,
                time: row.cancelledAt.map { AzmnDate.dateTime($0) },
                detail: row.cancelReasonAr
            ),
        ]
    }
    let rank = orderRank[row.status.uppercased()] ?? 0
    func at(_ needed: Int) -> AzmnStepState {
        if rank >= needed { return .done }
        return rank == needed - 1 ? .current : .pending
    }
    let onTheWay = row.shipmentStatus == "IN_TRANSIT"
    return [
        AzmnTimelineStep(
            title: String(localized: "stepOrderPlaced"),
            state: .done,
            time: AzmnDate.dateTime(order.placedAt)
        ),
        AzmnTimelineStep(
            title: String(localized: "stepPaymentConfirmed"),
            state: at(1),
            time: order.paymentConfirmedAt.map { AzmnDate.dateTime($0) }
        ),
        AzmnTimelineStep(title: String(localized: "stepOrderConfirmed"), state: at(2)),
        AzmnTimelineStep(title: String(localized: "stepPreparing"), state: at(3)),
        AzmnTimelineStep(
            title: String(localized: onTheWay ? "stepOnTheWay" : "stepShipped"),
            state: at(4),
            time: row.shippedAt.map { AzmnDate.dateTime($0) },
            detail: row.trackingNumber.map { String(format: String(localized: "trackingNumber"), $0) }
        ),
        AzmnTimelineStep(
            title: String(localized: "stepDelivered"),
            state: at(5),
            time: row.deliveredAt.map { AzmnDate.dateTime($0) }
        ),
        AzmnTimelineStep(
            title: String(localized: "stepCompleted"),
            state: rank >= 6 ? .done : (rank == 5 ? .current : .pending)
        ),
    ]
}

/// The four pills, in Flutter's order (`common/status.dart:86-93`).
enum OrderFilter: CaseIterable {
    case all, inProgress, delivered, cancelled

    var labelKey: LocalizedStringKey {
        switch self {
        case .all: return "all"
        case .inProgress: return "filterInProgress"
        case .delivered: return "filterDelivered"
        case .cancelled: return "filterCancelled"
        }
    }

    /// Flutter's `orderMatches` (`common/status.dart:88-93`): the same statuses in the same sets.
    func matches(_ status: String) -> Bool {
        switch self {
        case .all: return true
        case .inProgress: return ["PENDING_PAYMENT", "PAYMENT_UNDER_REVIEW", "PAID"].contains(status)
        case .delivered: return ["COMPLETED", "PARTIALLY_COMPLETED"].contains(status)
        case .cancelled: return ["CANCELLED", "CLOSED_UNFULFILLED"].contains(status)
        }
    }
}

/// The orders tab (`orders_screens.dart:21-99`): search, the four status pills, the order cards, and the load-more
/// button the server pages with. Signed out it is the way into sign-in, not an empty list.
struct OrdersView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter

    @State private var items: [OrderSummaryData] = []
    @State private var page = 1
    @State private var loading = true
    @State private var failure: String?
    @State private var more = true
    @State private var filter = OrderFilter.all
    @State private var query = ""

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if model.session == nil {
                    // Flutter's signed-out state (`orders_screens.dart:39-41`): the way in, not an empty list.
                    AzmnMessageState(titleKey: "signInPromptTitle", bodyKey: "signInPromptBody", actionKey: "signIn") {
                        router.openLogin()
                    }
                } else {
                    // The box and the pills narrow the page the server sent; they do not ask the server again.
                    SearchBar(
                        initial: "",
                        hintKey: "searchOrdersHint",
                        onChange: { query = $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() },
                        onSubmit: { _ in }
                    )
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: AzmnSpacing.xs) {
                            ForEach(OrderFilter.allCases, id: \.self) { option in
                                OrderPill(key: option.labelKey, selected: option == filter) { filter = option }
                            }
                        }
                    }
                    content
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.vertical, AzmnSpacing.md)
        }
        .background(AzmnColors.background)
        .navigationTitle("myOrders")
        .refreshable { await load(1) }
        .task { await load(1) }
    }

    /// Flutter's `shown` (`orders_screens.dart:70`): the pills and the box filter the page in hand.
    private var shown: [OrderSummaryData] {
        items.filter { filter.matches($0.status) && (query.isEmpty || $0.number.uppercased().contains(query)) }
    }

    @ViewBuilder
    private var content: some View {
        if items.isEmpty && loading {
            ProgressView().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
        } else if items.isEmpty, let failure {
            AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                Task { await load(1) }
            }
        } else if shown.isEmpty {
            // Flutter offers "browse products" only when there is nothing at all, not when a filter hides it.
            AzmnMessageState(titleKey: "ordersEmptyTitle", actionKey: items.isEmpty ? "browseProducts" : nil) {
                router.select(.categories, signedIn: model.session != nil)
            }
        } else {
            ForEach(shown) { order in
                Button {
                    router.push(.feature(feature: "orders", screen: "detail", args: ["orderId": order.id.uuidString]))
                } label: {
                    orderCard(order)
                }
                .buttonStyle(.plain)
            }
            if more {
                AzmnSecondaryButton(key: "loadMore") {
                    Task { await load(page + 1) }
                }
            }
        }
    }

    /// Flutter's `EdmnOrderCard` (`cards.dart:832-905`): the number with the status chip beside it, the date without a
    /// time, up to three thumbnails with the total beside them, and the row arrow.
    private func orderCard(_ order: OrderSummaryData) -> some View {
        HStack(alignment: .center, spacing: AzmnSpacing.xs) {
            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                HStack(spacing: AzmnSpacing.xs) {
                    Text("#\(order.number)")
                        .font(AzmnCairo.subheadline(.bold))
                        .foregroundStyle(AzmnColors.textPrimary)
                    Spacer(minLength: 0)
                    if let key = orderStatusKey(order.status) {
                        AzmnStatusChip(key: key, tone: orderStatusTone(order.status))
                    } else {
                        AzmnStatusChip(tone: orderStatusTone(order.status), raw: order.status)
                    }
                }
                Text(AzmnDate.date(order.placedAt)).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                HStack(spacing: AzmnSpacing.xs) {
                    ForEach(Array(order.thumbnails.prefix(3).enumerated()), id: \.offset) { thumb in
                        AzmnThumb(url: thumb.element)
                    }
                    Spacer(minLength: 0)
                    Text(AzmnMoney.egp(order.grandTotalPiastres))
                        .font(AzmnCairo.subheadline(.semibold))
                        .foregroundStyle(AzmnColors.textPrimary)
                }
            }
            AzmnIcons.glyph(AzmnIcons.chevronRightRounded, size: AzmnSizes.icon)
                .foregroundStyle(AzmnColors.textSecondary)
        }
        .padding(AzmnSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AzmnColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.card))
    }

    private func load(_ next: Int) async {
        loading = true
        failure = nil
        do {
            let page = try await model.gateway.orders(page: next)
            items = next == 1 ? page : items + page
            self.page = next
            more = page.count >= 20
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
        loading = false
    }
}

/// Flutter's `EdmnFilterPills` (`controls.dart`, a `ChoiceChip`): the selected pill is the primary fill, the others sit
/// on the app's surface colour with no border.
private struct OrderPill: View {
    let key: LocalizedStringKey
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(key)
                .font(AzmnCairo.subheadline(.semibold))
                .padding(.horizontal, AzmnSpacing.sm)
                .padding(.vertical, AzmnSpacing.xxs)
        }
        .foregroundStyle(selected ? AzmnColors.onPrimary : AzmnColors.textPrimary)
        .background(selected ? AzmnColors.primary : AzmnColors.surface)
        .clipShape(Capsule())
    }
}

/// The order page: what it costs, what state it is in, and the one action the server allows.
struct OrderDetailView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter
    let orderId: UUID

    @State private var order: OrderData?
    @State private var failure: String?
    @State private var cancelled = false
    @State private var confirmingCancel = false
    @State private var cancelIntent = IdempotencyIntent()
    @State private var receiptBusy = false
    @State private var receiptFailure = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                if let order {
                    // Flutter's header (`orders_screens.dart:151-163`): the number in the section face, the grand total
                    // in `priceLarge`, the placed date, and the status as a chip beside them.
                    AzmnCard {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                Text("orderRef \(order.number)")
                                    .font(AzmnCairo.font(size: 20, weight: .heavy))
                                    .lineSpacing(7)
                                    .foregroundStyle(AzmnColors.textPrimary)
                                Text(AzmnMoney.egp(order.grandTotalPiastres))
                                    .font(AzmnType.priceLarge.font)
                                    .foregroundStyle(AzmnColors.textPrimary)
                                Text(AzmnDate.dateTime(order.placedAt))
                                    .font(AzmnCairo.caption)
                                    .foregroundStyle(AzmnColors.textSecondary)
                                if cancelled {
                                    Text("orderCancelled").font(AzmnCairo.caption).foregroundStyle(AzmnColors.success)
                                }
                            }
                            Spacer(minLength: AzmnSpacing.xs)
                            if let key = orderStatusKey(order.status) {
                                AzmnStatusChip(key: key, tone: orderStatusTone(order.status))
                            } else {
                                AzmnStatusChip(tone: orderStatusTone(order.status), raw: order.status)
                            }
                        }
                    }
                    // Flutter's download button (`orders_screens.dart:142-153`), directly under the header and above
                    // any cancellation reason. The bytes come from the server; nothing is built on the phone.
                    AzmnSecondaryButton(key: "downloadReceipt", loading: receiptBusy, icon: AzmnIcons.receiptLongRounded) {
                        Task { await downloadReceipt(order) }
                    }
                    if receiptFailure {
                        // Flutter shows this in a snackbar (`orders_screens.dart:149-151`); the native app has no
                        // snackbar host, so the same words sit under the button in the danger tone and clear on the
                        // next attempt.
                        AzmnNoticeBox(tone: .danger, content: Text("receiptFailed"))
                    }
                    if let reason = order.cancelReasonAr {
                        AzmnNoticeBox(tone: .danger, content: Text(reason))
                    }
                    AzmnSectionHeader(key: "orderSummary")
                    totalRow("itemsTotal", order.merchandiseTotalPiastres)
                    totalRow("shippingFee", order.shippingTotalPiastres)
                    if order.buyerFeeTotalPiastres > 0 {
                        totalRow("buyerFee", order.buyerFeeTotalPiastres)
                    }
                    if order.discountTotalPiastres > 0 {
                        totalRow("discount", -order.discountTotalPiastres)
                    }
                    totalRow("total", order.grandTotalPiastres, strong: true)
                    if order.canCancelUnpaid {
                        AzmnSecondaryButton(key: "cancelOrder") { confirmingCancel = true }
                    }
                    if let payment = order.payment {
                        AzmnSectionHeader(key: "paymentTitle")
                        AzmnCard {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                                HStack {
                                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                        Text("amountDue").font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                                        Text(AzmnMoney.egp(payment.amountDuePiastres))
                                            .font(AzmnCairo.title3(.semibold))
                                            .foregroundStyle(AzmnColors.primary)
                                    }
                                    Spacer()
                                    AzmnStatusChip(
                                        key: paymentStatusKey(payment.status),
                                        tone: paymentStatusTone(payment.status)
                                    )
                                }
                                if payment.isTest {
                                    Text("testPaymentNotice")
                                        .font(AzmnCairo.caption)
                                        .foregroundStyle(AzmnColors.textSecondary)
                                }
                                if payment.status == "AWAITING_PAYMENT" || payment.status == "REJECTED" {
                                    Text("payBefore \(AzmnDate.dateTime(payment.dueAt))")
                                        .font(AzmnCairo.caption)
                                        .foregroundStyle(AzmnColors.textSecondary)
                                }
                                if payment.canSubmitProof {
                                    AzmnPrimaryButton(key: "payNow") {
                                        router.push(.feature(
                                            feature: "payments",
                                            screen: "payment",
                                            args: ["paymentId": payment.id.uuidString]
                                        ))
                                    }
                                }
                            }
                        }
                    }
                    ForEach(order.sellerOrders) { row in
                        sellerOrderCard(row, order: order)
                    }
                } else if let failure {
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                        Task { await load() }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("orderDetails")
        // Flutter asks before cancelling (`orders_screens.dart:211-217`): it cannot be undone.
        .alert("cancelOrder", isPresented: $confirmingCancel) {
            Button("cancel", role: .cancel) {}
            Button("cancelOrder", role: .destructive) { Task { await cancel() } }
        } message: {
            Text("cancelOrderConfirm")
        }
        .task { await load() }
    }

    /// One store's part of the order and the actions the server allows on it. A button exists only when the server's
    /// `allowedActions` names it, so the app never offers a step the order is not in.
    private func sellerOrderCard(_ row: BuyerSellerOrderRowData, order: OrderData) -> some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                HStack {
                    Text("sellerOrderLabel \(row.storeName)")
                        .font(AzmnCairo.subheadline(.semibold))
                        .foregroundStyle(AzmnColors.textPrimary)
                    Spacer(minLength: AzmnSpacing.xs)
                    let (statusKey, statusTone) = sellerOrderStatusChip(row.status)
                    if let statusKey {
                        AzmnStatusChip(key: statusKey, tone: statusTone)
                    } else {
                        AzmnStatusChip(tone: statusTone, raw: row.status)
                    }
                }
                // Flutter's thumbnail strip and item lines (`orders_screens.dart:265-289`): what was ordered, in the
                // order it was ordered, with each line's own total.
                if !row.items.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: AzmnSpacing.xs) {
                            ForEach(row.items) { item in
                                AzmnThumb(url: item.imageUrl)
                            }
                        }
                    }
                }
                ForEach(row.items) { item in
                    HStack(alignment: .top) {
                        Text(verbatim: "\(item.quantity) x \(item.title)")
                            .font(AzmnCairo.footnote)
                            .foregroundStyle(AzmnColors.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: AzmnSpacing.xs)
                        Text(AzmnMoney.egp(item.lineTotalPiastres))
                            .font(AzmnCairo.footnote(.bold))
                            .foregroundStyle(AzmnColors.textPrimary)
                    }
                }
                // Flutter's order-status block (`orders_screens.dart:291-299`): the server's own steps, then the
                // tracking number when the shipment has one.
                AzmnSectionHeader(key: "orderStatus")
                AzmnTrackingTimeline(steps: trackingSteps(order: order, row: row))
                if let tracking = row.trackingNumber {
                    AzmnSecondaryButton(key: "copyTrackingNumber") {
                        UIPasteboard.general.string = tracking
                    }
                }
                if row.cancellationPending {
                    AzmnNoticeBox(tone: .warning, content: Text("cancellationRequested"))
                }
                if row.openDispute {
                    AzmnNoticeBox(tone: .warning, content: Text("disputeOpen"))
                }
                ForEach(row.refunds) { refund in
                    HStack {
                        Text("refundStatus").font(AzmnCairo.footnote).foregroundStyle(AzmnColors.textSecondary)
                        Spacer(minLength: AzmnSpacing.xs)
                        Text(AzmnMoney.egp(refund.amountPiastres))
                            .font(AzmnCairo.footnote(.bold))
                            .foregroundStyle(AzmnColors.textPrimary)
                        let (refundKey, refundTone) = refundStatusChip(refund.status)
                        AzmnStatusChip(key: refundKey, tone: refundTone)
                    }
                }
                if row.allows("REQUEST_RETURN") {
                    AzmnSecondaryButton(key: "requestReturn") {
                        router.push(.feature(
                            feature: "orders",
                            screen: "returnRequest",
                            args: ["sellerOrderId": row.id.uuidString]
                        ))
                    }
                }
                if row.allows("WRITE_REVIEW") {
                    AzmnSecondaryButton(key: "writeReview") {
                        router.push(.feature(
                            feature: "orders",
                            screen: "review",
                            args: ["sellerOrderId": row.id.uuidString]
                        ))
                    }
                }
                if row.allows("OPEN_DISPUTE") {
                    AzmnSecondaryButton(key: "openDispute") {
                        router.push(.feature(
                            feature: "orders",
                            screen: "openDispute",
                            args: ["sellerOrderId": row.id.uuidString]
                        ))
                    }
                }
                if row.allows("REPORT_PROBLEM") {
                    AzmnSecondaryButton(key: "reportProblem") {
                        router.push(.feature(
                            feature: "orders",
                            screen: "problem",
                            args: ["sellerOrderId": row.id.uuidString]
                        ))
                    }
                }
                // Flutter links to the returns and disputes already open on this part (`orders_screens.dart:351-358`).
                ForEach(row.returns) { entry in
                    Button {
                        router.push(.feature(feature: "returns", screen: "detail", args: ["returnId": entry.id.uuidString]))
                    } label: {
                        Text(verbatim: String(localized: "returnLabel") + " #" + entry.number)
                            .font(AzmnCairo.footnote(.semibold))
                            .foregroundStyle(AzmnColors.primary)
                    }
                }
                ForEach(row.disputes) { entry in
                    Button {
                        router.push(.feature(feature: "disputes", screen: "detail", args: ["disputeId": entry.id.uuidString]))
                    } label: {
                        Text(verbatim: String(localized: "disputeLabel") + " #" + entry.number)
                            .font(AzmnCairo.footnote(.semibold))
                            .foregroundStyle(AzmnColors.primary)
                    }
                }
                if row.allows("CONFIRM_RECEIPT") {
                    AzmnSecondaryButton(key: "confirmReceipt") {
                        router.push(.feature(
                            feature: "orders",
                            screen: "confirmReceipt",
                            args: ["sellerOrderId": row.id.uuidString]
                        ))
                    }
                }
            }
        }
    }

    private func totalRow(_ key: LocalizedStringKey, _ piastres: Int, strong: Bool = false) -> some View {
        HStack {
            Text(key).font(strong ? AzmnCairo.subheadline(.semibold) : AzmnCairo.footnote).foregroundStyle(AzmnColors.textPrimary)
            Spacer()
            Text(AzmnMoney.egp(piastres)).font(strong ? AzmnCairo.headline(.bold) : AzmnCairo.footnote).foregroundStyle(AzmnColors.textPrimary)
        }
    }

    private func load() async {
        failure = nil
        do {
            order = try await model.gateway.order(id: orderId)
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
    }

    /// Flutter's download (`orders_screens.dart:145-152`): fetch the bytes, then hand them to the system sheet under
    /// the order's own file name. A failure is a notice, not a silent no-op. Main actor because the sheet and the
    /// button's state are the UI's.
    @MainActor
    private func downloadReceipt(_ order: OrderData) async {
        receiptFailure = false
        receiptBusy = true
        defer { receiptBusy = false }
        do {
            let bytes = try await model.gateway.orderReceipt(id: order.id)
            FilePicking.shared.share(name: "receipt-\(order.number).pdf", bytes: bytes)
        } catch {
            receiptFailure = true
        }
    }

    private func cancel() async {
        failure = nil
        do {
            try await model.gateway.cancelUnpaidOrder(id: orderId, idempotencyKey: cancelIntent.key)
            cancelIntent.onSuccess()
            cancelled = true
            await load()
        } catch let failureCode as AuthFailure {
            cancelIntent.onFailure(code: AppModel.problemCode(failureCode))
            failure = AppModel.problemCode(failureCode)
        } catch {
            cancelIntent.onFailure(code: nil)
            failure = "network"
        }
    }
}
