package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnField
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
import eg.edmn.azmn.core.network.api.models.GetWallet200Response
import eg.edmn.azmn.core.network.api.models.ListAccountPayoutRequests200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.PreviewAccountPayoutRequest200Response
import eg.edmn.azmn.core.network.cancelPayout
import eg.edmn.azmn.core.network.payoutRequests
import eg.edmn.azmn.core.network.previewPayout
import eg.edmn.azmn.core.network.requestPayout
import eg.edmn.azmn.core.network.wallet
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * A payout is a REQUEST. EDMN approves it (two people), reserves the money and transfers it in the admin console; this
 * screen previews what the request would cost, then asks, then shows the state the server reports. It never claims the
 * money was sent, and TRANSFER_UNCERTAIN reads as "being verified", not as paid or failed.
 */
@Composable
fun PayoutScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var wallet by remember { mutableStateOf<GetWallet200Response?>(null) }
    var requests by remember { mutableStateOf<List<ListAccountPayoutRequests200ResponseItemsInner>>(emptyList()) }
    var amount by remember { mutableStateOf("") }
    var destination by remember { mutableStateOf<String?>(null) }
    var preview by remember { mutableStateOf<PreviewAccountPayoutRequest200Response?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var loading by remember { mutableStateOf(true) }
    var busy by remember { mutableStateOf(false) }
    var requested by remember { mutableStateOf(false) }

    suspend fun load() {
        loading = true
        failure = null
        try {
            val summary = state.api.wallet()
            wallet = summary
            if (destination == null) destination = summary.payout.destinations.firstOrNull()?.key
            requests = state.api.payoutRequests().items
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

    LaunchedEffect(Unit) { load() }

    /** Piastres from the amount the buyer typed: the app never computes a total, only what was written. */
    fun typedPiastres(): Int? {
        val clean = amount.trim()
        if (clean.isEmpty()) return null
        val parts = clean.split(".")
        val whole = parts[0].toIntOrNull() ?: return null
        val fraction = if (parts.size > 1) parts[1].take(2).padEnd(2, '0').toIntOrNull() ?: return null else 0
        return whole * 100 + fraction
    }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.request_payout))
        }
        val summary = wallet
        when {
            loading && summary == null -> AzmnLoading()
            summary == null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = failure?.let { stringResource(errorText(it)) },
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            else -> LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                item {
                    Text(
                        text = stringResource(R.string.available_to_withdraw) + ": " + AzmnMoney.egp(summary.balances.availablePiastres),
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.textPrimary,
                    )
                }
                val blockReason = summary.payout.blockReason
                if (blockReason != null) {
                    item { AzmnNotice(message = stringResource(payoutBlockText(blockReason.value)), tone = AzmnTone.Warning) }
                }
                if (requested) {
                    item { AzmnNotice(message = stringResource(R.string.payout_requested), tone = AzmnTone.Success) }
                }
                item {
                    AzmnField(
                        value = amount,
                        onValueChange = {
                            amount = it
                            preview = null
                        },
                        label = stringResource(R.string.amount_egp_hint),
                        keyboardType = KeyboardType.Decimal,
                    )
                }
                item {
                    AzmnSectionHeader(title = stringResource(R.string.payout_account))
                    summary.payout.destinations.forEach { option ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = AzmnSpacing.xxs)
                                .clip(RoundedCornerShape(AzmnRadii.small))
                                .background(if (option.key == destination) AzmnColors.primaryLight else AzmnColors.surface)
                                .clickable {
                                    destination = option.key
                                    preview = null
                                }
                                .padding(AzmnSpacing.sm),
                        ) {
                            Text(option.label, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                        }
                    }
                    if (summary.payout.destinations.isEmpty()) {
                        Text(
                            text = stringResource(R.string.payout_block_no_account),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.error,
                        )
                    }
                }
                item {
                    val piastres = typedPiastres()
                    val chosen = destination
                    AzmnSecondaryButton(
                        label = stringResource(R.string.payout_net_amount),
                        modifier = Modifier.fillMaxWidth(),
                        enabled = piastres != null && chosen != null && !busy,
                        onClick = {
                            if (piastres == null || chosen == null) return@AzmnSecondaryButton
                            scope.launch {
                                busy = true
                                failure = null
                                try {
                                    preview = state.api.previewPayout(piastres, chosen)
                                } catch (refused: AuthFailure) {
                                    failure = refused.code ?: "network"
                                } catch (_: Exception) {
                                    failure = "network"
                                } finally {
                                    busy = false
                                }
                            }
                        },
                    )
                }
                preview?.let { quote ->
                    item {
                        AzmnCard {
                            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                                TotalRow(stringResource(R.string.amount_label), quote.amountPiastres)
                                TotalRow(stringResource(R.string.transfer_cost), quote.transferCostPiastres)
                                TotalRow(stringResource(R.string.payout_net_amount), quote.netPiastres, strong = true)
                                quote.violations.forEach { rule ->
                                    AzmnNotice(message = rule, tone = AzmnTone.Danger)
                                }
                                quote.warnings.forEach { warning ->
                                    AzmnNotice(message = warning, tone = AzmnTone.Warning)
                                }
                            }
                        }
                    }
                }
                item {
                    val piastres = typedPiastres()
                    val chosen = destination
                    AzmnPrimaryButton(
                        label = stringResource(R.string.request_payout),
                        loading = busy,
                        enabled = preview?.fits == true && piastres != null && chosen != null,
                    ) {
                        if (piastres == null || chosen == null) return@AzmnPrimaryButton
                        scope.launch {
                            busy = true
                            failure = null
                            try {
                                state.api.requestPayout(piastres, chosen)
                                requested = true
                                preview = null
                                amount = ""
                                load()
                            } catch (refused: AuthFailure) {
                                failure = refused.code ?: "network"
                            } catch (_: Exception) {
                                failure = "network"
                            } finally {
                                busy = false
                            }
                        }
                    }
                }
                if (failure != null) {
                    item {
                        Text(
                            text = stringResource(errorText(failure)),
                            style = AzmnType.secondary.toTextStyle(),
                            color = AzmnColors.error,
                        )
                    }
                }
                item { AzmnSectionHeader(title = stringResource(R.string.payout_requests)) }
                if (requests.isEmpty()) {
                    item { AzmnNotice(message = stringResource(R.string.no_payout_requests), tone = AzmnTone.Info) }
                } else {
                    items(requests, key = { it.id.toString() }) { request ->
                        PayoutRow(request) {
                            scope.launch {
                                try {
                                    state.api.cancelPayout(request.id)
                                    load()
                                } catch (refused: AuthFailure) {
                                    failure = refused.code ?: "network"
                                } catch (_: Exception) {
                                    failure = "network"
                                }
                            }
                        }
                    }
                }
                item { Spacer(Modifier.height(AzmnSpacing.xl)) }
            }
        }
    }
}

