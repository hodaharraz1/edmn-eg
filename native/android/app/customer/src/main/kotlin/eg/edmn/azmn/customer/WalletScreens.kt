package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.FilterChip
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
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnKeyValue
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnTestMoneyNotice
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSkeletonList
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTestMoneyNotice
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.GetWallet200Response
import eg.edmn.azmn.core.network.api.models.ListWalletActivity200ResponseItemsInner
import eg.edmn.azmn.core.network.wallet
import eg.edmn.azmn.core.network.walletActivity
import eg.edmn.azmn.core.network.walletActivityEntry
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * The wallet tab. Every number is the server's: the app never adds balances up, and holds, disputes and in-flight
 * requests are never shown as withdrawable. A payout is a request that EDMN approves in the admin console, and a
 * deposit is credited only after staff verify the receipt, so nothing here claims money moved.
 *
 * The prepaid balance exists only while the server's top-up flag is on (default off, and Real Money stays off), so the
 * deposit entry point is drawn only when the server says it is enabled.
 */
@Composable
fun WalletScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var wallet by remember { mutableStateOf<GetWallet200Response?>(null) }
    var recent by remember { mutableStateOf<List<ListWalletActivity200ResponseItemsInner>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failure by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        loading = true
        failure = null
        try {
            wallet = state.api.wallet()
            recent = state.api.walletActivity(pageSize = 5).items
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
        ScreenTitle(stringResource(R.string.wallet), help = stringResource(R.string.wallet_help))
        val current = wallet
        when {
            loading && current == null -> AzmnSkeletonList()
            failure != null && current == null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            current == null -> AzmnMessageState(title = stringResource(R.string.state_error_title))
            else -> LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.md),
            ) {
                item { BalanceCard(current) }
                if (!current.realMoney) {
                    item { AzmnTestMoneyNotice(stringResource(R.string.wallet_test_notice)) }
                }
                if (current.topUp.enabled) {
                    item {
                        AzmnCard {
                            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                                Text(stringResource(R.string.wallet_balance_label), style = AzmnType.cardTitle.toTextStyle(), color = AzmnColors.primaryDark)
                                Text(AzmnMoney.egp(current.topUp.balancePiastres), style = AzmnType.price.toTextStyle(), color = AzmnColors.textPrimary)
                                if (current.topUp.pending.isNotEmpty()) {
                                    Text(
                                        text = stringResource(R.string.deposit_pending_count, current.topUp.pending.size.toString()),
                                        style = AzmnType.caption.toTextStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                }
                                AzmnPrimaryButton(label = stringResource(R.string.wallet_deposit)) {
                                    nav.push(Route.Feature("wallet", "deposit"))
                                }
                            }
                        }
                    }
                }
                if (!current.hasEarnings) {
                    item { AzmnNotice(message = stringResource(R.string.no_earnings_yet), tone = AzmnTone.Info) }
                }
                item {
                    Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        QuickAction(stringResource(R.string.request_payout), Modifier.weight(1f)) {
                            nav.push(Route.Feature("wallet", "payout"))
                        }
                        QuickAction(stringResource(R.string.receiving_accounts), Modifier.weight(1f)) {
                            nav.push(Route.Feature("wallet", "accounts"))
                        }
                        QuickAction(stringResource(R.string.transaction_history), Modifier.weight(1f)) {
                            nav.push(Route.Feature("wallet", "activity"))
                        }
                    }
                }
                val blockReason = current.payout.blockReason
                if (blockReason != null && current.hasEarnings) {
                    item { AzmnNotice(message = stringResource(payoutBlockText(blockReason.value)), tone = AzmnTone.Warning) }
                }
                item { Breakdown(current) }
                if (current.sources.size > 1) {
                    item {
                        AzmnSectionHeader(title = stringResource(R.string.balance_by_source))
                        current.sources.forEach { source ->
                            TotalRow(
                                if (source.source.value == "MARKETPLACE") source.storeName ?: stringResource(R.string.source_store) else stringResource(R.string.protected_deal),
                                source.availablePiastres,
                            )
                        }
                    }
                }
                if (current.items.isNotEmpty()) {
                    item {
                        AzmnSectionHeader(title = stringResource(R.string.funds_by_order))
                        current.items.forEach { entry ->
                            TotalRow(
                                if (entry.kind.value == "DEAL") stringResource(R.string.protected_deal) + " " + entry.ref
                                else stringResource(R.string.order_ref, entry.ref),
                                entry.amountPiastres,
                            )
                        }
                    }
                }
                item {
                    AzmnSectionHeader(
                        title = stringResource(R.string.recent_activity),
                        actionLabel = stringResource(R.string.view_all),
                        onAction = { nav.push(Route.Feature("wallet", "activity")) },
                    )
                }
                if (recent.isEmpty()) {
                    item { AzmnNotice(message = stringResource(R.string.no_activity), tone = AzmnTone.Info) }
                } else {
                    items(recent, key = { it.id.toString() }) { entry ->
                        ActivityRow(entry) { nav.push(Route.Feature("wallet", "activityDetail", mapOf("activityId" to entry.id.toString()))) }
                    }
                }
                if (!current.topUp.enabled) {
                    item { AzmnNotice(message = stringResource(R.string.no_prepaid_balance), tone = AzmnTone.Info) }
                }
                item { Spacer(Modifier.height(AzmnSpacing.xl)) }
            }
        }
    }
}

