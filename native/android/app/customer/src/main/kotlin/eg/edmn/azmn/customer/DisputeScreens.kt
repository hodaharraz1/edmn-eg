package eg.edmn.azmn.customer

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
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
import androidx.compose.ui.text.input.KeyboardType
import eg.edmn.azmn.core.design.azmnLatinDigits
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
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSkeletonList
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.apis.DisputesApi
import eg.edmn.azmn.core.network.api.models.DisputeCase
import eg.edmn.azmn.core.network.api.models.DisputeSummary
import eg.edmn.azmn.core.network.myDispute
import eg.edmn.azmn.core.network.myDisputes
import eg.edmn.azmn.core.network.openDispute
import eg.edmn.azmn.core.network.replyDispute
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.launch

/**
 * The buyer's disputes. A dispute is the step after a store refuses or ignores: EDMN decides, so the screen shows the
 * conversation and never a verdict of its own.
 */
@Composable
fun DisputesScreen(state: AppState, nav: AzmnNavigator) {
    var items by remember { mutableStateOf<List<DisputeSummary>?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    suspend fun load() {
        failure = null
        try {
            items = state.api.myDisputes().items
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
            ScreenTitle(stringResource(R.string.my_disputes), help = stringResource(R.string.my_disputes_help))
        }
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            items == null -> AzmnSkeletonList()
            items!!.isEmpty() -> AzmnMessageState(title = stringResource(R.string.no_disputes))
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
            ) {
                items!!.forEach { entry ->
                    AzmnCard(Modifier.clickable { nav.push(Route.Feature("disputes", "detail", mapOf("disputeId" to entry.id.toString()))) }) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = stringResource(R.string.dispute_label) + " #" + entry.number,
                                    style = AzmnType.bodyStrong.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                                Text(
                                    text = returnReasonText(entry.reasonCode) + " - " +
                                        stringResource(
                                            if (entry.role.value == "CLAIMANT") R.string.you_opened_it else R.string.against_you,
                                        ),
                                    style = AzmnType.caption.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                )
                                Text(
                                    text = AzmnDate.date(entry.createdAt.toString()),
                                    style = AzmnType.caption.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                )
                            }
                            AzmnStatusChip(label = stringResource(disputeStatusText(entry.status)), tone = disputeStatusTone(entry.status))
                        }
                    }
                }
            }
        }
    }
}

/** One dispute: what it is about, whether the money is frozen, the conversation, and a reply box when the server allows it. */
@Composable
fun DisputeScreen(state: AppState, nav: AzmnNavigator, disputeId: String) {
    var current by remember { mutableStateOf<DisputeCase?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var actionFailure by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    // One key per reply: a reply carries evidence in a frozen-funds case, so a retry must not post it twice.
    val replyIntent = remember { MoneyIntent() }
    var reply by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()
    val id = java.util.UUID.fromString(disputeId)

    suspend fun load() {
        failure = null
        try {
            current = state.api.myDispute(id)
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(disputeId) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.dispute_label), help = stringResource(R.string.dispute_label_help))
        }
        val case = current
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            case == null -> AzmnLoading()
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
                            text = stringResource(R.string.dispute_label) + " #" + case.number,
                            style = AzmnType.section.toTextStyle(),
                            color = AzmnColors.textPrimary,
                        )
                        Text(
                            text = returnReasonText(case.reasonCode) + " - " + case.context.ref,
                            style = AzmnType.secondary.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                    }
                    AzmnStatusChip(label = stringResource(disputeStatusText(case.status)), tone = disputeStatusTone(case.status))
                }

                if (case.fundsFrozen) {
                    AzmnNotice(message = stringResource(R.string.dispute_freeze_note), tone = AzmnTone.Warning)
                }

                AzmnCard {
                    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                        Text(case.description, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                        if (case.claimedAmountPiastres != null) {
                            Row {
                                Text(
                                    text = stringResource(R.string.claimed_amount),
                                    style = AzmnType.body.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                    modifier = Modifier.weight(1f),
                                )
                                Text(
                                    text = AzmnMoney.egp(case.claimedAmountPiastres),
                                    style = AzmnType.bodyStrong.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                            }
                        }
                    }
                }

                val decision = case.decision
                if (decision != null) {
                    AzmnCard {
                        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                            Text(
                                text = stringResource(R.string.edmn_decision),
                                style = AzmnType.caption.toTextStyle(),
                                color = AzmnColors.textSecondary,
                            )
                            Text(
                                text = decisionText(decision.code) +
                                    (decision.amountPiastres?.let { " - " + AzmnMoney.egp(it) } ?: ""),
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                            )
                            decision.note?.let { note ->
                                Text(note, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary)
                            }
                        }
                    }
                }

                AzmnSectionHeader(title = stringResource(R.string.dispute_conversation))
                case.messages.forEach { message ->
                    AzmnCard {
                        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                            Text(
                                text = if (message.mine) stringResource(R.string.you) else stringResource(R.string.edmn_team),
                                style = AzmnType.caption.toTextStyle(),
                                color = AzmnColors.textSecondary,
                            )
                            Text(message.body, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                            Text(
                                text = AzmnDate.dateTime(message.createdAt.toString()),
                                style = AzmnType.caption.toTextStyle(),
                                color = AzmnColors.textSecondary,
                            )
                        }
                    }
                }

                if (actionFailure != null) {
                    AzmnNotice(message = stringResource(errorText(actionFailure)), tone = AzmnTone.Danger)
                }

                val allowed = case.allowedActions.map { it.value }.toSet()
                if ("REPLY" in allowed) {
                    AzmnField(
                        value = reply,
                        onValueChange = { reply = it },
                        label = stringResource(R.string.write_reply),
                        singleLine = false,
                    )
                    AzmnPrimaryButton(
                        label = stringResource(R.string.send),
                        loading = busy,
                        enabled = reply.trim().length >= 2,
                    ) {
                        scope.launch {
                            busy = true
                            actionFailure = null
                            try {
                                current = state.api.replyDispute(id, reply.trim(), replyIntent.key)
                                replyIntent.onSuccess()
                                reply = ""
                            } catch (refused: AuthFailure) {
                                replyIntent.onFailure(refused.code)
                                actionFailure = refused.code ?: "network"
                            } catch (_: Exception) {
                                replyIntent.onFailure("network")
                                actionFailure = "network"
                            } finally {
                                busy = false
                            }
                        }
                    }
                }
                if ("ADD_EVIDENCE" in allowed) {
                    AzmnNotice(message = stringResource(R.string.add_evidence_file), tone = AzmnTone.Info)
                }
            }
        }
    }
}