@Composable
private fun PayoutRow(request: ListAccountPayoutRequests200ResponseItemsInner, onCancel: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(AzmnRadii.card))
            .background(AzmnColors.surface)
            .padding(AzmnSpacing.md),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.order_ref, request.number), style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
                Text(AzmnMoney.egp(request.amountPiastres), style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                Text(AzmnDate.dateTime(request.createdAt?.toString()), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            }
            val label = activityStatusText("PAYOUT", request.status)
            if (label != null) AzmnStatusChip(label = stringResource(label), tone = activityStatusTone(request.status))
        }
        request.reasonAr?.let {
            Text(it, style = AzmnType.caption.toTextStyle(), color = AzmnColors.error)
        }
        if (request.status.uppercase() == "TRANSFER_UNCERTAIN") {
            AzmnNotice(message = stringResource(R.string.payout_uncertain_note), tone = AzmnTone.Warning)
        }
        if (request.cancellable) {
            AzmnSecondaryButton(label = stringResource(R.string.cancel), modifier = Modifier.fillMaxWidth(), onClick = onCancel)
        }
    }
}

/** The one place the payout wording for a status lives, so the list and the detail never disagree. */
@Composable
ckage eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnField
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
import eg.edmn.azmn.core.network.api.models.GetWallet200Response
import eg.edmn.azmn.core.network.api.models.ListAccountPayoutRequests200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.PreviewAccountPayoutRequest200Response
import eg.edmn.azmn.core.network.cancelPayout
import eg.edmn.azmn.core.network.payoutRequests
import eg.edmn.azmn.core.network.previewPayout
import eg.edmn.azmn.core.network.requestPayout
import eg.edmn.azmn.core.network.wallet
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * A payout is a REQUEST. EDMN approves it (two people), reserves the money and transfers it in the admin console; this
 * screen previews what the request would cost, then asks, then shows the state the server reports. It never claims the
 * money was sent, and TRANSFER_UNCERTAIN reads as "being verified", not as paid or failed.
 */
