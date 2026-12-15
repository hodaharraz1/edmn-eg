import AzmnCore
import AzmnSessionKit
import SwiftUI

/// Filing a return. The server decides what is returnable, which reasons are open and who pays the shipping, so the
/// screen asks for the options first and draws only what the answer allows. Evidence photos are the one field this
/// package does not fill (the picker is its own package), so a reason that demands them is shown as unavailable rather
/// than accepted and refused later.
struct ReturnRequestView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter
    let sellerOrderId: String

    @State private var options: ReturnOptionsData?
    @State private var quantities: [UUID: Int] = [:]
    @State private var reason: String?
    @State private var text = ""
    @State private var loading = true
    @State private var saving = false
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var intent = IdempotencyIntent()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let options {
                    if !options.eligible {
                        AzmnNotice(key: blockedKey(options.blockReason), tone: .warning)
                    } else {
                        AzmnSectionHeader(key: "whichItems")
                        ForEach(options.items) { item in
                            if (options.returnableQuantity[item.orderItemId] ?? 0) > 0 {
                                itemRow(item, options)
                            }
                        }
                        AzmnSectionHeader(key: "returnReason")
                        ForEach(options.reasons) { option in
                            reasonRow(option)
                        }
                        AzmnField(
                            key: "returnDescriptionHint",
                            text: $text,
                            isError: !text.isEmpty && trimmedCount < 10,
                            supporting: !text.isEmpty && trimmedCount < 10 ? "describeMore" : nil
                        )
                        Text(shippingKey(options.returnShippingPayer))
                            .font(AzmnCairo.caption)
                            .foregroundStyle(AzmnColors.textSecondary)
                        AzmnNotice(key: "returnRefundNote", tone: .info)
                        if let notice {
                            AzmnNotice(key: notice, tone: .warning)
                        }
                        if let failure {
                            AzmnNotice(key: problemKey(failure), tone: .danger)
                        }
                        AzmnPrimaryButton(key: "sendReturnRequest", loading: saving, enabled: canSend) {
                            Task { await send() }
                        }
                    }
                } else if loading {
                    AzmnSpinner().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                } else if let failure {
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                        Task { await load() }
                    }
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("requestReturn")
        .task(id: sellerOrderId) { await load() }
    }

    private var trimmedCount: Int {
        text.trimmingCharacters(in: .whitespacesAndNewlines).count
    }

    private var chosen: [(orderItemId: UUID, quantity: Int)] {
        quantities.filter { $0.value > 0 }.map { (orderItemId: $0.key, quantity: $0.value) }
    }

    /// The button is live only when the server would take the request: a reason, a quantity, and a description of the
    /// length the contract asks for.
    private var canSend: Bool {
        !saving && reason != nil && !chosen.isEmpty && trimmedCount >= 10
    }

    private func itemRow(_ item: ReturnItemData, _ options: ReturnOptionsData) -> some View {
        let returnable = options.returnableQuantity[item.orderItemId] ?? 0
        let picked = quantities[item.orderItemId] ?? 0
        return AzmnCard {
            HStack {
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    Text(item.title).font(AzmnCairo.body(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                    Text(azmnFormat("returnableOf", returnable, item.quantity))
                        .font(AzmnCairo.caption)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                Spacer()
                HStack(spacing: AzmnSpacing.sm) {
                    Button {
                        quantities[item.orderItemId] = max(0, picked - 1)
                    } label: {
                        Text("-").font(AzmnCairo.headline)
                    }
                    .disabled(picked == 0)
                    Text("\(picked)").font(AzmnCairo.body(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                    Button {
                        quantities[item.orderItemId] = min(returnable, picked + 1)
                    } label: {
                        Text("+").font(AzmnCairo.headline)
                    }
                    .disabled(picked >= returnable)
                }
            }
        }
    }

    /// A reason the server closed, or one that needs photos, is drawn and disabled: the buyer sees it exists and why it
    /// cannot be used here, instead of it being silently absent from the list.
    private func reasonRow(_ option: ReturnReasonOptionData) -> some View {
        let usable = option.available && !option.requiresEvidence
        return Button {
            guard usable else { return }
            reason = option.code
        } label: {
            AzmnCard {
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    HStack {
                        Text(returnReasonLabel(option.code))
                            .font(AzmnCairo.body(.semibold))
                            .foregroundStyle(usable ? AzmnColors.textPrimary : AzmnColors.disabled)
                        Spacer()
                        if reason == option.code {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(AzmnColors.primary)
                        }
                    }
                    if !option.available {
                        Text("reasonWindowClosed").font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                    } else if option.requiresEvidence {
                        Text("photosRequired").font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!usable)
    }

    private func blockedKey(_ blockReason: String?) -> LocalizedStringKey {
        switch blockReason {
        case "NOT_DELIVERED": return "returnNotDelivered"
        case "WINDOW_CLOSED": return "returnWindowClosed"
        default: return "returnNothingLeft"
        }
    }

    private func shippingKey(_ payer: String) -> LocalizedStringKey {
        payer == "SELLER" ? "returnShipSellerPays" : "returnShipBuyerPays"
    }

    private func load() async {
        loading = true
        failure = nil
        do {
            options = try await model.gateway.returnOptions(sellerOrderId: routeUUID(sellerOrderId))
        } catch let code as AuthFailure {
            failure = AppModel.problemCode(code)
        } catch {
            failure = "network"
        }
        loading = false
    }

    private func send() async {
        guard let reason, !chosen.isEmpty else {
            notice = "chooseItemToReturn"
            return
        }
        guard trimmedCount >= 10 else {
            notice = "describeMore"
            return
        }
        saving = true
        failure = nil
        notice = nil
        do {
            let created = try await model.gateway.createReturn(
                sellerOrderId: routeUUID(sellerOrderId),
                reason: reason,
                description: text.trimmingCharacters(in: .whitespacesAndNewlines),
                items: chosen,
                idempotencyKey: intent.key
            )
            intent.onSuccess()
            router.push(.feature(feature: "returns", screen: "detail", args: ["returnId": created.id.uuidString]))
        } catch let code as AuthFailure {
            intent.onFailure(code: AppModel.problemCode(code))
            failure = AppModel.problemCode(code)
        } catch {
            intent.onFailure(code: nil)
            failure = "network"
        }
        saving = false
    }
}
