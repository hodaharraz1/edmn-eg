import AzmnCore
import AzmnSessionKit
import SwiftUI

/// Asking for a payout: the amount, the account it goes to, and the server's own preview before the request is made.
/// The transfer cost and the net are the server's numbers, never the app's arithmetic.
struct PayoutView: View {
    @ObservedObject var model: AppModel

    @State private var wallet: WalletFullData?
    @State private var requests: [PayoutRequestData] = []
    @State private var amount = ""
    @State private var destination: String?
    @State private var preview: PayoutPreviewData?
    @State private var loading = true
    @State private var busy = false
    @State private var failure: String?

    private var amountPiastres: Int? {
        guard let whole = Int(amount.trimmingCharacters(in: .whitespaces)), whole > 0 else { return nil }
        return whole * 100
    }

    @State private var payoutIntent = MoneyIntent()
    @State private var cancelIntent = MoneyIntent()
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                if let wallet {
                    if !wallet.realMoney {
                        AzmnNotice(key: "payoutTestNotice", tone: .warning)
                    }
                    if let blocked = wallet.payout.blockReason {
                        AzmnNotice(key: payoutBlockKey(blocked), tone: .warning)
                    }
                    AzmnField(key: "amountEgpHint", text: $amount, keyboard: .numberPad)
                    if !wallet.payout.destinations.isEmpty {
                        AzmnSectionHeader(key: "payoutDestination")
                        ForEach(wallet.payout.destinations) { option in
                            Button {
                                destination = option.key
                                Task { await loadPreview() }
                            } label: {
                                HStack {
                                    Text(option.label).font(AzmnCairo.body).foregroundStyle(AzmnColors.textPrimary)
                                    Spacer()
                                    if destination == option.key {
                                        Image(systemName: "checkmark").foregroundStyle(AzmnColors.primary)
                                    }
                                }
                                .padding(.vertical, AzmnSpacing.xxs)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if let preview {
                        AzmnCard {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                AzmnKeyValue(name: String(localized: "transferCost"), value: AzmnMoney.egp(preview.transferCostPiastres))
                                AzmnKeyValue(name: String(localized: "payoutNetAmount"), value: AzmnMoney.egp(preview.netPiastres))
                                ForEach(preview.violations, id: \.self) { violation in
                                    AzmnNotice(key: problemKey(violation), tone: .danger)
                                }
                                ForEach(preview.warnings, id: \.self) { warning in
                                    AzmnNotice(key: problemKey(warning), tone: .warning)
                                }
                            }
                        }
                    }
                    if let failure {
                        AzmnNotice(key: problemKey(failure), tone: .danger)
                    }
                    AzmnPrimaryButton(
                        key: "requestPayout",
                        loading: busy,
                        enabled: preview?.fits == true && destination != nil && amountPiastres != nil
                    ) {
                        Task { await submit() }
                    }
                    if !requests.isEmpty {
                        AzmnSectionHeader(key: "payoutRequests")
                        ForEach(requests) { request in
                            AzmnCard {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    HStack {
                                        Text(request.number).font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                                        Spacer()
                                        Text(request.status).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                                    }
                                    AzmnKeyValue(name: String(localized: "checkAmount"), value: AzmnMoney.egp(request.amountPiastres))
                                    if let reason = request.reasonAr, !request.cancellable {
                                        Text(reason).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                                    }
                                    if request.cancellable {
                                        AzmnSecondaryButton(key: "cancel") {
                                            Task { await cancel(request.id) }
                                        }
                                    }
                                }
                            }
                        }
                    }
                } else if loading {
                    AzmnSpinner().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                } else if let failure {
                    // PAYOUT-EMPTY-01: a load that failed left `wallet` nil, `loading` false and nothing on screen, so
                    // the buyer saw an empty page with no way back. The reason and a retry are drawn instead.
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                        Task { await load() }
                    }
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("requestPayout")
        .task(id: model.session?.userId) { await load() }
        // PAYOUT-PREVIEW-01: the amount and the destination together decide the quote. Changing the amount used to leave
        // the old quote on screen while the button kept its old verdict, so a payout that no longer fit could be sent.
        .task(id: previewKey) { await refreshPreview() }
    }

    /// What the quote is made of: the amount as typed and the chosen destination.
    private var previewKey: String { "\(amount)|\(destination ?? "")" }

    /// A keystroke is not a request: the quote is asked for once the typing has settled, and it is dropped the moment the
    /// amount changes so a stale verdict can never enable the button.
    private func refreshPreview() async {
        preview = nil
        guard amountPiastres != nil, destination != nil else { return }
        try? await Task.sleep(nanoseconds: 400_000_000)
        guard !Task.isCancelled else { return }
        await loadPreview()
    }

