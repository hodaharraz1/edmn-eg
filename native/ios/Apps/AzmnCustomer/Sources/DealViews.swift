import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The protected-deal hub: the deals the server says this account is part of, split the way it splits them. Nothing is
/// filtered on the phone beyond open and closed, because the status word is the server's and it may add more.
struct DealsView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var deals: [DealSummaryData] = []
    @State private var loading = true
    @State private var failure: String?
    @State private var closed = false

    private var shown: [DealSummaryData] {
        deals.filter { closed ? dealIsClosed($0.status) : !dealIsClosed($0.status) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                HStack(spacing: AzmnSpacing.xs) {
                    FilterButton(key: "dealsActive", selected: !closed) { closed = false }
                    FilterButton(key: "dealsClosed", selected: closed) { closed = true }
                }
                HStack(spacing: AzmnSpacing.xs) {
                    AzmnSecondaryButton(key: "haveInvitation") {
                        router.push(.feature(feature: "deals", screen: "join", args: [:]))
                    }
                    AzmnPrimaryButton(key: "newDeal") {
                        router.push(.feature(feature: "deals", screen: "new", args: [:]))
                    }
                }
                if model.session == nil {
                    // APP-08: the home banner opens this hub signed out too. `load()` only runs with a session, so the
                    // spinner never ended; show the way in instead, as the orders screen does.
                    AzmnMessageState(titleKey: "signInPromptTitle", bodyKey: "signInPromptBody", actionKey: "signIn") {
                        router.openLogin()
                    }
                } else if loading {
                    AzmnSpinner().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                } else if let failure {
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                        Task { await load() }
                    }
                } else if shown.isEmpty {
                    AzmnMessageState(titleKey: "noDeals", bodyKey: "dealHubBody")
                } else {
                    ForEach(shown) { deal in
                        Button {
                            router.push(.feature(feature: "deals", screen: "detail", args: ["dealId": deal.id.uuidString]))
                        } label: {
                            AzmnCard {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    HStack {
                                        Text(deal.title).font(AzmnCairo.body(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                                        Spacer()
                                        AzmnStatusChip(key: dealStatusKey(deal.status, role: deal.role), tone: dealStatusTone(deal.status))
                                    }
                                    Text("\(deal.ref)  \(deal.role == "BUYER" ? String(localized: "dealRoleBuyer") : String(localized: "dealRoleSeller"))")
                                        .font(AzmnCairo.caption)
                                        .foregroundStyle(AzmnColors.textSecondary)
                                    if let total = deal.totalPiastres {
                                        Text(AzmnMoney.egp(total)).font(AzmnCairo.body).foregroundStyle(AzmnColors.textPrimary)
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("protectedDeal")
        .task(id: model.session?.userId) {
            if model.session != nil { await load() }
        }
    }

    private func load() async {
        loading = true
        failure = nil
        do {
            deals = try await model.gateway.deals()
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
        loading = false
    }
}

private struct FilterButton: View {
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
        .background(selected ? AzmnColors.primary : AzmnColors.subtle)
        .clipShape(Capsule())
    }
}

/// One deal: what it is, what it costs each side, what the terms history says, and the actions the server allows this
/// account right now. The buttons are the server's list, not a guess from the status.
struct DealDetailView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter
    let dealId: String

    @State private var deal: DealData?
    // One key per money action: a retry after a lost response must carry the same key, or the deal pays twice.
    @State private var paymentIntent = MoneyIntent()
    @State private var receiptIntent = MoneyIntent()
    @State private var loading = true
    @State private var failure: String?
    @State private var busy = false
    @State private var actionFailure: String?
    @State private var code: DealDeliveryCodeData?
    @State private var inviteLink: String?
    @State private var showPrompt = false
    @State private var promptText = ""
    @State private var showShipPrompt = false
    @State private var shipNote = ""
    // One key per action, like the money intents above: the two actions keep separate keys so a retry of one is never
    // sent under the other's key.
    @State private var notReceivedIntent = IdempotencyIntent()
    @State private var acceptChangeIntent = IdempotencyIntent()
    @State private var rejectChangeIntent = IdempotencyIntent()
    @State private var shippedIntent = IdempotencyIntent()
    @State private var showOffer = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                if let deal {
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            HStack {
                                Text(deal.title).font(AzmnCairo.title3(.bold)).foregroundStyle(AzmnColors.textPrimary)
                                Spacer()
                                AzmnStatusChip(key: dealStatusKey(deal.status, role: deal.role), tone: dealStatusTone(deal.status))
                            }
                            Text(deal.ref).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                            if let description = deal.description {
                                Text(description).font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary)
                            }
                            AzmnKeyValue(name: String(localized: "dealQuantity"), value: String(deal.quantity))
                            if let deadline = deal.deliveryDeadline {
                                AzmnKeyValue(name: String(localized: "dealDeadlineHint"), value: AzmnDate.date(deadline))
                            }
                        }
                    }
                    if deal.financialHold {
                        AzmnNotice(key: "dealOnHold", tone: .warning)
                    }
                    moneyCard(deal)
                    if !deal.terms.history.isEmpty {
                        AzmnSectionHeader(key: "dealTermsHistory")
                        ForEach(deal.terms.history) { version in
                            AzmnCard {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    Text("v\(version.version) - \(String(localized: termsStatusKey(version.status)))")
                                        .font(AzmnCairo.subheadline(.semibold))
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    if let message = version.message {
                                        Text(message).font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary)
                                    }
                                    Text(AzmnDate.date(version.createdAt)).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                                }
                            }
                        }
                    }
                    if let actionFailure {
                        AzmnNotice(key: problemKey(actionFailure), tone: .danger)
                    }
                    actions(deal)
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
        .navigationTitle("protectedDeal")
        .task(id: dealId) { await load() }
    }

    @ViewBuilder
    private func moneyCard(_ deal: DealData) -> some View {
        let total = deal.role == "BUYER" ? deal.money.buyerPaysPiastres : deal.money.sellerReceivesPiastres
        if let total {
            AzmnCard {
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    AzmnKeyValue(name: String(localized: "itemsTotal"), value: AzmnMoney.egp(deal.money.goodsTotalPiastres ?? 0))
                    if let shipping = deal.money.shippingFeePiastres, shipping > 0 {
                        AzmnKeyValue(name: String(localized: "shippingFee"), value: AzmnMoney.egp(shipping))
                    }
                    if deal.role == "BUYER" {
                        AzmnKeyValue(name: String(localized: "buyerFee"), value: AzmnMoney.egp(deal.money.buyerFeePiastres ?? 0))
                    } else {
                        AzmnKeyValue(name: String(localized: "commission"), value: AzmnMoney.egp(-(deal.money.sellerFeePiastres ?? 0)))
                    }
                    AzmnKeyValue(
                        name: deal.role == "BUYER" ? String(localized: "dealBuyerPays") : String(localized: "dealSellerReceives"),
                        value: AzmnMoney.egp(total)
                    )
                    Text(moneyBasisKey(deal.money.basis)).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                }
            }
        }
    }

    @ViewBuilder
    private func actions(_ deal: DealData) -> some View {
        let allowed = Set(deal.allowedActions)
        VStack(spacing: AzmnSpacing.xs) {
            if allowed.contains("START_PAYMENT") {
                AzmnPrimaryButton(key: "payNow", loading: busy) {
                    run(paymentIntent) { _ = try await self.model.gateway.startDealPayment(dealId: deal.id, method: "INSTAPAY", key: paymentIntent.key) }
                }
            }
            if allowed.contains("SUBMIT_OFFER") {
                AzmnPrimaryButton(key: "makeOffer", loading: busy) { showOffer = true }
            }
            if allowed.contains("CONFIRM_RECEIPT") {
                AzmnPrimaryButton(key: "confirmReceipt", loading: busy) {
                    run(receiptIntent) { _ = try await self.model.gateway.confirmDealReceipt(dealId: deal.id, key: receiptIntent.key) }
                }
            }
            if allowed.contains("RESPOND_TO_CHANGE_REQUEST"), let version = deal.terms.currentVersion {
                if let message = deal.terms.latestMessage, !message.isEmpty {
                    AzmnNotice(key: azmnFormatKey("dealChangeRequested", message), tone: .warning)
                }
                AzmnPrimaryButton(key: "acceptChange", loading: busy) {
                    run(acceptChangeIntent) {
                        try await self.model.gateway.respondDealChangeRequest(
                            dealId: deal.id,
                            version: version,
                            decision: "ACCEPT",
                            idempotencyKey: acceptChangeIntent.key
                        )
                    }
                }
                AzmnSecondaryButton(key: "rejectChange") {
                    run(rejectChangeIntent) {
                        try await self.model.gateway.respondDealChangeRequest(
                            dealId: deal.id,
                            version: version,
                            decision: "REJECT",
                            idempotencyKey: rejectChangeIntent.key
                        )
                    }
                }
            }
            if allowed.contains("MARK_SHIPPED") {
                AzmnSecondaryButton(key: "markShippedDeal") { showShipPrompt = true }
            }
            if allowed.contains("SHOW_DELIVERY_CODE") {
                AzmnSecondaryButton(key: "showDeliveryCode") {
                    Task {
                        do { code = try await model.gateway.deliveryCode(dealId: deal.id) }
                        catch { actionFailure = "network" }
                    }
                }
            }
            if allowed.contains("INVITE") {
                AzmnSecondaryButton(key: "inviteSeller") {
                    Task {
                        do { inviteLink = try await model.gateway.inviteSeller(dealId: deal.id, acceptTerms: true) }
                        catch { actionFailure = "network" }
                    }
                }
            }
            if allowed.contains("REPORT_NOT_RECEIVED") {
                AzmnSecondaryButton(key: "problemNotReceived") { showPrompt = true }
            }
            if allowed.contains("CANCEL") {
                AzmnSecondaryButton(key: "cancelDeal") { showPrompt = true }
            }
        }
        .alert("showDeliveryCode", isPresented: Binding(get: { code != nil }, set: { if !$0 { code = nil } })) {
            Button("cancel", role: .cancel) { code = nil }
        } message: {
            if let code {
                Text(code.available ? (code.code ?? "") : String(localized: "noActiveCode"))
            }
        }
        .alert("inviteSeller", isPresented: Binding(get: { inviteLink != nil }, set: { if !$0 { inviteLink = nil } })) {
            Button("cancel", role: .cancel) { inviteLink = nil }
        } message: {
            Text(inviteLink ?? "")
        }
        .sheet(isPresented: $showPrompt) {
            PromptSheet(key: "problemNotReceived", text: $promptText) { text in
                showPrompt = false
                run(notReceivedIntent) {
                    _ = try await self.model.gateway.reportDealNotReceived(
                        dealId: deal.id,
                        description: text,
                        idempotencyKey: notReceivedIntent.key
                    )
                }
            }
        }
        // The server wants a note with a shipment, so the button asks for one the way the problem sheet does. The
        // waybill photo is optional and its picker is not in this package, which leaves a complete shipment.
        .sheet(isPresented: $showOffer) {
            NavigationStack {
                DealOfferView(model: model, dealId: deal.id, first: deal.status == "SELLER_JOINED") {
                    Task { await load() }
                }
            }
        }
        .sheet(isPresented: $showShipPrompt) {
            PromptSheet(key: "shipNoteHint", text: $shipNote) { text in
                showShipPrompt = false
                let note = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard note.count >= 3 else { return }
                run(shippedIntent) {
                    _ = try await self.model.gateway.markDealShipped(
                        dealId: deal.id,
                        note: note,
                        idempotencyKey: shippedIntent.key
                    )
                }
            }
        }
    }

    /// Runs one action, then re-reads the deal: the server decides the next state, never the app.
    ///
    /// A money action passes the intent it holds, so a retry after a lost response carries the same key and the server can
    /// replay instead of paying twice. The key is renewed only when the action is done or the server says the intent is dead.
    private func run(_ intent: MoneyIntent? = nil, _ block: @escaping () async throws -> Void) {
        busy = true
        actionFailure = nil
        Task {
            do {
                try await block()
                intent?.onSuccess()
            } catch let failureCode as AuthFailure {
                intent?.onFailure(code: AppModel.problemCode(failureCode))
                actionFailure = AppModel.problemCode(failureCode)
            } catch {
                intent?.onFailure(code: nil)
                actionFailure = "network"
            }
            await load()
            busy = false
        }
    }

    private func load() async {
        loading = true
        failure = nil
        do {
            deal = try await model.gateway.deal(id: routeUUID(dealId))
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
        loading = false
    }
}

