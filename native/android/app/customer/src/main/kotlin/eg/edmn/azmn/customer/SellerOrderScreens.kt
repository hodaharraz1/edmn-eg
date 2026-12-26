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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnKeyValue
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.ListSellerOrders200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.RunSellerOrderStepRequest
import eg.edmn.azmn.core.network.api.models.SellerOrder
import eg.edmn.azmn.core.network.openStoreOrderConversation
import eg.edmn.azmn.core.network.runSellerOrderStep
import eg.edmn.azmn.core.network.saveSellerShipment
import eg.edmn.azmn.core.network.sellerOrder
import eg.edmn.azmn.core.network.sellerOrders
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

/** The store's orders: the server's page of them, newest first, with the count of items and what the buyer paid. */
@Composable
fun SellerOrdersScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var page by remember { mutableStateOf(1) }
    var items by remember { mutableStateOf<List<ListSellerOrders200ResponseItemsInner>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failure by remember { mutableStateOf<String?>(null) }
    var more by remember { mutableStateOf(true) }

    suspend fun load(next: Int) {
        // PAGING-01: a second tap while the first page was in flight asked for the same page again. The duplicate rows
        // then collided with the list's keys and Compose threw, closing the app.
        if (loading && next > 1) return
        loading = true
        failure = null
        try {
            val result = state.api.sellerOrders(page = next)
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

    LaunchedEffect(Unit) { load(1) }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.seller_orders), help = stringResource(R.string.seller_orders_help))
        }
        when {
            loading && items.isEmpty() -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                AzmnLoading()
            }
            failure != null && items.isEmpty() -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load(1) } },
            )
            items.isEmpty() -> AzmnMessageState(title = stringResource(R.string.orders_empty_title))
            else -> LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                items(items, key = { it.id.toString() }) { order ->
                    SellerOrderRow(order) {
                        nav.push(Route.Feature("seller", "order", mapOf("sellerOrderId" to order.id.toString())))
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

@Composable
private fun SellerOrderRow(order: ListSellerOrders200ResponseItemsInner, onClick: () -> Unit) {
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
            Text(
                stringResource(R.string.order_ref, order.number),
                style = AzmnType.bodyStrong.toTextStyle(),
                color = AzmnColors.textPrimary,
            )
            Text(
                sellerOrderStatusLabel(order.status)?.let { stringResource(it) } ?: order.status,
                style = AzmnType.caption.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
            Text(
                AzmnDate.dateTime(order.paidAt?.toString()),
                style = AzmnType.caption.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
        }
        Text(
            AzmnMoney.egp(order.merchandiseSubtotalPiastres),
            style = AzmnType.bodyStrong.toTextStyle(),
            color = AzmnColors.textPrimary,
        )
    }
}

/**
 * One order as the store sees it: the buyer's address, the lines, what the store keeps after the commission, the
 * shipment, and only the steps the server put in `allowedActions`.
 */
@Composable
fun SellerOrderScreen(state: AppState, nav: AzmnNavigator, sellerOrderId: String) {
    val scope = rememberCoroutineScope()
    val id = remember(sellerOrderId) { runCatching { UUID.fromString(sellerOrderId) }.getOrNull() }
    var order by remember { mutableStateOf<SellerOrder?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf<String?>(null) }
    var showShipment by remember { mutableStateOf(false) }
    /** Set while the seller is typing the reason an accepted cancellation needs. */
    var askCancelReason by remember { mutableStateOf(false) }
    var notice by remember { mutableStateOf<Int?>(null) }
    // One key per step and one per shipment: a retry after a lost response must not send either twice.
    val stepIntents = remember { mutableMapOf<String, MoneyIntent>() }
    val shipmentIntent = remember { MoneyIntent() }

    suspend fun load() {
        if (id == null) {
            failure = "not_found"
            return
        }
        failure = null
        try {
            order = state.api.sellerOrder(id)
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(sellerOrderId) { load() }

    suspend fun step(name: String, note: String? = null) {
        if (id == null) return
        val intent = stepIntents.getOrPut(name) { MoneyIntent() }
        busy = name
        notice = null
        try {
            order = state.api.runSellerOrderStep(
                id,
                RunSellerOrderStepRequest(RunSellerOrderStepRequest.Step.valueOf(name), note = note),
                intent.key,
            )
            intent.onSuccess()
            if (name == "ACCEPT_CANCELLATION") askCancelReason = false
            notice = R.string.seller_step_confirm
        } catch (refused: AuthFailure) {
            intent.onFailure(refused.code)
            notice = errorText(refused.code)
        } catch (_: Exception) {
            intent.onFailure("network")
            notice = R.string.error_network
        } finally {
            busy = null
        }
    }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.order_details), help = stringResource(R.string.order_details_help))
        }
        val current = order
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
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        stringResource(R.string.order_ref, current.number),
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.textPrimary,
                        modifier = Modifier.weight(1f),
                    )
                    AzmnStatusChip(
                        label = sellerOrderStatusLabel(current.status)?.let { stringResource(it) } ?: current.status,
                        tone = AzmnTone.Info,
                    )
                }

                AzmnSectionHeader(stringResource(R.string.recipient_details_title))
                AzmnCard {
                    current.shipTo.recipientName?.let { AzmnKeyValue(stringResource(R.string.recipient_hint), it) }
                    current.shipTo.phone?.let {
                        Text(it, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
                    }
                    val place = listOfNotNull(
                        current.shipTo.governorate,
                        current.shipTo.city,
                        current.shipTo.district,
                        current.shipTo.street,
                        current.shipTo.building,
                    ).joinToString(", ")
                    if (place.isNotBlank()) AzmnKeyValue(stringResource(R.string.shipping_address), place)
                }

                AzmnSectionHeader(stringResource(R.string.items_total))
                AzmnCard {
                    current.items.forEach { line ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    line.title,
                                    style = AzmnType.bodyStrong.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                                Text(
                                    line.quantity.toString() + " x " + line.variantLabel,
                                    style = AzmnType.secondary.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                )
                            }
                            Text(
                                AzmnMoney.egp(line.lineTotalPiastres),
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                            )
                        }
                        Spacer(Modifier.height(AzmnSpacing.xs))
                    }
                    AzmnKeyValue(stringResource(R.string.items_total), AzmnMoney.egp(current.merchandiseSubtotalPiastres))
                    AzmnKeyValue(stringResource(R.string.shipping_fee), AzmnMoney.egp(current.shippingFeePiastres))
                }

                current.economics?.let { money ->
                    AzmnCard {
                        AzmnKeyValue(stringResource(R.string.commission), AzmnMoney.egp(-money.commissionPiastres))
                        AzmnKeyValue(stringResource(R.string.seller_net), AzmnMoney.egp(money.sellerNetPiastres))
                        Text(
                            stringResource(R.string.seller_net_note),
                            style = AzmnType.secondary.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                    }
                }

                current.cancellationRequest?.let { request ->
                    AzmnNotice(
                        title = stringResource(R.string.cancellation_requested),
                        message = request.note.orEmpty(),
                        tone = AzmnTone.Warning,
                    )
                }
                if (current.openDispute) {
                    AzmnNotice(message = stringResource(R.string.dispute_open), tone = AzmnTone.Warning)
                }
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }

                current.shipment?.let { shipment ->
                    AzmnCard {
                        Text(
                            shipment.carrierName,
                            style = AzmnType.bodyStrong.toTextStyle(),
                            color = AzmnColors.textPrimary,
                        )
                        shipment.trackingNumber?.let {
                            Text(
                                stringResource(R.string.tracking_number, it),
                                style = AzmnType.secondary.toTextStyle(),
                                color = AzmnColors.textSecondary,
                            )
                        }
                        if (shipment.hasWaybill) {
                            Text(
                                stringResource(R.string.waybill_attached),
                                style = AzmnType.secondary.toTextStyle(),
                                color = AzmnColors.success,
                            )
                        }
                    }
                }

                if (showShipment) {
                    SellerShipmentForm(
                        carrier = current.shipment?.carrierName.orEmpty(),
                        tracking = current.shipment?.trackingNumber.orEmpty(),
                        busy = busy == "SHIPMENT",
                        onCancel = { showShipment = false },
                        onSave = { carrier, tracking, shippedOn ->
                            if (id != null) {
                                busy = "SHIPMENT"
                                notice = null
                                scope.launch {
                                    try {
                                        order = state.api.saveSellerShipment(
                                            id,
                                            carrier,
                                            AzmnShipDate.wire(shippedOn),
                                            tracking.ifBlank { null },
                                            idempotencyKey = shipmentIntent.key,
                                        )
                                        shipmentIntent.onSuccess()
                                        showShipment = false
                                    } catch (refused: AuthFailure) {
                                        shipmentIntent.onFailure(refused.code)
                                        notice = errorText(refused.code)
                                    } catch (_: Exception) {
                                        shipmentIntent.onFailure("network")
                                        notice = R.string.error_network
                                    } finally {
                                        busy = null
                                    }
                                }
                            }
                        },
                    )
                }

                sellerStepsFor(current.allowedActions).forEach { name ->
                    AzmnPrimaryButton(
                        label = sellerStepLabel(name)?.let { stringResource(it) } ?: name,
                        modifier = Modifier.fillMaxWidth(),
                        loading = busy == name,
                        enabled = busy == null,
                        // FIX-CANCELREASON-01: accepting a cancellation needs the seller's own reason, so it opens
                        // the form instead of running straight away.
                        onClick = {
                            if (name == "ACCEPT_CANCELLATION") {
                                askCancelReason = true
                            } else {
                                scope.launch { step(name) }
                            }
                        },
                    )
                }
                if (askCancelReason) {
                    CancellationReasonForm(
                        busy = busy == "ACCEPT_CANCELLATION",
                        onCancel = { askCancelReason = false },
                        onConfirm = { reason -> scope.launch { step("ACCEPT_CANCELLATION", reason) } },
                    )
                }
                if (current.allowedActions.contains("SAVE_SHIPMENT") && !showShipment) {
                    AzmnSecondaryButton(
                        label = stringResource(
                            if (current.shipment == null) R.string.add_shipment else R.string.edit_shipment,
                        ),
                        modifier = Modifier.fillMaxWidth(),
                        onClick = { showShipment = true },
                    )
                }
                if (current.allowedActions.contains("MESSAGE_BUYER")) {
                    // The server opens (or reuses) the conversation for this order and hands back its id, so the button
                    // lands on the real thread instead of a screen that has to guess it.
                    AzmnSecondaryButton(
                        label = stringResource(R.string.message_buyer),
                        modifier = Modifier.fillMaxWidth(),
                        enabled = busy == null,
                        onClick = {
                            scope.launch {
                                try {
                                    val threadId = state.api.openStoreOrderConversation(current.id)
                                    nav.push(Route.Feature("messaging", "thread", mapOf("threadId" to threadId)))
                                } catch (refused: AuthFailure) {
                                    failure = refused.code ?: "network"
                                } catch (cancelled: CancellationException) {
                                    throw cancelled
                                } catch (_: Exception) {
                                    failure = "network"
                                }
                            }
                        },
                    )
                }
            }
        }
    }
}

