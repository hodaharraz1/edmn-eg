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
import eg.edmn.azmn.core.design.AzmnChevronRow
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnKeyValue
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.GetMySellerMembership200ResponseMembership
import eg.edmn.azmn.core.network.api.models.GetSellerHome200Response
import eg.edmn.azmn.core.network.sellerHome
import eg.edmn.azmn.core.network.sellerMembership
import eg.edmn.azmn.core.network.storeUnreadMessages
import eg.edmn.azmn.core.session.AuthFailure
import java.util.Locale
import kotlinx.coroutines.launch

/**
 * The seller centre. Three honest answers and nothing else: this account has no store (the application is the next
 * screen), the store exists but the server says it cannot operate yet, or the store is open and this is its home.
 *
 * The menu is drawn from the membership's own permissions, so a manager without `finance.view` never sees a money row.
 * Rows whose screens land in 07B (funds, statement, payouts, promotions, questions, returns, disputes) are not drawn
 * here yet rather than opening an empty screen.
 */
@Composable
fun SellerCenterScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var membership by remember { mutableStateOf<GetMySellerMembership200ResponseMembership?>(null) }
    var loaded by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        failure = null
        try {
            membership = state.api.sellerMembership().membership
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        } finally {
            loaded = true
        }
    }

    LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.seller_center), help = stringResource(R.string.seller_center_help))
        }
        val current = membership
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            !loaded -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            current == null -> AzmnMessageState(
                title = stringResource(R.string.not_seller_title),
                body = stringResource(R.string.become_seller_body),
                actionLabel = stringResource(R.string.become_seller),
                onAction = { nav.push(Route.Feature("seller", "apply")) },
            )
            !current.canOperate -> AzmnMessageState(
                title = sellerStatusLabel(current.status)?.let { stringResource(it) } ?: current.status,
                body = stringResource(R.string.seller_not_operating_body),
                actionLabel = stringResource(R.string.continue_application),
                onAction = { nav.push(Route.Feature("seller", "apply")) },
            )
            else -> SellerHome(state, current, nav)
        }
    }
}

@Composable
private fun SellerHome(
    state: AppState,
    membership: GetMySellerMembership200ResponseMembership,
    nav: AzmnNavigator,
) {
    val scope = rememberCoroutineScope()
    var home by remember { mutableStateOf<GetSellerHome200Response?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var storeUnread by remember { mutableStateOf<Int?>(null) }
    val permissions = membership.permissions.toSet()

    suspend fun load() {
        failure = null
        try {
            home = state.api.sellerHome()
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
        // The inbox badge is a second call, and a failure there must not hide the store itself: no count, no badge.
        if (permissions.contains("orders.communicate")) {
            storeUnread = runCatching { state.api.storeUnreadMessages().unread }.getOrNull()
        }
    }

    LaunchedEffect(Unit) { load() }

    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(AzmnSpacing.screen),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
    ) {
        AzmnCard {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    membership.store?.name ?: stringResource(R.string.seller_center),
                    style = AzmnType.cardTitle.toTextStyle(),
                    color = AzmnColors.textPrimary,
                    modifier = Modifier.weight(1f),
                )
                AzmnStatusChip(
                    label = sellerStatusLabel(membership.status)?.let { stringResource(it) } ?: membership.status,
                    tone = sellerStatusTone(membership.status),
                )
            }
            val role = sellerRoleLabel(membership.role)?.let { stringResource(it) } ?: membership.role
            Text(
                stringResource(R.string.seller_role, role),
                style = AzmnType.secondary.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
        }

        val figures = home
        when {
            failure != null -> AzmnNotice(message = stringResource(errorText(failure)), tone = eg.edmn.azmn.core.design.AzmnTone.Danger)
            figures == null -> Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { AzmnLoading() }
            else -> AzmnCard {
                val sales = figures.sales
                if (sales != null) {
                    AzmnKeyValue(stringResource(R.string.sales_today), AzmnMoney.egp(sales.todayPiastres))
                } else {
                    AzmnKeyValue(stringResource(R.string.orders_last30), figures.orders.last30Days.toString())
                }
                AzmnKeyValue(
                    stringResource(R.string.orders_to_handle),
                    (
                        figures.orders.pendingConfirmation +
                            figures.orders.processing +
                            figures.orders.readyToShip
                        ).toString(),
                )
                AzmnKeyValue(stringResource(R.string.products_live), figures.products.live.toString())
                AzmnKeyValue(
                    stringResource(R.string.rating_label),
                    if (figures.rating.count == 0) {
                        AzmnMoney.egp(null)
                    } else {
                        String.format(Locale.ROOT, "%.1f", figures.rating.average)
                    },
                )
            }
        }

        AzmnSectionHeader(stringResource(R.string.seller_center))
        if (permissions.contains("products.manage") || permissions.contains("inventory.manage")) {
            AzmnChevronRow(stringResource(R.string.manage_products), { nav.push(Route.Feature("seller", "products")) })
        }
        if (permissions.contains("orders.manage")) {
            AzmnChevronRow(stringResource(R.string.seller_orders), { nav.push(Route.Feature("seller", "orders")) })
        }
        // STOREMSG-01: the inbox where the seller answers buyers. The server gates the store's messaging on
        // `orders.communicate` (messaging/service.ts), so the row appears exactly for the members who may use it.
        if (permissions.contains("orders.communicate")) {
            val unread = storeUnread ?: 0
            AzmnChevronRow(
                label = stringResource(R.string.store_messages),
                onClick = { nav.push(Route.Feature("seller", "messages")) },
                supporting = if (unread > 0) stringResource(R.string.store_messages_unread, unread) else null,
            )
        }
        if (permissions.contains("finance.view")) {
            AzmnChevronRow(stringResource(R.string.earnings_balance), { nav.push(Route.Feature("seller", "funds")) })
            AzmnChevronRow(stringResource(R.string.payout_requests), { nav.push(Route.Feature("seller", "payouts")) })
        }
        if (permissions.contains("finance.view")) {
            AzmnChevronRow(stringResource(R.string.financial_statement), { nav.push(Route.Feature("seller", "statement")) })
        }
        AzmnChevronRow(stringResource(R.string.seller_promotions), { nav.push(Route.Feature("seller", "promotions")) })
        AzmnChevronRow(stringResource(R.string.dash_csv), { nav.push(Route.Feature("seller", "csv")) })
        AzmnChevronRow(stringResource(R.string.seller_qa_title), { nav.push(Route.Feature("seller", "questions")) })
        if (permissions.contains("returns.manage")) {
            AzmnChevronRow(stringResource(R.string.store_return_requests), { nav.push(Route.Feature("seller", "returns")) })
        }
        if (permissions.contains("orders.manage") || permissions.contains("returns.manage")) {
            AzmnChevronRow(stringResource(R.string.store_disputes), { nav.push(Route.Feature("seller", "disputes")) })
        }
        if (permissions.contains("store.manage")) {
            AzmnChevronRow(stringResource(R.string.shipping_rates), { nav.push(Route.Feature("seller", "shipping")) })
            AzmnChevronRow(stringResource(R.string.store_settings), { nav.push(Route.Feature("seller", "store")) })
        }
        membership.store?.slug?.let { slug ->
            AzmnChevronRow(stringResource(R.string.view_my_store), { nav.push(Route.Store(slug)) })
        }
        AzmnPrimaryButton(
            label = stringResource(R.string.dash_title),
            modifier = Modifier.fillMaxWidth(),
            onClick = { nav.push(Route.Feature("seller", "dashboard")) },
        )
    }
}
