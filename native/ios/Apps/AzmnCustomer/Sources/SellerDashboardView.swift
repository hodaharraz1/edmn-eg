import AzmnCore
import SwiftUI

/// The board: the server's numbers for one period, what needs attention, the best products, the daily line and the
/// split by condition. Every figure arrives ready from the server and is printed as it comes; the only things worked
/// out here are the one-decimal conversion and the one-decimal rating, which is the same formatting the Android board
/// and the Flutter dashboard use.
struct SellerDashboardView: View {
    @ObservedObject var model: AppModel

    /// The server's own period keys. "custom" needs dates the screen does not offer yet, so it is not drawn.
    private let periods = ["today", "7d", "30d", "90d"]

    @State private var period = "7d"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AzmnSpacing.sm) {
                periodPicker
                LoadView(
                    key: period,
                    load: { [gateway = model.gateway, period] in
                        try await gateway.sellerDashboard(period: period)
                    }
                ) { board in
                    boardBody(board)
                }
            }
            .padding(.horizontal, AzmnSpacing.screen)
            .padding(.bottom, AzmnSpacing.screen)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AzmnColors.background)
        .navigationTitle("dashTitle")
    }

    private var periodPicker: some View {
        HStack(spacing: AzmnSpacing.md) {
            ForEach(periods, id: \.self) { option in
                Button { period = option } label: {
                    Text(dashboardPeriodKey(option))
                        .font(AzmnCairo.subheadline(.semibold))
                        .foregroundStyle(option == period ? AzmnColors.primary : AzmnColors.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, AzmnSpacing.xs)
    }

    @ViewBuilder
    private func boardBody(_ board: SellerDashboardData) -> some View {
        AzmnCard {
            VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                AzmnKeyValue(name: String(localized: "dashGross"), value: AzmnMoney.egp(board.grossSalesPiastres))
                AzmnKeyValue(name: String(localized: "dashOrders"), value: String(board.orderCount))
                AzmnKeyValue(name: String(localized: "dashAov"), value: AzmnMoney.egp(board.avgOrderValuePiastres))
                AzmnKeyValue(name: String(localized: "dashNetPayable"), value: AzmnMoney.egp(board.netPayablePiastres))
                AzmnKeyValue(name: String(localized: "dashAwaitingShipping"), value: String(board.awaitingShipping))
                AzmnKeyValue(name: String(localized: "dashViews"), value: String(board.views))
                AzmnKeyValue(name: String(localized: "dashConversion"), value: dashboardPercent(board.conversionRate))
                if let minutes = board.avgFirstResponseMinutes {
                    AzmnKeyValue(name: String(localized: "dashAvgQaResponse"), value: String(minutes))
                }
            }
        }
        Text("dashNetPayableHint").font(AzmnCairo.footnote).foregroundStyle(AzmnColors.textSecondary)

        if !board.viewsNoSales.isEmpty || !board.lowStock.isEmpty || !board.staleQuestions.isEmpty {
            AzmnSectionHeader(key: "dashAttention")
            ForEach(board.viewsNoSales) { row in
                DashboardNotice(
                    text: String(format: String(localized: "dashAttentionNoSales"), row.title),
                    tone: .info
                )
            }
            ForEach(board.lowStock) { row in
                DashboardNotice(
                    text: String(format: String(localized: "dashAttentionLowStock"), row.title, String(row.available)),
                    tone: .warning
                )
            }
            ForEach(board.staleQuestions) { row in
                DashboardNotice(
                    text: String(format: String(localized: "dashAttentionQuestion"), row.productTitle),
                    tone: .warning
                )
            }
        }

        if !board.topProducts.isEmpty {
            AzmnSectionHeader(key: "dashTopProducts")
            AzmnCard {
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    ForEach(board.topProducts) { row in
                        AzmnKeyValue(name: row.title, value: AzmnMoney.egp(row.revenuePiastres))
                    }
                }
            }
        }

        if !board.daily.isEmpty {
            AzmnSectionHeader(key: "dashDaily")
            AzmnCard {
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    ForEach(board.daily) { row in
                        AzmnKeyValue(name: row.id, value: AzmnMoney.egp(row.grossSalesPiastres))
                    }
                }
            }
        }

        if !board.byCondition.isEmpty {
            AzmnSectionHeader(key: "dashCondition")
            AzmnCard {
                VStack(alignment: .leading, spacing: AzmnSpacing.xxs) {
                    ForEach(board.byCondition) { row in
                        AzmnKeyValue(
                            name: String(localized: row.id == "NEW" ? "dashConditionNew" : "dashConditionUsed"),
                            value: AzmnMoney.egp(row.grossSalesPiastres)
                        )
                    }
                }
            }
        }
    }
}

/// A notice whose line is already formatted: the localized sentence plus the values it carries. The design system's
/// notice takes a key only, so a formatted line gets this small twin with the same shape.
private struct DashboardNotice: View {
    let text: String
    let tone: AzmnStatusChip.Tone

    private var tint: Color {
        switch tone {
        case .success: return AzmnColors.success
        case .danger: return AzmnColors.error
        case .warning: return AzmnColors.warning
        case .info: return AzmnColors.primary
        // Flutter's neutral tone is `textSecondary` ink (`packages/edmn_design/lib/src/components/status.dart:21`:
        // `EdmnTone.neutral => (EdmnColors.subtle, EdmnColors.textSecondary)`).
        case .neutral: return AzmnColors.textSecondary
        }
    }

    var body: some View {
        Text(text)
            .font(AzmnCairo.subheadline)
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AzmnSpacing.sm)
            .background(tint.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: AzmnRadii.small))
    }
}

/// The server's period key to the label the app already ships.
private func dashboardPeriodKey(_ period: String) -> LocalizedStringKey {
    switch period {
    case "today": return "dashToday"
    case "30d": return "dash30d"
    case "90d": return "dash90d"
    default: return "dash7d"
    }
}

/// A rate as one decimal and a percent sign, the same line the Android board prints.
private func dashboardPercent(_ rate: Double) -> String {
    String(format: "%.1f%%", locale: appNumberLocale, rate * 100)
}
