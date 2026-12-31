package eg.edmn.azmn.admin

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import kotlin.math.roundToInt

/**
 * The console's numbers, from the server's own dashboard answer: nothing here is computed from money on the device, and
 * the range chips only choose what the server aggregates.
 */
@Composable
fun DashboardScreen(model: AdminModel, onBack: () -> Unit) {
    val range = remember { mutableStateOf("30d") }

    AdminScreen(
        title = stringResource(R.string.admin_dashboard),
        onBack = onBack,
        // `dashboard_screen.dart:45` - `ListView(padding: EdgeInsetsDirectional.all(EdmnSpacing.sm))`: the 12 goes
        // into the list's own `contentPadding` below, so it sits inside the scroll instead of clipping at the frame.
        contentPadding = PaddingValues(0.dp),
    ) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            contentPadding = PaddingValues(
                start = AzmnSpacing.sm,
                top = AzmnSpacing.sm,
                end = AzmnSpacing.sm,
                bottom = AzmnSpacing.xxl,
            ),
        ) {
            item {
                // Flutter wraps the five chips in a horizontal `SingleChildScrollView`
                // (`dashboard_screen.dart:47-61`), so a narrow screen scrolls them instead of clipping the last one.
                Row(
                    modifier = Modifier.horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
                ) {
                    for (choice in RANGES) {
                        AdminChip(labelRes = choice.second, selected = range.value == choice.first, onClick = { range.value = choice.first })
                    }
                }
            }
            item {
                LoadOnce(range.value, { model.gateway.dashboard(range.value) }) { data ->
                    // Flutter's own rhythm (`dashboard_screen.dart:107-145`): each gap is written where it falls rather
                    // than one spacing for the whole column - sm under the test-money notice, md before the queues
                    // title, xs under it, sm before the read-only notice, md before the rankings, sm between them.
                    Column {
                        if (!data.realMoney) {
                            AdminNotice(R.string.admin_test_money_notice, Tone.warning)
                            Spacer(Modifier.height(AzmnSpacing.sm))
                        }
                        KpiGrid(data.kpis)
                        Spacer(Modifier.height(AzmnSpacing.md))
                        Text(
                            text = stringResource(R.string.admin_queues),
                            style = AzmnType.section.textStyle(),
                            color = AzmnColors.textPrimary,
                        )
                        Spacer(Modifier.height(AzmnSpacing.xs))
                        QueueGrid(data.queues)
                        if (data.queues.pendingWithdrawals > 0) {
                            Spacer(Modifier.height(AzmnSpacing.xs))
                            Row {
                                Text(
                                    text = stringResource(R.string.admin_queue_withdrawals) + ": ",
                                    style = AzmnType.body.textStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                                AdminEgp(data.queues.pendingWithdrawalsAmount)
                            }
                        }
                        Spacer(Modifier.height(AzmnSpacing.sm))
                        AdminNotice(R.string.admin_read_only_notice)
                        Spacer(Modifier.height(AzmnSpacing.md))
                        RankCard(R.string.admin_top_categories, data.topCategories)
                        Spacer(Modifier.height(AzmnSpacing.sm))
                        RankCard(R.string.admin_top_sellers, data.topSellers)
                    }
                }
            }
        }
    }
}

private val RANGES = listOf(
    "today" to R.string.admin_range_today,
    "7d" to R.string.admin_range7d,
    "30d" to R.string.admin_range30d,
    "90d" to R.string.admin_range90d,
    "365d" to R.string.admin_range365d,
)

/** One tile of a stat grid: the label, the value already formatted, the Material glyph and the tone Flutter gives it. */
private class Tile(
    val labelRes: Int,
    val value: String,
    val glyph: Int,
    val tint: Color = AzmnColors.primary,
)

/**
 * Flutter's dashboard grid: a `LayoutBuilder` over a `Wrap` spaced at `xs`, two columns, four at 600 or wider
 * (`apps/admin_mobile/lib/src/features/dashboard/dashboard_screen.dart:78-83`). A short last row keeps the tile width
 * instead of stretching the tiles across the row.
 */
