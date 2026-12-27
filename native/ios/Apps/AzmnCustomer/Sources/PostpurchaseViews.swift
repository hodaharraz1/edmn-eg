import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The buyer's returns, newest first. The status and the reason are the server's words; the screen only says what they
/// mean.
struct ReturnsView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var items: [ReturnSummaryData] = []
    @State private var loading = true
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if model.session == nil {
                    // A session that ends while this screen is open stops `load()` from running; without this the
                    // skeleton never ended (the APP-08 pattern).
                    AzmnMessageState(titleKey: "signInPromptTitle", bodyKey: "signInPromptBody", actionKey: "signIn") {
                        router.openLogin()
                    }
                } else if loading {
                    AzmnSkeletonList()
                } else if let failure {
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                        Task { await load() }
                    }
                } else if items.isEmpty {
                    AzmnMessageState(titleKey: "noReturns")
                } else {
                    ForEach(items) { entry in
                        Button {
                            router.push(.feature(feature: "returns", screen: "detail", args: ["returnId": entry.id.uuidString]))
                        } label: {
                            AzmnCard {
                                HStack {
                                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                        Text("\(String(localized: "returnLabel")) #\(entry.number)")
                                            .font(AzmnCairo.body(.semibold))
                                            .foregroundStyle(AzmnColors.textPrimary)
                                        Text("\(returnReasonLabel(entry.reason))  \(AzmnDate.date(entry.createdAt))")
                                            .font(AzmnCairo.caption)
                                            .foregroundStyle(AzmnColors.textSecondary)
                                    }
                                    Spacer()
                                    AzmnStatusChip(key: returnStatusKey(entry.status), tone: returnStatusTone(entry.status))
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
        .azmnScreen("myReturns")
        .task(id: model.session?.userId) { if model.session != nil { await load() } }
    }

    private func load() async {
        loading = true
        failure = nil
        do { items = try await model.gateway.returns() }
        catch let code as AuthFailure { failure = AppModel.problemCode(code) }
        catch { failure = "network" }
        loading = false
    }
}

/// One return: where it sits in the six steps, what was sent back, the address it goes to, and the two actions a buyer has
/// here - ship it back, or escalate it to EDMN.
struct ReturnDetailView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter
    let returnId: String

    @State private var current: ReturnData?
    @State private var loading = true
    @State private var failure: String?
    @State private var actionFailure: String?
    @State private var busy = false
    @State private var carrier = ""
    @State private var tracking = ""
    @State private var escalating = false
    @State private var escalateNote = ""
    // One key per action, held by the view: a retry after a lost response must be the same intent, not a second return.
    @State private var shipBackIntent = MoneyIntent()
    @State private var escalateIntent = MoneyIntent()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let current {
                    HStack {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            Text("\(String(localized: "returnLabel")) #\(current.number)")
                                .font(AzmnCairo.title3(.bold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Text("\(String(localized: "orderRefLabel")) #\(current.orderLabel)\(current.storeName.map { "  \($0)" } ?? "")")
                                .font(AzmnCairo.subheadline)
                                .foregroundStyle(AzmnColors.textSecondary)
                        }
                        Spacer()
                        AzmnStatusChip(key: returnStatusKey(current.status), tone: returnStatusTone(current.status))
                    }
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            ForEach(Array(returnSteps.enumerated()), id: \.offset) { index, step in
                                HStack(spacing: AzmnSpacing.xs) {
                                    Text("\(index + 1).")
                                        .font(AzmnCairo.caption)
                                        .foregroundStyle(index <= returnStepReached(current.status) ? AzmnColors.primary : AzmnColors.textSecondary)
                                    Text(step)
                                        .font(AzmnCairo.body)
                                        .foregroundStyle(index <= returnStepReached(current.status) ? AzmnColors.textPrimary : AzmnColors.textSecondary)
                                }
                            }
                        }
                    }
                    if let reason = current.decisionReason {
                        AzmnNotice(key: "storeDecision", tone: current.status.uppercased() == "REJECTED" ? .danger : .info)
                        Text(reason).font(AzmnCairo.body).foregroundStyle(AzmnColors.textSecondary)
                    }
                    AzmnSectionHeader(key: "returnedItems")
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            ForEach(current.items) { item in
                                HStack {
                                    Text("\(item.quantity) x \(item.title)")
                                        .font(AzmnCairo.body)
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    Spacer()
                                    Text(AzmnMoney.egp(item.unitPricePiastres * item.quantity))
                                        .font(AzmnCairo.body(.semibold))
                                        .foregroundStyle(AzmnColors.textPrimary)
                                }
                            }
                            Text("\(returnReasonLabel(current.reason)) - \(current.description)")
                                .font(AzmnCairo.caption)
                                .foregroundStyle(AzmnColors.textSecondary)
                        }
                    }
                    if let address = current.shipBackAddress {
                        AzmnSectionHeader(key: "shipBackTitle")
                        AzmnCard {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                Text(address).font(AzmnCairo.body).foregroundStyle(AzmnColors.textPrimary)
                                Text(current.shippingPayer?.uppercased() == "BUYER" ? String(localized: "returnShipBuyerPays") : String(localized: "returnShipSellerPays"))
                                    .font(AzmnCairo.caption)
                                    .foregroundStyle(AzmnColors.textSecondary)
                                if let carrier = current.returnCarrier {
                                    Text("\(carrier)\(current.returnTracking.map { " - \($0)" } ?? "")")
                                        .font(AzmnCairo.caption)
                                        .foregroundStyle(AzmnColors.textSecondary)
                                }
                            }
                        }
                    }
                    if let actionFailure {
                        AzmnNotice(key: problemKey(actionFailure), tone: .danger)
                    }
                    let allowed = Set(current.allowedActions)
                    if allowed.contains("SHIP_BACK") {
                        AzmnField(key: "carrierHint", text: $carrier)
                        AzmnField(key: "waybillHint", text: $tracking)
                        AzmnPrimaryButton(key: "iShippedItBack", loading: busy, enabled: !carrier.trimmingCharacters(in: .whitespaces).isEmpty) {
                            Task { await shipBack() }
                        }
                    }
                    if allowed.contains("ESCALATE") {
                        if escalating {
                            AzmnField(key: "escalateHint", text: $escalateNote)
                            AzmnPrimaryButton(key: "escalateToEdmn", loading: busy, enabled: escalateNote.trimmingCharacters(in: .whitespaces).count >= 10) {
                                Task { await escalate() }
                            }
                        } else {
                            AzmnSecondaryButton(key: "escalateToEdmn") { escalating = true }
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
        .azmnScreen("returnLabel")
        .task(id: returnId) { await load() }
    }

    private func load() async {
        loading = true
        failure = nil
        do { current = try await model.gateway.returnCase(id: routeUUID(returnId)) }
        catch let code as AuthFailure { failure = AppModel.problemCode(code) }
        catch { failure = "network" }
        loading = false
    }

    private func shipBack() async {
        busy = true
        actionFailure = nil
        do {
            current = try await model.gateway.shipBackReturn(
                returnId: routeUUID(returnId),
                carrier: carrier.trimmingCharacters(in: .whitespaces),
                tracking: tracking.trimmingCharacters(in: .whitespaces),
                key: shipBackIntent.key
            )
            shipBackIntent.onSuccess()
            carrier = ""
            tracking = ""
        } catch let code as AuthFailure {
            shipBackIntent.onFailure(code: AppModel.problemCode(code))
            actionFailure = AppModel.problemCode(code)
        }
        catch { shipBackIntent.onFailure(code: nil); actionFailure = "network" }
        busy = false
    }

    private func escalate() async {
        busy = true
        actionFailure = nil
        do {
            let disputeId = try await model.gateway.escalateReturn(
                returnId: routeUUID(returnId),
                description: escalateNote.trimmingCharacters(in: .whitespaces),
                key: escalateIntent.key
            )
            escalateIntent.onSuccess()
            escalating = false
            router.push(.feature(feature: "disputes", screen: "detail", args: ["disputeId": disputeId.uuidString]))
        } catch let code as AuthFailure {
            escalateIntent.onFailure(code: AppModel.problemCode(code))
            actionFailure = AppModel.problemCode(code)
        }
        catch { escalateIntent.onFailure(code: nil); actionFailure = "network" }
        busy = false
    }
}

