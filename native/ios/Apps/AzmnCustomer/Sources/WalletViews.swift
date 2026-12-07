import AzmnCore
import SwiftUI

/// The wallet tab: what is available, what is still on its way, and the recent activity. Read-only here - top-ups and
/// payouts are their own screens and their own package.
struct WalletView: View {
    @ObservedObject var model: AppModel

    @State private var wallet: WalletData?
    @State private var loading = true
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.md) {
                if let wallet {
                    AzmnCard {
                        VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                            Text("balanceAvailable").font(.subheadline).foregroundStyle(AzmnColors.textSecondary)
                            Text(AzmnMoney.egp(wallet.availablePiastres))
                                .font(.largeTitle.weight(.heavy))
                                .foregroundStyle(AzmnColors.textPrimary)
                            Text("balanceAvailableHint").font(.caption).foregroundStyle(AzmnColors.textSecondary)
                            HStack(spacing: AzmnSpacing.xxs) {
                                Text("balancePending").font(.body).foregroundStyle(AzmnColors.textSecondary)
                                Text(AzmnMoney.egp(wallet.pendingPiastres)).font(.body).foregroundStyle(AzmnColors.textSecondary)
                            }
                        }
                    }
                    ForEach(wallet.activity) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                                Text(entry.ref).font(.body).foregroundStyle(AzmnColors.textPrimary)
                                Text("\(AzmnDate.date(entry.createdAt))  \(entry.status)")
                                    .font(.caption)
                                    .foregroundStyle(AzmnColors.textSecondary)
                            }
                            Spacer()
                            Text(AzmnMoney.egp(entry.inbound ? entry.amountPiastres : -entry.amountPiastres))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AzmnColors.textPrimary)
                        }
                        .padding(.vertical, AzmnSpacing.xxs)
                    }
                } else if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(AzmnSpacing.xl)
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
            wallet = try await model.gateway.wallet()
        } catch let failureCode as AuthFailure {
            failure = AppModel.problemCode(failureCode)
        } catch {
            failure = "network"
        }
        loading = false
    }
}
