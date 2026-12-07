package eg.edmn.azmn.customer

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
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
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.ListWalletActivity200ResponseItemsInner
import eg.edmn.azmn.core.network.wallet
import eg.edmn.azmn.core.network.walletActivity
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/**
 * The wallet tab: what is available, what is still on its way, and the recent activity. Read-only here - top-ups and
 * payouts are their own screens and their own package.
 */
@Composable
fun WalletScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var available by remember { mutableStateOf<Int?>(null) }
    var pending by remember { mutableStateOf(0) }
    var activity by remember { mutableStateOf<List<ListWalletActivity200ResponseItemsInner>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failure by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        loading = true
        failure = null
        try {
            val wallet = state.api.wallet()
            available = wallet.balances.availablePiastres
            pending = wallet.balances.pendingPiastres
            activity = state.api.walletActivity(pageSize = 20).items
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        } finally {
            loading = false
        }
    }

    LaunchedEffect(state.session?.userId) { if (state.session != null) load() }

    Column(Modifier.fillMaxSize()) {
        ScreenTitle(stringResource(R.string.wallet))
        when {
            loading && available == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            failure != null && available == null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            else -> LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.md),
            ) {
                item {
                    AzmnCard {
                        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                            Text(stringResource(R.string.balance_available), style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary)
                            Text(AzmnMoney.egp(available), style = AzmnType.balance.toTextStyle(), color = AzmnColors.textPrimary)
                            Text(stringResource(R.string.balance_available_hint), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
                            Spacer(Modifier.height(AzmnSpacing.xs))
                            Text(
                                text = stringResource(R.string.balance_pending) + ": " + AzmnMoney.egp(pending),
                                style = AzmnType.body.toTextStyle(),
                                color = AzmnColors.textSecondary,
                            )
                        }
                    }
                }
                items(activity, key = { it.id.toString() }) { entry -> ActivityRow(entry) }
                item { Spacer(Modifier.height(AzmnSpacing.xl)) }
            }
        }
    }
}

@Composable
private fun ActivityRow(entry: ListWalletActivity200ResponseItemsInner) {
    Row(Modifier.fillMaxWidth().padding(vertical = AzmnSpacing.xxs), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(entry.ref, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
            Text(
                text = AzmnDate.dateTime(entry.createdAt?.toString()) + "  " + entry.status,
                style = AzmnType.caption.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
        }
        Text(
            text = AzmnMoney.egp(if (entry.direction.value == "IN") entry.amountPiastres else -entry.amountPiastres),
            style = AzmnType.bodyStrong.toTextStyle(),
            color = AzmnColors.textPrimary,
        )
    }
}
