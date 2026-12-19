package eg.edmn.azmn.admin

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
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import kotlinx.coroutines.launch

/**
 * The safety queue: reports on listings, stores and people, with the counts the server returns per status. A report is
 * started (review) and then decided (removed or rejected with a note); both writes go through the step-up gate.
 */
@Composable
fun SafetyScreen(model: AdminModel, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    val status = remember { mutableStateOf<String?>(null) }
    val reload = remember { mutableStateOf(0) }
    val failure = remember { mutableStateOf<AdminFailure?>(null) }
    val doneRes = remember { mutableStateOf(0) }
    val pending = remember { mutableStateOf<(() -> Unit)?>(null) }
    val openForNote = remember { mutableStateOf<String?>(null) }
    val note = remember { mutableStateOf("") }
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
                openForNote.value = null
                note.value = ""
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

    AdminScreen(
        title = stringResource(R.string.admin_safety_reports),
        onBack = onBack,
        // `safety_reports_screen.dart:103` - the list carries no padding of its own; its cards carry
        // `margin: EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 6)` (`:117`). The chip strip and the cards
        // carry those numbers themselves, so the frame adds nothing.
        contentPadding = PaddingValues(0.dp),
    ) {
        Column(Modifier.fillMaxSize()) {
            Row(
                // `safety_reports_screen.dart:85` - the chip strip is `symmetric(horizontal: 12, vertical: 8)`.
                modifier = Modifier.padding(start = AzmnSpacing.sm, top = AzmnSpacing.xs, end = AzmnSpacing.sm),
                horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
            ) {
                AdminChip(labelRes = R.string.admin_actor_all, selected = status.value == null, onClick = { status.value = null })
                AdminChip(labelRes = R.string.admin_safety_status_new, selected = status.value == "NEW", onClick = { status.value = "NEW" })
                AdminChip(labelRes = R.string.admin_safety_status_review, selected = status.value == "UNDER_REVIEW", onClick = { status.value = "UNDER_REVIEW" })
                AdminChip(labelRes = R.string.admin_safety_status_removed, selected = status.value == "REMOVED", onClick = { status.value = "REMOVED" })
                AdminChip(labelRes = R.string.admin_safety_status_rejected, selected = status.value == "REJECTED", onClick = { status.value = "REJECTED" })
            }
            Spacer(Modifier.height(AzmnSpacing.xs))
            // The two notices sit in the same 12 the cards sit in.
            Column(Modifier.padding(horizontal = AzmnSpacing.sm)) {
                if (doneRes.value != 0) AdminNotice(doneRes.value, Tone.success)
                failure.value?.let { AdminError(it) { failure.value = null } }
            }
            LoadOnce(listOf(status.value, reload.value.toString()), { model.gateway.safetyReports(status.value) }) { page ->
                if (page.rows.isEmpty()) {
                    AdminEmpty(R.string.admin_safety_empty)
                } else {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        // The Flutter card's own `vertical: 6` margin is the first card's top inset and half of
                        // the 12 between two of them.
                        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                        contentPadding = PaddingValues(
                            start = AzmnSpacing.sm,
                            top = 6.dp,
                            end = AzmnSpacing.sm,
                            bottom = AzmnSpacing.xxl,
                        ),
                    ) {
                        items(page.rows, key = { it.id }) { row ->
                            AdminCard {
                                Column(Modifier.fillMaxWidth()) {
                                    Row(Modifier.fillMaxWidth()) {
                                        Text(
                                            text = row.targetLabel,
                                            style = AzmnType.cardTitle.textStyle(),
                                            color = AzmnColors.textPrimary,
                                            modifier = Modifier.weight(1f),
                                        )
                                        AdminStatusChip(code = row.status, labelRes = safetyStatusLabel(row.status), tone = adminStatus(row.status).second)
                                    }
                                    val reason = safetyReasonLabel(row.reason)
                                    Text(
                                        text = if (reason == UNKNOWN_LABEL) row.reason else stringResource(reason),
                                        style = AzmnType.secondary.textStyle(),
                                        color = AzmnColors.textSecondary,
                                    )
                                    row.note?.takeIf { it.isNotBlank() }?.let {
                                        Text(it, style = AzmnType.body.textStyle(), color = AzmnColors.textPrimary)
                                    }
                                    row.resolutionNote?.takeIf { it.isNotBlank() }?.let {
                                        Text(it, style = AzmnType.secondary.textStyle(), color = AzmnColors.textSecondary)
                                    }
                                    if (row.status == "NEW") {
                                        Spacer(Modifier.height(AzmnSpacing.xs))
                                        AdminButton(
                                            textRes = R.string.admin_safety_start_review,
                                            primary = false,
                                            onClick = {
                                                confirm(AdminConfirmations.safetyStart) {
                                                    perform(R.string.admin_safety_review_started) {
                                                        model.write("safety.start:${row.id}") { key ->
                                                            model.gateway.startSafetyReview(row.id, key)
                                                        }
                                                    }
                                                }
                                            },
                                        )
                                    }
                                    if (row.status == "UNDER_REVIEW") {
                                        Spacer(Modifier.height(AzmnSpacing.xs))
                                        if (openForNote.value == row.id) {
                                            AdminTextField(
                                                value = note.value,
                                                onValueChange = { note.value = it.take(AdminLimits.SAFETY_NOTE_MAX) },
                                                labelRes = R.string.admin_safety_note_hint,
                                                singleLine = false,
                                            )
                                            Spacer(Modifier.height(AzmnSpacing.xs))
                                            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                                                AdminButton(
                                                    textRes = R.string.admin_safety_remove,
                                                    danger = true,
                                                    enabled = AdminLimits.longEnough(note.value, AdminLimits.SAFETY_NOTE_MIN) && !model.busy,
                                                    onClick = {
                                                        val body = note.value.trim()
                                                        confirm(AdminConfirmations.safetyRemove) {
                                                            perform(R.string.admin_safety_decided) {
                                                                model.write("safety.decide:${row.id}:REMOVED:$body") { key ->
                                                                    model.gateway.decideSafetyReport(row.id, "REMOVED", body, key)
                                                                }
                                                            }
                                                        }
                                                    },
                                                )
                                                AdminButton(
                                                    textRes = R.string.admin_safety_reject,
                                                    primary = false,
                                                    enabled = AdminLimits.longEnough(note.value, AdminLimits.SAFETY_NOTE_MIN) && !model.busy,
                                                    onClick = {
                                                        val body = note.value.trim()
                                                        confirm(AdminConfirmations.safetyReject) {
                                                            perform(R.string.admin_safety_decided) {
                                                                model.write("safety.decide:${row.id}:REJECTED:$body") { key ->
                                                                    model.gateway.decideSafetyReport(row.id, "REJECTED", body, key)
                                                                }
                                                            }
                                                        }
                                                    },
                                                )
                                            }
                                        } else {
                                            AdminButton(
                                                textRes = R.string.admin_safety_remove,
                                                primary = false,
                                                onClick = {
                                                    // ADMIN-NOTECLEAR-01: a note written on another report must not
                                                    // become this report's justification.
                                                    if (rowFieldStartsEmpty(openForNote.value, row.id)) note.value = ""
                                                    openForNote.value = row.id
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
            AdminConfirmHost(pendingConfirm.value) { pendingConfirm.value = null }
            StepUpGate(model, pending.value) { pending.value = null }
        }
    }
}