/// The buyer's disputes and one case with its conversation. A dispute is EDMN's decision, so the screen shows what was
/// said and what was decided, never a verdict of its own.
struct DisputesView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var items: [DisputeSummaryData] = []
    @State private var loading = true
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if model.session == nil {
                    // A session that ends while this screen is open stops `load()` from running; without this the
                    // skeleton never ended (the APP-08 pattern).
                    AzmnMessageState(titleKey: "signInPromptTitle", bodyKey: "signInPromptBody", actionKey: "signIn") {
                        router.openLogin()
                    }
                } else if loading {
                    AzmnSkeletonList()
                } else if let failure {
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                        Task { await load() }
                    }
                } else if items.isEmpty {
                    AzmnMessageState(titleKey: "noDisputes")
                } else {
                    ForEach(items) { entry in
                        Button {
                            router.push(.feature(feature: "disputes", screen: "detail", args: ["disputeId": entry.id.uuidString]))
                        } label: {
                            AzmnCard {
                                HStack {
                                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                        Text("\(String(localized: "disputeLabel")) #\(entry.number)")
                                            .font(AzmnCairo.body(.semibold))
                                            .foregroundStyle(AzmnColors.textPrimary)
                                        Text("\(returnReasonLabel(entry.reasonCode)) - \(entry.role == "CLAIMANT" ? String(localized: "youOpenedIt") : String(localized: "againstYou"))")
                                            .font(AzmnCairo.caption)
                                            .foregroundStyle(AzmnColors.textSecondary)
                                    }
                                    Spacer()
                                    AzmnStatusChip(key: disputeStatusKey(entry.status), tone: disputeStatusTone(entry.status))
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
        .azmnScreen("myDisputes")
        .task(id: model.session?.userId) { if model.session != nil { await load() } }
    }

    private func load() async {
        loading = true
        failure = nil
        do { items = try await model.gateway.disputes() }
        catch let code as AuthFailure { failure = AppModel.problemCode(code) }
        catch { failure = "network" }
        loading = false
    }
}

struct DisputeDetailView: View {
    @ObservedObject var model: AppModel
    let disputeId: String

    @State private var current: DisputeData?
    @State private var loading = true
    @State private var failure: String?
    @State private var reply = ""
    @State private var sending = false
    @State private var replyFailure: String?
    @State private var replyIntent = IdempotencyIntent()

    private var canReply: Bool {
        !sending && reply.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let current {
                    HStack {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            Text("\(String(localized: "disputeLabel")) #\(current.number)")
                                .font(AzmnCairo.title3(.bold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Text("\(returnReasonLabel(current.reasonCode)) - \(current.ref)")
                                .font(AzmnCairo.subheadline)
                                .foregroundStyle(AzmnColors.textSecondary)
                        }
                        Spacer()
                        AzmnStatusChip(key: disputeStatusKey(current.status), tone: disputeStatusTone(current.status))
                    }
                    if current.fundsFrozen {
                        AzmnNotice(key: "disputeFreezeNote", tone: .warning)
                    }
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            Text(current.description).font(AzmnCairo.body).foregroundStyle(AzmnColors.textPrimary)
                            if let claimed = current.claimedAmountPiastres {
                                AzmnKeyValue(name: String(localized: "claimedAmount"), value: AzmnMoney.egp(claimed))
                            }
                        }
                    }
                    if let code = current.decisionCode {
                        AzmnCard {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                Text("edmnDecision").font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                                Text("\(decisionLabel(code))\(current.decisionAmountPiastres.map { " - \(AzmnMoney.egp($0))" } ?? "")")
                                    .font(AzmnCairo.body(.semibold))
                                    .foregroundStyle(AzmnColors.textPrimary)
                                if let note = current.decisionNote {
                                    Text(note).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                                }
                            }
                        }
                    }
                    AzmnSectionHeader(key: "disputeConversation")
                    ForEach(current.messages) { message in
                        AzmnCard {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                Text(message.mine ? String(localized: "you") : String(localized: "edmnTeam"))
                                    .font(AzmnCairo.caption)
                                    .foregroundStyle(AzmnColors.textSecondary)
                                Text(message.body).font(AzmnCairo.body).foregroundStyle(AzmnColors.textPrimary)
                                Text(AzmnDate.date(message.createdAt)).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                            }
                        }
                    }
                    if current.allowedActions.contains("ADD_EVIDENCE") {
                        AzmnNotice(key: "addEvidenceFile", tone: .info)
                    }
                    if current.status != "RESOLVED" && current.status != "CLOSED" {
                        AzmnField(key: "disputeDescriptionHint", text: $reply)
                        if let replyFailure {
                            AzmnNotice(key: problemKey(replyFailure), tone: .danger)
                        }
                        AzmnPrimaryButton(key: "send", loading: sending, enabled: canReply) {
                            Task { await sendReply() }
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
        .azmnScreen("disputeLabel")
        .task(id: disputeId) { await load() }
    }

    /// One reply in the conversation. The server answers with the case as it stands, so the thread redraws from it and
    /// the box empties only after the server took the words.
    private func sendReply() async {
        sending = true
        replyFailure = nil
        do {
            current = try await model.gateway.replyDispute(
                disputeId: routeUUID(disputeId),
                body: reply.trimmingCharacters(in: .whitespacesAndNewlines),
                idempotencyKey: replyIntent.key
            )
            replyIntent.onSuccess()
            reply = ""
        } catch let code as AuthFailure {
            replyIntent.onFailure(code: AppModel.problemCode(code))
            replyFailure = AppModel.problemCode(code)
        } catch {
            replyIntent.onFailure(code: nil)
            replyFailure = "network"
        }
        sending = false
    }

    private func load() async {
        loading = true
        failure = nil
        do { current = try await model.gateway.dispute(id: routeUUID(disputeId)) }
        catch let code as AuthFailure { failure = AppModel.problemCode(code) }
        catch { failure = "network" }
        loading = false
    }
}

/// What a buyer can say about one seller order: that something is wrong, that they want it cancelled, or that it arrived.
struct OrderActionView: View {
    enum Action { case problem, cancel, confirm }

    @ObservedObject var model: AppModel
    let sellerOrderId: String
    let action: Action

    @State private var note = ""
    @State private var notReceived = false
    @State private var busy = false
    @State private var failure: String?
    @State private var done: LocalizedStringKey?
    // One key per action: confirming the receipt moves money, so a retry must replay the same intent.
    @State private var problemIntent = MoneyIntent()
    @State private var cancelIntent = MoneyIntent()
    @State private var receiptIntent = MoneyIntent()

    private var titleKey: String {
        switch action {
        case .problem: return "problemNotReceived"
        case .cancel: return "cancelRequest"
        case .confirm: return "confirmReceipt"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let done {
                    AzmnNotice(key: done, tone: .success)
                }
                switch action {
                case .problem:
                    AzmnSectionHeader(key: "problemNotReceived")
                    HStack(spacing: AzmnSpacing.xs) {
                        TogglePill(key: "drNotReceived", selected: notReceived) { notReceived = true }
                        TogglePill(key: "problemProductIssue", selected: !notReceived) { notReceived = false }
                    }
                    AzmnField(key: "problemDescriptionHint", text: $note)
                    AzmnPrimaryButton(key: "send", loading: busy, enabled: note.trimmingCharacters(in: .whitespaces).count >= 10) {
                        Task { await report() }
                    }
                case .cancel:
                    AzmnSectionHeader(key: "cancelRequest")
                    AzmnNotice(key: "cancellationRequested", tone: .info)
                    AzmnField(key: "cancellationReasonHint", text: $note)
                    AzmnPrimaryButton(key: "cancelRequest", loading: busy, enabled: !note.trimmingCharacters(in: .whitespaces).isEmpty) {
                        Task { await cancel() }
                    }
                case .confirm:
                    AzmnCard { Text("confirmReceiptConfirm").font(AzmnCairo.body).foregroundStyle(AzmnColors.textPrimary) }
                    AzmnPrimaryButton(key: "confirmReceipt", loading: busy) { Task { await confirm() } }
                        .accessibilityIdentifier("receipt.confirm")
                }
                if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .azmnScreen(titleKey)
    }

    private func report() async {
        busy = true
        failure = nil
        do {
            try await model.gateway.reportOrderProblem(
                sellerOrderId: routeUUID(sellerOrderId),
                kind: notReceived ? "NOT_RECEIVED" : "PRODUCT_PROBLEM",
                description: note.trimmingCharacters(in: .whitespaces),
                key: problemIntent.key
            )
            problemIntent.onSuccess()
            done = "problemReported"
        } catch let code as AuthFailure {
            problemIntent.onFailure(code: AppModel.problemCode(code))
            failure = AppModel.problemCode(code)
        }
        catch { problemIntent.onFailure(code: nil); failure = "network" }
        busy = false
    }

    private func cancel() async {
        busy = true
        failure = nil
        do {
            let status = try await model.gateway.requestCancellation(
                sellerOrderId: routeUUID(sellerOrderId),
                note: note.trimmingCharacters(in: .whitespaces),
                key: cancelIntent.key
            )
            cancelIntent.onSuccess()
            done = status == "CANCELLED" ? "statusCancelled" : "cancellationRequested"
        } catch let code as AuthFailure {
            cancelIntent.onFailure(code: AppModel.problemCode(code))
            failure = AppModel.problemCode(code)
        }
        catch { cancelIntent.onFailure(code: nil); failure = "network" }
        busy = false
    }

    private func confirm() async {
        busy = true
        failure = nil
        do {
            try await model.gateway.confirmSellerOrderReceipt(
                sellerOrderId: routeUUID(sellerOrderId),
                key: receiptIntent.key
            )
            receiptIntent.onSuccess()
            done = "receiptConfirmed"
        } catch let code as AuthFailure {
            receiptIntent.onFailure(code: AppModel.problemCode(code))
            failure = AppModel.problemCode(code)
        }
        catch { receiptIntent.onFailure(code: nil); failure = "network" }
        busy = false
    }
}

private struct TogglePill: View {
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

/// The reviews one order earns: the store's, from this account, and one review per item. An item that is not reviewed
/// yet opens a sheet; the server's answer replaces the options, so the row turns "reviewed" on the server's word.
/// Photos are the one part left out: the picker is a package of its own, and the field is optional.
struct WriteReviewView: View {
    @ObservedObject var model: AppModel
    let sellerOrderId: String

    @State private var options: ReviewOptionsData?
    @State private var loading = true
    @State private var failure: String?
    @State private var stars = 0
    @State private var body_ = ""
    @State private var busy = false
    @State private var reviewIntent = IdempotencyIntent()
    @State private var reviewing: ReviewItemData?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let options {
                    if !options.eligible {
                        AzmnNotice(key: "reviewAfterDelivery", tone: .warning)
                    } else {
                        AzmnNotice(key: "reviewVerifiedNote", tone: .info)
                        AzmnSectionHeader(key: "rateStore")
                        if options.sellerReviewed {
                            AzmnCard {
                                HStack {
                                    Text(options.storeName ?? "").font(AzmnCairo.body(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                                    Spacer()
                                    AzmnStatusChip(key: "reviewed", tone: .success)
                                }
                            }
                        } else {
                            AzmnCard {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                                    StarRow(stars: stars) { stars = $0 }
                                    AzmnField(key: "reviewBodyHint", text: $body_)
                                    AzmnPrimaryButton(key: "publishReview", loading: busy, enabled: stars > 0) {
                                        Task { await publish() }
                                    }
                                }
                            }
                        }
                        if !options.items.isEmpty {
                            AzmnSectionHeader(key: "rateProducts")
                            ForEach(options.items) { item in
                                Button {
                                    guard !item.reviewed else { return }
                                    reviewing = item
                                } label: {
                                    AzmnCard {
                                        HStack {
                                            Text(item.title).font(AzmnCairo.body(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                                            Spacer()
                                            AzmnStatusChip(key: item.reviewed ? "reviewed" : "writeReview", tone: item.reviewed ? .success : .info)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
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
        .azmnScreen("writeReview")
        .sheet(item: $reviewing) { item in
            NavigationStack {
                ItemReviewSheet(model: model, item: item) { updated in
                    options = updated
                    reviewing = nil
                }
            }
        }
        .task(id: sellerOrderId) { await load() }
    }

    private func load() async {
        loading = true
        failure = nil
        do { options = try await model.gateway.reviewOptions(sellerOrderId: routeUUID(sellerOrderId)) }
        catch let code as AuthFailure { failure = AppModel.problemCode(code) }
        catch { failure = "network" }
        loading = false
    }

    private func publish() async {
        busy = true
        failure = nil
        do {
            options = try await model.gateway.reviewSeller(
                sellerOrderId: routeUUID(sellerOrderId),
                rating: stars,
                body: body_.trimmingCharacters(in: .whitespaces).isEmpty ? nil : body_,
                idempotencyKey: reviewIntent.key
            )
            reviewIntent.onSuccess()
        } catch let code as AuthFailure {
            reviewIntent.onFailure(code: AppModel.problemCode(code))
            failure = AppModel.problemCode(code)
        }
        catch {
            reviewIntent.onFailure(code: nil)
            failure = "network"
        }
        busy = false
    }
}

/// One item's review: stars, an optional title and an optional body. The publish button is dead until a rating is
/// picked, because the server requires one and a dead button says so before the request does.
private struct ItemReviewSheet: View {
    @ObservedObject var model: AppModel
    let item: ReviewItemData
    let onPublished: (ReviewOptionsData) -> Void

    @State private var stars = 0
    @State private var title = ""
    @State private var text = ""
    @State private var saving = false
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var intent = IdempotencyIntent()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                Text(item.title)
                    .font(AzmnCairo.body(.semibold))
                    .foregroundStyle(AzmnColors.textPrimary)
                StarRow(stars: stars) { stars = $0 }
                AzmnField(key: "reviewTitleHint", text: $title)
                AzmnField(key: "reviewBodyHint", text: $text)
                if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                }
                if let notice {
                    AzmnNotice(key: notice, tone: .success)
                }
                AzmnPrimaryButton(key: "publishReview", loading: saving, enabled: stars > 0) {
                    Task { await publish() }
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .azmnScreen("writeReview")
    }

    private func publish() async {
        saving = true
        failure = nil
        notice = nil
        do {
            let updated = try await model.gateway.reviewProduct(
                orderItemId: item.orderItemId,
                rating: stars,
                title: title.trimmingCharacters(in: .whitespaces).isEmpty ? nil : title,
                body: text.trimmingCharacters(in: .whitespaces).isEmpty ? nil : text,
                idempotencyKey: intent.key
            )
            intent.onSuccess()
            notice = "reviewPublished"
            onPublished(updated)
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

private struct StarRow: View {
    let stars: Int
    let onPick: (Int) -> Void

    private static let full = String(UnicodeScalar(0x2605)!)
    private static let empty = String(UnicodeScalar(0x2606)!)

    var body: some View {
        HStack(spacing: AzmnSpacing.xxs) {
            ForEach(1...5, id: \.self) { index in
                Button { onPick(index) } label: {
                    Text(index <= stars ? Self.full : Self.empty)
                        .font(AzmnCairo.title2)
                        .foregroundStyle(index <= stars ? AzmnColors.warning : AzmnColors.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - The words these states read as

let returnSteps = ["retRequested", "retApproved", "retInTransit", "retReceived", "retRefundPending", "retRefunded"]

func returnStepReached(_ status: String) -> Int {
    switch status.uppercased() {
    case "REQUESTED": return 0
    case "APPROVED": return 1
    case "IN_TRANSIT", "SHIPPED_BACK": return 2
    case "RECEIVED": return 3
    case "REFUND_PENDING": return 4
    case "REFUNDED": return 5
    default: return 0
    }
}

func returnStatusKey(_ status: String) -> LocalizedStringKey {
    switch status.uppercased() {
    case "REQUESTED": return "retRequested"
    case "APPROVED": return "retApproved"
    case "REJECTED": return "retRejected"
    case "IN_TRANSIT", "SHIPPED_BACK": return "retInTransit"
    case "RECEIVED": return "retReceived"
    case "REFUND_PENDING": return "retRefundPending"
    case "REFUNDED": return "retRefunded"
    case "DISPUTED": return "retDisputed"
    default: return "errorUnknown"
    }
}

func returnStatusTone(_ status: String) -> AzmnStatusChip.Tone {
    switch status.uppercased() {
    case "REFUNDED", "RECEIVED": return .success
    case "REJECTED", "DISPUTED": return .danger
    case "REFUND_PENDING", "APPROVED": return .warning
    default: return .info
    }
}

func disputeStatusKey(_ status: String) -> LocalizedStringKey {
    switch status.uppercased() {
    case "OPEN": return "dspOpen"
    case "AWAITING_INFO": return "dspAwaitingInfo"
    case "UNDER_REVIEW": return "dspUnderReview"
    case "RESOLVED": return "dspResolved"
    case "CLOSED": return "dspClosed"
    default: return "errorUnknown"
    }
}

func disputeStatusTone(_ status: String) -> AzmnStatusChip.Tone {
    switch status.uppercased() {
    case "RESOLVED": return .success
    case "AWAITING_INFO": return .warning
    default: return .info
    }
}

func returnReasonLabel(_ code: String) -> String {
    switch code.uppercased() {
    case "CHANGED_MIND": return String(localized: "rrChangedMind")
    case "WRONG_ITEM": return String(localized: "rrWrongItem")
    case "DAMAGED": return String(localized: "rrDamaged")
    case "DEFECTIVE": return String(localized: "rrDefective")
    case "MISSING_PARTS": return String(localized: "rrMissingParts")
    case "NOT_AS_DESCRIBED": return String(localized: "rrNotAsDescribed")
    case "COUNTERFEIT", "COUNTERFEIT_SUSPECTED": return String(localized: "rrCounterfeit")
    case "NOT_RECEIVED": return String(localized: "drNotReceived")
    case "SELLER_UNRESPONSIVE": return String(localized: "drSellerUnresponsive")
    default: return String(localized: "rrOther")
    }
}

func decisionLabel(_ code: String) -> String {
    switch code.uppercased() {
    case "FULL_REFUND": return String(localized: "decFullRefund")
    case "PARTIAL_REFUND": return String(localized: "decPartialRefund")
    case "REJECT_CLAIM": return String(localized: "decRejectClaim")
    case "RELEASE_TO_SELLER": return String(localized: "decReleaseToSeller")
    case "RETURN_REQUIRED": return String(localized: "decReturnRequired")
    case "REPLACEMENT": return String(localized: "decReplacement")
    default: return String(localized: "errorUnknown")
    }
}
