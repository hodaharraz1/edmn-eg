import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The store's balance: every bucket the server keeps, and the one figure that can actually be withdrawn. Nothing is
/// computed here - the withdrawable number is the server's, and so is the sentence that says why it cannot move.
struct SellerFundsView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    var body: some View {
        LoadView(key: 0, load: { [gateway = model.gateway] in try await gateway.sellerFunds() }) { funds in
            ScrollView {
                VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            Text("availableToWithdraw")
                                .font(AzmnCairo.subheadline)
                                .foregroundStyle(AzmnColors.textSecondary)
                            Text(AzmnMoney.egp(funds.withdrawablePiastres))
                                .font(AzmnCairo.largeTitle(.heavy))
                                .foregroundStyle(AzmnColors.textPrimary)
                            if funds.openPayoutRequests > 0 {
                                AzmnKeyValue(
                                    name: String(localized: "payoutHistory"),
                                    value: String(funds.openPayoutRequests)
                                )
                            }
                        }
                    }
                    if let reason = funds.blockReasonAr {
                        Text(reason)
                            .font(AzmnCairo.subheadline)
                            .foregroundStyle(AzmnColors.warning)
                    }
                    AzmnSectionHeader(key: "balanceBreakdown")
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            AzmnKeyValue(name: String(localized: "fundsPending"), value: AzmnMoney.egp(funds.pendingPiastres))
                            AzmnKeyValue(name: String(localized: "fundsAvailable"), value: AzmnMoney.egp(funds.availablePiastres))
                            AzmnKeyValue(name: String(localized: "fundsHeld"), value: AzmnMoney.egp(funds.heldPiastres))
                            AzmnKeyValue(name: String(localized: "fundsReserved"), value: AzmnMoney.egp(funds.reservedForPayoutPiastres))
                            AzmnKeyValue(name: String(localized: "fundsDebt"), value: AzmnMoney.egp(funds.bookedDebtPiastres))
                            AzmnKeyValue(name: String(localized: "fundsUnsecured"), value: AzmnMoney.egp(funds.unsecuredClaimsPiastres))
                            AzmnKeyValue(name: String(localized: "withdrawable"), value: AzmnMoney.egp(funds.withdrawablePiastres))
                        }
                    }
                    Text("fundsNote")
                        .font(AzmnCairo.subheadline)
                        .foregroundStyle(AzmnColors.textSecondary)
                    AzmnPrimaryButton(key: "payoutRequests") {
                        router.push(.feature(feature: "seller", screen: "payouts", args: [:]))
                    }
                    AzmnSecondaryButton(key: "identityTitle") {
                        router.push(.feature(feature: "seller", screen: "identity", args: [:]))
                    }
                }
                .padding(.horizontal, AzmnSpacing.screen)
                .padding(.bottom, AzmnSpacing.screen)
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("earningsBalance")
    }
}

/// The payout account, the requests already made, and a new request: the amount is typed in pounds, the server previews
/// what would arrive, and only then is the request sent. The app never divides a payout itself.
struct SellerPayoutsView: View {
    @ObservedObject var model: AppModel

    @State private var account: SellerPayoutAccountData?
    @State private var items: [SellerPayoutRequestData] = []
    @State private var loaded = false
    @State private var failure: String?
    @State private var notice: LocalizedStringKey?
    @State private var busy = false
    @State private var preview: SellerPayoutPreviewData?
    @State private var amountText = ""
    @State private var amountTouched = false

    /// NUMBER-FIELDS-01: the amount is required by POST /api/v1/seller/payout-requests (`required: [amountPiastres,
    /// clientKey]` in openapi/mobile.v1.json), so an empty or zero field says so instead of only greying the button. The
    /// message waits for the first keystroke: a form that has not been touched yet is not an error.
    private var amountProblem: AzmnNumberProblem? {
        AzmnNumbers.touchedAmountProblem(amountText, touched: amountTouched)
    }
    @State private var clientKey = UUID().uuidString
    @State private var cancelIntent = IdempotencyIntent()