/** D24: the withdrawable figure, with what is still on its way and what is frozen underneath it. */
@Composable
private fun BalanceCard(wallet: GetWallet200Response) {
    val balances = wallet.balances
    Box(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(AzmnRadii.card))
            .background(AzmnColors.primary)
            .padding(AzmnSpacing.md),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
            Text(stringResource(R.string.available_to_withdraw), style = AzmnType.caption.toTextStyle(), color = AzmnColors.onPrimary)
            Text(AzmnMoney.egp(balances.availablePiastres), style = AzmnType.balance.toTextStyle(), color = AzmnColors.onPrimary)
            Row(Modifier.fillMaxWidth().padding(top = AzmnSpacing.xs)) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.balance_pending), style = AzmnType.caption.toTextStyle(), color = AzmnColors.onPrimary)
                    Text(
                        text = AzmnMoney.egp(balances.pendingPiastres + balances.awaitingReleasePiastres),
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.onPrimary,
                    )
                }
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.balance_held), style = AzmnType.caption.toTextStyle(), color = AzmnColors.onPrimary)
                    Text(
                        text = AzmnMoney.egp(balances.heldPiastres + balances.reservedPiastres),
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.onPrimary,
                    )
                }
            }
        }
    }
}

/** D25: the buckets exactly as the finance service classifies them, each with the sentence that explains it. */
@Composable
private fun Breakdown(wallet: GetWallet200Response) {
    val balances = wallet.balances
    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
        AzmnSectionHeader(title = stringResource(R.string.balance_breakdown))
        BucketLine(R.string.balance_available, R.string.balance_available_hint, balances.availablePiastres, AzmnColors.success)
        BucketLine(R.string.balance_pending, R.string.balance_pending_hint, balances.pendingPiastres, null)
        BucketLine(R.string.balance_awaiting_release, R.string.balance_awaiting_release_hint, balances.awaitingReleasePiastres, null)
        BucketLine(R.string.balance_held, R.string.balance_held_hint, balances.heldPiastres, AzmnColors.warning)
        BucketLine(R.string.balance_reserved, R.string.balance_reserved_hint, balances.reservedPiastres, null)
        if (balances.debtPiastres > 0) {
            BucketLine(R.string.balance_debt, R.string.balance_debt_hint, -balances.debtPiastres, AzmnColors.error)
        }
        if (balances.unsecuredClaimsPiastres > 0) {
            BucketLine(R.string.balance_claims, R.string.balance_claims_hint, balances.unsecuredClaimsPiastres, AzmnColors.error)
        }
        BucketLine(R.string.balance_paid_out, null, balances.paidOutPiastres, null)
    }
}

