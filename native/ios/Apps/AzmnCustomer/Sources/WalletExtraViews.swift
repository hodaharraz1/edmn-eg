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
                    ProgressView().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("requestPayout")
        .task(id: model.session?.userId) { await load() }
    }

    private func load() async {
        loading = true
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
                    ProgressView().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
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
struct WalletActivityView: View {
    @ObservedObject var model: AppModel

    @State private var entries: [WalletActivityData] = []
    @State private var loading = true
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
                } else if entries.isEmpty {
                    AzmnMessageState(titleKey: "noActivity")
                } else {
                    ForEach(entries) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                Text(entry.ref).font(AzmnCairo.body).foregroundStyle(AzmnColors.textPrimary)
                                Text("\(AzmnDate.date(entry.createdAt))  \(entry.status)")
                                    .font(AzmnCairo.caption)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                            Spacer()
                            Text(AzmnMoney.egp(entry.inbound ? entry.amountPiastres : -entry.amountPiastres))
                                .font(AzmnCairo.subheadline(.semibold))
                                .foregroundStyle(AzmnColors.textPrimary)
                        }
                        .padding(.vertical, AzmnSpacing.xxs)
                    }
                }
                if let failure {
                    AzmnNotice(key: problemKey(failure), tone: .danger)
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("recentActivity")
        .task(id: model.session?.userId) { await load() }
    }

    private func load() async {
        loading = true
        do { entries = try await model.gateway.walletActivity() }
        catch let failureCode as AuthFailure { failure = AppModel.problemCode(failureCode) }
        catch { failure = "network" }
        loading = false
    }
}

func receivingStatusKey(_ status: String) -> LocalizedStringKey {
    let word = status.uppercased()
    if word.contains("APPROV") { return "accountVerified" }
    if word.contains("REJECT") { return "accountRejected" }
    return "accountUnderReview"
}