/// A one-line prompt the server wants a sentence for: a cancellation reason or a not-received report.
struct PromptSheet: View {
    let key: LocalizedStringKey
    @Binding var text: String
    let submit: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.md) {
            AzmnSectionHeader(key: key)
            AzmnField(key: "fieldRequired", text: $text)
            AzmnPrimaryButton(key: "confirm", enabled: !text.trimmingCharacters(in: .whitespaces).isEmpty) {
                submit(text)
            }
            AzmnSecondaryButton(key: "cancel") { submit("") }
        }
        .padding(AzmnSpacing.screen)
        .presentationDetents([.medium])
    }
}

/// Joining a deal from an invitation link: the token is the invitation, so the field takes the whole link or just it.
struct JoinDealView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var token = ""
    @State private var busy = false
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                Text("joinDealBody").font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary)
                AzmnField(key: "inviteLinkHint", text: $token)
                if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                }
                AzmnPrimaryButton(key: "joinDeal", loading: busy, enabled: !token.trimmingCharacters(in: .whitespaces).isEmpty) {
                    Task { await join() }
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("joinDeal")
    }

    private func join() async {
        busy = true
        failure = nil
        let raw = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = raw.split(separator: "/").last.map(String.init) ?? raw
        do {
            let deal = try await model.gateway.claimDealInvitation(token: parsed)
            router.push(.feature(feature: "deals", screen: "detail", args: ["dealId": deal.id.uuidString]))
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
        busy = false
    }
}