@Composable
private fun BucketLine(label: Int, hint: Int?, piastres: Int, tone: androidx.compose.ui.graphics.Color?) {
    Row(Modifier.fillMaxWidth().padding(vertical = AzmnSpacing.xxs), verticalAlignment = Alignment.Top) {
        Column(Modifier.weight(1f)) {
            Text(stringResource(label), style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
            if (hint != null) {
                Text(stringResource(hint), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            }
        }
        Text(
            text = AzmnMoney.egp(piastres),
            style = AzmnType.bodyStrong.toTextStyle(),
            color = tone ?: AzmnColors.textPrimary,
        )
    }
}

@Composable
private fun QuickAction(label: String, modifier: Modifier, onClick: () -> Unit) {
    AzmnCard(modifier = modifier.clickable(onClick = onClick)) {
        Text(label, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.primary)
    }
}

/** Why a payout cannot be requested right now, in the buyer's own words. */
internal fun payoutBlockText(reason: String): Int = when (reason) {
    "IDENTITY" -> R.string.payout_block_identity
    "NO_DESTINATION" -> R.string.payout_block_no_account
    "DEBT" -> R.string.payout_block_debt
    "NOTHING_AVAILABLE" -> R.string.payout_block_nothing
    // FIX-PAYOUTBLOCK-01: an unrecognised reason used to fall through to the generic "something went wrong", which
    // gives the user nothing to act on for a block that is not a glitch.
    else -> R.string.payout_block_unknown
}

@Composable
internal fun ActivityRow(entry: ListWalletActivity200ResponseItemsInner, onClick: () -> Unit) {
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
            Text(activityTitle(entry.kind.value, entry.ref), style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
            Text(AzmnDate.dateTime(entry.createdAt?.toString()), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            val label = activityStatusText(entry.kind.value, entry.status)
            if (label != null) AzmnStatusChip(label = stringResource(label), tone = activityStatusTone(entry.status))
        }
        Text(
            text = AzmnMoney.egp(if (entry.direction.value == "IN") entry.amountPiastres else -entry.amountPiastres),
            style = AzmnType.bodyStrong.toTextStyle(),
            color = AzmnColors.textPrimary,
        )
    }
}

@Composable
private fun activityTitle(kind: String, ref: String): String = when (kind) {
    "PAYMENT" -> stringResource(R.string.activity_payment, ref)
    "REFUND" -> stringResource(R.string.activity_refund, ref)
    else -> stringResource(R.string.activity_payout, ref)
}

internal fun activityStatusText(kind: String, status: String): Int? = when (kind) {
    "PAYMENT" -> when (status.uppercase()) {
        "PENDING" -> R.string.status_pending_payment
        "PAID" -> R.string.status_paid
        "CANCELLED" -> R.string.status_cancelled
        else -> null
    }
    "REFUND" -> when (status.uppercase()) {
        "COMPLETED" -> R.string.status_completed
        "PENDING" -> R.string.status_processing
        else -> null
    }
    else -> when (status.uppercase()) {
        "REQUESTED" -> R.string.payout_under_review
        "PROCESSING" -> R.string.payout_processing
        "PAID" -> R.string.payout_paid
        "TRANSFER_UNCERTAIN" -> R.string.payout_uncertain
        "REJECTED" -> R.string.payout_rejected
        "CANCELLED" -> R.string.status_cancelled
        else -> null
    }
}

internal fun activityStatusTone(status: String): AzmnTone = when (status.uppercase()) {
    "PAID", "COMPLETED" -> AzmnTone.Success
    "REJECTED", "CANCELLED" -> AzmnTone.Danger
    "TRANSFER_UNCERTAIN", "PENDING", "REQUESTED", "PROCESSING" -> AzmnTone.Warning
    else -> AzmnTone.Info
}

/** D26: the full history, filtered and paged (`wallet_screens.dart:509-565`). The kind and the reference are the
 * server's own query, so a page always holds what the filter says, and a page replaces the one before it. */
@Composable
fun WalletActivityScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<ListWalletActivity200ResponseItemsInner>>(emptyList()) }
    var page by remember { mutableStateOf(1) }
    var kind by remember { mutableStateOf<String?>(null) }
    var query by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(true) }
    var failure by remember { mutableStateOf<String?>(null) }
    var more by remember { mutableStateOf(false) }

    suspend fun load(next: Int) {
        // PAGING-01: a second tap while the first page was in flight asked for the same page again. The duplicate rows
        // then collided with the list's keys and Compose threw, closing the app.
        if (loading && next > 1) return
        loading = true
        failure = null
        try {
            val result = state.api.walletActivity(
                page = next,
                pageSize = 20,
                kind = kind,
                q = query.ifEmpty { null },
            )
            items = result.items
            page = next
            more = result.hasMore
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
            ScreenTitle(stringResource(R.string.transaction_history), help = stringResource(R.string.transaction_history_help))
        }
        // Flutter asks the server on submit, not on every keystroke (`wallet_screens.dart:531-539`).
        SearchBar(
            initial = "",
            hint = stringResource(R.string.search_by_reference),
            onSubmit = { value ->
                query = value.trim()
                scope.launch { load(1) }
            },
        )
        Row(
            modifier = Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = AzmnSpacing.screen),
            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
        ) {
            activityKinds.forEach { option ->
                FilterChip(
                    selected = option.first == kind,
                    onClick = {
                        kind = option.first
                        scope.launch { load(1) }
                    },
                    label = {
                        Text(
                            text = stringResource(option.second),
                            style = AzmnType.caption.toTextStyle(),
                        )
                    },
                )
            }
        }
        Spacer(Modifier.height(AzmnSpacing.sm))
        when {
            loading -> AzmnSkeletonList()
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load(1) } },
            )
            items.isEmpty() -> AzmnMessageState(title = stringResource(R.string.no_activity))
            else -> LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                items(items, key = { it.id.toString() }) { entry ->
                    ActivityRow(entry) { nav.push(Route.Feature("wallet", "activityDetail", mapOf("activityId" to entry.id.toString()))) }
                }
                if (more) {
                    item {
                        AzmnSecondaryButton(label = stringResource(R.string.next), modifier = Modifier.fillMaxWidth()) {
                            scope.launch { load(page + 1) }
                        }
                    }
                }
                if (page > 1) {
                    item {
                        AzmnSecondaryButton(label = stringResource(R.string.previous_page), modifier = Modifier.fillMaxWidth()) {
                            scope.launch { load(page - 1) }
                        }
                    }
                }
            }
        }
    }
}

