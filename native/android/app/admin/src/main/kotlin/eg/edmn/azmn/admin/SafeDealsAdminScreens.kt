package eg.edmn.azmn.admin

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import kotlinx.coroutines.launch

/**
 * SAFE-DEALS in the admin app: the release queue and the deal reports.
 *
 * Both screens read; a report is closed with a written reason. Neither moves money — releasing a payout stays the finance
 * screen's job, and the queue shows the commission exactly as it was frozen on each deal.
 */

@Composable
fun DealReleaseQueueScreen(model: AdminModel, onBack: () -> Unit) {
    AdminScreen(title = stringResource(R.string.admin_deal_release_queue_title), onBack = onBack) {
        LoadOnce(Unit, { model.gateway.dealReleaseQueue() }) { queue ->
            if (queue.items.isEmpty()) {
                AdminEmpty(R.string.admin_deal_queue_empty)
            } else {
                LazyColumn(
                    Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(AzmnSpacing.sm),
                    verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
                ) {
                    item {
                        AdminCard {
                            Fact(R.string.admin_deal_kyc_threshold, formatEgp(queue.kycThreshold))
                        }
                    }
                    items(queue.items, key = { it.dealId }) { item ->
                        AdminCard {
                            Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(
                                        "#" + item.number + " · " + item.title,
                                        style = AzmnType.bodyStrong.textStyle(),
                                        color = AzmnColors.textPrimary,
                                    )
                                    Spacer(Modifier.weight(1f))
                                    Text(item.dealType, style = AzmnType.caption.textStyle(), color = AzmnColors.textSecondary)
                                }
                                Fact(R.string.admin_deal_buyer_pays, formatEgp(item.buyerPays))
                                // The four frozen columns the payout was computed from.
                                Fact(
                                    R.string.admin_deal_frozen_fee,
                                    formatEgp(item.feeAmount) + " · " + feePercent(item.feeBps) + " · " + codeText(feePayerLabel(item.feePayer), item.feePayer),
                                )
                                Fact(R.string.admin_deal_buyer_fee, formatEgp(item.buyerFeeAmount))
                                Fact(R.string.admin_deal_seller_fee, formatEgp(item.sellerFeeAmount))
                                Fact(R.string.admin_deal_net_payout, formatEgp(item.payout), strong = true)
                                item.receiptBasis?.let { Fact(R.string.admin_deal_receipt_basis, codeText(receiptBasisLabel(it), it)) }
                                item.entitledAt?.let { Fact(R.string.admin_deal_entitled_at, formatDate(it)) }
                                Fact(R.string.admin_deal_payee, item.payeeName ?: "—")
                                Fact(R.string.admin_deal_payee_identity, codeText(identityLabel(item.payeeIdentity), item.payeeIdentity))
                                if (item.releaseLocked) {
                                    Text(
                                        stringResource(R.string.admin_deal_release_locked),
                                        style = AzmnType.secondary.textStyle(),
                                        color = AzmnColors.warning,
                                    )
                                    item.lockReason?.let {
                                        Text(it, style = AzmnType.caption.textStyle(), color = AzmnColors.textSecondary)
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
}

@Composable
fun DealReportsScreen(model: AdminModel, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    val status = remember { mutableStateOf<String?>("OPEN") }
    val type = remember { mutableStateOf<String?>(null) }
    val reload = remember { mutableStateOf(0) }
    val pendingConfirm = remember { mutableStateOf<ConfirmRequest?>(null) }
    val doneRes = remember { mutableStateOf(0) }
    val failure = remember { mutableStateOf<AdminFailure?>(null) }
    val reviewing = remember { mutableStateOf<DealReportRow?>(null) }
    val action = remember { mutableStateOf("REVIEWED") }
    val note = remember { mutableStateOf("") }

    fun perform(row: DealReportRow, chosen: String, reason: String) {
        failure.value = null
        scope.launch {
            try {
                model.write("deal.report:" + row.id + ":" + chosen + ":" + reason) { key ->
                    model.gateway.reviewDealReport(row.id, chosen, reason, key)
                }
                doneRes.value = if (chosen == "CLOSED") R.string.admin_deal_report_closed else R.string.admin_deal_report_reviewed
                reviewing.value = null
                note.value = ""
                reload.value += 1
            } catch (e: AdminFailure) {
                failure.value = e
                model.onRefusal(e)
            }
        }
    }

    AdminScreen(title = stringResource(R.string.admin_deal_reports_title), onBack = onBack) {
        Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                AdminChip(R.string.admin_deal_report_open, selected = status.value == "OPEN") { status.value = "OPEN" }
                AdminChip(R.string.admin_deal_report_reviewed_status, selected = status.value == "REVIEWED") { status.value = "REVIEWED" }
                AdminChip(R.string.admin_deal_report_closed_status, selected = status.value == "CLOSED") { status.value = "CLOSED" }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                AdminChip(R.string.admin_actor_all, selected = type.value == null) { type.value = null }
                AdminChip(R.string.deals_filter_product, selected = type.value == "PRODUCT") { type.value = "PRODUCT" }
                AdminChip(R.string.deals_filter_service, selected = type.value == "SERVICE") { type.value = "SERVICE" }
                AdminChip(R.string.deals_filter_advance, selected = type.value == "ADVANCE") { type.value = "ADVANCE" }
            }
            if (doneRes.value != 0) {
                Text(
                    stringResource(doneRes.value),
                    style = AzmnType.secondary.textStyle(),
                    color = AzmnColors.success,
                )
            }
            failure.value?.let {
                Text(
                    stringResource(errorMessageRes(it.code)),
                    style = AzmnType.secondary.textStyle(),
                    color = AzmnColors.error,
                )
            }
            LoadOnce(listOf(status.value, type.value, reload.value.toString()), {
                model.gateway.dealReports(status.value, type.value)
            }) { rows ->
                if (rows.isEmpty()) {
                    AdminEmpty(R.string.admin_deal_reports_empty)
                } else {
                    LazyColumn(
                        Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(AzmnSpacing.sm),
                        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
                    ) {
                        items(rows, key = { it.id }) { row ->
                            AdminCard {
                                Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            "#" + row.number + " · " + row.dealType,
                                            style = AzmnType.bodyStrong.textStyle(),
                                            color = AzmnColors.textPrimary,
                                        )
                                        Spacer(Modifier.weight(1f))
                                        Text(row.status, style = AzmnType.caption.textStyle(), color = AzmnColors.textSecondary)
                                    }
                                    Text(
                                        stringResource(dealReportReasonText(row.reason)),
                                        style = AzmnType.secondary.textStyle(),
                                        color = AzmnColors.textPrimary,
                                    )
                                    row.note?.let { Text(it, style = AzmnType.body.textStyle(), color = AzmnColors.textPrimary) }
                                    row.reporterName?.let {
                                        Text(it, style = AzmnType.caption.textStyle(), color = AzmnColors.textSecondary)
                                    }
                                    row.createdAt?.let {
                                        Text(formatDate(it), style = AzmnType.caption.textStyle(), color = AzmnColors.textSecondary)
                                    }
                                    if (row.status != "CLOSED") {
                                        AdminButton(R.string.admin_deal_report_review, primary = false, onClick = {
                                            action.value = "REVIEWED"
                                            note.value = ""
                                            reviewing.value = row
                                        })
                                    }
                                }
                            }
                        }
                        item { Spacer(Modifier.height(AzmnSpacing.xl)) }
                    }
                }
            }
        }
    }

    reviewing.value?.let { row ->
        val closing = action.value == "CLOSED"
        AlertDialog(
            onDismissRequest = { reviewing.value = null },
            title = { Text(stringResource(R.string.admin_deal_report_review_note)) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                    AdminTextField(
                        value = note.value,
                        onValueChange = { note.value = it.take(AdminLimits.SAFETY_NOTE_MAX) },
                        labelRes = R.string.admin_deal_report_review_note,
                    )
                    AdminButton(
                        textRes = if (closing) R.string.admin_deal_report_close else R.string.admin_deal_report_review,
                        onClick = {
                            val chosen = action.value
                            val reason = note.value.trim()
                            pendingConfirm.value = ConfirmRequest(
                                if (chosen == "CLOSED") AdminConfirmations.dealReportClose else AdminConfirmations.dealReportReview,
                            ) { perform(row, chosen, reason) }
                        },
                        enabled = AdminLimits.longEnough(note.value, AdminLimits.SAFETY_NOTE_MIN),
                        danger = closing,
                    )
                    if (!closing) {
                        AdminButton(R.string.admin_deal_report_close, primary = false, danger = true, onClick = {
                            action.value = "CLOSED"
                        })
                    }
                }
            },
            confirmButton = {},
            dismissButton = {
                TextButton(onClick = { reviewing.value = null }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
    AdminConfirmHost(pendingConfirm.value) { pendingConfirm.value = null }
}

/** A label and its value on one row, the shape every fact in the queue uses. */
@Composable
private fun Fact(labelRes: Int, value: String, strong: Boolean = false) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(
            stringResource(labelRes),
            style = AzmnType.caption.textStyle(),
            color = AzmnColors.textSecondary,
        )
        Spacer(Modifier.weight(1f))
        Text(
            value,
            style = (if (strong) AzmnType.bodyStrong else AzmnType.secondary).textStyle(),
            color = AzmnColors.textPrimary,
        )
    }
}

/** Basis points as the percentage the console shows: 250 bps is 2.50%. */
private fun feePercent(bps: Int): String = String.format(java.util.Locale.US, "%.2f%%", bps / 100.0)

/** The five report reasons, worded the same as the customer app words them. */
private fun dealReportReasonText(code: String): Int = when (code.uppercase()) {
    "NOT_AS_DESCRIBED" -> R.string.deal_report_reason_not_as_described
    "NO_DELIVERY" -> R.string.deal_report_reason_no_delivery
    "ABUSE" -> R.string.deal_report_reason_abuse
    "FRAUD" -> R.string.deal_report_reason_fraud
    else -> R.string.deal_report_reason_other
}

/**
 * SAFE-DEALS settings: the six keys with the bounds the server enforces, changed one at a time with a written reason.
 * The screen validates nothing itself — the server's schema accepts or refuses, and a sensitive change asks for step-up
 * through the model's own write path.
 */
@Composable
fun SafeDealsSettingsScreen(model: AdminModel, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    val reload = remember { mutableStateOf(0) }
    val editing = remember { mutableStateOf<SafeDealsSetting?>(null) }
    val typed = remember { mutableStateOf("") }
    val chosen = remember { mutableStateOf("") }
    val reason = remember { mutableStateOf("") }
    val pendingConfirm = remember { mutableStateOf<ConfirmRequest?>(null) }
    val doneRes = remember { mutableStateOf(0) }
    val failure = remember { mutableStateOf<AdminFailure?>(null) }

    fun save(item: SafeDealsSetting, newValue: String, why: String) {
        failure.value = null
        scope.launch {
            try {
                model.write("safeDeal.setting:" + item.key + ":" + newValue + ":" + why) { key ->
                    model.gateway.updateSafeDealsSetting(
                        key = item.key,
                        intValue = if (item.kind == "enum") null else newValue.trim().toIntOrNull(),
                        enumValue = if (item.kind == "enum") newValue else null,
                        reason = why,
                        idempotencyKey = key,
                    )
                }
                // The answer is the stored row: the list takes what came back, never what the screen typed.
                doneRes.value = R.string.admin_safe_deals_saved
                editing.value = null
                reason.value = ""
                reload.value += 1
            } catch (e: AdminFailure) {
                failure.value = e
                model.onRefusal(e)
            }
        }
    }

    AdminScreen(title = stringResource(R.string.admin_safe_deals_settings), onBack = onBack) {
        Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
            if (doneRes.value != 0) {
                Text(stringResource(doneRes.value), style = AzmnType.secondary.textStyle(), color = AzmnColors.success)
            }
            failure.value?.let {
                Text(stringResource(errorMessageRes(it.code)), style = AzmnType.secondary.textStyle(), color = AzmnColors.error)
            }
            LoadOnce(reload.value, { model.gateway.safeDealsSettings() }) { items ->
                LazyColumn(
                    Modifier.fillMaxSize(),
                    contentPadding = PaddingValues(AzmnSpacing.sm),
                    verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
                ) {
                    items(items, key = { it.key }) { item ->
                        AdminCard {
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    stringResource(safeDealsSettingLabel(item.key)),
                                    style = AzmnType.body.textStyle(),
                                    color = AzmnColors.textPrimary,
                                )
                                Spacer(Modifier.weight(1f))
                                Text(item.displayValue, style = AzmnType.bodyStrong.textStyle(), color = AzmnColors.textPrimary)
                            }
                            AdminButton(R.string.admin_safe_deals_save, primary = false, onClick = {
                                typed.value = item.intValue?.toString() ?: ""
                                chosen.value = item.enumValue ?: item.options.firstOrNull() ?: ""
                                reason.value = ""
                                editing.value = item
                            })
                        }
                    }
                    item {
                        Text(
                            stringResource(R.string.admin_safe_deals_settings_footer),
                            style = AzmnType.caption.textStyle(),
                            color = AzmnColors.textSecondary,
                        )
                    }
                    item { Spacer(Modifier.height(AzmnSpacing.xl)) }
                }
            }
        }
    }

    editing.value?.let { item ->
        val enum = item.kind == "enum"
        AlertDialog(
            onDismissRequest = { editing.value = null },
            title = { Text(stringResource(safeDealsSettingLabel(item.key))) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                    if (enum) {
                        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                            item.options.forEach { option ->
                                AdminChip(R.string.admin_safe_deals_value_hint, literal = option, selected = chosen.value == option) {
                                    chosen.value = option
                                }
                            }
                        }
                    } else {
                        AdminTextField(
                            value = typed.value,
                            onValueChange = { typed.value = it.filter { c -> c.isDigit() } },
                            labelRes = R.string.admin_safe_deals_value_hint,
                            numeric = true,
                        )
                        val bounds = when {
                            item.min != null && item.max != null -> stringResource(
                                R.string.admin_safe_deals_range, item.min!!, item.max!!,
                            )
                            item.min != null -> stringResource(R.string.admin_safe_deals_no_upper_bound, item.min!!)
                            else -> ""
                        }
                        if (bounds.isNotEmpty()) {
                            Text(bounds, style = AzmnType.caption.textStyle(), color = AzmnColors.textSecondary)
                        }
                    }
                    AdminTextField(
                        value = reason.value,
                        onValueChange = { reason.value = it.take(AdminLimits.SAFETY_NOTE_MAX) },
                        labelRes = R.string.admin_safe_deals_reason_hint,
                    )
                    AdminButton(
                        textRes = R.string.admin_safe_deals_save,
                        onClick = {
                            val newValue = if (enum) chosen.value else typed.value.trim()
                            val why = reason.value.trim()
                            pendingConfirm.value = ConfirmRequest(
                                AdminConfirmation(
                                    titleRes = R.string.admin_confirm_title,
                                    messageRes = R.string.admin_confirm_safe_deal_setting,
                                    danger = true,
                                    messageArg = item.displayValue + " → " + newValue,
                                ),
                            ) { save(item, newValue, why) }
                        },
                        enabled = AdminLimits.longEnough(reason.value, AdminLimits.SAFETY_NOTE_MIN) &&
                            (if (enum) chosen.value.isNotEmpty() else typed.value.trim().isNotEmpty()),
                        danger = true,
                    )
                }
            },
            confirmButton = {},
            dismissButton = {
                TextButton(onClick = { editing.value = null }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
    AdminConfirmHost(pendingConfirm.value) { pendingConfirm.value = null }
}

/** One string per setting, so the screen says what the key means rather than showing `safeDeals.serviceCommissionBps`. */
private fun safeDealsSettingLabel(key: String): Int = when (key) {
    "safeDeals.serviceCommissionBps" -> R.string.admin_safe_deals_service_commission
    "safeDeals.advanceCommissionBps" -> R.string.admin_safe_deals_advance_commission
    "safeDeals.commissionPayer" -> R.string.admin_safe_deals_commission_payer
    "safeDeals.responseWindowHours" -> R.string.admin_safe_deals_response_window
    "safeDeals.deliveryGraceHours" -> R.string.admin_safe_deals_grace_hours
    else -> R.string.admin_safe_deals_kyc_threshold
}

/** The server's code in the app's words; a code the app has no sentence for is shown as it came. */
@Composable
private fun codeText(label: Int, code: String): String = if (label == UNKNOWN_LABEL) code else stringResource(label)

private fun feePayerLabel(code: String): Int = when (code) {
    "SELLER" -> R.string.admin_deal_fee_payer_seller
    "BUYER" -> R.string.admin_deal_fee_payer_buyer
    else -> UNKNOWN_LABEL
}

private fun receiptBasisLabel(code: String): Int = when (code) {
    "BUYER_CONFIRMED" -> R.string.admin_deal_receipt_basis_buyer_confirmed
    "TIMEOUT_ENTITLEMENT" -> R.string.admin_deal_receipt_basis_timeout_entitlement
    "DISPUTE_DECISION" -> R.string.admin_deal_receipt_basis_dispute_decision
    "LEGACY_ADMIN_ON_BEHALF" -> R.string.admin_deal_receipt_basis_legacy_admin_on_behalf
    "LEGACY_PRE_HARDENING" -> R.string.admin_deal_receipt_basis_legacy_pre_hardening
    else -> UNKNOWN_LABEL
}

/** Identity statuses share the console's status sentences; only INCOMPLETE has none there. */
private fun identityLabel(code: String): Int =
    if (code == "INCOMPLETE") R.string.admin_deal_identity_incomplete else adminStatus(code).first
