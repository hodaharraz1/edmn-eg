import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The customers' questions on the store's products, newest first, with the ones waiting for an answer marked by the
/// server's own count. An answered question shows its answers and no field.
struct SellerQuestionsView: View {
    @ObservedObject var model: AppModel

    @State private var inbox: SellerQaInboxData?
    @State private var items: [SellerQuestionData] = []
    @State private var page = 1
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busyId: String?
    /// PAGING-01: true while a page is in flight, so a second tap on "load more" does not ask for the same page again.
    @State private var loading = false
    @State private var drafts: [String: String] = [:]
    // One key per answer: a retry after a lost response publishes the same answer instead of posting it twice.
    @State private var answerIntent = IdempotencyIntent()

    var body: some View {
        Group {
            if let failure, inbox == nil {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load(1) } }
                )
            } else if let inbox {
                content(inbox)
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("sellerQaTitle")
        .task { await load(1) }
    }

    @ViewBuilder
    private func content(_ inbox: SellerQaInboxData) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let notice {
                    AzmnNotice(key: notice, tone: .info)
                }
                // FIX-LOADMORE-01: a failed "load more" used to leave nothing on screen. The error state only draws while
                // no page has loaded, so the button looked dead and the reason never appeared. The rows stay, and the
                // reason shows above them.
                if let failure, !items.isEmpty {
                    AzmnNotice(key: problemKey(failure), tone: .warning)
                }
                if inbox.pendingCount > 0 {
                    AzmnKeyValue(name: String(localized: "sellerQaPending"), value: String(inbox.pendingCount))
                }
                if let average = inbox.avgFirstResponseMinutes {
                    AzmnKeyValue(
                        name: String(localized: "sellerQaAvgResponse"),
                        value: String(format: "%.0f", locale: appNumberLocale, average)
                    )
                }
                if items.isEmpty {
                    Text("sellerQaEmpty")
                        .font(AzmnCairo.body)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                ForEach(items) { question in
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            Text(question.productTitle)
                                .font(AzmnCairo.caption)
                                .foregroundStyle(AzmnColors.textSecondary)
                            Text(question.questionText)
                                .font(AzmnCairo.subheadline(.semibold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Text(AzmnDate.date(question.createdAt) + " - " + question.askerFirstName)
                                .font(AzmnCairo.caption)
                                .foregroundStyle(AzmnColors.textSecondary)
                            ForEach(question.answers) { answer in
                                Text(answer.answerText)
                                    .font(AzmnCairo.body)
                                    .foregroundStyle(AzmnColors.textPrimary)
                            }
                            if question.answered {
                                AzmnStatusChip(key: "qaAnswerPublished", tone: .success)
                            } else {
                                AzmnField(
                                    key: "qaAnswerHint",
                                    text: Binding(
                                        get: { drafts[question.id] ?? "" },
                                        set: { drafts[question.id] = $0 }
                                    )
                                )
                                AzmnPrimaryButton(
                                    key: "qaAnswer",
                                    loading: busyId == question.id,
                                    enabled: busyId == nil && (drafts[question.id] ?? "").trimmingCharacters(in: .whitespaces).count >= 2
                                ) {
                                    Task { await answer(question.id) }
                                }
                            }
                        }
                    }
                }
                if items.count < inbox.total {
                    AzmnPrimaryButton(key: "loadMore") { Task { await load(page + 1) } }
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.bottom, AzmnSpacing.screen)
        }
    }

    private func load(_ next: Int) async {
        // PAGING-01: a second tap while the first page was in flight asked for the same page again, so the same
        // questions were appended twice.
        if loading && next > 1 { return }
        loading = true
        failure = nil
        defer { loading = false }
        do {
            let result = try await model.gateway.sellerQaInbox(page: next)
            inbox = result
            items = next == 1 ? result.questions : items + result.questions
            page = next
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }

    private func answer(_ id: String) async {
        guard let questionId = UUID(uuidString: id) else { return }
        let text = (drafts[id] ?? "").trimmingCharacters(in: .whitespaces)
        busyId = id
        notice = nil
        do {
            _ = try await model.gateway.answerSellerQuestion(questionId, text: text, idempotencyKey: answerIntent.key)
            answerIntent.onSuccess()
            notice = "qaAnswerPublished"
            drafts[id] = ""
            await load(1)
        } catch let refused as AuthFailure {
            answerIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            answerIntent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busyId = nil
    }
}

/// The store's returns: the server's summaries, and one return with the steps the server allows on it.
struct StoreReturnsView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    var body: some View {
        LoadView(key: 0, load: { [gateway = model.gateway] in try await gateway.storeReturns() }) { cases in
            ScrollView {
                VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                    ForEach(cases) { item in
                        AzmnCard {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                HStack {
                                    Text(item.number)
                                        .font(AzmnCairo.subheadline(.semibold))
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    Spacer()
                                    AzmnStatusChip(key: storeReturnStatusText(item.status), tone: storeReturnStatusTone(item.status))
                                }
                                Text(item.reason)
                                    .font(AzmnCairo.body)
                                    .foregroundStyle(AzmnColors.textPrimary)
                                AzmnPrimaryButton(key: "orderDetails") {
                                    router.push(.feature(
                                        feature: "seller",
                                        screen: "return",
                                        args: ["returnId": item.id]
                                    ))
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, AzmnSpacing.screen)
                .padding(.bottom, AzmnSpacing.screen)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("storeReturnRequests")
    }
}

struct StoreReturnView: View {
    @ObservedObject var model: AppModel
    let returnId: String

    @State private var item: ReturnData?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busy = false
    /// One key per step, so a retried step keeps its key and a different step does not borrow it.
    @State private var stepIntents: [String: IdempotencyIntent] = [:]
    /// The server refuses a rejection without a reason the buyer reads (`rejectReturn` calls `requireReason`), so a
    /// reject asks for it first, as Flutter's prompt does.
    @State private var askingRejectReason = false
    @State private var rejectReason = ""

    var body: some View {
        Group {
            if let failure, item == nil {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if let item {
                content(item)
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("storeReturnRequests")
        .task { await load() }
        .sheet(isPresented: $askingRejectReason) {
            PromptSheet(key: "rejectReasonHint", text: $rejectReason) { reason in
                askingRejectReason = false
                let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !why.isEmpty else { return }
                Task { await run("REJECT", reason: why) }
            }
        }
    }

    @ViewBuilder
    private func content(_ item: ReturnData) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let notice {
                    AzmnNotice(key: notice, tone: .info)
                }
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        HStack {
                            Text(item.number)
                                .font(AzmnCairo.title3(.bold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Spacer()
                            AzmnStatusChip(key: storeReturnStatusText(item.status), tone: storeReturnStatusTone(item.status))
                        }
                        AzmnKeyValue(name: String(localized: "orderDetails"), value: item.orderLabel)
                        AzmnKeyValue(name: String(localized: "noteLabel"), value: item.reason)
                        if let refund = item.refundAmountPiastres {
                            AzmnKeyValue(name: String(localized: "refundsTotal"), value: AzmnMoney.egp(refund))
                        }
                        Text(item.description)
                            .font(AzmnCairo.body)
                            .foregroundStyle(AzmnColors.textPrimary)
                    }
                }
                AzmnSectionHeader(key: "returnedItems")
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        ForEach(item.items) { line in
                            AzmnKeyValue(name: line.title, value: String(line.quantity))
                        }
                    }
                }
                AzmnNotice(key: "acceptRefundNote", tone: .info)
                ForEach(item.allowedActions, id: \.self) { action in
                    AzmnPrimaryButton(key: storeReturnStepText(action), loading: busy, enabled: !busy) {
                        if action == "REJECT" {
                            askingRejectReason = true
                        } else {
                            Task { await run(action) }
                        }
                    }
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.bottom, AzmnSpacing.screen)
        }
    }

    private func load() async {
        guard let id = UUID(uuidString: returnId) else {
            failure = "not_found"
            return
        }
        failure = nil
        do {
            item = try await model.gateway.storeReturn(id)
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

    private func run(_ step: String, reason: String? = nil) async {
        guard let id = UUID(uuidString: returnId) else { return }
        let intent = intent(step)
        busy = true
        notice = nil
        do {
            item = try await model.gateway.runStoreReturnStep(id, step: step, reason: reason, idempotencyKey: intent.key)
            intent.onSuccess()
        } catch let refused as AuthFailure {
            intent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            intent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }
}

/// The store's disputes: the list, one case with its messages, and a reply.
struct StoreDisputesView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    var body: some View {
        LoadView(key: 0, load: { [gateway = model.gateway] in try await gateway.storeDisputes() }) { cases in
            ScrollView {
                VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                    ForEach(cases) { item in
                        AzmnCard {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                HStack {
                                    Text(item.number)
                                        .font(AzmnCairo.subheadline(.semibold))
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    Spacer()
                                    AzmnStatusChip(key: storeDisputeStatusText(item.status), tone: storeDisputeStatusTone(item.status))
                                }
                                Text(item.reasonCode)
                                    .font(AzmnCairo.body)
                                    .foregroundStyle(AzmnColors.textPrimary)
                                AzmnPrimaryButton(key: "orderDetails") {
                                    router.push(.feature(
                                        feature: "seller",
                                        screen: "dispute",
                                        args: ["disputeId": item.id]
                                    ))
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, AzmnSpacing.screen)
                .padding(.bottom, AzmnSpacing.screen)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("storeDisputes")
    }
}

struct StoreDisputeView: View {
    @ObservedObject var model: AppModel
    let disputeId: String

    @State private var item: DisputeData?
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busy = false
    @State private var reply = ""
    @State private var replyIntent = IdempotencyIntent()

    var body: some View {
        Group {
            if let failure, item == nil {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if let item {
                content(item)
            } else {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("storeDisputes")
        .task { await load() }
    }

    @ViewBuilder
    private func content(_ item: DisputeData) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let notice {
                    AzmnNotice(key: notice, tone: .info)
                }
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        HStack {
                            Text(item.number)
                                .font(AzmnCairo.title3(.bold))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Spacer()
                            AzmnStatusChip(key: storeDisputeStatusText(item.status), tone: storeDisputeStatusTone(item.status))
                        }
                        AzmnKeyValue(name: String(localized: "noteLabel"), value: item.reasonCode)
                        Text(item.description)
                            .font(AzmnCairo.body)
                            .foregroundStyle(AzmnColors.textPrimary)
                    }
                }
                ForEach(item.messages) { message in
                    AzmnCard {
                        Text(message.body)
                            .font(AzmnCairo.body)
                            .foregroundStyle(AzmnColors.textPrimary)
                    }
                }
                AzmnField(key: "writeReply", text: $reply)
                AzmnPrimaryButton(
                    key: "send",
                    loading: busy,
                    enabled: !busy && reply.trimmingCharacters(in: .whitespaces).count >= 2
                ) {
                    Task { await send() }
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.bottom, AzmnSpacing.screen)
        }
    }

    private func load() async {
        guard let id = UUID(uuidString: disputeId) else {
            failure = "not_found"
            return
        }
        failure = nil
        do {
            item = try await model.gateway.storeDispute(id)
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }

    private func send() async {
        guard let id = UUID(uuidString: disputeId) else { return }
        let text = reply.trimmingCharacters(in: .whitespaces)
        busy = true
        notice = nil
        do {
            item = try await model.gateway.replyStoreDispute(id, body: text, idempotencyKey: replyIntent.key)
            replyIntent.onSuccess()
            reply = ""
        } catch let refused as AuthFailure {
            replyIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            replyIntent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }
}

/// The steps a store runs on a return, in the words the buyer reads on the same case.
func storeReturnStepText(_ step: String) -> LocalizedStringKey {
    switch step {
    case "APPROVE": return "acceptReturnRefund"
    case "REJECT": return "sellerRejected"
    case "MARK_RECEIVED": return "markReturnReceived"
    case "START_INSPECTION": return "conditionNotes"
    case "ACCEPT": return "confirm"
    default: return LocalizedStringKey(step)
    }
}
