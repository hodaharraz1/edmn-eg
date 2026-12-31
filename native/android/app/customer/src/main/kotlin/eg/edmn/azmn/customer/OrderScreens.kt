package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnIconGlyph
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.LocalSnackbarHostState
import eg.edmn.azmn.core.design.showAzmnMessage
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnStepState
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnTextStyle
import eg.edmn.azmn.core.design.AzmnTimelineStep
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnTrackingTimeline
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.ListOrders200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.Order
import eg.edmn.azmn.core.network.addToCart
import eg.edmn.azmn.core.network.cancelUnpaidOrder
import eg.edmn.azmn.core.network.order
import eg.edmn.azmn.core.network.openOrderConversation
import eg.edmn.azmn.core.network.orderReceiptFile
import eg.edmn.azmn.core.network.orders
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/** The four pills on the orders tab, in Flutter's order (`common/status.dart:86-93`). */
private enum class OrderFilter { All, InProgress, Delivered, Cancelled }

/** Flutter's `orderMatches` (`common/status.dart:88-93`): the same statuses in the same sets. */
private fun orderMatches(filter: OrderFilter, status: String): Boolean = when (filter) {
    OrderFilter.All -> true
    OrderFilter.InProgress -> status == "PENDING_PAYMENT" || status == "PAYMENT_UNDER_REVIEW" || status == "PAID"
    OrderFilter.Delivered -> status == "COMPLETED" || status == "PARTIALLY_COMPLETED"
    OrderFilter.Cancelled -> status == "CANCELLED" || status == "CLOSED_UNFULFILLED"
}

/** The pills' labels, in Flutter's order. */
private fun orderFilterLabel(filter: OrderFilter): Int = when (filter) {
    OrderFilter.All -> R.string.all
    OrderFilter.InProgress -> R.string.filter_in_progress
    OrderFilter.Delivered -> R.string.filter_delivered
    OrderFilter.Cancelled -> R.string.filter_cancelled
}

/**
 * The orders tab (`orders_screens.dart:21-99`): search, the four status pills, the order cards, and the load-more
 * button the server pages with. Signed out it is the way into sign-in, not an empty list.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun OrdersScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var page by remember { mutableStateOf(1) }
    var items by remember { mutableStateOf<List<ListOrders200ResponseItemsInner>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failure by remember { mutableStateOf<String?>(null) }
    var more by remember { mutableStateOf(true) }
    var filter by remember { mutableStateOf(OrderFilter.All) }
    var query by remember { mutableStateOf("") }
    var refreshing by remember { mutableStateOf(false) }

    suspend fun load(next: Int) {
        // PAGING-01: a second tap while the first page was in flight asked for the same page again. The duplicate rows
        // then collided with the list's keys and Compose threw, closing the app.
        if (loading && next > 1) return
        loading = true
        failure = null
        try {
            val result = state.api.orders(next)
            items = if (next == 1) result.items else (items + result.items).distinctBy { it.id }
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
        ScreenTitle(stringResource(R.string.my_orders), help = stringResource(R.string.my_orders_help))
        if (state.session == null) {
            // Flutter's signed-out state (`orders_screens.dart:39-41`): the way in, not an empty list.
            AzmnMessageState(
                title = stringResource(R.string.sign_in_prompt_title),
                body = stringResource(R.string.sign_in_prompt_body),
                actionLabel = stringResource(R.string.sign_in),
                onAction = { nav.push(Route.Login) },
            )
            return
        }
        // Flutter's search box (`orders_screens.dart:43-49`) and the pills under it (`:50-56`). The box narrows the page
        // the server sent; it does not ask the server again.
        SearchBar(
            initial = "",
            hint = stringResource(R.string.search_orders_hint),
            onSubmit = {},
            onChanged = { query = it.trim().uppercase() },
        )
        // Flutter's "order again" entry, between the box and the pills (`orders_screens.dart:47-49`).
        AzmnSecondaryButton(
            label = stringResource(R.string.reorder),
            modifier = Modifier
                .padding(start = AzmnSpacing.screen, end = AzmnSpacing.screen, bottom = AzmnSpacing.sm)
                .fillMaxWidth(),
            icon = AzmnIcons.ReplayRounded,
            onClick = { nav.push(Route.Feature("orders", "reorder")) },
        )
        Row(
            modifier = Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = AzmnSpacing.screen),
            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
        ) {
            OrderFilter.entries.forEach { option ->
                FilterChip(
                    selected = option == filter,
                    onClick = { filter = option },
                    label = {
                        Text(
                            text = stringResource(orderFilterLabel(option)),
                            style = AzmnType.caption.toTextStyle(),
                        )
                    },
                )
            }
        }
        val shown = items.filter {
            orderMatches(filter, it.status) && (query.isEmpty() || it.number.uppercase().contains(query))
        }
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
            shown.isEmpty() -> AzmnMessageState(
                title = stringResource(R.string.orders_empty_title),
                // Flutter offers "browse products" only when there is nothing at all, not when a filter hides it.
                actionLabel = if (items.isEmpty()) stringResource(R.string.browse_products) else null,
                onAction = { nav.push(Route.Categories) },
            )
            else -> PullToRefreshBox(
                isRefreshing = refreshing,
                onRefresh = {
                    scope.launch {
                        refreshing = true
                        load(1)
                        refreshing = false
                    }
                },
                modifier = Modifier.fillMaxSize(),
            ) {
                LazyColumn(
                    Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(AzmnSpacing.screen),
                    verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                ) {
                    items(shown, key = { it.id.toString() }) { order ->
                        OrderCard(order) {
                            nav.push(Route.Feature("orders", "detail", mapOf("orderId" to order.id.toString())))
                        }
                    }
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
}

/**
 * Flutter's `EdmnOrderCard` (`cards.dart:832-905`): the number in `cardTitle` w700 with the status chip beside it, the
 * date without a time, up to three thumbnails with the total beside them, and the row arrow.
 */