    private var amount: Int? {
        guard let whole = Int(amountText), whole > 0 else { return nil }
        return whole * 100
    }

    var body: some View {
        Group {
            if let failure, !loaded {
                AzmnMessageState(
                    titleKey: "stateErrorTitle",
                    bodyKey: problemKey(failure),
                    actionKey: "retry",
                    action: { Task { await load() } }
                )
            } else if !loaded {
                AzmnSpinner().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                content
            }
        }
        .background(AzmnColors.background)
        .navigationTitle("payoutRequests")
        .task { await load() }
    }

    @ViewBuilder
    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if let notice {
                    AzmnNotice(key: notice, tone: .info)
                }
                if model.config?.realMoney == false {
                    AzmnNotice(key: "payoutTestNotice", tone: .warning)
                }
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                        AzmnSectionHeader(key: "payoutAccount")
                        if let account {
                            AzmnKeyValue(name: account.type, value: account.label)
                        } else {
                            Text("payoutBlockNoAccount")
                                .font(AzmnCairo.body)
                                .foregroundStyle(AzmnColors.textPrimary)
                        }
                        Text("payoutAccountNote")
                            .font(AzmnCairo.subheadline)
                            .foregroundStyle(AzmnColors.textSecondary)
                    }
                }
                AzmnCard {
                    VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                        AzmnSectionHeader(key: "requestPayout")
                        AzmnField(
                            key: "withdrawable",
                            text: Binding(
                                get: { amountText },
                                set: { value in
                                    amountTouched = true
                                    amountText = azmnLatinDigits(value).filter { $0.isNumber }
                                    preview = nil
                                }
                            ),
                            isError: amountProblem != nil,
                            supporting: amountProblem.map(numberProblemKey),
                            keyboard: .numberPad
                        )
                        if let preview {
                            AzmnKeyValue(name: String(localized: "payoutNetAmount"), value: AzmnMoney.egp(preview.netPiastres))
                            ForEach(preview.warnings, id: \.self) { warning in
                                Text(warning)
                                    .font(AzmnCairo.subheadline)
                                    .foregroundStyle(AzmnColors.warning)
                            }
                            ForEach(preview.violations, id: \.self) { violation in
                                Text(violation)
                                    .font(AzmnCairo.subheadline)
                                    .foregroundStyle(AzmnColors.error)
                            }
                            Text("payoutPreviewNote")
                                .font(AzmnCairo.subheadline)
                                .foregroundStyle(AzmnColors.textSecondary)
                        }
                        HStack(spacing: AzmnSpacing.sm) {
                            AzmnSecondaryButton(key: "payoutNetAmount", enabled: amountProblem == nil) {
                                Task { await runPreview() }
                            }
                            AzmnPrimaryButton(
                                key: "sendPayoutRequest",
                                loading: busy,
                                enabled: !busy && amount != nil && amountProblem == nil && preview != nil
                                    && (preview?.violations.isEmpty ?? false)
                            ) {
                                Task { await send() }
                            }
                        }
                        Text("payoutRequestNote")
                            .font(AzmnCairo.subheadline)
                            .foregroundStyle(AzmnColors.textSecondary)
                    }
                }
                AzmnSectionHeader(key: "payoutHistory")
                if items.isEmpty {
                    Text("noPayouts")
                        .font(AzmnCairo.body)
                        .foregroundStyle(AzmnColors.textSecondary)
                }
                ForEach(items) { request in
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            HStack {
                                Text(AzmnMoney.egp(request.amountPiastres))
                                    .font(AzmnCairo.subheadline(.semibold))
                                    .foregroundStyle(AzmnColors.textPrimary)
                                Spacer()
                                AzmnStatusChip(key: payoutStatusText(request.status), tone: payoutStatusTone(request.status))
                            }
                            Text(AzmnDate.date(request.createdAt))
                                .font(AzmnCairo.caption)
                                .foregroundStyle(AzmnColors.textSecondary)
                            if let reference = request.reference {
                                Text(reference)
                                    .font(AzmnCairo.caption)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                            if let reason = request.reasonAr {
                                Text(reason)
                                    .font(AzmnCairo.subheadline)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                            if request.cancellable {
                                AzmnSecondaryButton(key: "cancelPayoutConfirm") {
                                    Task { await cancel(request.id) }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.bottom, AzmnSpacing.screen)
        }
    }

    private func load() async {
        failure = nil
        do {
            account = try await model.gateway.sellerPayoutAccount()
            items = try await model.gateway.sellerPayoutRequests()
        } catch let refused as AuthFailure {
            failure = AppModel.problemCode(refused)
        } catch {
            failure = "network"
        }
        loaded = true
    }

    private func runPreview() async {
        guard let amount else { return }
        busy = true
        notice = nil
        do {
            preview = try await model.gateway.previewSellerPayout(amountPiastres: amount)
        } catch let refused as AuthFailure {
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }

    private func send() async {
        guard let amount else { return }
        busy = true
        notice = nil
        do {
            let created = try await model.gateway.createSellerPayoutRequest(
                amountPiastres: amount,
                clientKey: clientKey
            )
            if created {
                notice = "payoutRequested"
                clientKey = UUID().uuidString
                amountText = ""
                preview = nil
                items = try await model.gateway.sellerPayoutRequests()
            } else {
                notice = "payoutAlreadyRequested"
            }
        } catch let refused as AuthFailure {
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }

    private func cancel(_ id: String) async {
        guard let requestId = UUID(uuidString: id) else { return }
        busy = true
        do {
            items = try await model.gateway.cancelSellerPayoutRequest(requestId, idempotencyKey: cancelIntent.key)
            cancelIntent.onSuccess()
        } catch let refused as AuthFailure {
            cancelIntent.onFailure(code: AppModel.problemCode(refused))
            notice = problemKey(AppModel.problemCode(refused))
        } catch {
            cancelIntent.onFailure(code: nil)
            notice = problemKey(Problem.code(error))
        }
        busy = false
    }
}

/// The statement: what the server booked, one line at a time, with the totals it gives on top. Every figure is the
/// ledger's own.
struct SellerStatementView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        LoadView(key: 0, load: { [gateway = model.gateway] in try await gateway.sellerStatement() }) { statement in
            ScrollView {
                VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            AzmnKeyValue(name: String(localized: "dashGross"), value: AzmnMoney.egp(statement.totals.grossSalesPiastres))
                            AzmnKeyValue(name: String(localized: "commission"), value: AzmnMoney.egp(-statement.totals.edmnFeesPiastres))
                            AzmnKeyValue(name: String(localized: "refundsTotal"), value: AzmnMoney.egp(-statement.totals.refundsPiastres))
                            AzmnKeyValue(name: String(localized: "fundsPending"), value: AzmnMoney.egp(statement.totals.pendingPiastres))
                            AzmnKeyValue(name: String(localized: "fundsAvailable"), value: AzmnMoney.egp(statement.totals.ledgerAvailablePiastres))
                            AzmnKeyValue(name: String(localized: "fundsReserved"), value: AzmnMoney.egp(statement.totals.reservedPiastres))
                            AzmnKeyValue(name: String(localized: "fundsDebt"), value: AzmnMoney.egp(statement.totals.debtPiastres))
                        }
                    }
                    AzmnSectionHeader(key: "fundsByOrder")
                    ForEach(statement.rows) { row in
                        AzmnCard {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                HStack {
                                    Text(row.description)
                                        .font(AzmnCairo.subheadline(.semibold))
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    Spacer()
                                    Text(AzmnMoney.egp(row.netEffectPiastres))
                                        .font(AzmnCairo.subheadline(.semibold))
                                        .foregroundStyle(AzmnColors.textPrimary)
                                }
                                Text(AzmnDate.date(row.date))
                                    .font(AzmnCairo.caption)
                                    .foregroundStyle(AzmnColors.textSecondary)
                                if let orderRef = row.orderRef {
                                    Text(orderRef)
                                        .font(AzmnCairo.caption)
                                        .foregroundStyle(AzmnColors.textSecondary)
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
        .navigationTitle("financialStatement")
    }
}
