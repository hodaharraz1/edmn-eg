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
    /// SAFE-DEALS: nil is every type. The row carries the type the server stored, so nothing is guessed from the title.
    @State private var typeFilter: String?

    private var shown: [DealSummaryData] {
        deals
            .filter { closed ? dealIsClosed($0.status) : !dealIsClosed($0.status) }
            .filter { typeFilter == nil || $0.dealType == typeFilter }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                HStack(spacing: AzmnSpacing.xs) {
                    FilterButton(key: "dealsActive", selected: !closed) { closed = false }
                    FilterButton(key: "dealsClosed", selected: closed) { closed = true }
                }
                // SAFE-DEALS: four chips do not fit one row on a narrow phone, so they scroll instead of squeezing.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AzmnSpacing.xs) {
                        FilterButton(key: "dealsFilterAll", selected: typeFilter == nil) { typeFilter = nil }
                        FilterButton(key: "dealsFilterProduct", selected: typeFilter == "PRODUCT") { typeFilter = "PRODUCT" }
                        FilterButton(key: "dealsFilterService", selected: typeFilter == "SERVICE") { typeFilter = "SERVICE" }
                        FilterButton(key: "dealsFilterAdvance", selected: typeFilter == "ADVANCE") { typeFilter = "ADVANCE" }
                    }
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
                                    // One word for the phase, the same map the web console uses for the same status.
                                    if let phase = DealPhase.of(status: deal.status, role: deal.role) {
                                        Text(phase.key)
                                            .font(AzmnCairo.caption)
                                            .foregroundStyle(AzmnColors.textSecondary)
                                    }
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
    @Environment(\.dismiss) private var dismiss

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
    @State private var cancelIntent = IdempotencyIntent()
    @State private var declineIntent = IdempotencyIntent()
    @State private var acceptOfferIntent = IdempotencyIntent()
    @State private var rejectOfferIntent = IdempotencyIntent()
    @State private var newCodeIntent = IdempotencyIntent()
    @State private var showOffer = false
    // Each prompt has its own sheet: "cancel deal" used to open the not-received sheet and send that report instead.
    @State private var showCancelPrompt = false
    @State private var cancelReason = ""
    @State private var showDeclinePrompt = false
    @State private var declineReason = ""
    @State private var showVerifyPrompt = false
    @State private var verifyCode = ""
    // SAFE-DEALS: the declaration sheet, the escalation prompt and the report sheet.
    @State private var showDelivery = false
    @State private var showNotReceived = false
    @State private var showReport = false
    /// "ACCEPT" or "REJECT" while the buyer confirms an answer to the seller's offer.
    @State private var offerDecision: String?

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
                            AzmnKeyValue(name: String(localized: "dealTypeLabel"), value: dealTypeWord(deal.dealType))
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
                    // The buyer's response window: a countdown while it runs, the closed message once it has. The money
                    // moves on its own when it closes, which is what the message says instead of a dead button.
                    if let due = deal.buyerResponseDueAt {
                        if responseWindowClosed(deal) {
                            AzmnNotice(key: "dealWindowExpired", tone: .warning)
                        } else {
                            AzmnNoticeBox(tone: .info, content: Text(responseCountdown(due)))
                        }
                    }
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
        let isService = deal.dealType != "PRODUCT"
        VStack(spacing: AzmnSpacing.xs) {
            if allowed.contains("START_PAYMENT") {
                AzmnPrimaryButton(key: "payNow", loading: busy) {
                    // Flutter opens the payment right away (`deals_screens.dart:549-553`): that screen is where the buyer
                    // sees the InstaPay details and uploads the receipt. The id used to be thrown away, leaving no way there.
                    run(paymentIntent) {
                        let started = try await self.model.gateway.startDealPayment(dealId: deal.id, method: "INSTAPAY", key: paymentIntent.key)
                        let router = self.router
                        let paymentId = started.paymentId
                        await MainActor.run {
                            router.push(.feature(feature: "payments", screen: "payment", args: ["paymentId": paymentId]))
                        }
                    }
                }
            }
            if let payment = deal.payment, !allowed.contains("START_PAYMENT") {
                AzmnSecondaryButton(key: "paymentTitle") {
                    router.push(.feature(feature: "payments", screen: "payment", args: ["paymentId": payment.id]))
                }
            }
            if allowed.contains("SUBMIT_OFFER") {
                AzmnPrimaryButton(key: "makeOffer", loading: busy) { showOffer = true }
            }
            // The server's action names (`src/server/modules/allowed-actions.ts`); the screen compares them exactly.
            if allowed.contains("RESPOND_TO_OFFER"), deal.terms.currentVersion != nil {
                AzmnPrimaryButton(key: "acceptOffer", loading: busy) { offerDecision = "ACCEPT" }
                AzmnSecondaryButton(key: "rejectOffer") { offerDecision = "REJECT" }
            }
            if allowed.contains("CONFIRM_RECEIPT") {
                AzmnPrimaryButton(key: "confirmReceipt", loading: busy) {
                    run(receiptIntent) { _ = try await self.model.gateway.confirmDealReceipt(dealId: deal.id, key: receiptIntent.key) }
                }
            }
            if allowed.contains("RESPOND_TO_CHANGE_REQUEST"), let version = deal.terms.currentVersion {
                if let message = deal.terms.latestMessage, !message.isEmpty {
                    // "dealChangeRequested" is a bare title with no slot: it heads the notice and the buyer's message is the body,
                    // as on Android.
                    AzmnNoticeBox(tone: .warning, content: Text(verbatim: message), title: Text("dealChangeRequested"))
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
            // SAFE-DEALS: a SERVICE/ADVANCE delivery is a written, evidenced declaration rather than a shipment, and an
            // ADVANCE deal cannot be declared before the agreed hand-over moment. PRODUCT keeps its shipping prompt.
            if allowed.contains("MARK_SHIPPED") {
                if isService {
                    if let lockedUntil = deal.handoverAt, advanceLocked(deal) {
                        AzmnNoticeBox(
                            tone: .warning,
                            content: Text(String(format: String(localized: "dealAdvanceLockedAt"), AzmnDate.date(lockedUntil)))
                        )
                    }
                    AzmnPrimaryButton(key: "dealDeclareDelivery", loading: busy, enabled: !advanceLocked(deal)) {
                        showDelivery = true
                    }
                } else {
                    AzmnSecondaryButton(key: "markShippedDeal") { showShipPrompt = true }
                }
            }
            if allowed.contains("VIEW_DELIVERY_CODE") {
                AzmnSecondaryButton(key: "showDeliveryCode") {
                    Task {
                        do { code = try await model.gateway.deliveryCode(dealId: deal.id) }
                        catch { actionFailure = "network" }
                    }
                }
            }
            if allowed.contains("REGENERATE_DELIVERY_CODE") {
                AzmnSecondaryButton(key: "newDeliveryCode") {
                    run(newCodeIntent) {
                        _ = try await self.model.gateway.regenerateDeliveryCode(dealId: deal.id, idempotencyKey: newCodeIntent.key)
                    }
                }
            }
            if allowed.contains("VERIFY_DELIVERY_CODE") {
                AzmnPrimaryButton(key: "enterDeliveryCode", loading: busy) { verifyCode = ""; showVerifyPrompt = true }
            }
            if allowed.contains("INVITE_SELLER") {
                AzmnSecondaryButton(key: "inviteSeller") {
                    Task {
                        do { inviteLink = try await model.gateway.inviteSeller(dealId: deal.id, acceptTerms: true) }
                        catch { actionFailure = "network" }
                    }
                }
            }
            if allowed.contains("REPORT_NOT_RECEIVED") {
                // «ما استلمتش»: the service escalation, which the server allows straight from ACTIVE once the agreed
                // moment plus the grace has passed and the provider never declared anything.
                if isService && deal.status == "ACTIVE" {
                    AzmnPrimaryButton(key: "dealNotReceived", loading: busy) { promptText = ""; showNotReceived = true }
                } else {
                    AzmnSecondaryButton(key: "problemNotReceived") { promptText = ""; showPrompt = true }
                }
            }
            // SAFE-DEALS: the report with its five reasons, open to either side until the deal closes.
            if !["DRAFT", "CANCELLED"].contains(deal.status) {
                AzmnSecondaryButton(key: "dealReport") { showReport = true }
            }
            if allowed.contains("REJECT_INVITATION") {
                AzmnSecondaryButton(key: "declineDeal") { declineReason = ""; showDeclinePrompt = true }
            }
            if allowed.contains("CANCEL") {
                AzmnSecondaryButton(key: "cancelDeal") { cancelReason = ""; showCancelPrompt = true }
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
                // The sheet's own cancel button submits an empty text; that is a dismissal, not a report.
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                run(notReceivedIntent) {
                    _ = try await self.model.gateway.reportDealNotReceived(
                        dealId: deal.id,
                        description: text,
                        idempotencyKey: notReceivedIntent.key
                    )
                }
            }
        }
        .sheet(isPresented: $showCancelPrompt) {
            PromptSheet(key: "cancellationReasonHint", text: $cancelReason) { text in
                showCancelPrompt = false
                let reason = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !reason.isEmpty else { return }
                run(cancelIntent) {
                    _ = try await self.model.gateway.cancelDeal(dealId: deal.id, reason: reason, key: cancelIntent.key)
                }
            }
        }
        .sheet(isPresented: $showDeclinePrompt) {
            PromptSheet(key: "cancellationReasonHint", text: $declineReason) { text in
                showDeclinePrompt = false
                let reason = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !reason.isEmpty else { return }
                // A declined deal leaves the seller's list, so reloading it would only show a refusal: go back instead.
                busy = true
                actionFailure = nil
                Task {
                    do {
                        _ = try await self.model.gateway.declineInvitation(
                            dealId: deal.id, reason: reason, idempotencyKey: declineIntent.key)
                        declineIntent.onSuccess()
                        busy = false
                        dismiss()
                    } catch let refused as AuthFailure {
                        declineIntent.onFailure(code: AppModel.problemCode(refused))
                        actionFailure = AppModel.problemCode(refused)
                        busy = false
                    } catch {
                        declineIntent.onFailure(code: nil)
                        actionFailure = "network"
                        busy = false
                    }
                }
            }
        }
        .sheet(isPresented: $showVerifyPrompt) {
            PromptSheet(key: "enterDeliveryCode", text: $verifyCode) { text in
                showVerifyPrompt = false
                let entered = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !entered.isEmpty else { return }
                run {
                    _ = try await self.model.gateway.verifyDeliveryCode(dealId: deal.id, code: entered)
                }
            }
        }
        .alert(
            LocalizedStringKey(offerDecision == "REJECT" ? "rejectOffer" : "acceptOffer"),
            isPresented: Binding(get: { offerDecision != nil }, set: { if !$0 { offerDecision = nil } })
        ) {
            Button("confirm") {
                let decision = offerDecision ?? "ACCEPT"
                offerDecision = nil
                guard let version = deal.terms.currentVersion else { return }
                let intent = decision == "REJECT" ? rejectOfferIntent : acceptOfferIntent
                run(intent) {
                    _ = try await self.model.gateway.respondDealOffer(
                        dealId: deal.id, version: version, decision: decision, idempotencyKey: intent.key)
                }
            }
            Button("cancel", role: .cancel) { offerDecision = nil }
        } message: {
            Text(LocalizedStringKey(offerDecision == "REJECT" ? "rejectOfferConfirm" : "acceptOfferConfirm"))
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
        .sheet(isPresented: $showDelivery) {
            DealDeliverySheet(model: model, deal: deal) {
                Task { await load() }
            }
        }
        .sheet(isPresented: $showNotReceived) {
            PromptSheet(key: "dealNotReceived", bodyKey: "dealNotReceivedBody", text: $promptText) { text in
                showNotReceived = false
                let detail = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !detail.isEmpty else { return }
                run(notReceivedIntent) {
                    _ = try await self.model.gateway.reportDealNotReceived(
                        dealId: deal.id,
                        description: detail,
                        idempotencyKey: notReceivedIntent.key
                    )
                }
            }
        }
        .sheet(isPresented: $showReport) {
            DealReportSheet(model: model, dealId: deal.id) {
                Task { await load() }
            }
        }
    }

    /// An ADVANCE deal whose agreed hand-over moment has not come: the server refuses the declaration, so the button
    /// is greyed rather than left to fail.
    private func advanceLocked(_ deal: DealData) -> Bool {
        guard deal.dealType == "ADVANCE", let at = deal.handoverAt else { return false }
        return at > Date()
    }

    /// The buyer's response window has closed: the money moves on its own from here.
    private func responseWindowClosed(_ deal: DealData) -> Bool {
        guard let due = deal.buyerResponseDueAt, due < Date() else { return false }
        return ["DELIVERED", "DELIVERY_HANDOVER_VERIFIED", "BUYER_CONFIRMATION_PENDING"].contains(deal.status)
    }

    /// «فاضل …»: hours while there is more than one left, minutes under that, never zero.
    private func responseCountdown(_ due: Date) -> String {
        let seconds = max(0, Int(due.timeIntervalSinceNow))
        let hours = seconds / 3600
        if hours >= 1 {
            return String(format: String(localized: "dealResponseHoursLeft"), hours)
        }
        return String(format: String(localized: "dealResponseMinutesLeft"), max(1, seconds / 60))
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
    /// A line of explanation under the title, for the prompts whose consequence needs saying (the escalation does).
    var bodyKey: LocalizedStringKey? = nil
    @Binding var text: String
    let submit: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AzmnSpacing.md) {
            AzmnSectionHeader(key: key)
            if let bodyKey {
                Text(bodyKey).font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary)
            }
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
    /// The token an invitation link carried. Filled in and claimed once on arrival (LINK-INVITE-01); nil when the buyer
    /// opened the screen from the deals hub to paste a link themselves.
    var initialToken: String? = nil

    @State private var token = ""
    @State private var busy = false
    @State private var failure: String?
    /// The token already claimed, so a redraw does not claim it twice.
    @State private var claimed: String?
    /// A provider's link lands on a deal whose price the provider set: the price is shown for a decision before any
    /// payment exists, and the claim does not bind the buyer to paying it.
    @State private var priceDeal: DealData?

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
        .sheet(item: $priceDeal) { deal in
            DealPriceView(model: model, deal: deal) {
                priceDeal = nil
                router.push(.feature(feature: "deals", screen: "detail", args: ["dealId": deal.id.uuidString]))
            }
        }
        .task {
            guard let initial = initialToken?.trimmingCharacters(in: .whitespacesAndNewlines), !initial.isEmpty,
                  claimed == nil, token.isEmpty
            else { return }
            token = initial
            claimed = initial
            await join()
        }
    }

    private func join() async {
        busy = true
        failure = nil
        let raw = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = raw.split(separator: "/").last.map(String.init) ?? raw
        do {
            let deal = try await model.gateway.claimDealInvitation(token: parsed)
            if deal.role == "BUYER", deal.status == "OFFER_PENDING_BUYER", deal.terms.currentVersion != nil {
                priceDeal = deal
            } else {
                router.push(.feature(feature: "deals", screen: "detail", args: ["dealId": deal.id.uuidString]))
            }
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

    /// NUMBER-FIELDS-01: the quantity is read once and its problem is shown under the field, the same three pieces the
    /// Android form already has (`NewDealScreen.kt:74-75, 118-119`). An empty or zero field says so instead of only
    /// greying the button, and nothing behind the field is defaulted.
    private var quantityProblem: AzmnNumberProblem? {
        AzmnNumbers.wholeNumberProblem(quantity)
    }

    private var valid: Bool {
        title.trimmingCharacters(in: .whitespaces).count >= 3
            && detail.trimmingCharacters(in: .whitespaces).count >= 10
            && quantityProblem == nil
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
                AzmnField(
                    key: "quantityHint",
                    text: $quantity,
                    isError: quantityProblem != nil,
                    supporting: quantityProblem.map(numberProblemKey),
                    keyboard: .numberPad
                )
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
        // No fallback: the button is only live when this parses, and a value the seller did not type is never sent.
        guard let quantityValue = Int(azmnLatinDigits(quantity).trimmingCharacters(in: .whitespacesAndNewlines)),
              quantityProblem == nil else { return }
        busy = true
        failure = nil
        do {
            let id = try await model.gateway.createDeal(
                title: title.trimmingCharacters(in: .whitespaces),
                description: detail.trimmingCharacters(in: .whitespaces),
                condition: condition,
                quantity: quantityValue,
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
    // Every server status (`DEAL_STATUSES`, `src/domain/machines.ts`), worded per side - the Android table
    // (`dealStatusText`, `DealScreens.kt`). The old substring guesses fell through to "draft" for most of them.
    switch status.uppercased() {
    case "DRAFT": return "dealDraft"
    case "INVITED": return "dealInvited"
    case "SELLER_JOINED": return "dealSellerJoined"
    case "OFFER_PENDING_BUYER": return role == "BUYER" ? "dealOfferPending" : "dealAwaitingBuyer"
    case "CHANGE_REQUESTED": return role == "SELLER" ? "dealChangeRequested" : "dealAwaitingSeller"
    case "ACCEPTED", "PAYMENT_PENDING": return "statusPendingPayment"
    case "PAYMENT_UNDER_REVIEW": return "statusPaymentUnderReview"
    case "ACTIVE": return "dealFundsHeld"
    case "DELIVERED": return "dealDelivered"
    case "DELIVERY_HANDOVER_VERIFIED", "BUYER_CONFIRMATION_PENDING": return "dealInspection"
    case "BUYER_CONFIRMED_RECEIPT", "ENTITLED_AWAITING_RELEASE": return "dealAwaitingRelease"
    case "COMPLETED": return "statusCompleted"
    case "DISPUTED": return "disputeOpen"
    case "REFUND_PENDING": return "refundInProgress"
    case "REFUNDED": return "refundCompleted"
    case "CANCELLED": return "statusCancelled"
    default: return "errorUnknown"
    }
}

/// The deal's type as the row chips word it, so the detail and the filter never disagree.
func dealTypeWord(_ type: String) -> String {
    switch type.uppercased() {
    case "SERVICE": return String(localized: "dealsFilterService")
    case "ADVANCE": return String(localized: "dealsFilterAdvance")
    default: return String(localized: "dealsFilterProduct")
    }
}

func dealStatusTone(_ status: String) -> AzmnStatusChip.Tone {
    switch status.uppercased() {
    case "COMPLETED": return .success
    case "DISPUTED", "CANCELLED": return .danger
    case "OFFER_PENDING_BUYER", "CHANGE_REQUESTED", "ACCEPTED", "PAYMENT_PENDING", "PAYMENT_UNDER_REVIEW",
         "DELIVERY_HANDOVER_VERIFIED", "BUYER_CONFIRMATION_PENDING", "REFUND_PENDING":
        return .warning
    default: return .info
    }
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
