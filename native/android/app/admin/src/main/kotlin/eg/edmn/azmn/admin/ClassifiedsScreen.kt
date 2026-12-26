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
import androidx.compose.material3.Text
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
 * The classifieds queue (maqbara): listings waiting for a decision, then the ones already decided. A rejection has to say
 * why - the customer sees that reason in the app - so the reason field is what enables the reject button.
 */
@Composable
fun ClassifiedsScreen(model: AdminModel, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    val status = remember { mutableStateOf<String?>("PENDING") }
    val reload = remember { mutableStateOf(0) }
    val failure = remember { mutableStateOf<AdminFailure?>(null) }
    val doneRes = remember { mutableStateOf(0) }
    val pending = remember { mutableStateOf<(() -> Unit)?>(null) }
    val openForReason = remember { mutableStateOf<String?>(null) }
    val reason = remember { mutableStateOf("") }
    val pendingConfirm = remember { mutableStateOf<ConfirmRequest?>(null) }

    /** ADMIN-CONFIRM-01: every action below asks first; the request keeps the action until the reviewer says yes. */
    fun confirm(confirmation: AdminConfirmation, action: () -> Unit) {
        pendingConfirm.value = ConfirmRequest(confirmation, action)
    }

    fun perform(done: Int, action: suspend () -> Unit) {
        failure.value = null
        scope.launch {
            try {
                action()
                doneRes.value = done
                pending.value = null
                openForReason.value = null
                reason.value = ""
                reload.value += 1
            } catch (e: AdminFailure) {
                if (e.code == "step_up_required") {
                    pending.value = { perform(done, action) }
                } else {
                    failure.value = e
                    model.onRefusal(e)
                }
            } catch (e: Exception) {
                failure.value = AdminFailure(null, e.message)
            }
        }
    }

    AdminScreen(title = stringResource(R.string.classifieds), onBack = onBack) {
        Column(Modifier.fillMaxSize()) {
            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                AdminChip(labelRes = R.string.admin_actor_all, selected = status.value == null, onClick = { status.value = null })
                AdminChip(labelRes = R.string.classifieds_status_pending, selected = status.value == "PENDING", onClick = { status.value = "PENDING" })
                AdminChip(labelRes = R.string.classifieds_status_active, selected = status.value == "ACTIVE", onClick = { status.value = "ACTIVE" })
                AdminChip(labelRes = R.string.classifieds_status_rejected, selected = status.value == "REJECTED", onClick = { status.value = "REJECTED" })
            }
            Spacer(Modifier.height(AzmnSpacing.xs))
            if (doneRes.value != 0) AdminNotice(doneRes.value, Tone.success)
            val current = failure.value
            if (current != null) AdminError(current) { failure.value = null }
            LoadOnce(listOf(status.value, reload.value.toString()), { model.gateway.classifiedQueue(status.value) }) { page ->
                if (page.rows.isEmpty()) {
                    AdminEmpty(R.string.classifieds_empty_title)
                } else {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
                        contentPadding = PaddingValues(bottom = AzmnSpacing.xxl),
                    ) {
                        items(page.rows, key = { it.id }) { row ->
                            AdminCard {
                                Column(Modifier.fillMaxWidth()) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            text = row.title,
                                            style = AzmnType.cardTitle.textStyle(),
                                            color = AzmnColors.textPrimary,
                                            modifier = Modifier.weight(1f),
                                        )
                                        AdminStatusChip(
                                            code = row.status,
                                            labelRes = classifiedStatusLabel(row.status),
                                            tone = adminStatus(row.status).second,
                                        )
                                    }
                                    Text(
                                        // ADMIN-POLISH-01: a part the server left empty leaves no separator behind.
                                        text = listOf(row.categoryLabel, row.governorateName, row.area)
                                            .filter { it.isNotBlank() }
                                            .joinToString(" $SEP "),
                                        style = AzmnType.secondary.textStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                    Text(
                                        text = row.advertiserName,
                                        style = AzmnType.secondary.textStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                    AdminEgp(row.pricePiastres, style = AzmnType.bodyStrong.textStyle())
                                    row.rejectionReason?.takeIf { it.isNotBlank() }?.let {
                                        Text(it, style = AzmnType.secondary.textStyle(), color = AzmnColors.error)
                                    }
                                    if (row.status == "PENDING") {
                                        Spacer(Modifier.height(AzmnSpacing.xs))
                                        if (openForReason.value == row.id) {
                                            AdminTextField(
                                                value = reason.value,
                                                onValueChange = { reason.value = it.take(AdminLimits.CLASSIFIED_REASON_MAX) },
                                                labelRes = R.string.classifieds_review_note,
                                                singleLine = false,
                                            )
                                            Spacer(Modifier.height(AzmnSpacing.xs))
                                            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                                                AdminButton(
                                                    textRes = R.string.classifieds_approve,
                                                    enabled = !model.busy,
                                                    onClick = {
                                                        confirm(AdminConfirmations.classifiedPublish) {
                                                            perform(R.string.classifieds_decision_done) {
                                                                model.write("classifieds.decide:${row.id}:PUBLISH:") { key ->
                                                                    model.gateway.decideClassified(row.id, "PUBLISH", null, key)
                                                                }
                                                            }
                                                        }
                                                    },
                                                )
                                                AdminButton(
                                                    textRes = R.string.classifieds_decline,
                                                    primary = false,
                                                    enabled = AdminLimits.longEnough(reason.value, AdminLimits.CLASSIFIED_REASON_MIN) && !model.busy,
                                                    onClick = {
                                                        val text = reason.value.trim()
                                                        confirm(AdminConfirmations.classifiedReject) {
                                                            perform(R.string.classifieds_decision_done) {
                                                                model.write("classifieds.decide:${row.id}:REJECT:$text") { key ->
                                                                    model.gateway.decideClassified(row.id, "REJECT", text, key)
                                                                }
                                                            }
                                                        }
                                                    },
                                                )
                                            }
                                        } else {
                                            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                                                AdminButton(
                                                    textRes = R.string.classifieds_approve,
                                                    enabled = !model.busy,
                                                    onClick = {
                                                        confirm(AdminConfirmations.classifiedPublish) {
                                                            perform(R.string.classifieds_decision_done) {
                                                                model.write("classifieds.decide:${row.id}:PUBLISH:") { key ->
                                                                    model.gateway.decideClassified(row.id, "PUBLISH", null, key)
                                                                }
                                                            }
                                                        }
                                                    },
                                                )
                                                AdminButton(
                                                    textRes = R.string.classifieds_decline,
                                                    primary = false,
                                                    onClick = {
                                                        // ADMIN-NOTECLEAR-01: a reason written for another ad must not
                                                        // become this ad's rejection reason.
                                                        if (rowFieldStartsEmpty(openForReason.value, row.id)) reason.value = ""
                                                        openForReason.value = row.id
                                                    },
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            AdminConfirmHost(pendingConfirm.value) { pendingConfirm.value = null }
            StepUpGate(model, pending.value) { pending.value = null }
        }
    }
}
