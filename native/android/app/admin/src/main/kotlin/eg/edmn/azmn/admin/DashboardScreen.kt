package eg.edmn.azmn.admin

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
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

    AdminScreen(title = stringResource(R.string.admin_dashboard), onBack = onBack) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            contentPadding = PaddingValues(bottom = AzmnSpacing.xxl),
        ) {
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                    for (choice in RANGES) {
                        AdminChip(labelRes = choice.second, selected = range.value == choice.first, onClick = { range.value = choice.first })
                    }
                }
            }
            item {
                LoadOnce(range.value, { model.gateway.dashboard(range.value) }) { data ->
                    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                        if (!data.realMoney) AdminNotice(R.string.admin_test_money_notice, Tone.warning)
                        KpiGrid(data.kpis)
                        AdminCard {
                            Column(Modifier.fillMaxWidth()) {
                                Text(
                                    text = stringResource(R.string.admin_queues),
                                    style = AzmnType.section.textStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                                QueueRow(R.string.admin_queue_sellers, data.queues.pendingSellers)
                                QueueRow(R.string.admin_queue_products, data.queues.pendingProducts)
                                QueueRow(R.string.admin_queue_payments, data.queues.pendingPayments)
                                QueueRow(R.string.admin_queue_withdrawals, data.queues.pendingWithdrawals)
                                QueueRow(R.string.admin_queue_refunds, data.queues.pendingRefunds)
                                QueueRow(R.string.admin_queue_disputes, data.queues.openDisputes)
                                QueueRow(R.string.admin_queue_tickets, data.queues.openTickets)
                                QueueRow(R.string.admin_queue_deliveries, data.queues.unconfirmedDeliveries)
                            }
                        }
                        AdminNotice(R.string.admin_read_only_notice)
                        RankCard(R.string.admin_top_categories, data.topCategories)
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

@Composable
private fun KpiGrid(kpis: Kpis) {
    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            AdminStatTile(R.string.admin_kpi_gmv, formatEgp(kpis.gmv), modifier = Modifier.weight(1f))
            AdminStatTile(R.string.admin_kpi_revenue, formatEgp(kpis.revenue), modifier = Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            AdminStatTile(R.string.admin_kpi_orders, "${kpis.ordersPaid ?: 0}/${kpis.ordersTotal ?: 0}", modifier = Modifier.weight(1f))
            AdminStatTile(R.string.admin_kpi_deals, "${kpis.deals ?: 0}", modifier = Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            AdminStatTile(R.string.admin_kpi_buyers, "${kpis.activeBuyers ?: 0}", modifier = Modifier.weight(1f))
            AdminStatTile(R.string.admin_kpi_sellers, "${kpis.activeSellers ?: 0}", modifier = Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            AdminStatTile(R.string.admin_kpi_return_rate, rate(kpis.returnRate), modifier = Modifier.weight(1f))
            AdminStatTile(R.string.admin_kpi_dispute_rate, rate(kpis.disputeRate), modifier = Modifier.weight(1f))
        }
    }
}

/** A share as the console prints it: one decimal, with a percent sign, from the server's own ratio. */
private fun rate(value: Double): String = "${(value * 1000).roundToInt() / 10.0}%"

@Composable
private fun QueueRow(labelRes: Int, count: Int) {
    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
        Text(stringResource(labelRes), style = AzmnType.body.textStyle(), color = AzmnColors.textSecondary, modifier = Modifier.weight(1f))
        Text("$count", style = AzmnType.bodyStrong.textStyle(), color = AzmnColors.textPrimary)
    }
}

@Composable
private fun RankCard(titleRes: Int, rows: List<RankRow>) {
    AdminCard {
        Column(Modifier.fillMaxWidth()) {
            Text(stringResource(titleRes), style = AzmnType.section.textStyle(), color = AzmnColors.textPrimary)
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
