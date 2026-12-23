package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.text.input.KeyboardType
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSkeletonList
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.apis.ReturnsApi
import eg.edmn.azmn.core.network.api.models.GetReturnOptions200Response
import eg.edmn.azmn.core.network.api.models.ReturnCase
import eg.edmn.azmn.core.network.api.models.ReturnSummary
import eg.edmn.azmn.core.network.api.models.ShipBackReturnRequest
import eg.edmn.azmn.core.network.createReturn
import eg.edmn.azmn.core.network.escalateMyReturn
import eg.edmn.azmn.core.network.myReturn
import eg.edmn.azmn.core.network.myReturns
import eg.edmn.azmn.core.network.returnOptions
import eg.edmn.azmn.core.network.shipBackReturn
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.launch

/**
 * The buyer's returns, newest first. The status word and the reason come from the server; the screen only says what they
 * mean.
 */
@Composable
fun ReturnsScreen(state: AppState, nav: AzmnNavigator) {
    var items by remember { mutableStateOf<List<ReturnSummary>?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    suspend fun load() {
        failure = null
        try {
            items = state.api.myReturns().items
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
            ScreenTitle(stringResource(R.string.my_returns), help = stringResource(R.string.my_returns_help))
        }
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            items == null -> AzmnSkeletonList()
            items!!.isEmpty() -> AzmnMessageState(title = stringResource(R.string.no_returns))
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
            ) {
                items!!.forEach { entry ->
                    AzmnCard(Modifier.clickable { nav.push(Route.Feature("returns", "detail", mapOf("returnId" to entry.id.toString()))) }) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = stringResource(R.string.return_label) + " #" + entry.number,
                                    style = AzmnType.bodyStrong.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                                Text(
                                    text = returnReasonText(entry.reason) + " - " + AzmnDate.date(entry.createdAt.toString()),
                                    style = AzmnType.caption.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                )
                            }
                            AzmnStatusChip(label = stringResource(returnStatusText(entry.status)), tone = returnStatusTone(entry.status))
                        }
                    }
                }
            }
        }
    }
}