/// A new deal: what it is, its condition and how many. The server answers with the deal and the step it expects next, and
/// the deal page takes it from there.
struct NewDealView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var title = ""
    @State private var detail = ""
    @State private var condition = "NEW"
    @State private var quantity = "1"
    @State private var busy = false
    @State private var failure: String?
    // A deal created twice is two deals, so a retry after a lost response must carry the same key.
    @State private var createIntent = IdempotencyIntent()

    private var valid: Bool {
        title.trimmingCharacters(in: .whitespaces).count >= 3
            && detail.trimmingCharacters(in: .whitespaces).count >= 10
            && (Int(quantity) ?? 0) > 0
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                AzmnField(key: "dealTitleHint", text: $title)
                AzmnField(key: "dealDescriptionHint", text: $detail)
                AzmnSectionHeader(key: "conditionLabel")
                HStack(spacing: AzmnSpacing.xs) {
                    FilterButton(key: "conditionNew", selected: condition == "NEW") { condition = "NEW" }
                    FilterButton(key: "conditionUsed", selected: condition == "USED") { condition = "USED" }
                }
                AzmnField(key: "quantityHint", text: $quantity, keyboard: .numberPad)
                AzmnNotice(key: "dealNoReleaseNote", tone: .info)
                if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                }
                AzmnPrimaryButton(key: "newDeal", loading: busy, enabled: valid) {
                    Task { await create() }
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("newDeal")
    }

    private func create() async {
        busy = true
        failure = nil
        do {
            let id = try await model.gateway.createDeal(
                title: title.trimmingCharacters(in: .whitespaces),
                description: detail.trimmingCharacters(in: .whitespaces),
                condition: condition,
                quantity: Int(quantity) ?? 1,
                idempotencyKey: createIntent.key
            )
            createIntent.onSuccess()
            router.push(.feature(feature: "deals", screen: "detail", args: ["dealId": id.uuidString]))
        } catch let failureCode as AuthFailure {
            createIntent.onFailure(code: AppModel.problemCode(failureCode))
            failure = AppModel.problemCode(failureCode)
        } catch {
            createIntent.onFailure(code: nil)
            failure = "network"
        }
        busy = false
    }
}

