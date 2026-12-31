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
 * The admin's own sessions: the phone in their hand, plus every other device still holding a token. Signing the others
 * out is the first thing to do after a lost device, so it is one button at the top rather than a per-row decision.
 */
@Composable
fun SessionsScreen(model: AdminModel, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    val reload = remember { mutableStateOf(0) }
    val failure = remember { mutableStateOf<AdminFailure?>(null) }
    val doneRes = remember { mutableStateOf(0) }
    val pending = remember { mutableStateOf<(() -> Unit)?>(null) }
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

    AdminScreen(title = stringResource(R.string.devices), onBack = onBack) {
        Column(Modifier.fillMaxSize()) {
            if (doneRes.value != 0) AdminNotice(doneRes.value, Tone.success)
            val current = failure.value
            if (current != null) AdminError(current) { failure.value = null }
            LoadOnce("sessions-${reload.value}", { model.gateway.mySessions() }) { rows ->
                // ADMIN-REVIEW 2.7: the button only shows while another device still holds a session.
                if (rows.any { !it.current }) {
                    AdminButton(
                        textRes = R.string.sign_out_other_devices,
                        primary = false,
                        enabled = !model.busy,
                        onClick = {
                            // The plural key needs a real count and this endpoint returns none, so the notice says done
                            // rather than inventing a number.
                            confirm(AdminConfirmations.revokeOthers) {
                                perform(R.string.sign_out_others_done) {
                                    model.write("sessions.revoke-others") { key ->
                                        model.gateway.revokeMyOtherSessions(key)
                                    }
                                }
                            }
                        },
                    )
                    Spacer(Modifier.height(AzmnSpacing.xs))
                }
                if (rows.isEmpty()) {
                    AdminEmpty()
                } else {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
                        contentPadding = PaddingValues(bottom = AzmnSpacing.xxl),
                    ) {
                        items(rows, key = { it.id }) { session ->
                            AdminCard {
                                Column(Modifier.fillMaxWidth()) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            text = session.device?.takeIf { it.isNotBlank() } ?: stringResource(R.string.admin_unknown_device),
                                            style = AzmnType.cardTitle.textStyle(),
                                            color = AzmnColors.textPrimary,
                                            modifier = Modifier.weight(1f),
                                        )
                                        if (session.current) {
                                            Text(
                                                text = stringResource(R.string.this_device),
                                                style = AzmnType.caption.textStyle(),
                                                color = AzmnColors.success,
                                            )
                                        }
                                    }
                                    val seen = session.lastSeenAt ?: session.createdAt
                                    if (seen != null) {
                                        Text(
                                            text = formatTime(seen),
                                            style = AzmnType.secondary.textStyle(),
                                            color = AzmnColors.textSecondary,
                                        )
                                    }
                                    if (!session.current) {
                                        Spacer(Modifier.height(AzmnSpacing.xs))
                                        AdminButton(
                                            textRes = R.string.sign_out_device,
                                            primary = false,
                                            enabled = !model.busy,
                                            onClick = {
                                                confirm(AdminConfirmations.revokeSession) {
                                                    perform(R.string.admin_tab_done) {
                                                        model.write("sessions.revoke:${session.id}") { key ->
                                                            model.gateway.revokeMySession(session.id, key)
                                                        }
                                                    }
                                                }
                                            },
                                        )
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
