package eg.edmn.azmn.customer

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
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnKeyValue
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.GetSellerStatement200Response
import eg.edmn.azmn.core.network.sellerStatement
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.launch

/**
 * The statement: what the server booked, one line at a time, with the totals it gives on top. Every figure is the
 * ledger's own; the screen adds nothing up.
 */
@Composable
fun SellerStatementScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var statement by remember { mutableStateOf<GetSellerStatement200Response?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        failure = null
        try {
            statement = state.api.sellerStatement()
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.financial_statement), help = stringResource(R.string.financial_statement_help))
        }
        val current = statement
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            current == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                val totals = current.totals
                AzmnCard {
                    AzmnKeyValue(stringResource(R.string.dash_gross), AzmnMoney.egp(totals.grossSalesPiastres))
                    AzmnKeyValue(stringResource(R.string.commission), AzmnMoney.egp(-totals.edmnFeesPiastres))
                    AzmnKeyValue(stringResource(R.string.refunds_total), AzmnMoney.egp(-totals.refundsPiastres))
                    AzmnKeyValue(stringResource(R.string.funds_pending), AzmnMoney.egp(totals.pendingPiastres))
                    AzmnKeyValue(stringResource(R.string.funds_available), AzmnMoney.egp(totals.ledgerAvailablePiastres))
                    AzmnKeyValue(stringResource(R.string.funds_reserved), AzmnMoney.egp(totals.reservedPiastres))
                    AzmnKeyValue(stringResource(R.string.funds_debt), AzmnMoney.egp(totals.debtPiastres))
                }
                AzmnSectionHeader(stringResource(R.string.funds_by_order))
                current.rows.forEach { row ->
                    AzmnCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                row.description,
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                                modifier = Modifier.weight(1f),
                            )
                            Text(
                                AzmnMoney.egp(row.netEffectPiastres),
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                            )
                        }
                        Text(
                            AzmnDate.date(row.date),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        row.orderRef?.let {
                            Text(it, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
                        }
                    }
                }
            }
        }
    }
}
