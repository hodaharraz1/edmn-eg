package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnTextStyle
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.ListOrders200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.Order
import eg.edmn.azmn.core.network.cancelUnpaidOrder
import eg.edmn.azmn.core.network.order
import eg.edmn.azmn.core.network.openOrderConversation
import eg.edmn.azmn.core.network.orders
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/** The orders tab: newest first, the way the server pages them. A tap opens the order. */
@Composable
fun OrdersScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var page by remember { mutableStateOf(1) }
    var items by remember { mutableStateOf<List<ListOrders200ResponseItemsInner>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failure by remember { mutableStateOf<String?>(null) }
    var more by remember { mutableStateOf(true) }

    suspend fun load(next: Int) {
        loading = true
        failure = null
        try {
            val result = state.api.orders(next)
            items = if (next == 1) result.items else items + result.items
            page = next
            more = result.items.size >= result.pageSize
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

    androidx.compose.runtime.LaunchedEffect(Unit) { load(1) }

    Column(Modifier.fillMaxSize()) {
        ScreenTitle(stringResource(R.string.my_orders))
        when {
            loading && items.isEmpty() -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                eg.edmn.azmn.core.design.AzmnLoading()
            }
            failure != null && items.isEmpty() -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load(1) } },
            )
            items.isEmpty() -> AzmnMessageState(
                title = stringResource(R.string.orders_empty_title),
                actionLabel = stringResource(R.string.browse_products),
                onAction = { nav.select(Tab.Categories) },
            )
            else -> LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                items(items, key = { it.id.toString() }) { order -> OrderRow(order) { nav.push(Route.Feature("orders", "detail", mapOf("orderId" to order.id.toString()))) } }
                if (more) {
                    item {
                        AzmnSecondaryButton(
                            label = stringResource(R.string.load_more),
                            modifier = Modifier.fillMaxWidth(),
                            onClick = { scope.launch { load(page + 1) } },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun OrderRow(order: ListOrders200ResponseItemsInner, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(AzmnRadii.card))
            .background(AzmnColors.surface)
            .clickable(onClick = onClick)
            .padding(AzmnSpacing.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
            Text(stringResource(R.string.order_ref, order.number), style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
            Text(orderStatusText(order.status), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            Text(AzmnDate.dateTime(order.placedAt.toString()), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
        }
        Text(AzmnMoney.egp(order.grandTotalPiastres), style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
    }
}

/** The order page: what was ordered, where it goes, what it costs, and the one action the server allows. */
@Composable
fun OrderDetailScreen(state: AppState, nav: AzmnNavigator, orderId: String) {
    val scope = rememberCoroutineScope()
    val id = remember(orderId) { runCatching { UUID.fromString(orderId) }.getOrNull() }
    var order by remember { mutableStateOf<Order?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var cancelled by remember { mutableStateOf(false) }

    suspend fun load() {
        failure = null
        if (id == null) {
            failure = "not_found"
            return
        }
        try {
            order = state.api.order(id)
        } catch (cancelledEx: CancellationException) {
            throw cancelledEx
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    androidx.compose.runtime.LaunchedEffect(orderId) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.order_details))
        }
        val current = order
        if (current == null) {
            AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = failure?.let { stringResource(errorText(it)) },
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
        } else {
            LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.md),
            ) {
                // Flutter's header (`orders_screens.dart:151-163`): the number in the section face, the grand total in
                // `priceLarge`, the placed date, and the status as a chip beside them.
                item {
                    AzmnCard {
                        Row(verticalAlignment = Alignment.Top) {
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                                Text(
                                    text = stringResource(R.string.order_ref, current.number),
                                    style = AzmnTextStyle(20f, 27f, FontWeight.W800).toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                                Text(
                                    text = AzmnMoney.egp(current.grandTotalPiastres),
                                    style = AzmnType.priceLarge.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                                Text(
                                    text = AzmnDate.dateTime(current.placedAt.toString()),
                                    style = AzmnType.secondary.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                )
                                if (cancelled) {
                                    Text(stringResource(R.string.order_cancelled), style = AzmnType.caption.toTextStyle(), color = AzmnColors.success)
                                }
                            }
                            val (statusLabel, statusTone) = orderStatusChip(current.status)
                            AzmnStatusChip(label = statusLabel, tone = statusTone)
                        }
                    }
                }
                current.cancelReasonAr?.let { reason ->
                    item {
                        AzmnNotice(message = reason, tone = AzmnTone.Danger)
                    }
                }
                item {
                    AzmnSectionHeader(title = stringResource(R.string.order_summary))
                    // The same rows Flutter draws, in the same order (`orders_screens.dart:174-183`).
                    TotalRow(stringResource(R.string.items_total), current.merchandiseTotalPiastres)
                    TotalRow(stringResource(R.string.shipping_fee), current.shippingTotalPiastres)
                    if (current.buyerFeeTotalPiastres > 0) TotalRow(stringResource(R.string.buyer_fee), current.buyerFeeTotalPiastres)
                    if (current.discountTotalPiastres > 0) TotalRow(stringResource(R.string.discount), -current.discountTotalPiastres)
                    TotalRow(stringResource(R.string.total), current.grandTotalPiastres, strong = true)
                }
                current.payment?.let { payment ->
                    item {
                        AzmnSectionHeader(title = stringResource(R.string.payment_title))
                        AzmnCard {
                            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                                Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(
                                            text = stringResource(R.string.amount_due),
                                            style = AzmnType.caption.toTextStyle(),
                                            color = AzmnColors.textSecondary,
                                        )
                                        Text(
                                            text = AzmnMoney.egp(payment.amountDuePiastres),
                                            style = AzmnType.priceLarge.toTextStyle(),
                                            color = AzmnColors.primary,
                                        )
                                    }
                                    AzmnStatusChip(stringResource(statusLabel(payment.status)), statusTone(payment.status))
                                }
                                if (payment.isTest) {
                                    Text(
                                        text = stringResource(R.string.test_payment_notice),
                                        style = AzmnType.caption.toTextStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                }
                                if (payment.status == "AWAITING_PAYMENT" || payment.status == "REJECTED") {
                                    Text(
                                        text = stringResource(R.string.pay_before, AzmnDate.dateTime(payment.dueAt.toString())),
                                        style = AzmnType.caption.toTextStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                }
                                if (payment.allowedActions.any { it.toString() == "SUBMIT_PROOF" }) {
                                    AzmnPrimaryButton(label = stringResource(R.string.pay_now)) {
                                        nav.push(
                                            Route.Feature(
                                                "payments",
                                                "payment",
                                                mapOf("paymentId" to payment.id.toString()),
                                            ),
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
                items(current.sellerOrders, key = { it.id.toString() }) { sellerOrder ->
                    AzmnCard {
                        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = sellerOrder.store.name,
                                    style = AzmnType.bodyStrong.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                    modifier = Modifier.weight(1f),
                                )
                                Text(
                                    text = orderStatusText(sellerOrder.status),
                                    style = AzmnType.caption.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                )
                            }
                            sellerOrder.items.forEach { item ->
                                Row {
                                    Text(
                                        text = item.quantity.toString() + " x " + item.title,
                                        style = AzmnType.secondary.toTextStyle(),
                                        color = AzmnColors.textSecondary,
                                        modifier = Modifier.weight(1f),
                                    )
                                    Text(
                                        text = AzmnMoney.egp(item.lineTotalPiastres),
                                        style = AzmnType.secondary.toTextStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                }
                            }
                            val actions = sellerOrder.allowedActions.map { it.value }.toSet()
                            if ("CONFIRM_RECEIPT" in actions) {
                                AzmnPrimaryButton(label = stringResource(R.string.confirm_receipt)) {
                                    nav.push(Route.Feature("orders", "confirmReceipt", mapOf("sellerOrderId" to sellerOrder.id.toString())))
                                }
                            }
                            if ("REQUEST_RETURN" in actions) {
                                AzmnSecondaryButton(label = stringResource(R.string.return_label)) {
                                    nav.push(Route.Feature("returns", "new", mapOf("sellerOrderId" to sellerOrder.id.toString())))
                                }
                            }
                            if ("REPORT_PROBLEM" in actions) {
                                AzmnSecondaryButton(label = stringResource(R.string.problem_not_received)) {
                                    nav.push(Route.Feature("orders", "problem", mapOf("sellerOrderId" to sellerOrder.id.toString())))
                                }
                            }
                            if ("OPEN_DISPUTE" in actions) {
                                AzmnSecondaryButton(label = stringResource(R.string.open_dispute)) {
                                    nav.push(Route.Feature("disputes", "new", mapOf("sellerOrderId" to sellerOrder.id.toString())))
                                }
                            }
                            if ("REQUEST_CANCELLATION" in actions) {
                                AzmnSecondaryButton(label = stringResource(R.string.cancel_request)) {
                                    nav.push(Route.Feature("orders", "cancelRequest", mapOf("sellerOrderId" to sellerOrder.id.toString())))
                                }
                            }
                            if ("WRITE_REVIEW" in actions) {
                                AzmnSecondaryButton(label = stringResource(R.string.write_review)) {
                                    nav.push(Route.Feature("orders", "review", mapOf("sellerOrderId" to sellerOrder.id.toString())))
                                }
                            }
                            // The same gate the Flutter screen uses, and the server opens (or reuses) the conversation
                            // for this order instead of the app guessing which one it is.
                            if ("MESSAGE_SELLER" in actions) {
                                AzmnSecondaryButton(label = stringResource(R.string.message_seller)) {
                                    scope.launch {
                                        try {
                                            val threadId = state.api.openOrderConversation(sellerOrder.id)
                                            nav.push(Route.Feature("messaging", "thread", mapOf("threadId" to threadId)))
                                        } catch (refused: AuthFailure) {
                                            failure = refused.code ?: "network"
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                if (current.allowedActions.contains(Order.AllowedActions.CANCEL_UNPAID)) {
                    item {
                        // One key per cancel: a retry after a lost response must not cancel the order twice.
                        val cancelIntent = remember { MoneyIntent() }
                        var confirmingCancel by remember { mutableStateOf(false) }
                        // Flutter asks first (`orders_screens.dart:211-217`): cancelling cannot be undone.
                        AzmnSecondaryButton(
                            label = stringResource(R.string.cancel_order),
                            modifier = Modifier.fillMaxWidth(),
                            onClick = { confirmingCancel = true },
                        )
                        if (confirmingCancel) {
                            AlertDialog(
                                onDismissRequest = { confirmingCancel = false },
                                title = { Text(stringResource(R.string.cancel_order)) },
                                text = { Text(stringResource(R.string.cancel_order_confirm)) },
                                confirmButton = {
                                    TextButton(onClick = {
                                        confirmingCancel = false
                                        scope.launch {
                                            try {
                                                state.api.cancelUnpaidOrder(current.id, cancelIntent.key)
                                                cancelIntent.onSuccess()
                                                cancelled = true
                                                load()
                                            } catch (refused: AuthFailure) {
                                                cancelIntent.onFailure(refused.code)
                                                failure = refused.code ?: "network"
                                            } catch (_: Exception) {
                                                cancelIntent.onFailure("network")
                                                failure = "network"
                                            }
                                        }
                                    }) { Text(stringResource(R.string.cancel_order)) }
                                },
                                dismissButton = {
                                    TextButton(onClick = { confirmingCancel = false }) {
                                        Text(stringResource(R.string.cancel))
                                    }
                                },
                            )
                        }
                    }
                }
                item { Spacer(Modifier.height(AzmnSpacing.xl)) }
            }
        }
    }
}

/**
 * The server's order status as Flutter words it (`common/status.dart:8-17`): `PAID` reads as "in progress", and a
 * status the map does not know - `PROCESSING` included - shows as the server sent it, in the neutral tone.
 */
@Composable
internal fun orderStatusChip(status: String): Pair<String, AzmnTone> = when (status.uppercase()) {
    "PENDING_PAYMENT" -> stringResource(R.string.status_pending_payment) to AzmnTone.Warning
    "PAYMENT_UNDER_REVIEW" -> stringResource(R.string.status_payment_under_review) to AzmnTone.Warning
    "PAID" -> stringResource(R.string.status_processing) to AzmnTone.Info
    "PARTIALLY_COMPLETED" -> stringResource(R.string.status_partially_completed) to AzmnTone.Success
    "COMPLETED" -> stringResource(R.string.status_completed) to AzmnTone.Success
    "CANCELLED" -> stringResource(R.string.status_cancelled) to AzmnTone.Danger
    "CLOSED_UNFULFILLED" -> stringResource(R.string.status_closed_unfulfilled) to AzmnTone.Danger
    else -> status to AzmnTone.Neutral
}

@Composable
internal fun orderStatusText(status: String): String = orderStatusChip(status).first