@Composable
fun PayoutScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var wallet by remember { mutableStateOf<GetWallet200Response?>(null) }
    var requests by remember { mutableStateOf<List<ListAccountPayoutRequests200ResponseItemsInner>>(emptyList()) }
    var amount by remember { mutableStateOf("") }
    var destination by remember { mutableStateOf<String?>(null) }
    var preview by remember { mutableStateOf<PreviewAccountPayoutRequest200Response?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var loading by remember { mutableStateOf(true) }
    var busy by remember { mutableStateOf(false) }
    var requested by remember { mutableStateOf(false) }

    suspend fun load() {
        loading = true
        failure = null
        try {
            val summary = state.api.wallet()
            wallet = summary
            if (destination == null) destination = summary.payout.destinations.firstOrNull()?.key
            requests = state.api.payoutRequests().items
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

    LaunchedEffect(Unit) { load() }

    /** Piastres from the amount the buyer typed: the app never computes a total, only what was written. */
    fun typedPiastres(): Int? {
        val clean = amount.trim()
        if (clean.isEmpty()) return null
        val parts = clean.split(".")
        val whole = parts[0].toIntOrNull() ?: return null
        val fraction = if (parts.size > 1) parts[1].take(2).padEnd(2, '0').toIntOrNull() ?: return null else 0
        return whole * 100 + fraction
    }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.request_payout))
        }
        val summary = wallet
        when {
            loading && summary == null -> AzmnLoading()
            summary == null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = failure?.let { stringResource(errorText(it)) },
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            else -> LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                item {
                    Text(
                        text = stringResource(R.string.available_to_withdraw) + ": " + AzmnMoney.egp(summary.balances.availablePiastres),
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.textPrimary,
                    )
                }
                val blockReason = summary.payout.blockReason
                if (blockReason != null) {
                    item { AzmnNotice(message = stringResource(payoutBlockText(blockReason.value)), tone = AzmnTone.Warning) }
                }
                if (requested) {
                    item { AzmnNotice(message = stringResource(R.string.payout_requested), tone = AzmnTone.Success) }
                }
                item {
                    AzmnField(
                        value = amount,
                        onValueChange = {
                            amount = it
                            preview = null
                        },
                        label = stringResource(R.string.amount_egp_hint),
                        keyboardType = KeyboardType.Decimal,
                    )
                }
                item {
                    AzmnSectionHeader(title = stringResource(R.string.payout_account))
                    summary.payout.destinations.forEach { option ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = AzmnSpacing.xxs)
                                .clip(RoundedCornerShape(AzmnRadii.small))
                                .background(if (option.key == destination) AzmnColors.primaryLight else AzmnColors.surface)
                                .clickable {
                                    destination = option.key
                                    preview = null
                                }
                                .padding(AzmnSpacing.sm),
                        ) {
                            Text(option.label, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                        }
                    }
                    if (summary.payout.destinations.isEmpty()) {
                        Text(
                            text = stringResource(R.string.payout_block_no_account),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.error,
                        )
                    }
                }
                item {
                    val piastres = typedPiastres()
                    val chosen = destination
                    AzmnSecondaryButton(
                        label = stringResource(R.string.payout_net_amount),
                        modifier = Modifier.fillMaxWidth(),
                        enabled = piastres != null && chosen != null && !busy,
                        onClick = {
                            if (piastres == null || chosen == null) return@AzmnSecondaryButton
                            scope.launch {
                                busy = true
                                failure = null
                                try {
                                    preview = state.api.previewPayout(piastres, chosen)
                                } catch (refused: AuthFailure) {
                                    failure = refused.code ?: "network"
                                } catch (_: Exception) {
                                    failure = "network"
                                } finally {
                                    busy = false
                                }
                            }
                        },
                    )
                }
                preview?.let { quote ->
                    item {
                        AzmnCard {
                            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                                TotalRow(stringResource(R.string.amount_label), quote.amountPiastres)
                                TotalRow(stringResource(R.string.transfer_cost), quote.transferCostPiastres)
                                TotalRow(stringResource(R.string.payout_net_amount), quote.netPiastres, strong = true)
                                quote.violations.forEach { rule ->
                                    AzmnNotice(message = rule, tone = AzmnTone.Danger)
                                }
                                quote.warnings.forEach { warning ->
                                    AzmnNotice(message = warning, tone = AzmnTone.Warning)
                                }
                            }
                        }
                    }
                }
                item {
                    val piastres = typedPiastres()
                    val chosen = destination
                    AzmnPrimaryButton(
                        label = stringResource(R.string.request_payout),
                        loading = busy,
                        enabled = preview?.fits == true && piastres != null && chosen != null,
                    ) {
                        if (piastres == null || chosen == null) return@AzmnPrimaryButton
                        scope.launch {
                            busy = true
                            failure = null
                            try {
                                state.api.requestPayout(piastres, chosen)
                                requested = true
                                preview = null
                                amount = ""
                                load()
                            } catch (refused: AuthFailure) {
                                failure = refused.code ?: "network"
                            } catch (_: Exception) {
                                failure = "network"
                            } finally {
                                busy = false
                            }
                        }
                    }
                }
                if (failure != null) {
                    item {
                        Text(
                            text = stringResource(errorText(failure)),
                            style = AzmnType.secondary.toTextStyle(),
                            color = AzmnColors.error,
                        )
                    }
                }
                item { AzmnSectionHeader(title = stringResource(R.string.payout_requests)) }
                if (requests.isEmpty()) {
                    item { AzmnNotice(message = stringResource(R.string.no_payout_requests), tone = AzmnTone.Info) }
                } else {
                    items(requests, key = { it.id.toString() }) { request ->
                        PayoutRow(request) {
                            scope.launch {
                                try {
                                    state.api.cancelPayout(request.id)
                                    load()
                                } catch (refused: AuthFailure) {
                                    failure = refused.code ?: "network"
                                } catch (_: Exception) {
                                    failure = "network"
                                }
                            }
                        }
                    }
                }
                item { Spacer(Modifier.height(AzmnSpacing.xl)) }
            }
        }
    }
}

