package eg.edmn.azmn.customer

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnSpinner
import kotlinx.coroutines.launch

/**
 * The sign-in screen, matching the Flutter one screen-for-screen: title and subtitle, the identifier field (the hint is
 * the phone hint, the server accepts an email or a phone in the same field), the password field, the forgot-password
 * link, the error notice, then the sign-in button. The social buttons, guest entry and the register link are NATIVE-02's
 * scope (the full auth phase) and are not drawn here rather than drawn dead.
 */
@Composable
fun LoginScreen(
    state: AppState,
    onRegister: () -> Unit = {},
    onForgot: () -> Unit = {},
    onGuest: (() -> Unit)? = null,
) {
    var identifier by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var showRequired by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    val identifierBlank = identifier.isBlank()
    val passwordBlank = password.isBlank()

    Surface(modifier = Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
        Column(
            // FIX-LOGINTITLE-01: the window is edge to edge, and this screen applied no insets, so the title sat under
            // the clock at rest and slid under it on a scroll, and the keyboard could cover the fields. The status-bar
            // and IME insets are applied outside the scroll, so the content stops at the clock in every scroll position.
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xl),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.height(AzmnSpacing.xxl))
            Text(
                text = stringResource(R.string.welcome_title),
                style = MaterialTheme.typography.titleLarge,
                color = AzmnColors.textPrimary,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(AzmnSpacing.xs))
            Text(
                text = stringResource(R.string.welcome_subtitle),
                style = MaterialTheme.typography.bodyMedium,
                color = AzmnColors.textSecondary,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(AzmnSpacing.xl))

            OutlinedTextField(
                value = identifier,
                onValueChange = { identifier = it },
                modifier = Modifier.fillMaxWidth(),
                label = { Text(stringResource(R.string.phone_hint)) },
                singleLine = true,
                isError = showRequired && identifierBlank,
                shape = androidx.compose.foundation.shape.RoundedCornerShape(AzmnRadii.field),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next),
                supportingText = if (showRequired && identifierBlank) {
                    { Text(stringResource(R.string.field_required)) }
                } else {
                    null
                },
            )
            Spacer(Modifier.height(AzmnSpacing.sm))
            OutlinedTextField(
                value = password,
                onValueChange = { password = it },
                modifier = Modifier.fillMaxWidth(),
                label = { Text(stringResource(R.string.password_label)) },
                singleLine = true,
                isError = showRequired && passwordBlank,
                visualTransformation = PasswordVisualTransformation(),
                shape = androidx.compose.foundation.shape.RoundedCornerShape(AzmnRadii.field),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done),
                supportingText = if (showRequired && passwordBlank) {
                    { Text(stringResource(R.string.field_required)) }
                } else {
                    null
                },
            )

            if (state.error != null) {
                Spacer(Modifier.height(AzmnSpacing.sm))
                Text(
                    text = stringResource(errorText(state.error)),
                    style = MaterialTheme.typography.bodyMedium,
                    color = AzmnColors.error,
                    modifier = Modifier.fillMaxWidth(),
                )
            }

            Spacer(Modifier.height(AzmnSpacing.lg))
            Button(
                onClick = {
                    showRequired = true
                    if (!identifierBlank && !passwordBlank) {
                        scope.launch { state.signIn(identifier, password) }
                    }
                },
                enabled = !state.busy,
                shape = androidx.compose.foundation.shape.RoundedCornerShape(AzmnRadii.button),
                modifier = Modifier
                    .fillMaxWidth()
                    .height(AzmnSizes.buttonHeight),
            ) {
                if (state.busy) {
                    // Flutter's sign-in button is an `EdmnPrimaryButton`: 22 across, stroke 2.4, `EdmnColors.disabled`
                    // (`packages/edmn_design/lib/src/components/controls.dart:38-44`, used at
                    // `apps/customer_mobile/lib/src/features/auth/sign_in_screen.dart:192`).
                    AzmnSpinner(size = 22.dp, stroke = 2.4.dp, color = AzmnColors.disabled)
                } else {
                    Text(stringResource(R.string.sign_in), style = MaterialTheme.typography.labelLarge)
                }
            }
            Spacer(Modifier.height(AzmnSpacing.md))
            Text(
                text = stringResource(R.string.forgot_password),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.align(Alignment.Start).clickable(onClick = onForgot),
            )
            Spacer(Modifier.height(AzmnSpacing.lg))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(text = stringResource(R.string.no_account), style = MaterialTheme.typography.bodyMedium, color = AzmnColors.textSecondary)
                Spacer(Modifier.width(AzmnSpacing.xxs))
                Text(
                    text = stringResource(R.string.create_account),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.clickable(onClick = onRegister),
                )
            }
            if (onGuest != null) {
                Spacer(Modifier.height(AzmnSpacing.md))
                androidx.compose.material3.TextButton(onClick = onGuest) { Text(stringResource(R.string.continue_as_guest)) }
            }
        }
    }
}

/** Server problem codes → the app's own strings. Unknown codes fall back to the generic network line. */
/**
 * FIX-ERRTEXT-01: the fallback used to be the network line, so a conflict, a validation refusal, an insufficient stock or a
 * status this build cannot read all told the user to check the connection. The list is `errors.dart` in
 * `packages/edmn_design`; `network` is the only code that says that now, and a code this build does not know says the
 * generic line. Each module keeps its own copy because `R.string` belongs to the module that reads it (`core/strings` is
 * resources only), which is the same reason the mapper was already repeated here.
 */
fun errorText(code: String?): Int = when (code) {
    "unauthenticated" -> R.string.error_unauthenticated
    "validation_failed", "validation" -> R.string.error_validation
    "forbidden" -> R.string.error_forbidden
    "not_found" -> R.string.error_not_found
    "conflict" -> R.string.error_conflict
    "invalid_state" -> R.string.error_invalid_state
    "insufficient_stock" -> R.string.error_insufficient_stock
    "insufficient_balance" -> R.string.error_insufficient_balance
    "rate_limited" -> R.string.error_rate_limited
    "idempotency_in_progress", "idempotency_key_reused" -> R.string.error_idempotency
    "mfa_required" -> R.string.error_mfa_required
    "step_up_required" -> R.string.error_step_up_required
    "identity_required" -> R.string.error_identity_required
    "seller_required" -> R.string.error_seller_required
    "feature_disabled" -> R.string.error_feature_disabled
    "server_error", "internal_error" -> R.string.error_internal
    "network" -> R.string.error_network
    else -> R.string.error_unknown
}
