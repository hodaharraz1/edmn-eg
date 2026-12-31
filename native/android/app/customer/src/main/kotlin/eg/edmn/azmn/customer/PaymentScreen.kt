package eg.edmn.azmn.customer

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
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
import eg.edmn.azmn.core.network.PaymentDetail
import eg.edmn.azmn.core.network.payment
import eg.edmn.azmn.core.network.submitPaymentProof
import eg.edmn.azmn.core.session.AuthFailure
import java.util.UUID
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/**
 * Manual payment, the same screen as the Flutter `payment_screen.dart`: what is due, the accounts to transfer to, the
 * receipts already sent and their review, and the receipt upload. Uploading never marks the payment paid; the server
 * queues it for EDMN review and the screen says so in words.
 */
@Composable
fun PaymentScreen(state: AppState, navigator: AzmnNavigator, paymentId: String) {
    var detail by remember { mutableStateOf<PaymentDetail?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var reload by remember { mutableStateOf(0) }
    var submitted by remember { mutableStateOf(false) }

    LaunchedEffect(paymentId, reload) {
        failure = null
        val id = runCatching { UUID.fromString(paymentId) }.getOrNull()
        if (id == null) {
            failure = "not_found"
            return@LaunchedEffect
        }
        try {
            detail = state.api.payment(id)
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            failure = "network"
        }
    }

    Column(modifier = Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { navigator.pop() })
            ScreenTitle(stringResource(R.string.payment_title), help = stringResource(R.string.payment_title_help), modifier = Modifier.weight(1f))
        }
        val shown = detail
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.payment_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { reload += 1 },
            )

            shown == null -> AzmnLoading()

            else -> Column(
                modifier = Modifier.fillMaxWidth().verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                if (shown.isTest) {
                    AzmnNotice(message = stringResource(R.string.test_payment_notice), tone = AzmnTone.Warning)
                }
                if (submitted) {
                    AzmnNotice(message = stringResource(R.string.receipt_submitted), tone = AzmnTone.Info)
                }
                SummaryCard(shown)
                if (shown.destinations.isNotEmpty()) {
                    AzmnSectionHeader(stringResource(R.string.transfer_to))
                    shown.destinations.forEach { destination ->
                        AzmnCard {
                            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Text(
                                        text = destination.label,
                                        modifier = Modifier.weight(1f),
                                        style = AzmnType.body.toTextStyle(),
                                        color = AzmnColors.textPrimary,
                                    )
                                    if (destination.isTest) {
                                        AzmnStatusChip(stringResource(R.string.test_tag), AzmnTone.Warning)
                                    }
                                }
                                destination.details.forEach { (key, value) ->
                                    // Selectable so the buyer can long-press to copy the account number into their bank app.
                                    SelectionContainer { AzmnKeyValue(destinationFieldLabel(key), value) }
                                }
                                destination.instructionsAr?.let { line ->
                                    Text(
                                        text = line,
                                        style = AzmnType.caption.toTextStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                }
                            }
                        }
                    }
                }
                if (shown.submissions.isNotEmpty()) {
                    AzmnSectionHeader(stringResource(R.string.submissions))
                    shown.submissions.forEach { row ->
                        AzmnCard {
                            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Text(
                                        text = AzmnMoney.egp(row.claimedAmountPiastres),
                                        modifier = Modifier.weight(1f),
                                        style = AzmnType.body.toTextStyle(),
                                        color = AzmnColors.textPrimary,
                                    )
                                    AzmnStatusChip(stringResource(submissionLabel(row.status)), submissionTone(row.status))
                                }
                                Text(
                                    text = AzmnDate.dateTime(row.submittedAt),
                                    style = AzmnType.caption.toTextStyle(),
                                    color = AzmnColors.textSecondary,
                                )
                                row.reviewReasonAr?.let { reason ->
                                    Text(
                                        text = stringResource(R.string.receipt_rejected, reason),
                                        style = AzmnType.caption.toTextStyle(),
                                        color = AzmnColors.error,
                                    )
                                }
                            }
                        }
                    }
                }
                if (shown.canSubmitProof) {
                    ReceiptForm(
                        state = state,
                        paymentId = shown.id,
                        onSent = {
                            submitted = true
                            reload += 1
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun SummaryCard(shown: PaymentDetail) {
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
                        text = AzmnMoney.egp(shown.amountDuePiastres),
                        style = AzmnType.priceLarge.toTextStyle(),
                        color = AzmnColors.primary,
                    )
                }
                AzmnStatusChip(stringResource(statusLabel(shown.status)), statusTone(shown.status))
            }
            shown.orderNumber?.let { number -> AzmnKeyValue(stringResource(R.string.order_ref_label), number) }
            if (shown.status == "AWAITING_PAYMENT" || shown.status == "REJECTED") {
                Text(
                    text = stringResource(R.string.pay_before, AzmnDate.dateTime(shown.dueAt)),
                    style = AzmnType.caption.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
            }
            shown.lastRejectionReasonAr?.let { reason ->
                AzmnNotice(
                    message = stringResource(R.string.receipt_rejected, reason),
                    tone = AzmnTone.Danger,
                )
            }
        }
    }
}

/**
 * The receipt upload. The file, the amount the buyer says they transferred, and two optional fields. One `clientKey` is
 * held for the whole screen, so a retry after a lost response cannot file the same receipt twice.
 */