/** Flutter's four pills (`wallet_screens.dart:541-545`), in its order: everything, then each kind of entry. */
private val activityKinds: List<Pair<String?, Int>> = listOf(
    null to R.string.filter_all,
    "PAYMENT" to R.string.filter_payments,
    "REFUND" to R.string.filter_refunds,
    "PAYOUT" to R.string.filter_payouts,
)

@Composable
fun WalletActivityDetailScreen(state: AppState, nav: AzmnNavigator, activityId: String) {
    val id = remember(activityId) { runCatching { UUID.fromString(activityId) }.getOrNull() }
    var entry by remember { mutableStateOf<eg.edmn.azmn.core.network.api.models.GetWalletActivity200Response?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(activityId) {
        if (id == null) {
            failure = "not_found"
            return@LaunchedEffect
        }
        try {
            entry = state.api.walletActivityEntry(id)
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.transaction_history), help = stringResource(R.string.transaction_history_help))
        }
        val current = entry
        if (current == null) {
            if (failure != null) {
                AzmnMessageState(
                    title = stringResource(R.string.state_error_title),
                    body = stringResource(errorText(failure)),
                )
            } else {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            }
        } else {
            val inbound = current.direction.value == "IN"
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                AzmnCard {
                    Column(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
                    ) {
                        Text(
                            text = activityTitle(current.kind.value, current.ref),
                            style = AzmnType.bodyStrong.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        Text(
                            text = signedEgp(if (inbound) current.amountPiastres else -current.amountPiastres),
                            style = AzmnType.balance.toTextStyle(),
                            color = if (inbound) AzmnColors.success else AzmnColors.textPrimary,
                        )
                        val status = activityStatusText(current.kind.value, current.status)
                        if (status != null) AzmnStatusChip(label = stringResource(status), tone = activityStatusTone(current.status))
                    }
                }
                // Flutter's three notices (`wallet_screens.dart:601-608`): test money, an unknown money mode, and a
                // transfer the bank has not confirmed. Each is drawn only in its own case.
                if (current.isTest == true) {
                    AzmnTestMoneyNotice(message = stringResource(R.string.activity_test_notice))
                }
                if (current.isTest == null) {
                    AzmnNotice(message = stringResource(R.string.activity_money_mode_unknown), tone = AzmnTone.Info)
                }
                if (current.kind.value == "PAYOUT" && current.status == "TRANSFER_UNCERTAIN") {
                    AzmnNotice(message = stringResource(R.string.payout_uncertain_note), tone = AzmnTone.Warning)
                }
                AzmnCard {
                    Column(Modifier.fillMaxWidth()) {
                        AzmnKeyValue(stringResource(R.string.reference_number), ltrValue(current.ref))
                        AzmnKeyValue(stringResource(R.string.date_label), AzmnDate.dateTime(current.createdAt.toString()))
                        current.method?.let { AzmnKeyValue(stringResource(R.string.payment_method), methodLabel(it)) }
                        current.reference?.let { AzmnKeyValue(stringResource(R.string.transfer_reference), ltrValue(it)) }
                        current.note?.takeIf { it.isNotEmpty() }?.let { note ->
                            AzmnKeyValue(
                                stringResource(if (current.kind.value == "PAYOUT") R.string.destination_label else R.string.note_label),
                                note,
                            )
                        }
                    }
                }
                current.link?.let { link ->
                    val target = link.id.toString()
                    AzmnSecondaryButton(
                        label = stringResource(activityLinkLabel(link.kind.value)),
                        modifier = Modifier.fillMaxWidth(),
                        onClick = {
                            when (link.kind.value) {
                                "PAYMENT" -> nav.push(Route.Feature("payments", "payment", mapOf("paymentId" to target)))
                                "DEAL" -> nav.push(Route.Feature("deals", "detail", mapOf("dealId" to target)))
                                else -> nav.push(Route.Feature("orders", "detail", mapOf("orderId" to target)))
                            }
                        },
                    )
                }
            }
        }
    }
}