@Composable
private fun OrderCard(order: ListOrders200ResponseItemsInner, onClick: () -> Unit) {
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
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = "#" + order.number,
                    style = AzmnType.cardTitle.toTextStyle().copy(fontWeight = FontWeight.W700),
                    color = AzmnColors.textPrimary,
                    modifier = Modifier.weight(1f),
                )
                val (label, tone) = orderStatusChip(order.status)
                AzmnStatusChip(label = label, tone = tone)
            }
            Text(
                text = AzmnDate.date(order.placedAt.toString()),
                style = AzmnType.secondary.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
            ) {
                order.thumbnails.take(3).forEach { url ->
                    Box(
                        modifier = Modifier
                            .size(AzmnSizes.thumb)
                            .clip(RoundedCornerShape(AzmnRadii.small))
                            .background(AzmnColors.surface)
                            .border(1.dp, AzmnColors.border, RoundedCornerShape(AzmnRadii.small))
                            .padding(AzmnSpacing.xxs),
                    ) {
                        RemoteImage(url = url, contentDescription = null, modifier = Modifier.fillMaxSize())
                    }
                }
                Spacer(Modifier.weight(1f))
                Text(
                    text = AzmnMoney.egp(order.grandTotalPiastres),
                    style = AzmnType.price.toTextStyle(),
                    color = AzmnColors.textPrimary,
                )
            }
        }
        Spacer(Modifier.width(AzmnSpacing.xs))
        AzmnIconGlyph(AzmnIcons.ChevronRightRounded, AzmnSizes.icon, AzmnColors.textSecondary)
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
    var receiptBusy by remember { mutableStateOf(false) }
    // Flutter's snackbar needs the words before the coroutine starts, so they are read in composition.
    val receiptFailedText = stringResource(R.string.receipt_failed)
    val snackbar = LocalSnackbarHostState.current
    val context = LocalContext.current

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
            ScreenTitle(stringResource(R.string.order_details), help = stringResource(R.string.order_details_help))
        }
        val current = order
        if (current == null && failure == null) {
            // Still loading: before the first answer the screen showed «حصلت مشكلة» with no reason under it (the
            // Android tour's "order after receipt" screenshot). The wallet's entry screen waits the same way.
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
        } else if (current == null) {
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
                // CANCEL-01: a cancel the server refused used to set `failure` and show nothing, because the only branch
                // that drew it was the one for "no order loaded". The reason now sits above the order.
                failure?.let { code ->
                    item { AzmnNotice(message = stringResource(errorText(code)), tone = AzmnTone.Danger) }
                }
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
                // Flutter's download button (`orders_screens.dart:142-153`), directly under the header and above any
                // cancellation reason. The bytes come from the server; nothing is built on the phone.
                item {
                    AzmnSecondaryButton(
                        label = stringResource(R.string.download_receipt),
                        icon = AzmnIcons.ReceiptLongRounded,
                        loading = receiptBusy,
                        onClick = {
                            receiptBusy = true
                            scope.launch {
                                try {
                                    val file = state.api.orderReceiptFile(current.id)
                                    val bytes = try {
                                        file.readBytes()
                                    } finally {
                                        file.delete()
                                    }
                                    shareFile(context, "receipt-" + current.number + ".pdf", "application/pdf", bytes)
                                } catch (cancelledEx: CancellationException) {
                                    throw cancelledEx
                                } catch (_: Exception) {
                                    // Flutter's `ScaffoldMessenger.showSnackBar` on the receipt failure
                                    // (`orders_screens.dart:149-151`).
                                    snackbar.showAzmnMessage(receiptFailedText)
                                } finally {
                                    receiptBusy = false
                                }
                            }
                        },
                    )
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
                                val (soLabel, soTone) = sellerOrderStatusChip(sellerOrder.status)
                                AzmnStatusChip(label = soLabel, tone = soTone)
                            }
                            // Flutter's thumbnail strip (`orders_screens.dart:265-273`): what was ordered, at `thumb`
                            // size, in the order it was ordered.
                            if (sellerOrder.items.isNotEmpty()) {
                                Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                                    sellerOrder.items.forEach { item ->
                                        Box(
                                            modifier = Modifier
                                                .size(AzmnSizes.thumb)
                                                .clip(RoundedCornerShape(AzmnRadii.small))
                                                .background(AzmnColors.surface)
                                                .border(1.dp, AzmnColors.border, RoundedCornerShape(AzmnRadii.small))
                                                .padding(AzmnSpacing.xxs),
                                        ) {
                                            RemoteImage(
                                                url = item.imageUrl,
                                                contentDescription = item.title,
                                                modifier = Modifier.fillMaxSize(),
                                            )
                                        }
                                    }
                                }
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
                            // Flutter's order-status block (`orders_screens.dart:291-299`): the server's own steps, then
                            // the tracking number when the shipment has one.
                            AzmnSectionHeader(title = stringResource(R.string.order_status))
                            AzmnTrackingTimeline(
                                steps = trackingSteps(
                                    placedAt = current.placedAt.toString(),
                                    paymentConfirmedAt = current.payment?.confirmedAt?.toString(),
                                    status = sellerOrder.status,
                                    shippedAt = sellerOrder.shippedAt?.toString(),
                                    deliveredAt = sellerOrder.deliveredAt?.toString(),
                                    cancelledAt = sellerOrder.cancelledAt?.toString(),
                                    cancelReasonAr = sellerOrder.cancelReasonAr,
                                    shipmentStatus = sellerOrder.shipment?.status,
                                    trackingNumber = sellerOrder.shipment?.trackingNumber,
                                ),
                            )
                            val actions = sellerOrder.allowedActions.map { it.value }.toSet()
                            // Flutter links to the returns and disputes already open on this part
                            // (`orders_screens.dart:351-358`).
                            sellerOrder.returns.forEach { entry ->
                                TextButton(onClick = {
                                    nav.push(Route.Feature("returns", "detail", mapOf("returnId" to entry.id.toString())))
                                }) {
                                    Text(stringResource(R.string.return_label) + " #" + entry.number)
                                }
                            }
                            sellerOrder.disputes.forEach { entry ->
                                TextButton(onClick = {
                                    nav.push(Route.Feature("disputes", "detail", mapOf("disputeId" to entry.id.toString())))
                                }) {
                                    Text(stringResource(R.string.dispute_label) + " #" + entry.number)
                                }
                            }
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
                                        } catch (cancelled: CancellationException) {
                                            throw cancelled
                                        } catch (_: Exception) {
                                            failure = "network"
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

/**
 * One store's part of the order in Flutter's words (`common/status.dart:19-31`): the steps as the buyer meets them, not
 * the server's own words. An unknown status shows as the server sent it, in the neutral tone.
 */
@Composable
internal fun sellerOrderStatusChip(status: String): Pair<String, AzmnTone> = when (status.uppercase()) {
    "PENDING_PAYMENT" -> stringResource(R.string.status_pending_payment) to AzmnTone.Warning
    "PAYMENT_UNDER_REVIEW" -> stringResource(R.string.status_payment_under_review) to AzmnTone.Warning
    "PAID" -> stringResource(R.string.step_payment_confirmed) to AzmnTone.Info
    "SELLER_CONFIRMED" -> stringResource(R.string.step_order_confirmed) to AzmnTone.Info
    "PROCESSING", "READY_TO_SHIP" -> stringResource(R.string.step_preparing) to AzmnTone.Info
    "SHIPPED" -> stringResource(R.string.step_on_the_way) to AzmnTone.Info
    "AWAITING_BUYER_RESPONSE", "DELIVERED" -> stringResource(R.string.step_delivered) to AzmnTone.Success
    "COMPLETED" -> stringResource(R.string.status_completed) to AzmnTone.Success
    "DELIVERY_FAILED" -> stringResource(R.string.delivery_failed) to AzmnTone.Danger
    "CANCELLED" -> stringResource(R.string.status_cancelled) to AzmnTone.Danger
    else -> status to AzmnTone.Neutral
}

/** Where each server status sits on the buyer's timeline (`common/status.dart:95-105`). */
private val orderRank = mapOf(
    "PENDING_PAYMENT" to 0,
    "PAYMENT_UNDER_REVIEW" to 0,
    "PAID" to 1,
    "SELLER_CONFIRMED" to 2,
    "PROCESSING" to 3,
    "READY_TO_SHIP" to 3,
    "SHIPPED" to 4,
    "AWAITING_BUYER_RESPONSE" to 5,
    "DELIVERED" to 5,
    "COMPLETED" to 6,
)

/**
 * Flutter's `trackingSteps` (`common/status.dart:111-141`): a step is done only when the server's status has reached
 * it, the next one is current and the rest wait. A cancelled order or a failed delivery ends the timeline with one
 * failed step carrying the reason. A step with no server time carries no time line.
 */
@Composable
private fun trackingSteps(
    placedAt: String,
    paymentConfirmedAt: String?,
    status: String,
    shippedAt: String?,
    deliveredAt: String?,
    cancelledAt: String?,
    cancelReasonAr: String?,
    shipmentStatus: String?,
    trackingNumber: String?,
): List<AzmnTimelineStep> {
    val cancelled = status == "CANCELLED"
    if (cancelled || status == "DELIVERY_FAILED") {
        return listOf(
            AzmnTimelineStep(stringResource(R.string.step_order_placed), AzmnStepState.Done, time = AzmnDate.dateTime(placedAt)),
            AzmnTimelineStep(
                stringResource(if (cancelled) R.string.status_cancelled else R.string.delivery_failed),
                AzmnStepState.Failed,
                time = cancelledAt?.let { AzmnDate.dateTime(it) },
                detail = cancelReasonAr,
            ),
        )
    }
    val rank = orderRank[status.uppercase()] ?: 0
    fun at(needed: Int) = when {
        rank >= needed -> AzmnStepState.Done
        rank == needed - 1 -> AzmnStepState.Current
        else -> AzmnStepState.Pending
    }
    val onTheWay = shipmentStatus == "IN_TRANSIT"
    return listOf(
        AzmnTimelineStep(stringResource(R.string.step_order_placed), AzmnStepState.Done, time = AzmnDate.dateTime(placedAt)),
        AzmnTimelineStep(
            stringResource(R.string.step_payment_confirmed),
            at(1),
            time = paymentConfirmedAt?.let { AzmnDate.dateTime(it) },
        ),
        AzmnTimelineStep(stringResource(R.string.step_order_confirmed), at(2)),
        AzmnTimelineStep(stringResource(R.string.step_preparing), at(3)),
        AzmnTimelineStep(
            stringResource(if (onTheWay) R.string.step_on_the_way else R.string.step_shipped),
            at(4),
            time = shippedAt?.let { AzmnDate.dateTime(it) },
            detail = trackingNumber?.let { stringResource(R.string.tracking_number, it) },
        ),
        AzmnTimelineStep(stringResource(R.string.step_delivered), at(5), time = deliveredAt?.let { AzmnDate.dateTime(it) }),
        AzmnTimelineStep(
            stringResource(R.string.step_completed),
            if (rank >= 6) AzmnStepState.Done else if (rank == 5) AzmnStepState.Current else AzmnStepState.Pending,
        ),
    )
}

/**
 * "Reorder" (`orders_screens.dart:506-534`): the completed orders, each line re-added at today's server price. Nothing
 * is priced here: every line is a plain add-to-cart and the server answers with what it took.
 */
@Composable
fun ReorderScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<ListOrders200ResponseItemsInner>?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        failure = null
        try {
            items = state.api.orders(1).items.filter { orderMatches(OrderFilter.Delivered, it.status) }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    androidx.compose.runtime.LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.reorder), help = stringResource(R.string.reorder_help))
        }
        if (state.session == null) {
            // Flutter's signed-out state (`orders_screens.dart:517-524`): the way in, not an empty list.
            AzmnMessageState(
                title = stringResource(R.string.sign_in_prompt_title),
                body = stringResource(R.string.sign_in_prompt_body),
                actionLabel = stringResource(R.string.sign_in),
                onAction = { nav.push(Route.Login) },
            )
            return
        }
        val list = items
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            list == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                eg.edmn.azmn.core.design.AzmnLoading()
            }
            list.isEmpty() -> AzmnMessageState(
                title = stringResource(R.string.reorder_empty_title),
                body = stringResource(R.string.reorder_empty_body),
            )
            else -> LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                item { AzmnNotice(message = stringResource(R.string.reorder_notice), tone = AzmnTone.Info) }
                items(list, key = { it.id.toString() }) { summary -> ReorderCard(state, summary) }
            }
        }
    }
}