/** One return: where it is in the six steps, what was sent back, and the actions the server allows right now. */
@Composable
fun ReturnScreen(state: AppState, nav: AzmnNavigator, returnId: String) {
    var current by remember { mutableStateOf<ReturnCase?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var actionFailure by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    // One key per action: a retry after a lost response must carry the same key, or the return ships back twice.
    val shipBackIntent = remember { MoneyIntent() }
    val escalateIntent = remember { MoneyIntent() }
    var carrier by remember { mutableStateOf("") }
    var tracking by remember { mutableStateOf("") }
    var escalating by remember { mutableStateOf(false) }
    var escalateNote by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    val id = java.util.UUID.fromString(returnId)

    suspend fun load() {
        failure = null
        try {
            current = state.api.myReturn(id)
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    androidx.compose.runtime.LaunchedEffect(returnId) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.return_label), help = stringResource(R.string.return_label_help))
        }
        val deal = current
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            deal == null -> AzmnLoading()
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            text = stringResource(R.string.return_label) + " #" + deal.number,
                            style = AzmnType.section.toTextStyle(),
                            color = AzmnColors.textPrimary,
                        )
                        Text(
                            text = stringResource(R.string.order_ref_label) + " #" + deal.orderLabel +
                                (deal.storeName?.let { " - $it" } ?: ""),
                            style = AzmnType.secondary.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                    }
                    AzmnStatusChip(label = stringResource(returnStatusText(deal.status)), tone = returnStatusTone(deal.status))
                }

                AzmnCard {
                    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                        val reached = returnStepReached(deal.status)
                        ReturnSteps.forEachIndexed { index, label ->
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = (index + 1).toString() + ".",
                                    style = AzmnType.caption.toTextStyle(),
                                    color = if (index <= reached) AzmnColors.primary else AzmnColors.textSecondary,
                                )
                                Text(
                                    text = stringResource(label),
                                    style = AzmnType.body.toTextStyle(),
                                    color = if (index <= reached) AzmnColors.textPrimary else AzmnColors.textSecondary,
                                    modifier = Modifier.padding(start = AzmnSpacing.xs),
                                )
                            }
                        }
                    }
                }

                val decisionReason = deal.decisionReason
                if (decisionReason != null) {
                    AzmnNotice(
                        message = decisionReason,
                        tone = if (deal.status.uppercase() == "REJECTED") AzmnTone.Danger else AzmnTone.Info,
                        title = stringResource(R.string.store_decision),
                    )
                }

                AzmnSectionHeader(title = stringResource(R.string.returned_items))
                AzmnCard {
                    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                        deal.items.forEach { item ->
                            Row {
                                Text(
                                    text = item.quantity.toString() + " x " + item.title,
                                    style = AzmnType.body.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                    modifier = Modifier.weight(1f),
                                )
                                Text(
                                    text = AzmnMoney.egp(item.unitPricePiastres * item.quantity),
                                    style = AzmnType.bodyStrong.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                            }
                        }
                        Text(
                            text = returnReasonText(deal.reason) + " - " + deal.description,
                            style = AzmnType.secondary.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        if (deal.refundAmountPiastres != null) {
                            Row {
                                Text(
                                    text = stringResource(R.string.refund_status),
                                    style = AzmnType.body.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                    modifier = Modifier.weight(1f),
                                )
                                Text(
                                    text = AzmnMoney.egp(deal.refundAmountPiastres),
                                    style = AzmnType.bodyStrong.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                            }
                        }
                    }
                }

                val shipBackTo = deal.shipBackTo
                if (shipBackTo != null) {
                    AzmnSectionHeader(title = stringResource(R.string.ship_back_title))
                    AzmnCard {
                        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                            Text(
                                text = shipBackTo.address,
                                style = AzmnType.body.toTextStyle(),
                                color = AzmnColors.textPrimary,
                            )
                            Text(
                                text = if (shipBackTo.shippingPayer.uppercase() == "BUYER") {
                                    stringResource(R.string.return_ship_buyer_pays)
                                } else {
                                    stringResource(R.string.return_ship_seller_pays)
                                },
                                style = AzmnType.caption.toTextStyle(),
                                color = AzmnColors.textSecondary,
                            )
                            if (deal.returnCarrier != null) {
                                Text(
                                    text = deal.returnCarrier + (deal.returnTracking?.let { " - $it" } ?: ""),
                                    style = AzmnType.caption.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                )
                            }
                        }
                    }
                }

                if (actionFailure != null) {
                    AzmnNotice(message = stringResource(errorText(actionFailure)), tone = AzmnTone.Danger)
                }

                val allowed = deal.allowedActions.toSet()
                if ("SHIP_BACK" in allowed) {
                    AzmnField(value = carrier, onValueChange = { carrier = it }, label = stringResource(R.string.carrier_hint))
                    AzmnField(value = tracking, onValueChange = { tracking = it }, label = stringResource(R.string.waybill_hint))
                    AzmnPrimaryButton(
                        label = stringResource(R.string.i_shipped_it_back),
                        loading = busy,
                        enabled = carrier.trim().isNotEmpty(),
                    ) {
                        scope.launch {
                            busy = true
                            actionFailure = null
                            try {
                                current = state.api.shipBackReturn(
                                    id,
                                    ShipBackReturnRequest(carrier = carrier.trim(), tracking = tracking.trim()),
                                    shipBackIntent.key,
                                )
                                shipBackIntent.onSuccess()
                                carrier = ""
                                tracking = ""
                            } catch (refused: AuthFailure) {
                                shipBackIntent.onFailure(refused.code)
                                actionFailure = refused.code ?: "network"
                            } catch (_: Exception) {
                                shipBackIntent.onFailure("network")
                                actionFailure = "network"
                            } finally {
                                busy = false
                            }
                        }
                    }
                }

                if ("ESCALATE" in allowed) {
                    if (escalating) {
                        AzmnField(
                            value = escalateNote,
                            onValueChange = { escalateNote = it },
                            label = stringResource(R.string.escalate_hint),
                            singleLine = false,
                        )
                        AzmnPrimaryButton(
                            label = stringResource(R.string.escalate_to_edmn),
                            loading = busy,
                            enabled = escalateNote.trim().length >= 10,
                        ) {
                            scope.launch {
                                busy = true
                                actionFailure = null
                                try {
                                    val dispute = state.api.escalateMyReturn(id, escalateNote.trim(), escalateIntent.key)
                                    escalateIntent.onSuccess()
                                    escalating = false
                                    nav.push(Route.Feature("disputes", "detail", mapOf("disputeId" to dispute.disputeId.toString())))
                                } catch (refused: AuthFailure) {
                                    escalateIntent.onFailure(refused.code)
                                    actionFailure = refused.code ?: "network"
                                } catch (_: Exception) {
                                    escalateIntent.onFailure("network")
                                    actionFailure = "network"
                                } finally {
                                    busy = false
                                }
                            }
                        }
                    } else {
                        AzmnSecondaryButton(label = stringResource(R.string.escalate_to_edmn)) { escalating = true }
                    }
                }
            }
        }
    }
}