    private func load() async {
        loading = true
        failure = nil
        do {
            wallet = try await model.gateway.walletFull()
            requests = try await model.gateway.payoutRequests()
            destination = destination ?? wallet?.payout.destinations.first?.key
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
        loading = false
    }

    private func loadPreview() async {
        guard let amountPiastres, let destination else { preview = nil; return }
        do { preview = try await model.gateway.previewPayout(amountPiastres: amountPiastres, destination: destination) }
        catch { preview = nil; failure = "network" }
    }

    private func submit() async {
        guard let amountPiastres, let destination else { return }
        busy = true
        failure = nil
        do {
            requests = try await model.gateway.requestPayout(
                amountPiastres: amountPiastres,
                destination: destination,
                key: payoutIntent.key
            )
            payoutIntent.onSuccess()
            preview = nil
            amount = ""
        } catch let failureCode as AuthFailure {
            payoutIntent.onFailure(code: AppModel.problemCode(failureCode))
            failure = AppModel.problemCode(failureCode)
        } catch {
            payoutIntent.onFailure(code: nil)
            failure = "network"
        }
        busy = false
    }

    private func cancel(_ id: String) async {
        busy = true
        do {
            requests = try await model.gateway.cancelPayout(id: id, key: cancelIntent.key)
            cancelIntent.onSuccess()
        } catch let failureCode as AuthFailure {
            cancelIntent.onFailure(code: AppModel.problemCode(failureCode))
            failure = AppModel.problemCode(failureCode)
        } catch {
            cancelIntent.onFailure(code: nil)
            failure = "network"
        }
        busy = false
    }
}

/// The accounts a payout can go to. Adding one asks for a shape the server validates per type, so this screen lists what
/// exists and archives what is no longer wanted; a new account is added from the Flutter-parity form in a later package.
struct ReceivingAccountsView: View {
    @ObservedObject var model: AppModel

    @State private var accounts: [ReceivingAccountData] = []
    @State private var loading = true
    @State private var failure: String?
    @State private var archiveIntent = IdempotencyIntent()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                if loading {
                    AzmnSpinner().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                } else if accounts.isEmpty {
                    AzmnMessageState(titleKey: "noReceivingAccounts", bodyKey: "receivingAccountsNote")
                } else {
                    ForEach(accounts) { account in
                        AzmnCard {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                HStack {
                                    Text(account.label).font(AzmnCairo.subheadline(.semibold)).foregroundStyle(AzmnColors.textPrimary)
                                    Spacer()
                                    AzmnStatusChip(key: receivingStatusKey(account.status), tone: account.status.uppercased() == "APPROVED" ? .success : .warning)
                                }
                                Text(account.holderName).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                                if let note = account.reviewNote, !note.isEmpty {
                                    Text(note).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                                }
                                AzmnSecondaryButton(key: "removeAccount") {
                                    Task { await archive(account.id) }
                                }
                            }
                        }
                    }
                }
                if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("receivingAccounts")
        .task(id: model.session?.userId) { await load() }
    }

    private func load() async {
        loading = true
        do { accounts = try await model.gateway.receivingAccounts() }
        catch let failureCode as AuthFailure { failure = AppModel.problemCode(failureCode) }
        catch { failure = "network" }
        loading = false
    }

    private func archive(_ id: String) async {
        do {
            accounts = try await model.gateway.archiveReceivingAccount(id: id, idempotencyKey: archiveIntent.key)
            archiveIntent.onSuccess()
        } catch let failureCode as AuthFailure {
            archiveIntent.onFailure(code: AppModel.problemCode(failureCode))
            failure = AppModel.problemCode(failureCode)
        } catch {
            archiveIntent.onFailure(code: nil)
            failure = "network"
        }
    }
}

