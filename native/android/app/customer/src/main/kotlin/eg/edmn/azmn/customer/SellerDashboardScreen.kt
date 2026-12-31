package eg.edmn.azmn.customer

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnKeyValue
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.apis.SellerDashboardApi
import eg.edmn.azmn.core.network.api.models.SellerDashboard
import eg.edmn.azmn.core.network.api.models.SellerDashboardByConditionInner
import eg.edmn.azmn.core.network.sellerDashboard
import eg.edmn.azmn.core.session.AuthFailure
import java.util.Locale
import kotlinx.coroutines.launch

/**
 * The board: the server's numbers for one period, the delta against the period before it, what needs attention, the
 * best products and the daily line. Nothing here is computed on the phone - the commission, the net payable and the
 * rates all arrive ready.
 */
@Composable
fun SellerDashboardScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var period by remember { mutableStateOf(SellerDashboardApi.PeriodGetSellerDashboard._7d) }
    var board by remember { mutableStateOf<SellerDashboard?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        failure = null
        try {
            board = state.api.sellerDashboard(period)
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(period) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.dash_title), help = stringResource(R.string.dash_title_help))
        }
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(AzmnSpacing.screen),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                SellerDashboardApi.PeriodGetSellerDashboard.entries.forEach { option ->
                    val selected = option == period
                    Text(
                        stringResource(dashboardPeriodLabel(option.value)),
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = if (selected) AzmnColors.primary else AzmnColors.textSecondary,
                        modifier = Modifier
                            .padding(end = AzmnSpacing.sm)
                            .clickable { period = option },
                    )
                }
            }
            val current = board
            when {
                failure != null -> AzmnMessageState(
                    title = stringResource(R.string.state_error_title),
                    body = stringResource(errorText(failure)),
                    actionLabel = stringResource(R.string.retry),
                    onAction = { scope.launch { load() } },
                )
                current == null -> Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { AzmnLoading() }
                else -> {
                    val kpis = current.kpis
                    AzmnCard {
                        AzmnKeyValue(stringResource(R.string.dash_gross), AzmnMoney.egp(kpis.grossSales))
                        AzmnKeyValue(stringResource(R.string.dash_orders), kpis.orderCount.toString())
                        AzmnKeyValue(stringResource(R.string.dash_aov), AzmnMoney.egp(kpis.avgOrderValue))
                        AzmnKeyValue(stringResource(R.string.dash_net_payable), AzmnMoney.egp(kpis.netPayable))
                        AzmnKeyValue(stringResource(R.string.dash_awaiting_shipping), kpis.awaitingShipping.toString())
                        AzmnKeyValue(stringResource(R.string.dash_views), kpis.views.toString())
                        AzmnKeyValue(
                            stringResource(R.string.dash_conversion),
                            String.format(Locale.ROOT, "%.1f%%", kpis.conversionRate * 100),
                        )
                        kpis.avgFirstResponseMinutes?.let {
                            AzmnKeyValue(stringResource(R.string.dash_avg_qa_response), it.toString())
                        }
                    }
                    Text(
                        stringResource(R.string.dash_net_payable_hint),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )

                    val attention = current.attention
                    val empty = attention.viewsNoSales.isEmpty() &&
                        attention.lowStock.isEmpty() &&
                        attention.staleQuestions.isEmpty()
                    if (!empty) {
                        AzmnSectionHeader(stringResource(R.string.dash_attention))
                        attention.viewsNoSales.forEach { row ->
                            AzmnNotice(
                                message = stringResource(R.string.dash_attention_no_sales, row.title),
                                tone = AzmnTone.Info,
                            )
                        }
                        attention.lowStock.forEach { row ->
                            AzmnNotice(
                                message = stringResource(R.string.dash_attention_low_stock, row.title, row.available),
                                tone = AzmnTone.Warning,
                            )
                        }
                        attention.staleQuestions.forEach { row ->
                            AzmnNotice(
                                message = stringResource(R.string.dash_attention_question, row.productTitle),
                                tone = AzmnTone.Warning,
                            )
                        }
                    }

                    if (current.topProducts.isNotEmpty()) {
                        AzmnSectionHeader(stringResource(R.string.dash_top_products))
                        AzmnCard {
                            current.topProducts.forEach { product ->
                                AzmnKeyValue(product.title, AzmnMoney.egp(product.revenue))
                            }
                        }
                    }

                    if (current.daily.isNotEmpty()) {
                        AzmnSectionHeader(stringResource(R.string.dash_daily))
                        AzmnCard {
                            current.daily.forEach { day ->
                                AzmnKeyValue(day.day, AzmnMoney.egp(day.grossSales))
                            }
                        }
                    }

                    if (current.byCondition.isNotEmpty()) {
                        AzmnSectionHeader(stringResource(R.string.dash_condition))
                        AzmnCard {
                            current.byCondition.forEach { row ->
                                val label = when (row.condition) {
                                    SellerDashboardByConditionInner.Condition.NEW -> stringResource(R.string.dash_condition_new)
                                    SellerDashboardByConditionInner.Condition.USED -> stringResource(R.string.dash_condition_used)
                                }
                                AzmnKeyValue(label, AzmnMoney.egp(row.grossSales))
                            }
                        }
                    }
                }
            }
        }
    }
}