/** Flutter's `_ReorderCard` (`orders_screens.dart:536-594`): the number, the date, the thumbnails, one button. */
@Composable
private fun ReorderCard(state: AppState, summary: ListOrders200ResponseItemsInner) {
    val scope = rememberCoroutineScope()
    // Lint's `LocalContextGetResourceValueCall`: a context read in composition is not configuration-aware, so the
    // resources are taken from `LocalResources` and read inside the coroutine (`FeatureMessages.kt` does the same).
    val resources = LocalResources.current
    // Flutter reports the result in a snackbar (`orders_screens.dart:583`), not in the card.
    val snackbar = LocalSnackbarHostState.current
    var busy by remember { mutableStateOf(false) }

    AzmnCard(modifier = Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = "#" + summary.number,
                    style = AzmnType.cardTitle.toTextStyle().copy(fontWeight = FontWeight.W700),
                    color = AzmnColors.textPrimary,
                    modifier = Modifier.weight(1f),
                )
                Text(
                    text = AzmnDate.date(summary.placedAt.toString()),
                    style = AzmnType.secondary.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
            }
            if (summary.thumbnails.isNotEmpty()) {
                Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                    summary.thumbnails.forEach { url ->
                        Box(
                            modifier = Modifier
                                .size(AzmnSizes.thumb)
                                .clip(RoundedCornerShape(AzmnRadii.small))
                                .background(AzmnColors.surface)
                                .border(1.dp, AzmnColors.border, RoundedCornerShape(AzmnRadii.small))
                                .padding(AzmnSpacing.xxs),
                        ) {
                            RemoteImage(url = url, contentDescription = null, modifier = Modifier.fillMaxSize())
                        }
                    }
                }
            }
            AzmnSecondaryButton(
                label = stringResource(R.string.order_again),
                icon = AzmnIcons.ReplayRounded,
                loading = busy,
                onClick = {
                    busy = true
                    scope.launch {
                        var added = 0
                        var failed = 0
                        try {
                            val full = state.api.order(summary.id)
                            full.sellerOrders.forEach { sellerOrder ->
                                sellerOrder.items.forEach { item ->
                                    try {
                                        state.api.addToCart(item.variantId, item.quantity, MoneyIntent().key)
                                        added += 1
                                    } catch (cancelled: CancellationException) {
                                        throw cancelled
                                    } catch (_: Exception) {
                                        // Sold out or withdrawn since: counted and reported, never swapped.
                                        failed += 1
                                    }
                                }
                            }
                            state.cart.refresh()
                            snackbar.showAzmnMessage(
                                message = if (failed == 0) {
                                    resources.getString(R.string.reorder_added, added)
                                } else {
                                    resources.getString(R.string.reorder_partial, added, failed)
                                },
                                // Flutter's `error: added == 0` (`orders_screens.dart:583`).
                                error = added == 0,
                            )
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (refused: AuthFailure) {
                            snackbar.showAzmnMessage(resources.getString(errorText(refused.code)), error = true)
                        } catch (_: Exception) {
                            snackbar.showAzmnMessage(resources.getString(errorText(null)), error = true)
                        } finally {
                            busy = false
                        }
                    }
                },
            )
        }
    }
}