/** Flutter's `EgpText(signed: true)` (`money_text.dart:26-31`): a credit carries a plus, a debit already has its minus. */
private fun signedEgp(piastres: Int): String =
    if (piastres > 0) "+" + AzmnMoney.egp(piastres) else AzmnMoney.egp(piastres)

/** Flutter's `ltrCode` (`wallet_screens.dart:481-482`): a code inside Arabic text is isolated so it never reverses. */
private fun ltrValue(value: String): String = "\u2066" + value + "\u2069"

/** Flutter's `methodLabel` (`wallet_screens.dart:642-652`): the server's code in the app's words. A code the app does
 * not know is shown as the server sent it. */
@Composable
private fun methodLabel(code: String): String = when (code.uppercase()) {
    "INSTAPAY" -> stringResource(R.string.method_instapay)
    "VODAFONE_CASH", "ORANGE_CASH", "ETISALAT_CASH", "WE_PAY", "BM_WALLET", "MOBILE_WALLET" ->
        stringResource(R.string.method_wallet)
    "BANK_TRANSFER", "BANK_ACCOUNT" -> stringResource(R.string.method_bank)
    "COD" -> stringResource(R.string.payment_cash)
    else -> code
}

/** Flutter's link labels (`wallet_screens.dart:624-627`): the payment, the deal or the order the entry belongs to. */
private fun activityLinkLabel(kind: String): Int = when (kind) {
    "PAYMENT" -> R.string.payment_title
    "DEAL" -> R.string.protected_deal
    else -> R.string.order_details
}