@Composable
private fun ReceiptForm(state: AppState, paymentId: String, onSent: () -> Unit) {
    val scope = rememberCoroutineScope()
    var picked by remember { mutableStateOf<PickedFile?>(null) }
    var claimed by remember { mutableStateOf("") }
    var reference by remember { mutableStateOf("") }
    var payerName by remember { mutableStateOf("") }
    var sending by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    var amountMissing by remember { mutableStateOf(false) }
    val clientKey = remember(paymentId) { UUID.randomUUID().toString().replace("-", "") }
    val pick = rememberFilePicker(allowPdf = true) { file -> picked = file }

    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
        AzmnSectionHeader(stringResource(R.string.upload_receipt))
        AzmnCard {
            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                Text(
                    text = picked?.name ?: stringResource(R.string.upload_receipt_hint),
                    style = AzmnType.body.toTextStyle(),
                    color = if (picked == null) AzmnColors.textSecondary else AzmnColors.textPrimary,
                )
                AzmnPrimaryButton(
                    label = stringResource(R.string.upload_receipt),
                    enabled = !sending,
                    onClick = pick,
                )
                AzmnField(
                    value = claimed,
                    onValueChange = {
                        claimed = azmnLatinDigits(it).filter { char -> char.isDigit() || char == '.' }
                        amountMissing = false
                    },
                    label = stringResource(R.string.claimed_amount_hint),
                    enabled = !sending,
                    isError = amountMissing,
                    supporting = if (amountMissing) stringResource(R.string.field_required) else null,
                    keyboardType = KeyboardType.Decimal,
                )
                AzmnField(
                    value = reference,
                    onValueChange = { reference = it },
                    label = stringResource(R.string.reference_hint),
                    enabled = !sending,
                    maxLength = 100,
                )
                AzmnField(
                    value = payerName,
                    onValueChange = { payerName = it },
                    label = stringResource(R.string.payer_name_hint),
                    enabled = !sending,
                    maxLength = 120,
                )
                problem?.let { code ->
                    AzmnNotice(message = stringResource(errorText(code)), tone = AzmnTone.Danger)
                }
                AzmnPrimaryButton(
                    label = stringResource(R.string.submit_receipt),
                    loading = sending,
                    enabled = !sending,
                    onClick = {
                        val file = picked
                        if (file == null) {
                            problem = "validation"
                            return@AzmnPrimaryButton
                        }
                        if (claimed.isBlank()) {
                            amountMissing = true
                            return@AzmnPrimaryButton
                        }
                        sending = true
                        problem = null
                        scope.launch {
                            try {
                                state.api.submitPaymentProof(
                                    paymentId = UUID.fromString(paymentId),
                                    proof = file.bytes,
                                    fileName = file.name,
                                    claimedAmount = claimed.trim(),
                                    reference = reference.trim().ifBlank { null },
                                    payerName = payerName.trim().ifBlank { null },
                                    notes = null,
                                    clientKey = clientKey,
                                )
                                picked = null
                                claimed = ""
                                reference = ""
                                payerName = ""
                                onSent()
                            } catch (refused: AuthFailure) {
                                problem = refused.code ?: "network"
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                problem = "network"
                            } finally {
                                sending = false
                            }
                        }
                    },
                )
            }
        }
    }
}

/** The payment's own status, in the buyer's words. An unknown status is shown rather than hidden. */
internal fun statusLabel(status: String): Int = when (status) {
    "AWAITING_PAYMENT", "PENDING" -> R.string.status_pending_payment
    "PAYMENT_UNDER_REVIEW", "UNDER_REVIEW" -> R.string.status_payment_under_review
    "CONFIRMED", "PAID" -> R.string.payment_confirmed
    "REJECTED" -> R.string.payment_rejected
    else -> R.string.status_pending_payment
}

internal fun statusTone(status: String): AzmnTone = when (status) {
    "CONFIRMED", "PAID" -> AzmnTone.Success
    "REJECTED" -> AzmnTone.Danger
    "PAYMENT_UNDER_REVIEW", "UNDER_REVIEW" -> AzmnTone.Info
    else -> AzmnTone.Warning
}

/** One receipt's review state. A receipt nobody has looked at yet is "under review", not an error. */
private fun submissionLabel(status: String): Int = when (status) {
    "ACCEPTED" -> R.string.payment_confirmed
    "REJECTED" -> R.string.payment_rejected
    "SUPERSEDED" -> R.string.superseded
    else -> R.string.receipt_under_review
}

private fun submissionTone(status: String): AzmnTone = when (status) {
    "ACCEPTED" -> AzmnTone.Success
    "REJECTED" -> AzmnTone.Danger
    "SUPERSEDED" -> AzmnTone.Info
    else -> AzmnTone.Warning
}

/** A destination's field keys as the buyer reads them, as Flutter's `destinationLabel`; an unknown key is shown as sent. */
@Composable
internal fun destinationFieldLabel(key: String): String = when (key) {
    "bankName" -> stringResource(R.string.dest_bank_name)
    "accountName" -> stringResource(R.string.dest_account_name)
    "accountNumber" -> stringResource(R.string.dest_account_number)
    "iban" -> "IBAN"
    "instapayAddress" -> stringResource(R.string.dest_instapay_address)
    "walletNumber" -> stringResource(R.string.dest_wallet_number)
    else -> key
}