/** A new return: what the server says may come back, how many of each, why, and a description it will not accept short. */
@Composable
fun ReturnCreateScreen(state: AppState, nav: AzmnNavigator, sellerOrderId: String) {
    var options by remember { mutableStateOf<GetReturnOptions200Response?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var actionFailure by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    // One key for the return request: the picker is a retry surface, and a retry must not open a second return.
    val createIntent = remember { MoneyIntent() }
    var quantities by remember { mutableStateOf<Map<String, Int>>(emptyMap()) }
    var reason by remember { mutableStateOf<String?>(null) }
    var description by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    val orderId = java.util.UUID.fromString(sellerOrderId)

    androidx.compose.runtime.LaunchedEffect(sellerOrderId) {
        try {
            options = state.api.returnOptions(orderId)
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.return_label), help = stringResource(R.string.return_label_help))
        }
        val opts = options
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
            )
            opts == null -> AzmnLoading()
            !opts.eligible -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                AzmnNotice(message = stringResource(returnBlockText(opts.blockReason?.value)), tone = AzmnTone.Warning)
                AzmnSecondaryButton(label = stringResource(R.string.open_dispute)) {
                    nav.push(Route.Feature("disputes", "new", mapOf("sellerOrderId" to sellerOrderId)))
                }
            }
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                AzmnSectionHeader(title = stringResource(R.string.which_items))
                opts.items.filter { it.returnableQuantity > 0 }.forEach { item ->
                    val picked = quantities[item.orderItemId.toString()] ?: 0
                    AzmnCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(item.title, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
                                Text(
                                    text = stringResource(
                                        R.string.returnable_of,
                                        item.returnableQuantity,
                                        item.quantity,
                                    ),
                                    style = AzmnType.caption.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                )
                                Text(AzmnMoney.egp(item.unitPricePiastres), style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary)
                            }
                            StepButtons(
                                value = picked,
                                max = item.returnableQuantity,
                                onChange = { next -> quantities = quantities + (item.orderItemId.toString() to next) },
                            )
                        }
                    }
                }
                AzmnSectionHeader(title = stringResource(R.string.return_reason))
                opts.reasons.forEach { option ->
                    val selected = reason == option.code.value
                    AzmnCard(
                        Modifier.clickable(enabled = option.available) { reason = option.code.value },
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = returnReasonText(option.code.value),
                                    style = AzmnType.body.toTextStyle(),
                                    color = if (option.available) AzmnColors.textPrimary else AzmnColors.textSecondary,
                                )
                                if (!option.available) {
                                    Text(
                                        text = stringResource(R.string.reason_window_closed),
                                        style = AzmnType.caption.toTextStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                } else if (option.requiresEvidence) {
                                    Text(
                                        text = stringResource(R.string.photos_required),
                                        style = AzmnType.caption.toTextStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                }
                            }
                            if (selected) {
                                Text(stringResource(R.string.confirm), style = AzmnType.caption.toTextStyle(), color = AzmnColors.primary)
                            }
                        }
                    }
                }
                AzmnField(
                    value = description,
                    onValueChange = { description = it },
                    label = stringResource(R.string.return_description_hint),
                    singleLine = false,
                    maxLength = 2000,
                )
                AzmnNotice(message = stringResource(R.string.return_refund_note), tone = AzmnTone.Info)
                if (actionFailure != null) {
                    AzmnNotice(message = stringResource(errorText(actionFailure)), tone = AzmnTone.Danger)
                }
                AzmnPrimaryButton(
                    label = stringResource(R.string.send_return_request),
                    loading = busy,
                    enabled = reason != null && description.trim().length >= 10 &&
                        quantities.values.any { it > 0 },
                ) {
                    val picked = reason
                    scope.launch {
                        if (picked == null) return@launch
                        busy = true
                        actionFailure = null
                        try {
                            val itemsJson = quantities.entries
                                .filter { it.value > 0 }
                                .joinToString(prefix = "[", postfix = "]") { (key, count) ->
                                    "{\"orderItemId\":\"$key\",\"quantity\":$count}"
                                }
                            val created = state.api.createReturn(
                                sellerOrderId = orderId,
                                reason = ReturnsApi.ReasonCreateReturn.entries.first { it.value == picked },
                                description = description.trim(),
                                itemsJson = itemsJson,
                                idempotencyKey = createIntent.key,
                            )
                            createIntent.onSuccess()
                            nav.pop()
                            nav.push(Route.Feature("returns", "detail", mapOf("returnId" to created.id.toString())))
                        } catch (refused: AuthFailure) {
                            createIntent.onFailure(refused.code)
                            actionFailure = refused.code ?: "network"
                        } catch (_: Exception) {
                            createIntent.onFailure("network")
                            actionFailure = "network"
                        } finally {
                            busy = false
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun StepButtons(value: Int, max: Int, onChange: (Int) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
        AzmnSecondaryButton(
            label = "-",
            modifier = Modifier.width(48.dp),
            onClick = { if (value > 0) onChange(value - 1) },
        )
        Text(value.toString(), style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
        AzmnSecondaryButton(
            label = "+",
            modifier = Modifier.width(48.dp),
            onClick = { if (value < max) onChange(value + 1) },
        )
    }
}

private val ReturnSteps = listOf(
    R.string.ret_requested,
    R.string.ret_approved,
    R.string.ret_in_transit,
    R.string.ret_received,
    R.string.ret_refund_pending,
    R.string.ret_refunded,
)

/** How far along the six return steps a status sits. A refusal is not a step, so it stays at the request. */
internal fun returnStepReached(status: String): Int = when (status.uppercase()) {
    "REQUESTED" -> 0
    "APPROVED" -> 1
    "IN_TRANSIT", "SHIPPED_BACK" -> 2
    "RECEIVED" -> 3
    "REFUND_PENDING" -> 4
    "REFUNDED" -> 5
    else -> 0
}

internal fun returnStatusText(status: String): Int = when (status.uppercase()) {
    "REQUESTED" -> R.string.ret_requested
    "APPROVED" -> R.string.ret_approved
    "REJECTED" -> R.string.ret_rejected
    "IN_TRANSIT", "SHIPPED_BACK" -> R.string.ret_in_transit
    "RECEIVED" -> R.string.ret_received
    "REFUND_PENDING" -> R.string.ret_refund_pending
    "REFUNDED" -> R.string.ret_refunded
    "DISPUTED" -> R.string.ret_disputed
    else -> R.string.error_unknown
}

internal fun returnStatusTone(status: String): AzmnTone = when (status.uppercase()) {
    "REFUNDED", "RECEIVED" -> AzmnTone.Success
    "REJECTED", "DISPUTED" -> AzmnTone.Danger
    "REFUND_PENDING", "APPROVED" -> AzmnTone.Warning
    else -> AzmnTone.Info
}

internal fun returnBlockText(reason: String?): Int = when (reason) {
    "NOT_DELIVERED" -> R.string.return_not_delivered
    "WINDOW_CLOSED" -> R.string.return_window_closed
    else -> R.string.return_nothing_left
}

/** The reason codes the API documents, in the buyer's words. An unknown code is shown as the code itself. */
@Composable
internal fun returnReasonText(code: String): String = when (code.uppercase()) {
    "CHANGED_MIND" -> stringResource(R.string.rr_changed_mind)
    "WRONG_ITEM" -> stringResource(R.string.rr_wrong_item)
    "DAMAGED" -> stringResource(R.string.rr_damaged)
    "DEFECTIVE" -> stringResource(R.string.rr_defective)
    "MISSING_PARTS" -> stringResource(R.string.rr_missing_parts)
    "NOT_AS_DESCRIBED" -> stringResource(R.string.rr_not_as_described)
    "COUNTERFEIT", "COUNTERFEIT_SUSPECTED" -> stringResource(R.string.rr_counterfeit)
    "NOT_RECEIVED" -> stringResource(R.string.dr_not_received)
    "SELLER_UNRESPONSIVE" -> stringResource(R.string.dr_seller_unresponsive)
    else -> stringResource(R.string.rr_other)
}