/** Opening a dispute against a store order: the reason, what happened, and what is being claimed back. */
@Composable
fun DisputeNewScreen(state: AppState, nav: AzmnNavigator, sellerOrderId: String) {
    var reason by remember { mutableStateOf<String?>(null) }
    var description by remember { mutableStateOf("") }
    var claimed by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    // One key for the opening: a dispute freezes funds, so a retry must land on the same case.
    val openIntent = remember { MoneyIntent() }
    var failure by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val orderId = java.util.UUID.fromString(sellerOrderId)

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.open_dispute), help = stringResource(R.string.open_dispute_help))
        }
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(AzmnSpacing.screen),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            AzmnNotice(message = stringResource(R.string.dispute_try_first), tone = AzmnTone.Info)
            AzmnSectionHeader(title = stringResource(R.string.dispute_reason_title))
            DisputeReasons.forEach { option ->
                val selected = reason == option
                AzmnCard(Modifier.clickable { reason = option }) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = returnReasonText(option),
                            style = AzmnType.body.toTextStyle(),
                            color = AzmnColors.textPrimary,
                            modifier = Modifier.weight(1f),
                        )
                        if (selected) {
                            Text(stringResource(R.string.confirm), style = AzmnType.caption.toTextStyle(), color = AzmnColors.primary)
                        }
                    }
                }
            }
            AzmnField(
                value = description,
                onValueChange = { description = it },
                label = stringResource(R.string.dispute_description_hint),
                singleLine = false,
                maxLength = 2000,
            )
            AzmnField(
                value = claimed,
                onValueChange = { claimed = azmnLatinDigits(it).filter { ch -> ch.isDigit() } },
                label = stringResource(R.string.dispute_claim_hint),
                keyboardType = KeyboardType.Number,
            )
            if (failure != null) {
                AzmnNotice(message = stringResource(errorText(failure)), tone = AzmnTone.Danger)
            }
            AzmnPrimaryButton(
                label = stringResource(R.string.open_dispute),
                loading = busy,
                enabled = reason != null && description.trim().length >= 10,
            ) {
                val picked = reason
                scope.launch {
                    if (picked == null) return@launch
                    busy = true
                    failure = null
                    try {
                        val opened = state.api.openDispute(
                            idempotencyKey = openIntent.key,
                            reasonCode = DisputesApi.ReasonCodeOpenDispute.entries.first { it.value == picked },
                            description = description.trim(),
                            sellerOrderId = orderId,
                            dealId = null,
                            claimedAmountPiastres = claimed.toIntOrNull()?.let { it * 100 },
                        )
                        openIntent.onSuccess()
                        nav.pop()
                        nav.push(Route.Feature("disputes", "detail", mapOf("disputeId" to opened.id.toString())))
                    } catch (refused: AuthFailure) {
                        openIntent.onFailure(refused.code)
                        failure = refused.code ?: "network"
                    } catch (_: Exception) {
                        openIntent.onFailure("network")
                        failure = "network"
                    } finally {
                        busy = false
                    }
                }
            }
        }
    }
}

/** The reasons the endpoint documents. The screen sends the word the server knows, never a translated label. */
private val DisputeReasons = listOf(
    "NOT_RECEIVED",
    "NOT_AS_DESCRIBED",
    "DAMAGED",
    "DEFECTIVE",
    "WRONG_ITEM",
    "COUNTERFEIT",
    "SELLER_UNRESPONSIVE",
    "OTHER",
)

internal fun disputeStatusText(status: String): Int = when (status.uppercase()) {
    "OPEN" -> R.string.dsp_open
    "AWAITING_INFO" -> R.string.dsp_awaiting_info
    "UNDER_REVIEW" -> R.string.dsp_under_review
    "RESOLVED" -> R.string.dsp_resolved
    "CLOSED" -> R.string.dsp_closed
    else -> R.string.error_unknown
}

internal fun disputeStatusTone(status: String): AzmnTone = when (status.uppercase()) {
    "RESOLVED" -> AzmnTone.Success
    "CLOSED" -> AzmnTone.Info
    "AWAITING_INFO" -> AzmnTone.Warning
    else -> AzmnTone.Info
}

/** What EDMN decided, in the buyer's words. The codes are the ones the dispute decision carries. */
@Composable
internal fun decisionText(code: String): String = when (code.uppercase()) {
    "FULL_REFUND" -> stringResource(R.string.dec_full_refund)
    "PARTIAL_REFUND" -> stringResource(R.string.dec_partial_refund)
    "REJECT_CLAIM" -> stringResource(R.string.dec_reject_claim)
    "RELEASE_TO_SELLER" -> stringResource(R.string.dec_release_to_seller)
    "RETURN_REQUIRED" -> stringResource(R.string.dec_return_required)
    "REPLACEMENT" -> stringResource(R.string.dec_replacement)
    else -> stringResource(R.string.error_unknown)
}