@Composable
private fun PayoutRow(request: ListAccountPayoutRequests200ResponseItemsInner, onCancel: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(AzmnRadii.card))
            .background(AzmnColors.surface)
            .padding(AzmnSpacing.md),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(stringResource(R.string.order_ref, request.number), style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
                Text(AzmnMoney.egp(request.amountPiastres), style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                Text(AzmnDate.dateTime(request.createdAt?.toString()), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            }
            val label = activityStatusText("PAYOUT", request.status)
            if (label != null) AzmnStatusChip(label = stringResource(label), tone = activityStatusTone(request.status))
        }
        request.reasonAr?.let {
            Text(it, style = AzmnType.caption.toTextStyle(), color = AzmnColors.error)
        }
        if (request.status.uppercase() == "TRANSFER_UNCERTAIN") {
            AzmnNotice(message = stringResource(R.string.payout_uncertain_note), tone = AzmnTone.Warning)
        }
        if (request.cancellable) {
            AzmnSecondaryButton(label = stringResource(R.string.cancel), modifier = Modifier.fillMaxWidth(), onClick = onCancel)
        }
    }
}

/** The one place the payout wording for a status lives, so the list and the detail never disagree. */
@Composable
internal fun payoutStatusText(status: String): String? = activityStatusText("PAYOUT", status)?.let { stringResource(it) }
