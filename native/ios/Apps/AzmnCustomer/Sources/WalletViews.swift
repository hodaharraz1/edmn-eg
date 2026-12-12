import AzmnCore
import AzmnSessionKit
import SwiftUI

/// The wallet tab: every bucket the server keeps, where the money came from, and what can be done with it next. The
/// amounts are the server's; nothing here adds them up.
struct WalletView: View {
    @ObservedObject var model: AppModel
    let router: AzmnRouter

    @State private var wallet: WalletFullData?
    @State private var loading = true
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                if let wallet {
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            Text("balanceAvailable").font(AzmnCairo.subheadline).foregroundStyle(AzmnColors.textSecondary)
                            Text(AzmnMoney.egp(wallet.buckets.availablePiastres))
                                .font(AzmnCairo.largeTitle(.heavy))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Text("balanceAvailableHint").font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                            AzmnKeyValue(name: String(localized: "balancePending"), value: AzmnMoney.egp(wallet.buckets.pendingPiastres))
                            if wallet.buckets.heldPiastres != 0 {
                                AzmnKeyValue(name: String(localized: "balanceHeld"), value: AzmnMoney.egp(wallet.buckets.heldPiastres))
                            }
                            if wallet.buckets.awaitingReleasePiastres != 0 {
                                AzmnKeyValue(name: String(localized: "balanceAwaitingRelease"), value: AzmnMoney.egp(wallet.buckets.awaitingReleasePiastres))
                            }
                            if wallet.buckets.reservedPiastres != 0 {
                                AzmnKeyValue(name: String(localized: "balanceReserved"), value: AzmnMoney.egp(wallet.buckets.reservedPiastres))
                            }
                            if wallet.buckets.debtPiastres != 0 {
                                AzmnKeyValue(name: String(localized: "balanceDebt"), value: AzmnMoney.egp(wallet.buckets.debtPiastres))
                            }
                        }
                    }
                    if !wallet.realMoney {
                        AzmnNotice(key: "walletTestNotice", tone: .warning)
                    }
                    if !wallet.sources.isEmpty {
                        AzmnSectionHeader(key: "balanceBySource")
                        ForEach(wallet.sources) { source in
                            AzmnCard {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    Text(source.storeName ?? sourceLabel(source.source))
                                        .font(AzmnCairo.subheadline(.semibold))
                                        .foregroundStyle(AzmnColors.textPrimary)
                                    AzmnKeyValue(name: String(localized: "balanceAvailable"), value: AzmnMoney.egp(source.buckets.availablePiastres))
                                    AzmnKeyValue(name: String(localized: "balancePending"), value: AzmnMoney.egp(source.buckets.pendingPiastres))
                                }
                            }
                        }
                    }
                    AzmnSectionHeader(key: "payoutAccount")
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xs) {
                            if let blocked = wallet.payout.blockReason {
                                AzmnNotice(key: payoutBlockKey(blocked), tone: .warning)
                            } else {
                                AzmnKeyValue(name: String(localized: "payoutMinimum"), value: AzmnMoney.egp(wallet.payout.minimumPiastres))
                            }
                            AzmnSecondaryButton(key: "payoutAccount") {
                                router.push(.feature(feature: "wallet", screen: "payout", args: [:]))
                            }
                            AzmnSecondaryButton(key: "receivingAccounts") {
                                router.push(.feature(feature: "wallet", screen: "accounts", args: [:]))
                            }
                        }
                    }
                    if wallet.topUp.enabled {
                        AzmnSectionHeader(key: "depositTitle")
                        AzmnCard {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                AzmnKeyValue(name: String(localized: "walletBalanceLabel"), value: AzmnMoney.egp(wallet.topUp.balancePiastres))
                                AzmnKeyValue(
                                    name: String(localized: "depositRemainingToday"),
                                    value: AzmnMoney.egp(wallet.topUp.dailyLimitPiastres - wallet.topUp.usedTodayPiastres)
                                )
                            }
                        }
                    }
                    AzmnSectionHeader(key: "recentActivity", actionKey: "viewAll") {
                        router.push(.feature(feature: "wallet", screen: "activity", args: [:]))
                    }
                    if wallet.items.isEmpty {
                        AzmnMessageState(titleKey: "noActivity")
                    } else {
                        ForEach(wallet.items.prefix(6)) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                    Text(item.ref).font(AzmnCairo.body).foregroundStyle(AzmnColors.textPrimary)
                                    Text(item.bucket).font(AzmnCairo.caption).foregroundStyle(AzmnColors.textSecondary)
                                }
                                Spacer()
                                Text(AzmnMoney.egp(item.amountPiastres))
                                    .font(AzmnCairo.subheadline(.semibold))
                                    .foregroundStyle(AzmnColors.textPrimary)
                            }
                            .padding(.vertical, AzmnSpacing.xxs)
                        }
                    }
                } else if loading {
                    AzmnSkeletonList(rows: 3)
                } else if let failure {
                    AzmnMessageState(titleKey: "stateErrorTitle", bodyKey: problemKey(failure), actionKey: "retry") {
                        Task { await load() }
                    }
                }
            }
            .padding(AzmnSpacing.screen)
        }
        .background(AzmnColors.background)
        .navigationTitle("wallet")
        .task(id: model.session?.userId) {
            if model.session != nil { await load() }
        }
    }

    private func load() async {
        loading = true
        failure = nil
        do {
            wallet = try await model.gateway.walletFull()
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
        loading = false
    }
}

/// A bucket or source word as the screen shows it. The server's word is kept when there is no generated key for it, so an
/// unknown value is visible instead of hidden.
func sourceLabel(_ source: String) -> String {
    source == "PROTECTED_DEAL" ? String(localized: "protectedDeal") : String(localized: "sourceStore")
}

func payoutBlockKey(_ reason: String) -> LocalizedStringKey {
    switch reason.uppercased() {
    case "IDENTITY": return "payoutBlockIdentity"
    case "NO_DESTINATION": return "payoutBlockNoAccount"
    case "DEBT": return "payoutBlockDebt"
    case "NOTHING_AVAILABLE": return "payoutBlockNothing"
    // FIX-PAYOUTBLOCK-01: an unrecognised reason used to fall through to "nothing available", which tells the user their
    // balance is empty when the server blocked the payout for a reason this build does not know yet.
    default: return "payoutBlockUnknown"
    }
}
