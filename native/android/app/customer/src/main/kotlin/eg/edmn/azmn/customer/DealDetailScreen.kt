package eg.edmn.azmn.customer

import androidx.annotation.StringRes
import androidx.compose.foundation.background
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
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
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
import eg.edmn.azmn.core.design.AzmnTestMoneyNotice
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.CancelDealRequest
import eg.edmn.azmn.core.network.api.models.GetDealDeliveryCode200Response
import eg.edmn.azmn.core.network.api.models.ProtectedDeal
import eg.edmn.azmn.core.network.api.models.RespondDealOfferRequest
import eg.edmn.azmn.core.network.api.models.StartDealPaymentRequest
import eg.edmn.azmn.core.network.api.models.RespondDealChangeRequestRequest
import eg.edmn.azmn.core.network.cancelDeal
import eg.edmn.azmn.core.network.confirmDealReceipt
import eg.edmn.azmn.core.network.dealDeliveryCode
import eg.edmn.azmn.core.network.declineDealInvitation
import eg.edmn.azmn.core.network.getDeal
import eg.edmn.azmn.core.network.inviteDealSeller
import eg.edmn.azmn.core.network.markDealShipped
import eg.edmn.azmn.core.network.refreshDealInvitation
import eg.edmn.azmn.core.network.regenerateDealDeliveryCode
import eg.edmn.azmn.core.network.reportDeal
import eg.edmn.azmn.core.network.respondDealChangeRequest
import eg.edmn.azmn.core.network.respondDealOffer
import eg.edmn.azmn.core.network.reportDealNotReceived
import eg.edmn.azmn.core.network.revokeDealInvitation
import eg.edmn.azmn.core.network.startDealPayment
import eg.edmn.azmn.core.network.verifyDealDeliveryCode
import eg.edmn.azmn.core.session.AuthFailure
import java.io.File
import java.time.Duration
import java.time.OffsetDateTime
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * The deal page: what it costs, where it stands, and only the actions the server says are allowed right now.
 *
 * The timeline is read from the status, so a step is never drawn as done because the app assumed it. The delivery code
 * is fetched from the server when the sheet opens and never cached: expiry and attempts change on the server.
 */
