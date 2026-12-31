package eg.edmn.azmn.admin

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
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
 * Sign a customer out of every device: the support action behind "my phone was stolen". The user id and the reason are
 * typed by the admin, and the server asks for a fresh code before it acts (step-up).
 */
@Composable
fun RevokeSessionsScreen(model: AdminModel, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    val userId = remember { mutableStateOf("") }
    val reason = remember { mutableStateOf("") }
    val failure = remember { mutableStateOf<AdminFailure?>(null) }
    val revoked = remember { mutableStateOf<Int?>(null) }
    val pending = remember { mutableStateOf<(() -> Unit)?>(null) }
    val pendingConfirm = remember { mutableStateOf<ConfirmRequest?>(null) }

    /** ADMIN-CONFIRM-01: cutting another account's sessions asks first; the request keeps the action. */
    fun confirm(confirmation: AdminConfirmation, action: () -> Unit) {
        pendingConfirm.value = ConfirmRequest(confirmation, action)
    }

    fun submit() {
        failure.value = null
        revoked.value = null
        scope.launch {
            try {
                val who = userId.value.trim()
                val why = reason.value.trim()
                revoked.value = model.write("sessions.revoke-user:$who:$why") { key ->
                    model.gateway.revokeUserSessions(who, why, key)
                }
                pending.value = null
            } catch (e: AdminFailure) {
                if (e.code == "step_up_required") {
                    pending.value = { submit() }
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
        // ADMIN-REVIEW 2.10: the screen is named for what it does to a customer, not after its button.
        title = stringResource(R.string.revoke_user_sessions_title),
        onBack = onBack,
        // `revoke_user_sessions_screen.dart:62` - `ListView(padding: EdgeInsetsDirectional.all(16))`, top included,
        // so the 16 goes on the scrolling column below and scrolls with the fields.
        contentPadding = PaddingValues(0.dp),
    ) {
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(AzmnSpacing.md),
        ) {
            AdminTextField(value = userId.value, onValueChange = { userId.value = it }, labelRes = R.string.admin_field_customer, ltr = true)
            // ADMIN-CODES-01: the spec declares this path parameter as a UUID. A typo is a sentence here rather than a
            // server refusal that says nothing about which field is wrong.
            if (userId.value.isNotBlank() && !AdminLimits.isUserId(userId.value)) {
                Text(
                    text = stringResource(R.string.admin_user_not_uuid),
                    style = AzmnType.secondary.textStyle(),
                    color = AzmnColors.error,
                )
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            AdminTextField(value = reason.value, onValueChange = { reason.value = it.take(AdminLimits.REVOKE_REASON_MAX) }, labelRes = R.string.admin_field_reason, singleLine = false)
            Spacer(Modifier.height(AzmnSpacing.md))
            AdminButton(
                textRes = R.string.sign_out_other_devices,
                danger = true,
                enabled = AdminLimits.isUserId(userId.value) && AdminLimits.longEnough(reason.value, AdminLimits.REVOKE_REASON_MIN) && !model.busy,
                onClick = { confirm(AdminConfirmations.revokeUser) { submit() } },
            )
            val count = revoked.value
            if (count != null) {
                Spacer(Modifier.height(AzmnSpacing.sm))
                AdminCard {
                    Column {
                        Text(
                            // ADMIN-POLISH-01: one sentence. The plural already carries the count, and the second Text
                            // under it printed the same number again in the price style.
                            westernPlural(R.plurals.signed_out_others, count),
                            style = AzmnType.body.textStyle(),
                            color = AzmnColors.textPrimary,
                        )
                    }
                }
            }
            val current = failure.value
            if (current != null) {
                Spacer(Modifier.height(AzmnSpacing.sm))
                AdminError(current) { failure.value = null }
            }
            Spacer(Modifier.height(AzmnSpacing.md))
            AdminConfirmHost(pendingConfirm.value) { pendingConfirm.value = null }
            StepUpGate(model, pending.value) { pending.value = null }
        }
    }
}
