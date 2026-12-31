package eg.edmn.azmn.customer

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnKeyValue
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.DisputeCase
import eg.edmn.azmn.core.network.api.models.ListMyDisputes200Response
import eg.edmn.azmn.core.network.api.models.ListMyReturns200Response
import eg.edmn.azmn.core.network.api.models.ReturnCase
import eg.edmn.azmn.core.network.api.models.RunStoreReturnStepRequest
import eg.edmn.azmn.core.network.api.models.SellerQaInbox
import eg.edmn.azmn.core.network.answerSellerQuestion
import eg.edmn.azmn.core.network.replyStoreDispute
import eg.edmn.azmn.core.network.runStoreReturnStep
import eg.edmn.azmn.core.network.sellerQaInbox
import eg.edmn.azmn.core.network.storeDispute
import eg.edmn.azmn.core.network.storeDisputes
import eg.edmn.azmn.core.network.storeReturn
import eg.edmn.azmn.core.network.storeReturns
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/** The customers' questions on the store's products, newest first, with the ones waiting for an answer marked. */
@Composable
fun SellerQuestionsScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var page by remember { mutableStateOf(1) }
    var inbox by remember { mutableStateOf<SellerQaInbox?>(null) }
    var items by remember { mutableStateOf(emptyList<eg.edmn.azmn.core.network.api.models.SellerQaInboxQuestionsInner>()) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    var busyId by remember { mutableStateOf<UUID?>(null) }
    var loading by remember { mutableStateOf(false) }

    suspend fun load(next: Int) {
        // PAGING-01: a second tap while the first page was in flight asked for the same page again, so the same
        // questions were appended twice.
        if (loading && next > 1) return
        loading = true
        failure = null
        try {
            val result = state.api.sellerQaInbox(next)
            inbox = result
            items = if (next == 1) result.questions else items + result.questions
            page = next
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
            ScreenTitle(stringResource(R.string.seller_qa_title), help = stringResource(R.string.seller_qa_title_help))
        }
        val current = inbox
        when {
            // FIX-LOADMORE-01: a failed "load more" used to replace the questions already on screen with a full-screen
            // error, so the seller lost their place and the answer they were typing. The list stays and the reason shows
            // above it; the full-screen state is only for a first load that never arrived.
            failure != null && current == null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load(1) } },
            )
            current == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                failure?.let { AzmnNotice(message = stringResource(errorText(it)), tone = AzmnTone.Warning) }
                if (current.pendingCount > 0) {
                    AzmnNotice(
                        message = stringResource(R.string.seller_qa_pending, current.pendingCount),
                        tone = AzmnTone.Warning,
                    )
                }
                current.avgFirstResponseMinutes?.let {
                    Text(
                        stringResource(R.string.seller_qa_avg_response, it.toString()),
                        style = AzmnType.caption.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                }
                if (items.isEmpty()) {
                    Text(
                        stringResource(R.string.seller_qa_empty),
                        style = AzmnType.body.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                }
                items.forEach { question ->
                    AzmnCard {
                        Text(
                            question.productTitle,
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        Text(
                            question.questionText,
                            style = AzmnType.bodyStrong.toTextStyle(),
                            color = AzmnColors.textPrimary,
                        )
                        Text(
                            AzmnDate.dateTime(question.createdAt.toString()) + " - " + question.askerFirstName,
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        question.answers.forEach { answer ->
                            Text(
                                answer.answerText,
                                style = AzmnType.body.toTextStyle(),
                                color = AzmnColors.textPrimary,
                            )
                        }
                        if (!question.answered) {
                            var text by remember(question.id) { mutableStateOf("") }
                            // One key per answer: a retry after a lost response must not publish the same answer twice.
                            val answerIntent = remember(question.id) { MoneyIntent() }
                            AzmnField(
                                value = text,
                                onValueChange = { text = it },
                                label = stringResource(R.string.qa_answer_hint),
                                singleLine = false,
                            )
                            Spacer(Modifier.height(AzmnSpacing.xs))
                            AzmnPrimaryButton(
                                label = stringResource(R.string.qa_answer),
                                modifier = Modifier.fillMaxWidth(),
                                loading = busyId == question.id,
                                enabled = busyId == null && text.trim().length >= 2,
                                onClick = {
                                    busyId = question.id
                                    notice = null
                                    scope.launch {
                                        try {
                                            state.api.answerSellerQuestion(question.id, text.trim(), answerIntent.key)
                                            answerIntent.onSuccess()
                                            notice = R.string.qa_answer_published
                                            load(1)
                                        } catch (refused: AuthFailure) {
                                            answerIntent.onFailure(refused.code)
                                            notice = errorText(refused.code)
                                        } catch (_: Exception) {
                                            answerIntent.onFailure("network")
                                            notice = R.string.error_network
                                        } finally {
                                            busyId = null
                                        }
                                    }
                                },
                            )
                        } else {
                            AzmnStatusChip(label = stringResource(R.string.qa_answer_published), tone = AzmnTone.Success)
                        }
                    }
                }
                if (items.size < current.total) {
                    AzmnPrimaryButton(
                        label = stringResource(R.string.load_more),
                        modifier = Modifier.fillMaxWidth(),
                        onClick = { scope.launch { load(page + 1) } },
                    )
                }
            }
        }
    }
}