@Composable
fun DealDetailScreen(state: AppState, nav: AzmnNavigator, dealId: String) {
    val scope = rememberCoroutineScope()
    val id = remember(dealId) { runCatching { UUID.fromString(dealId) }.getOrNull() }
    var deal by remember { mutableStateOf<ProtectedDeal?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    // One key per money action: a retry after a lost response must carry the same key, or the deal pays twice.
    val paymentIntent = remember { MoneyIntent() }
    val receiptIntent = remember { MoneyIntent() }
    val cancelIntent = remember { MoneyIntent() }
    // One key per action below: a retry after a lost response must not send the same action twice.
    val revokeInviteIntent = remember { MoneyIntent() }
    val declineIntent = remember { MoneyIntent() }
    val shipIntent = remember { MoneyIntent() }
    val newCodeIntent = remember { MoneyIntent() }
    val notReceivedIntent = remember { MoneyIntent() }
    val acceptIntent = remember { MoneyIntent() }
    val rejectIntent = remember { MoneyIntent() }
    val acceptChangeIntent = remember { MoneyIntent() }
    val rejectChangeIntent = remember { MoneyIntent() }
    var inviteLink by remember { mutableStateOf<String?>(null) }
    var prompt by remember { mutableStateOf<Prompt?>(null) }
    var confirm by remember { mutableStateOf<Prompt?>(null) }
    var codeSheet by remember { mutableStateOf<GetDealDeliveryCode200Response?>(null) }
    // SAFE-DEALS: the declaration sheet, the report sheet and their own intents.
    var declaring by remember { mutableStateOf(false) }
    var deliverNote by remember { mutableStateOf("") }
    var proofs by remember { mutableStateOf<List<File>>(emptyList()) }
    var reporting by remember { mutableStateOf(false) }
    var reportReason by remember { mutableStateOf<String?>(null) }
    var reportNote by remember { mutableStateOf("") }
    val reportIntent = remember { MoneyIntent() }
    val context = LocalContext.current
    // The declaration's evidence: a photo from the gallery (already bounded to 1600px JPEG by the shared pipeline) or a
    // file, copied into the cache as the multipart call needs a File.
    fun addProof(name: String, bytes: ByteArray) {
        val file = File(context.cacheDir, "proof-" + UUID.randomUUID().toString() + "-" + name).apply { writeBytes(bytes) }
        proofs = proofs + file
    }
    val pickProof = rememberPhotoPicker { picked -> addProof(picked.name, picked.bytes) }
    val pickProofFile = rememberFilePicker(allowPdf = false) { picked -> addProof(picked.name, picked.bytes) }

    suspend fun load() {
        failure = null
        if (id == null) {
            failure = "not_found"
            return
        }
        try {
            deal = state.api.getDeal(id)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(dealId) { load() }

    /**
     * Runs one action, then re-reads the deal: the server decides what the next state is, never the app.
     *
     * A money action passes the intent it holds, so a retry after a lost response carries the same key and the server can
     * replay instead of paying twice. The key is renewed only when the action is done or the server says the intent is dead.
     */
    fun act(intent: MoneyIntent? = null, block: suspend () -> Unit) {
        scope.launch {
            busy = true
            failure = null
            try {
                block()
                intent?.onSuccess()
                load()
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (refused: AuthFailure) {
                intent?.onFailure(refused.code)
                failure = refused.code ?: "network"
            } catch (_: Exception) {
                intent?.onFailure("network")
                failure = "network"
            } finally {
                busy = false
            }
        }
    }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.protected_deal), help = stringResource(R.string.protected_deal_help))
        }
        val current = deal
        when {
            current == null && failure == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            current == null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            else -> {
                val actions = current.allowedActions.toSet()
                val role = current.role.value
                // SAFE-DEALS: SERVICE/ADVANCE deliver by declaration, PRODUCT by the verified hand-over code.
                val isService = current.dealType.value != "PRODUCT"
                LazyColumn(
                    Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(AzmnSpacing.screen),
                    verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                ) {
                    item {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(current.title, style = AzmnType.section.toTextStyle(), color = AzmnColors.textPrimary)
                                Text(
                                    text = current.ref + " - " + stringResource(if (role == "BUYER") R.string.deal_role_buyer else R.string.deal_role_seller),
                                    style = AzmnType.caption.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                )
                            }
                            AzmnStatusChip(label = stringResource(dealStatusText(current.status, role)), tone = dealStatusTone(current.status))
                        }
                    }
                    if (current.financialHold) {
                        item { AzmnNotice(message = stringResource(R.string.deal_on_hold), tone = AzmnTone.Warning) }
                    }
                    // SAFE-DEALS: the buyer's response window — a countdown while it runs, the closed message once it has.
                    current.buyerResponseDueAt?.let { due ->
                        item {
                            if (responseWindowClosed(current.status, due)) {
                                AzmnNotice(message = stringResource(R.string.deal_window_expired), tone = AzmnTone.Warning)
                            } else {
                                AzmnNotice(message = responseCountdown(due), tone = AzmnTone.Info)
                            }
                        }
                    }
                    inviteLink?.let { link ->
                        item {
                            AzmnCard {
                                Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                                    Text(stringResource(R.string.invite_link_ready), style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
                                    Text(link, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.primary)
                                }
                            }
                        }
                    }
                    item { MoneyCard(current, role) }
                    if (current.payment?.isTest != true) {
                        item { AzmnTestMoneyNotice(stringResource(R.string.test_payment_notice)) }
                    }
                    item { TimelineCard(current) }
                    if (current.terms.history.isNotEmpty()) {
                        item {
                            Column {
                                AzmnSectionHeader(title = stringResource(R.string.deal_terms_history))
                                current.terms.history.forEach { version ->
                                    Text(
                                        text = "v" + version.version + " - " + stringResource(
                                            if (version.proposedBy == "SELLER") R.string.deal_party_seller else R.string.deal_party_buyer,
                                        ),
                                        style = AzmnType.bodyStrong.toTextStyle(),
                                        color = AzmnColors.textPrimary,
                                    )
                                    Text(
                                        text = stringResource(termsStatusText(version.status)) + (version.message?.let { " - $it" } ?: ""),
                                        style = AzmnType.caption.toTextStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                }
                            }
                        }
                    }
                    if (actions.contains("INVITE_SELLER")) {
                        item {
                            AzmnPrimaryButton(label = stringResource(R.string.invite_seller), loading = busy) {
                                act {
                                    inviteLink = state.api.inviteDealSeller(current.id, eg.edmn.azmn.core.network.api.models.InviteDealSellerRequest(acceptTerms = eg.edmn.azmn.core.network.api.models.InviteDealSellerRequest.AcceptTerms.`true`)).link
                                }
                            }
                        }
                    }
                    if (actions.contains("REFRESH_INVITATION")) {
                        item {
                            AzmnSecondaryButton(label = stringResource(R.string.new_invite_link), modifier = Modifier.fillMaxWidth()) {
                                act { inviteLink = state.api.refreshDealInvitation(current.id).link }
                            }
                        }
                    }
                    if (actions.contains("REVOKE_INVITATION")) {
                        item {
                            AzmnSecondaryButton(label = stringResource(R.string.revoke_invite), modifier = Modifier.fillMaxWidth()) {
                                act(revokeInviteIntent) {
                                    state.api.revokeDealInvitation(current.id, revokeInviteIntent.key)
                                }
                            }
                        }
                    }
                    if (actions.contains("SUBMIT_OFFER")) {
                        item {
                            AzmnPrimaryButton(label = stringResource(R.string.make_offer), loading = false) {
                                nav.push(Route.Feature("deals", "offer", mapOf("dealId" to current.id.toString())))
                            }
                        }
                    }
                    val version = current.terms.currentVersion
                    if (actions.contains("RESPOND_TO_OFFER") && version != null) {
                        item {
                            AzmnPrimaryButton(label = stringResource(R.string.accept_offer), loading = busy) {
                                confirm = Prompt.Confirm(
                                    title = R.string.accept_offer,
                                    body = R.string.accept_offer_confirm,
                                    run = {
                                        act(acceptIntent) {
                                            state.api.respondDealOffer(
                                                current.id,
                                                version,
                                                RespondDealOfferRequest.Decision.ACCEPT,
                                                acceptIntent.key,
                                            )
                                        }
                                    },
                                )
                            }
                        }
                        item {
                            AzmnSecondaryButton(label = stringResource(R.string.reject_offer), modifier = Modifier.fillMaxWidth()) {
                                confirm = Prompt.Confirm(
                                    title = R.string.reject_offer,
                                    body = R.string.reject_offer_confirm,
                                    run = {
                                        act(rejectIntent) {
                                            state.api.respondDealOffer(
                                                current.id,
                                                version,
                                                RespondDealOfferRequest.Decision.REJECT,
                                                rejectIntent.key,
                                            )
                                        }
                                    },
                                )
                            }
                        }
                    }
                    if (actions.contains("RESPOND_TO_CHANGE_REQUEST") && version != null) {
                        current.terms.latestMessage?.takeIf { it.isNotBlank() }?.let { message ->
                            item {
                                AzmnNotice(
                                    message = message,
                                    tone = AzmnTone.Warning,
                                    title = stringResource(R.string.deal_change_requested),
                                )
                            }
                        }
                        item {
                            AzmnPrimaryButton(label = stringResource(R.string.accept_change), loading = busy) {
                                act(acceptChangeIntent) {
                                    state.api.respondDealChangeRequest(
                                        current.id,
                                        version,
                                        RespondDealChangeRequestRequest.Decision.ACCEPT,
                                        acceptChangeIntent.key,
                                    )
                                }
                            }
                        }
                        item {
                            AzmnSecondaryButton(
                                label = stringResource(R.string.reject_change),
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                act(rejectChangeIntent) {
                                    state.api.respondDealChangeRequest(
                                        current.id,
                                        version,
                                        RespondDealChangeRequestRequest.Decision.REJECT,
                                        rejectChangeIntent.key,
                                    )
                                }
                            }
                        }
                    }
                    if (actions.contains("START_PAYMENT")) {
                        item {
                            AzmnPrimaryButton(label = stringResource(R.string.pay_now), loading = busy) {
                                // Flutter opens the payment right away (`deals_screens.dart:549-553`): that screen holds the
                                // InstaPay details and the receipt upload. The id used to be dropped, leaving no way there.
                                act(paymentIntent) {
                                    val started = state.api.startDealPayment(
                                        current.id,
                                        StartDealPaymentRequest(method = StartDealPaymentRequest.Method.INSTAPAY),
                                        paymentIntent.key,
                                    )
                                    nav.push(
                                        Route.Feature("payments", "payment", mapOf("paymentId" to started.paymentId.toString())),
                                    )
                                }
                            }
                        }
                    }
                    val existingPayment = current.payment
                    if (existingPayment != null && !actions.contains("START_PAYMENT")) {
                        item {
                            AzmnSecondaryButton(label = stringResource(R.string.payment_title), modifier = Modifier.fillMaxWidth()) {
                                nav.push(
                                    Route.Feature("payments", "payment", mapOf("paymentId" to existingPayment.id.toString())),
                                )
                            }
                        }
                    }
                    if (actions.contains("VIEW_DELIVERY_CODE")) {
                        item {
                            AzmnPrimaryButton(label = stringResource(R.string.show_delivery_code), loading = busy) {
                                scope.launch {
                                    try {
                                        codeSheet = state.api.dealDeliveryCode(current.id)
                                    } catch (refused: AuthFailure) {
                                        failure = refused.code ?: "network"
                                    } catch (_: Exception) {
                                        failure = "network"
                                    }
                                }
                            }
                        }
                    }
                    if (actions.contains("CONFIRM_RECEIPT")) {
                        item {
                            AzmnPrimaryButton(label = stringResource(R.string.confirm_receipt), loading = busy) {
                                confirm = Prompt.Confirm(
                                    title = R.string.confirm_receipt,
                                    body = R.string.deal_confirm_receipt_confirm,
                                    run = { act(receiptIntent) { state.api.confirmDealReceipt(current.id, receiptIntent.key) } },
                                )
                            }
                        }
                    }
                    if (actions.contains("REGENERATE_DELIVERY_CODE")) {
                        item {
                            AzmnSecondaryButton(label = stringResource(R.string.new_delivery_code), modifier = Modifier.fillMaxWidth()) {
                                act(newCodeIntent) {
                                    state.api.regenerateDealDeliveryCode(current.id, newCodeIntent.key)
                                }
                            }
                        }
                    }
                    if (actions.contains("VERIFY_DELIVERY_CODE")) {
                        item {
                            AzmnPrimaryButton(label = stringResource(R.string.enter_delivery_code), loading = busy) {
                                prompt = Prompt.Text(
                                    title = R.string.enter_delivery_code,
                                    hint = R.string.delivery_code,
                                    run = { value -> act { state.api.verifyDealDeliveryCode(current.id, value) } },
                                )
                            }
                        }
                    }
                    if (actions.contains("MARK_SHIPPED")) {
                        item {
                            if (isService) {
                                // «سلّمت»: a written, evidenced declaration. An ADVANCE deal cannot be declared before the
                                // agreed hand-over moment, which the server refuses too, so the button says why and waits.
                                val lockedUntil = current.handoverAt?.takeIf {
                                    current.dealType.value == "ADVANCE" && it.isAfter(OffsetDateTime.now())
                                }
                                if (lockedUntil != null) {
                                    AzmnNotice(
                                        message = stringResource(
                                            R.string.deal_advance_locked_at,
                                            AzmnDate.date(lockedUntil.toString()),
                                        ),
                                        tone = AzmnTone.Warning,
                                    )
                                }
                                AzmnPrimaryButton(
                                    label = stringResource(R.string.deal_declare_delivery),
                                    loading = busy,
                                    enabled = lockedUntil == null,
                                ) { declaring = true }
                            } else {
                                AzmnPrimaryButton(label = stringResource(R.string.mark_shipped_deal), loading = busy) {
                                    prompt = Prompt.Text(
                                        title = R.string.mark_shipped_deal,
                                        hint = R.string.ship_note_hint,
                                        run = { value ->
                                            act(shipIntent) {
                                                state.api.markDealShipped(current.id, value, null, shipIntent.key)
                                            }
                                        },
                                    )
                                }
                            }
                        }
                    }
                    if (actions.contains("REPORT_NOT_RECEIVED")) {
                        item {
                            // «ما استلمتش»: the escalation the server allows straight from ACTIVE once the agreed moment
                            // plus the grace has passed and the provider never declared anything.
                            val escalating = isService && current.status == "ACTIVE"
                            if (escalating) {
                                AzmnPrimaryButton(label = stringResource(R.string.deal_not_received), loading = busy) {
                                    prompt = Prompt.Text(
                                        title = R.string.deal_not_received,
                                        hint = R.string.problem_description_hint,
                                        run = { value ->
                                            act(notReceivedIntent) {
                                                state.api.reportDealNotReceived(current.id, value, notReceivedIntent.key)
                                            }
                                        },
                                    )
                                }
                            } else {
                                AzmnSecondaryButton(label = stringResource(R.string.problem_not_received), modifier = Modifier.fillMaxWidth()) {
                                    prompt = Prompt.Text(
                                        title = R.string.problem_not_received,
                                        hint = R.string.problem_description_hint,
                                        run = { value ->
                                            act(notReceivedIntent) {
                                                state.api.reportDealNotReceived(current.id, value, notReceivedIntent.key)
                                            }
                                        },
                                    )
                                }
                            }
                        }
                    }
                    // SAFE-DEALS: the report with its five reasons, open to either side until the deal closes.
                    if (current.status != "DRAFT" && current.status != "CANCELLED") {
                        item {
                            AzmnSecondaryButton(label = stringResource(R.string.deal_report), modifier = Modifier.fillMaxWidth()) {
                                reportReason = null
                                reportNote = ""
                                reporting = true
                            }
                        }
                    }
                    if (actions.contains("REJECT_INVITATION")) {
                        item {
                            AzmnSecondaryButton(label = stringResource(R.string.decline_deal), modifier = Modifier.fillMaxWidth()) {
                                prompt = Prompt.Text(
                                    title = R.string.decline_deal,
                                    hint = R.string.cancellation_reason_hint,
                                    run = { value ->
                                        act(declineIntent) {
                                            state.api.declineDealInvitation(
                                                current.id,
                                                CancelDealRequest(reason = value),
                                                declineIntent.key,
                                            )
                                        }
                                    },
                                )
                            }
                        }
                    }
                    if (actions.contains("CANCEL")) {
                        item {
                            AzmnSecondaryButton(label = stringResource(R.string.cancel_deal), modifier = Modifier.fillMaxWidth()) {
                                prompt = Prompt.Text(
                                    title = R.string.cancel_deal,
                                    hint = R.string.cancellation_reason_hint,
                                    run = { value -> act(cancelIntent) { state.api.cancelDeal(current.id, value, cancelIntent.key) } },
                                )
                            }
                        }
                    }
                    if (failure != null) {
                        item {
                            Text(stringResource(errorText(failure)), style = AzmnType.secondary.toTextStyle(), color = AzmnColors.error)
                        }
                    }
                    item { AzmnNotice(message = stringResource(R.string.deal_no_release_note), tone = AzmnTone.Info) }
                    item { Spacer(Modifier.height(AzmnSpacing.xl)) }
                }
            }
        }
    }

    prompt?.let { current ->
        if (current is Prompt.Text) {
            TextPrompt(current, onDismiss = { prompt = null }) { value ->
                prompt = null
                current.run(value)
            }
        }
    }
    confirm?.let { current ->
        if (current is Prompt.Confirm) {
            AlertDialog(
                onDismissRequest = { confirm = null },
                title = { Text(stringResource(current.title)) },
                text = { Text(stringResource(current.body)) },
                confirmButton = {
                    TextButton(onClick = {
                        confirm = null
                        current.run()
                    }) { Text(stringResource(R.string.confirm)) }
                },
                dismissButton = {
                    TextButton(onClick = { confirm = null }) { Text(stringResource(R.string.cancel)) }
                },
            )
        }
    }
    val live = deal
    if (declaring && live != null) {
        DeclareDeliveryDialog(
            deal = live,
            note = deliverNote,
            onNoteChange = { deliverNote = it },
            proofs = proofs,
            onPickPhoto = { pickProof.gallery() },
            onPickFile = { pickProofFile() },
            onClear = { proofs = emptyList() },
            sending = busy,
            onDismiss = { declaring = false },
            onConfirm = {
                val note = deliverNote
                val files = proofs
                act(shipIntent) {
                    state.api.markDealShipped(live.id, note.trim(), files, shipIntent.key)
                    declaring = false
                    deliverNote = ""
                    proofs = emptyList()
                }
            },
        )
    }
    if (reporting) {
        val live = deal
        ReportDealDialog(
            reason = reportReason,
            onReason = { reportReason = it },
            note = reportNote,
            onNoteChange = { reportNote = it },
            sending = busy,
            onDismiss = { reporting = false },
            onConfirm = {
                val reason = reportReason
                val note = reportNote.trim()
                if (live != null && reason != null) {
                    act(reportIntent) {
                        state.api.reportDeal(live.id, reason, note.ifEmpty { null }, reportIntent.key)
                        reporting = false
                    }
                }
            },
        )
    }
    codeSheet?.let { code ->
        AlertDialog(
            onDismissRequest = { codeSheet = null },
            title = { Text(stringResource(R.string.delivery_code)) },
            text = {
                Column {
                    val codeText = code.code
                    if (code.available && codeText != null) {
                        Text(codeText, style = AzmnType.balance.toTextStyle(), color = AzmnColors.textPrimary)
                    } else {
                        Text(stringResource(R.string.no_active_code), style = AzmnType.body.toTextStyle(), color = AzmnColors.textSecondary)
                    }
                    if (code.expiresAt != null) {
                        Text(
                            text = stringResource(
                                R.string.code_expires,
                                AzmnDate.dateTime(code.expiresAt.toString()),
                                code.attemptsLeft ?: 0,
                            ),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { codeSheet = null }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
}

/** The one dialog the page can open: a sentence for the server, or a yes/no. */
internal sealed interface Prompt {
    data class Text(@StringRes val title: Int, @StringRes val hint: Int, val run: (String) -> Unit) : Prompt
    data class Confirm(@StringRes val title: Int, @StringRes val body: Int, val run: () -> Unit) : Prompt
}

@Composable
private fun TextPrompt(prompt: Prompt.Text, onDismiss: () -> Unit, onConfirm: (String) -> Unit) {
    var value by remember(prompt.title) { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(prompt.title)) },
        text = {
            AzmnField(value = value, onValueChange = { value = it }, label = stringResource(prompt.hint), singleLine = false)
        },
        confirmButton = {
            TextButton(onClick = { onConfirm(value.trim()) }, enabled = value.trim().length >= 3) {
                Text(stringResource(R.string.confirm))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) }
        },
    )
}

/**
 * The provider's declaration: a note and at least one proof, which is what the server demands for SERVICE/ADVANCE. The
 * submit button stays dead until both are there, and the call carries one intent so a retry is the same declaration.
 */
@Composable
private fun DeclareDeliveryDialog(
    deal: ProtectedDeal,
    note: String,
    onNoteChange: (String) -> Unit,
    proofs: List<File>,
    onPickPhoto: () -> Unit,
    onPickFile: () -> Unit,
    onClear: () -> Unit,
    sending: Boolean,
    onDismiss: () -> Unit,
    onConfirm: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.deal_declare_delivery_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                Text(
                    stringResource(R.string.deal_declare_delivery_body),
                    style = AzmnType.secondary.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
                AzmnField(
                    value = note,
                    onValueChange = onNoteChange,
                    label = stringResource(R.string.deal_deliver_note_hint),
                    enabled = !sending,
                    maxLength = 1000,
                )
                Text(
                    text = proofs.size.toString() + " · " + stringResource(R.string.deal_proofs_added),
                    style = AzmnType.secondary.toTextStyle(),
                    color = if (proofs.isEmpty()) AzmnColors.textSecondary else AzmnColors.textPrimary,
                )
                // Five is the server's cap on one declaration.
                if (proofs.size < 5) {
                    Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        TextButton(onClick = onPickPhoto, enabled = !sending) { Text(stringResource(R.string.deal_add_proof)) }
                        TextButton(onClick = onPickFile, enabled = !sending) { Text(stringResource(R.string.add_evidence_file)) }
                    }
                }
                if (proofs.isNotEmpty()) {
                    TextButton(onClick = onClear, enabled = !sending) { Text(stringResource(R.string.deal_clear_proofs)) }
                }
                Text(
                    text = deal.ref,
                    style = AzmnType.caption.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
            }
        },
        confirmButton = {
            TextButton(
                onClick = onConfirm,
                enabled = !sending && note.trim().length >= 3 && proofs.isNotEmpty(),
            ) { Text(stringResource(R.string.deal_declare_delivery)) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

/** The report: one of the five reasons the server accepts, with an optional note. */
@Composable
private fun ReportDealDialog(
    reason: String?,
    onReason: (String) -> Unit,
    note: String,
    onNoteChange: (String) -> Unit,
    sending: Boolean,
    onDismiss: () -> Unit,
    onConfirm: () -> Unit,
) {
    val reasons = listOf(
        "NOT_AS_DESCRIBED" to R.string.deal_report_reason_not_as_described,
        "NO_DELIVERY" to R.string.deal_report_reason_no_delivery,
        "ABUSE" to R.string.deal_report_reason_abuse,
        "FRAUD" to R.string.deal_report_reason_fraud,
        "OTHER" to R.string.deal_report_reason_other,
    )
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.deal_report_title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                Text(
                    stringResource(R.string.deal_report_body),
                    style = AzmnType.secondary.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
                reasons.forEach { (code, label) ->
                    TextButton(onClick = { onReason(code) }, enabled = !sending) {
                        Text(
                            text = stringResource(label),
                            color = if (reason == code) AzmnColors.primary else AzmnColors.textPrimary,
                        )
                    }
                }
                AzmnField(
                    value = note,
                    onValueChange = onNoteChange,
                    label = stringResource(R.string.report_note_hint),
                    enabled = !sending,
                    maxLength = 2000,
                )
            }
        },
        confirmButton = {
            TextButton(onClick = onConfirm, enabled = !sending && reason != null) {
                Text(stringResource(R.string.send_report))
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

/** The window has closed: the money moves on its own from here. */
private fun responseWindowClosed(status: String, due: OffsetDateTime): Boolean =
    due.isBefore(OffsetDateTime.now()) &&
        status.uppercase() in setOf("DELIVERED", "DELIVERY_HANDOVER_VERIFIED", "BUYER_CONFIRMATION_PENDING")

/** «فاضل …»: hours while there is more than one left, minutes under that, never zero. */
@Composable
private fun responseCountdown(due: OffsetDateTime): String {
    val minutes = Duration.between(OffsetDateTime.now(), due).toMinutes()
    val hours = minutes / 60
    return if (hours >= 1) {
        stringResource(R.string.deal_response_hours_left, hours.toInt())
    } else {
        stringResource(R.string.deal_response_minutes_left, maxOf(1, minutes).toInt())
    }
}

@Composable
private fun MoneyCard(deal: ProtectedDeal, role: String) {
    val money = deal.money
    val total = if (role == "BUYER") money.buyerPaysPiastres else money.sellerReceivesPiastres
    if (total == null) return
    AzmnCard {
        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
            TotalRow(stringResource(R.string.items_total), money.goodsTotalPiastres ?: 0)
            if ((money.shippingFeePiastres ?: 0) > 0) TotalRow(stringResource(R.string.shipping_fee), money.shippingFeePiastres ?: 0)
            if (role == "BUYER") TotalRow(stringResource(R.string.buyer_fee), money.buyerFeePiastres ?: 0)
            if (role == "SELLER") TotalRow(stringResource(R.string.commission), -(money.sellerFeePiastres ?: 0))
            TotalRow(
                if (role == "BUYER") stringResource(R.string.deal_buyer_pays) else stringResource(R.string.deal_seller_receives),
                total,
                strong = true,
            )
            Text(
                text = stringResource(
                    when (money.basis.value) {
                        "AGREED" -> R.string.deal_money_note
                        "OFFER" -> R.string.deal_money_offer
                        else -> R.string.deal_money_indicative
                    },
                ),
                style = AzmnType.caption.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
        }
    }
}

/** The steps in the order the server moves through them; a step is done only when the status has passed it. */
@Composable
private fun TimelineCard(deal: ProtectedDeal) {
    val rank = dealRank(deal.status)
    val steps = listOf(
        R.string.deal_tl_created to (rank > 0),
        R.string.deal_tl_invited to (rank > 1),
        R.string.deal_tl_agreed to (rank > 3),
        R.string.deal_tl_paid to (rank > 5),
        R.string.deal_tl_held to (rank > 6),
        R.string.deal_tl_shipped to (rank > 7),
        R.string.deal_tl_handover to (rank > 8),
        R.string.deal_tl_confirmed to (rank > 9),
        R.string.deal_tl_released to (deal.status.uppercase() == "COMPLETED"),
    )
    AzmnCard {
        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
            Text(stringResource(R.string.deal_timeline), style = AzmnType.cardTitle.toTextStyle(), color = AzmnColors.primaryDark)
            steps.forEach { (label, done) ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        Modifier
                            .height(8.dp)
                            .fillMaxWidth(0.08f)
                            .clip(RoundedCornerShape(AzmnRadii.chip))
                            .background(if (done) AzmnColors.success else AzmnColors.subtle),
                    )
                    Text(
                        text = stringResource(label),
                        style = AzmnType.secondary.toTextStyle(),
                        color = if (done) AzmnColors.textPrimary else AzmnColors.textSecondary,
                        modifier = Modifier.padding(start = AzmnSpacing.xs),
                    )
                }
            }
            Text(
                text = AzmnDate.dateTime(deal.createdAt.toString()),
                style = AzmnType.caption.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
        }
    }
}

/** Where a status sits on the deal's own order, so the timeline never claims a step the server has not reached. */
internal fun dealRank(status: String): Int = when (status.uppercase()) {
    "DRAFT" -> 0
    "INVITED" -> 1
    "SELLER_JOINED" -> 2
    "OFFER_PENDING_BUYER", "CHANGE_REQUESTED" -> 3
    "ACCEPTED" -> 4
    "PAYMENT_PENDING" -> 4
    "PAYMENT_UNDER_REVIEW" -> 5
    "ACTIVE" -> 6
    "DELIVERED" -> 7
    "DELIVERY_HANDOVER_VERIFIED", "BUYER_CONFIRMATION_PENDING" -> 8
    "BUYER_CONFIRMED_RECEIPT", "ENTITLED_AWAITING_RELEASE" -> 9
    "COMPLETED" -> 10
    else -> 0
}

internal fun termsStatusText(status: String): Int = when (status.uppercase()) {
    "PROPOSED" -> R.string.terms_proposed
    "ACCEPTED" -> R.string.terms_accepted
    "REJECTED" -> R.string.terms_rejected
    "SUPERSEDED" -> R.string.terms_superseded
    else -> R.string.error_unknown
}