/**
 * The shipment fields: who carried it, the number the carrier gave, and the day it went out. The day used to be whatever
 * the device clock said; it is now the seller's own choice, defaulting to today.
 */
@Composable
private fun SellerShipmentForm(
    carrier: String,
    tracking: String,
    busy: Boolean,
    onCancel: () -> Unit,
    onSave: (String, String, LocalDate) -> Unit,
) {
    var carrierName by remember { mutableStateOf(carrier) }
    var trackingNumber by remember { mutableStateOf(tracking) }
    var shippedOn by remember { mutableStateOf(LocalDate.now()) }
    var pickDate by remember { mutableStateOf(false) }
    AzmnCard {
        AzmnSectionHeader(stringResource(R.string.shipment_details))
        AzmnField(
            value = carrierName,
            onValueChange = { carrierName = it },
            label = stringResource(R.string.carrier_hint),
        )
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(
            value = trackingNumber,
            onValueChange = { trackingNumber = it },
            label = stringResource(R.string.tracking_hint),
        )
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnSecondaryButton(
            label = stringResource(R.string.date_label) + ": " + shippedOn.toString(),
            modifier = Modifier.fillMaxWidth(),
            onClick = { pickDate = true },
        )
        Spacer(Modifier.height(AzmnSpacing.sm))
        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            AzmnSecondaryButton(
                label = stringResource(R.string.cancel),
                modifier = Modifier.weight(1f),
                onClick = onCancel,
            )
            AzmnPrimaryButton(
                label = stringResource(R.string.save),
                modifier = Modifier.weight(1f),
                loading = busy,
                enabled = carrierName.trim().length >= 2 && !busy,
                onClick = { onSave(carrierName.trim(), trackingNumber.trim(), shippedOn) },
            )
        }
    }
    if (pickDate) {
        val pickerState = rememberDatePickerState(
            initialSelectedDateMillis = shippedOn.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
        )
        DatePickerDialog(
            onDismissRequest = { pickDate = false },
            confirmButton = {
                TextButton(
                    onClick = {
                        pickerState.selectedDateMillis?.let { millis ->
                            val picked = Instant.ofEpochMilli(millis).atZone(ZoneOffset.UTC).toLocalDate()
                            // The server refuses more than two days ahead, so a later day is not kept.
                            shippedOn = if (AzmnShipDate.allows(picked, LocalDate.now())) picked else AzmnShipDate.latest(LocalDate.now())
                        }
                        pickDate = false
                    },
                ) { Text(stringResource(R.string.save)) }
            },
            dismissButton = {
                TextButton(onClick = { pickDate = false }) { Text(stringResource(R.string.cancel)) }
            },
        ) { DatePicker(state = pickerState) }
    }
}

