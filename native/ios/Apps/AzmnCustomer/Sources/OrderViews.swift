import AzmnCore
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

/// The orders tab: newest first, the way the server pages them. A tap opens the order.
struct OrdersView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter

    @State private var items: [OrderSummaryData] = []
    @State private var page = 1
    @State private var loading = true
    @State private var failure: String?
    @State private var more = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if items.isEmpty && loading {
                    ProgressView().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                } else if items.isEmpty, let failure {
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                        Task { await load(1) }
                    }
                } else if items.isEmpty {
                    AzmnMessageState(titleKey: "ordersEmptyTitle", actionKey: "browseProducts") {
                        router.select(.categories, signedIn: model.session != nil)
                    }
                } else {
                    ForEach(items) { order in
                        Button {
                            router.push(.feature(feature: "orders", screen: "detail", args: ["orderId": order.id.uuidString]))
                        } label: {
                            row(order)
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
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("myOrders")
        .task { await load(1) }
    }

    private func row(_ order: OrderSummaryData) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                Text("orderRef \(order.number)").font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                if let key = orderStatusKey(order.status) {
                    Text(key).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                } else {
                    Text(order.status).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                }
                Text(AzmnDate.date(order.placedAt)).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
            }
            Spacer()
            Text(AzmnMoney.egp(order.grandTotalPiastres)).font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.textPrimary)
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
                        sellerOrderCard(row)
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
    private func sellerOrderCard(_ row: BuyerSellerOrderRowData) -> some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                Text("sellerOrderLabel \(row.storeName)")
                    .font(AzmnCairo.subheadline(.semibold))
                    .foregroundStyle(AzmnColors.textPrimary)
                if let key = orderStatusKey(row.status) {
                    Text(key).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                } else {
                    Text(row.status).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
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