@Composable
private fun TileGrid(tiles: List<Tile>) {
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val columns = if (maxWidth >= 600.dp) 4 else 2
        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
            for (row in tiles.chunked(columns)) {
                Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                    for (tile in row) {
                        AdminStatTile(tile.labelRes, tile.value, tile.glyph, tile.tint, Modifier.weight(1f))
                    }
                    repeat(columns - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

@Composable
private fun KpiGrid(kpis: Kpis) {
    TileGrid(
        listOf(
            Tile(R.string.admin_kpi_gmv, formatEgp(kpis.gmv), 0xF266),                              // payments_outlined
            Tile(R.string.admin_kpi_revenue, formatEgp(kpis.revenue), 0xF47D, AzmnColors.success),   // verified_user_outlined
            Tile(R.string.admin_kpi_orders, "${kpis.ordersPaid ?: 0}/${kpis.ordersTotal ?: 0}", 0xF37D), // shopping_bag_outlined
            Tile(R.string.admin_kpi_deals, "${kpis.deals ?: 0}", 0xF06A4),                           // handshake_outlined
            Tile(R.string.admin_kpi_buyers, "${kpis.activeBuyers ?: 0}", 0xE488),                    // people_outline
            Tile(R.string.admin_kpi_sellers, "${kpis.activeSellers ?: 0}", 0xF3EF),                  // storefront_outlined
            Tile(R.string.admin_kpi_return_rate, rate(kpis.returnRate), 0xEE99),                     // assignment_return_outlined
            Tile(R.string.admin_kpi_dispute_rate, rate(kpis.disputeRate), 0xF0C0),                   // gavel_outlined
        ),
    )
}

/** The eight queues, tinted the way Flutter tints them: grey at zero, red for payments and disputes, amber otherwise. */
@Composable
private fun QueueGrid(queues: Queues) {
    TileGrid(
        listOf(
            queueTile(R.string.admin_queue_sellers, queues.pendingSellers, 0xF117),                     // how_to_reg_outlined
            queueTile(R.string.admin_queue_products, queues.pendingProducts, 0xF134),                   // inventory_2_outlined
            queueTile(R.string.admin_queue_payments, queues.pendingPayments, 0xE19F, danger = true),    // credit_card
            queueTile(R.string.admin_queue_withdrawals, queues.pendingWithdrawals, 0xEE33),             // account_balance_wallet_outlined
            queueTile(R.string.admin_queue_refunds, queues.pendingRefunds, 0xE556),                     // schedule
            queueTile(R.string.admin_queue_disputes, queues.openDisputes, 0xF0C0, danger = true),       // gavel_outlined
            queueTile(R.string.admin_queue_tickets, queues.openTickets, 0xE621),                        // support_agent
            queueTile(R.string.admin_queue_deliveries, queues.unconfirmedDeliveries, 0xF18E),           // local_shipping_outlined
        ),
    )
}

private fun queueTile(labelRes: Int, count: Int, glyph: Int, danger: Boolean = false) = Tile(
    labelRes = labelRes,
    value = "$count",
    glyph = glyph,
    tint = if (count == 0) AzmnColors.textSecondary else if (danger) AzmnColors.error else AzmnColors.warning,
)

/** A share as the console prints it: one decimal, with a percent sign, from the server's own ratio. */
private fun rate(value: Double): String = "${(value * 1000).roundToInt() / 10.0}%"

@Composable
private fun RankCard(titleRes: Int, rows: List<RankRow>) {
    AdminCard {
        Column(Modifier.fillMaxWidth()) {
            Text(stringResource(titleRes), style = AzmnType.section.textStyle(), color = AzmnColors.textPrimary)
            Spacer(Modifier.height(AzmnSpacing.xs))
            if (rows.isEmpty()) {
                Text(stringResource(R.string.admin_no_data), style = AzmnType.secondary.textStyle(), color = AzmnColors.textSecondary)
            }
            for (row in rows) {
                Row(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
                    Text(row.name, style = AzmnType.body.textStyle(), color = AzmnColors.textPrimary, modifier = Modifier.weight(1f))
                    AdminEgp(row.gmv, style = AzmnType.bodyStrong.textStyle())
                }
            }
        }
    }
}