/** The store's returns: the list, and one return with the steps the server allows on it. */
@Composable
fun StoreReturnsScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var cases by remember { mutableStateOf<ListMyReturns200Response?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        failure = null
        try {
            cases = state.api.storeReturns()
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
            ScreenTitle(stringResource(R.string.store_return_requests), help = stringResource(R.string.store_return_requests_help))
        }
        val current = cases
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
                current.items.forEach { item ->
                    AzmnCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                item.number,
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                                modifier = Modifier.weight(1f),
                            )
                            AzmnStatusChip(label = storeReturnStatusLabel(item.status)?.let { stringResource(it) } ?: item.status, tone = storeReturnStatusTone(item.status))
                        }
                        Text(item.reason, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                        AzmnPrimaryButton(
                            label = stringResource(R.string.order_details),
                            modifier = Modifier.fillMaxWidth(),
                            onClick = {
                                nav.push(Route.Feature("seller", "return", mapOf("returnId" to item.id.toString())))
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun StoreReturnScreen(state: AppState, nav: AzmnNavigator, returnId: String) {
    val scope = rememberCoroutineScope()
    val id = remember(returnId) { runCatching { UUID.fromString(returnId) }.getOrNull() }
    var case by remember { mutableStateOf<ReturnCase?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    var busy by remember { mutableStateOf(false) }
    var askingRejectReason by remember { mutableStateOf(false) }
    var rejectReason by remember { mutableStateOf("") }

    suspend fun load() {
        if (id == null) {
            failure = "not_found"
            return
        }
        failure = null
        try {
            case = state.api.storeReturn(id)
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(returnId) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.store_return_requests), help = stringResource(R.string.store_return_requests_help))
        }
        val current = case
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
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                AzmnCard {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            current.number,
                            style = AzmnType.cardTitle.toTextStyle(),
                            color = AzmnColors.textPrimary,
                            modifier = Modifier.weight(1f),
                        )
                        AzmnStatusChip(label = storeReturnStatusLabel(current.status)?.let { stringResource(it) } ?: current.status, tone = storeReturnStatusTone(current.status))
                    }
                    AzmnKeyValue(stringResource(R.string.order_details), current.orderLabel)
                    AzmnKeyValue(stringResource(R.string.note_label), current.reason)
                    current.refundAmountPiastres?.let {
                        AzmnKeyValue(stringResource(R.string.refunds_total), AzmnMoney.egp(it))
                    }
                    Text(current.description, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                }
                AzmnSectionHeader(stringResource(R.string.returned_items))
                AzmnCard {
                    current.items.forEach { line ->
                        AzmnKeyValue(line.title, line.quantity.toString())
                    }
                }
                AzmnNotice(message = stringResource(R.string.accept_refund_note), tone = AzmnTone.Info)
                current.allowedActions.forEach { action ->
                    val step = RunStoreReturnStepRequest.Step.entries.firstOrNull { it.value == action } ?: return@forEach
                    // One key per step: a retry after a lost response must not run the same step twice.
                    val stepIntent = remember(action) { MoneyIntent() }
                    val run: (String?) -> Unit = { reason ->
                        if (id != null) {
                            busy = true
                            notice = null
                            scope.launch {
                                try {
                                    case = state.api.runStoreReturnStep(
                                        id,
                                        RunStoreReturnStepRequest(step = step, reason = reason),
                                        stepIntent.key,
                                    )
                                    stepIntent.onSuccess()
                                } catch (cancelled: CancellationException) {
                                    throw cancelled
                                } catch (refused: AuthFailure) {
                                    stepIntent.onFailure(refused.code)
                                    notice = errorText(refused.code)
                                } catch (_: Exception) {
                                    stepIntent.onFailure("network")
                                    notice = R.string.error_network
                                } finally {
                                    busy = false
                                }
                            }
                        }
                    }
                    AzmnPrimaryButton(
                        label = stepWord(step),
                        modifier = Modifier.fillMaxWidth(),
                        loading = busy,
                        enabled = !busy,
                        onClick = {
                            // The server refuses a rejection without a reason the buyer reads (`requireReason`), so a
                            // reject asks for it first, as Flutter's prompt does.
                            if (step == RunStoreReturnStepRequest.Step.REJECT) askingRejectReason = true else run(null)
                        },
                    )
                    if (step == RunStoreReturnStepRequest.Step.REJECT && askingRejectReason) {
                        AlertDialog(
                            onDismissRequest = { askingRejectReason = false },
                            title = { Text(stringResource(R.string.reject_reason_hint)) },
                            text = {
                                AzmnField(
                                    value = rejectReason,
                                    onValueChange = { rejectReason = it },
                                    label = stringResource(R.string.reject_reason_hint),
                                    singleLine = false,
                                )
                            },
                            confirmButton = {
                                TextButton(
                                    enabled = rejectReason.isNotBlank(),
                                    onClick = {
                                        askingRejectReason = false
                                        run(rejectReason.trim())
                                    },
                                ) { Text(stringResource(R.string.confirm)) }
                            },
                            dismissButton = {
                                TextButton(onClick = { askingRejectReason = false }) { Text(stringResource(R.string.cancel)) }
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun stepWord(step: RunStoreReturnStepRequest.Step): String = when (step) {
    RunStoreReturnStepRequest.Step.APPROVE -> stringResource(R.string.accept_return_refund)
    RunStoreReturnStepRequest.Step.REJECT -> stringResource(R.string.seller_rejected)
    RunStoreReturnStepRequest.Step.MARK_RECEIVED -> stringResource(R.string.mark_return_received)
    RunStoreReturnStepRequest.Step.START_INSPECTION -> stringResource(R.string.condition_notes)
    RunStoreReturnStepRequest.Step.ACCEPT -> stringResource(R.string.confirm)
}

/** The store's disputes: the list, one case with its messages, and a reply. */
@Composable
fun StoreDisputesScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var cases by remember { mutableStateOf<ListMyDisputes200Response?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        failure = null
        try {
            cases = state.api.storeDisputes()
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
            ScreenTitle(stringResource(R.string.store_disputes), help = stringResource(R.string.store_disputes_help))
        }
        val current = cases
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
                current.items.forEach { item ->
                    AzmnCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                item.number,
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                                modifier = Modifier.weight(1f),
                            )
                            AzmnStatusChip(label = storeDisputeStatusLabel(item.status)?.let { stringResource(it) } ?: item.status, tone = storeDisputeStatusTone(item.status))
                        }
                        Text(item.reasonCode, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                        AzmnPrimaryButton(
                            label = stringResource(R.string.order_details),
                            modifier = Modifier.fillMaxWidth(),
                            onClick = {
                                nav.push(Route.Feature("seller", "dispute", mapOf("disputeId" to item.id.toString())))
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun StoreDisputeScreen(state: AppState, nav: AzmnNavigator, disputeId: String) {
    val scope = rememberCoroutineScope()
    val id = remember(disputeId) { runCatching { UUID.fromString(disputeId) }.getOrNull() }
    var case by remember { mutableStateOf<DisputeCase?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    var busy by remember { mutableStateOf(false) }
    var reply by remember { mutableStateOf("") }
    // One key per reply: a retry after a lost response must not post the same reply twice.
    val replyIntent = remember { MoneyIntent() }

    suspend fun load() {
        if (id == null) {
            failure = "not_found"
            return
        }
        failure = null
        try {
            case = state.api.storeDispute(id)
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
            ScreenTitle(stringResource(R.string.store_disputes), help = stringResource(R.string.store_disputes_help))
        }
        val current = case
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
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                AzmnCard {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            current.number,
                            style = AzmnType.cardTitle.toTextStyle(),
                            color = AzmnColors.textPrimary,
                            modifier = Modifier.weight(1f),
                        )
                        AzmnStatusChip(label = storeDisputeStatusLabel(current.status)?.let { stringResource(it) } ?: current.status, tone = storeDisputeStatusTone(current.status))
                    }
                    AzmnKeyValue(stringResource(R.string.note_label), current.reasonCode)
                    Text(current.description, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                }
                current.messages.forEach { message ->
                    AzmnCard {
                        Text(
                            message.body,
                            style = AzmnType.body.toTextStyle(),
                            color = AzmnColors.textPrimary,
                        )
                    }
                }
                AzmnField(
                    value = reply,
                    onValueChange = { reply = it },
                    label = stringResource(R.string.write_reply),
                    singleLine = false,
                )
                AzmnPrimaryButton(
                    label = stringResource(R.string.send),
                    modifier = Modifier.fillMaxWidth(),
                    loading = busy,
                    enabled = !busy && reply.trim().length >= 2,
                    onClick = {
                        if (id != null) {
                            busy = true
                            notice = null
                            scope.launch {
                                try {
                                    case = state.api.replyStoreDispute(id, reply.trim(), replyIntent.key)
                                    replyIntent.onSuccess()
                                    reply = ""
                                } catch (refused: AuthFailure) {
                                    replyIntent.onFailure(refused.code)
                                    notice = errorText(refused.code)
                                } catch (_: Exception) {
                                    replyIntent.onFailure("network")
                                    notice = R.string.error_network
                                } finally {
                                    busy = false
                                }
                            }
                        }
                    },
                )
            }
        }
    }
}