/// The wallet's own ledger: every payment, refund and payout the server recorded, newest first.
/// D26: the full history, filtered and paged (`wallet_screens.dart:509-565`). The kind and the reference are the
/// server's own query, so a page always holds what the filter says, and a page replaces the one before it.
struct WalletActivityView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter

    @State private var entries: [WalletActivityData] = []
    @State private var page = 1
    @State private var kind: String?
    @State private var query = ""
    @State private var loading = true
    @State private var failure: String?
    @State private var more = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                // Flutter asks the server on submit, not on every keystroke (`wallet_screens.dart:531-539`).
                SearchBar(
                    initial: "",
                    hintKey: "searchByReference",
                    onChange: { _ in },
                    onSubmit: { value in
                        query = value.trimmingCharacters(in: .whitespacesAndNewlines)
                        Task { await load(1) }
                    }
                )
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AzmnSpacing.xs) {
                        ForEach(activityKindOptions) { option in
                            OrderPill(key: option.labelKey, selected: option.value == kind) {
                                kind = option.value
                                Task { await load(1) }
                            }
                        }
                    }
                }
                if loading {
                    AzmnSpinner().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                } else if let failure {
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                        Task { await load(1) }
                    }
                } else if entries.isEmpty {
                    AzmnMessageState(titleKey: "noActivity")
                } else {
                    AzmnCard {
                        VStack(alignment: .leading, spacing: 0) {
                            // Flutter's `ActivityRow` (`wallet_screens.dart:490-507`): the entry in the app's words with
                            // its own status chip, a signed amount, and a tap that opens the reference support asks for.
                            ForEach(entries) { entry in
                                Button {
                                    router.push(.feature(feature: "wallet", screen: "activityDetail", args: ["activityId": entry.id]))
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                            Text(activityTitleKey(entry.kind, entry.ref))
                                                .font(AzmnCairo.subheadline(.semibold))
                                                .foregroundStyle(AzmnColors.textPrimary)
                                            Text(AzmnDate.dateTime(entry.createdAt))
                                                .font(AzmnCairo.caption)
                                                .foregroundStyle(AzmnColors.textSecondary)
                                            if let key = activityStatusChip(entry.kind, entry.status).0 {
                                                AzmnStatusChip(key: key, tone: activityStatusChip(entry.kind, entry.status).1)
                                            } else {
                                                AzmnStatusChip(tone: activityStatusChip(entry.kind, entry.status).1, raw: entry.status)
                                            }
                                        }
                                        Spacer()
                                        Text(signedEgp(entry.inbound ? entry.amountPiastres : -entry.amountPiastres))
                                            .font(AzmnCairo.subheadline(.semibold))
                                            .foregroundStyle(entry.inbound ? AzmnColors.success : AzmnColors.textPrimary)
                                    }
                                    .padding(.vertical, AzmnSpacing.xs)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if more {
                        AzmnSecondaryButton(key: "next") { Task { await load(page + 1) } }
                    }
                    if page > 1 {
                        AzmnSecondaryButton(key: "previousPage") { Task { await load(page - 1) } }
                    }
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("transactionHistory")
        .task(id: model.session?.userId) { await load(1) }
    }

    private func load(_ next: Int) async {
        loading = true
        failure = nil
        do {
            let response = try await model.gateway.walletActivityPage(
                page: next,
                kind: kind,
                q: query.isEmpty ? nil : query
            )
            entries = response.items
            page = next
            more = response.hasMore
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
        loading = false
    }
}

/// Flutter's four pills (`wallet_screens.dart:541-545`), in its order: everything, then each kind of entry.
private struct ActivityKindOption: Identifiable {
    let value: String?
    let labelKey: LocalizedStringKey
    var id: String { value ?? "ALL" }
}

/// Main-actor isolated: `ActivityKindOption` holds a `LocalizedStringKey`, which is not `Sendable`, so a plain global
/// `let` is not concurrency-safe under Swift 6. The only reader is a view body, which is already on the main actor.
@MainActor private let activityKindOptions: [ActivityKindOption] = [
    ActivityKindOption(value: nil, labelKey: "filterAll"),
    ActivityKindOption(value: "PAYMENT", labelKey: "filterPayments"),
    ActivityKindOption(value: "REFUND", labelKey: "filterRefunds"),
    ActivityKindOption(value: "PAYOUT", labelKey: "filterPayouts"),
]

func receivingStatusKey(_ status: String) -> LocalizedStringKey {
    let word = status.uppercased()
    if word.contains("APPROV") { return "accountVerified" }
    if word.contains("REJECT") { return "accountRejected" }
    return "accountUnderReview"
}

/// Flutter's `EgpText(signed: true)` (`money_text.dart:26-31`): a credit carries a plus, a debit already has its minus.
func signedEgp(_ piastres: Int) -> String {
    piastres > 0 ? "+" + AzmnMoney.egp(piastres) : AzmnMoney.egp(piastres)
}

/// Flutter's `ltrCode` (`wallet_screens.dart:481-482`): a code inside Arabic text is isolated so it never reverses.
func ltrValue(_ value: String) -> String {
    "\u{2066}" + value + "\u{2069}"
}

/// Flutter's `activityTitle` (`wallet_screens.dart:486-491`): the kind in the app's words, with the reference inside.
func activityTitleKey(_ kind: String, _ ref: String) -> LocalizedStringKey {
    switch kind.uppercased() {
    case "PAYMENT": return azmnFormatKey("activityPayment", ltrValue(ref))
    case "REFUND": return azmnFormatKey("activityRefund", ltrValue(ref))
    default: return azmnFormatKey("activityPayout", ltrValue(ref))
    }
}

/// Flutter's `activityStatus` (`wallet_screens.dart:476-481`): each kind of entry reads its status in its own words.
func activityStatusChip(_ kind: String, _ status: String) -> (LocalizedStringKey?, AzmnStatusChip.Tone) {
    switch kind.uppercased() {
    case "PAYMENT":
        return (Optional(paymentStatusKey(status)), paymentStatusTone(status))
    case "REFUND":
        let (key, tone) = refundStatusChip(status)
        return (key, tone)
    default:
        return (Optional(payoutStatusText(status)), payoutStatusTone(status))
    }
}

/// Flutter's `methodLabel` (`wallet_screens.dart:642-652`): the server's code in the app's words. A code the app does
/// not know is shown as the server sent it, which the caller does by falling back to the raw value.
func walletMethodLabel(_ code: String) -> String.LocalizationValue? {
    switch code.uppercased() {
    case "INSTAPAY": return "methodInstapay"
    case "VODAFONE_CASH", "ORANGE_CASH", "ETISALAT_CASH", "WE_PAY", "BM_WALLET", "MOBILE_WALLET": return "methodWallet"
    case "BANK_TRANSFER", "BANK_ACCOUNT": return "methodBank"
    case "COD": return "paymentCash"
    default: return nil
    }
}

/// Flutter's link labels (`wallet_screens.dart:624-627`): the payment, the deal or the order the entry belongs to.
func activityLinkKey(_ kind: String) -> LocalizedStringKey {
    switch kind.uppercased() {
    case "PAYMENT": return "paymentTitle"
    case "DEAL": return "protectedDeal"
    default: return "orderDetails"
    }
}

/// The note row's label: a payout's note is where the money went, every other entry's is a note.
private func activityNoteLabelKey(_ kind: String) -> String.LocalizationValue {
    kind.uppercased() == "PAYOUT" ? "destinationLabel" : "noteLabel"
}

/// D26/D27: one entry with the reference the support desk asks for (`wallet_screens.dart:567-635`).
struct WalletActivityDetailView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var router: AzmnRouter
    let activityId: String

    @State private var entry: WalletActivityData?
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let entry {
                    AzmnCard {
                        VStack(spacing: AzmnSpacing.xs) {
                            Text(activityTitleKey(entry.kind, entry.ref))
                                .font(AzmnCairo.subheadline)
                                .foregroundStyle(AzmnColors.textSecondary)
                            Text(signedEgp(entry.inbound ? entry.amountPiastres : -entry.amountPiastres))
                                .font(AzmnCairo.largeTitle(.heavy))
                                .foregroundStyle(entry.inbound ? AzmnColors.success : AzmnColors.textPrimary)
                            if let key = activityStatusChip(entry.kind, entry.status).0 {
                                AzmnStatusChip(key: key, tone: activityStatusChip(entry.kind, entry.status).1)
                            } else {
                                AzmnStatusChip(tone: activityStatusChip(entry.kind, entry.status).1, raw: entry.status)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    // Flutter's three notices (`wallet_screens.dart:601-608`), each in its own case only.
                    if entry.isTest == true {
                        AzmnNotice(key: "activityTestNotice", tone: .warning)
                    }
                    if entry.isTest == nil {
                        AzmnNotice(key: "activityMoneyModeUnknown", tone: .info)
                    }
                    if entry.kind.uppercased() == "PAYOUT" && entry.status == "TRANSFER_UNCERTAIN" {
                        AzmnNotice(key: "payoutUncertainNote", tone: .warning)
                    }
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            AzmnKeyValue(name: String(localized: "referenceNumber"), value: ltrValue(entry.ref))
                            AzmnKeyValue(name: String(localized: "dateLabel"), value: AzmnDate.dateTime(entry.createdAt))
                            if let method = entry.method {
                                AzmnKeyValue(
                                    name: String(localized: "methodLabel"),
                                    value: walletMethodLabel(method).map { String(localized: $0) } ?? method
                                )
                            }
                            if let reference = entry.reference {
                                AzmnKeyValue(name: String(localized: "transferReference"), value: ltrValue(reference))
                            }
                            if let note = entry.note, !note.isEmpty {
                                AzmnKeyValue(name: String(localized: activityNoteLabelKey(entry.kind)), value: note)
                            }
                        }
                    }
                    if let kind = entry.linkKind, let target = entry.linkId {
                        AzmnSecondaryButton(key: activityLinkKey(kind)) {
                            switch kind.uppercased() {
                            case "PAYMENT":
                                router.push(.feature(feature: "payments", screen: "payment", args: ["paymentId": target]))
                            case "DEAL":
                                router.push(.feature(feature: "deals", screen: "detail", args: ["dealId": target]))
                            default:
                                router.push(.feature(feature: "orders", screen: "detail", args: ["orderId": target]))
                            }
                        }
                    }
                } else if let failure {
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                        Task { await load() }
                    }
                } else {
                    AzmnSpinner().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("transactionDetails")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        failure = nil
        guard let id = UUID(uuidString: activityId) else {
            failure = "not_found"
            return
        }
        do {
            entry = try await model.gateway.walletActivityEntry(id: id)
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
    }
}