// MARK: - The words the deal states read as

func dealIsClosed(_ status: String) -> Bool {
    let word = status.uppercased()
    return word.contains("CANCELLED") || word.contains("CANCELED") || word.contains("COMPLETED")
        || word.contains("REFUNDED") || word.contains("DISPUTED") || word.contains("DECLINED") || word.contains("EXPIRED")
}

func dealStatusKey(_ status: String, role: String) -> LocalizedStringKey {
    let word = status.uppercased()
    if word.contains("DRAFT") { return "dealDraft" }
    if word.contains("INVITED") { return "dealInvited" }
    if word.contains("OFFER") { return "dealOfferPending" }
    if word.contains("CHANGE") { return "dealChangeRequested" }
    if word.contains("PAID") || word.contains("HELD") { return "dealFundsHeld" }
    if word.contains("SHIPPED") { return "dealDelivered" }
    if word.contains("INSPECTION") { return "dealInspection" }
    if word.contains("RELEASED") || word.contains("COMPLETED") { return role == "BUYER" ? "dealDelivered" : "dealFundsHeld" }
    if word.contains("DISPUTE") { return "disputeOpen" }
    if word.contains("REFUND") { return "refundInProgress" }
    if word.contains("CANCEL") { return "cancelDeal" }
    return "dealDraft"
}

func dealStatusTone(_ status: String) -> AzmnStatusChip.Tone {
    let word = status.uppercased()
    if word.contains("DISPUTE") || word.contains("CANCEL") { return .danger }
    if word.contains("REFUND") || word.contains("CHANGE") { return .warning }
    if word.contains("RELEASED") || word.contains("COMPLETED") { return .success }
    return .info
}

func termsStatusKey(_ status: String) -> String.LocalizationValue {
    let word = status.uppercased()
    if word.contains("ACCEPT") { return "termsAccepted" }
    if word.contains("REJECT") { return "termsRejected" }
    if word.contains("SUPERSEDE") { return "termsSuperseded" }
    return "termsProposed"
}

func moneyBasisKey(_ basis: String) -> LocalizedStringKey {
    switch basis.uppercased() {
    case "AGREED": return "dealMoneyNote"
    case "OFFER": return "dealMoneyOffer"
    default: return "dealMoneyIndicative"
    }
}