/**
 * FIX-CANCELREASON-01: the seller types the reason the server requires, in the same card the shipment form uses. The
 * confirm button stays disabled until the text passes [AzmnCancellationReason], so the app can never send a note the
 * server would refuse, and it never invents one.
 */
@Composable
private fun CancellationReasonForm(
    busy: Boolean,
    onCancel: () -> Unit,
    onConfirm: (String) -> Unit,
) {
    var reason by remember { mutableStateOf("") }
    val note = AzmnCancellationReason.note(reason)
    AzmnCard {
        AzmnSectionHeader(stringResource(R.string.step_accept_cancellation))
        Text(
            text = stringResource(R.string.accept_cancellation_confirm),
            style = AzmnType.secondary.toTextStyle(),
            color = AzmnColors.textSecondary,
        )
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(
            value = reason,
            onValueChange = { reason = it },
            label = stringResource(R.string.cancellation_reason_hint),
        )
        if (reason.isNotEmpty() && note == null) {
            Spacer(Modifier.height(AzmnSpacing.xxs))
            Text(
                text = stringResource(R.string.field_required),
                style = AzmnType.caption.toTextStyle(),
                color = AzmnColors.error,
            )
        }
        Spacer(Modifier.height(AzmnSpacing.sm))
        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            AzmnSecondaryButton(
                label = stringResource(R.string.cancel),
                modifier = Modifier.weight(1f),
                onClick = onCancel,
            )
            AzmnPrimaryButton(
                label = stringResource(R.string.step_accept_cancellation),
                modifier = Modifier.weight(1f),
                loading = busy,
                enabled = note != null && !busy,
                onClick = { note?.let(onConfirm) },
            )
        }
    }
}
