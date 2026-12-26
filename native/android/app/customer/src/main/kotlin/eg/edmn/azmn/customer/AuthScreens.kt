package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import eg.edmn.azmn.core.design.azmnLatinDigits
import eg.edmn.azmn.core.design.AzmnCheckboxRow
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import kotlinx.coroutines.launch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton

/**
 * Registration, password recovery and phone/email verification: the rest of the auth phase NATIVE-01 left out.
 *
 * Same split as the Flutter screens: a screen holds only what the user typed and the problem code that came back; the
 * call itself goes through [AppState], so no composable talks to the API and every refusal is a code that becomes a
 * string resource. Nothing here invents copy: every sentence is a key from the ARB.
 */

/** The registration form: name, email, phone, password twice, the marketing choice, then the account is created. */
@Composable
fun RegisterScreen(state: AppState, onDone: () -> Unit, onBack: () -> Unit, onLegal: () -> Unit = {}) {
    val scope = rememberCoroutineScope()
    var fullName by remember { mutableStateOf("") }
    var email by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var confirm by remember { mutableStateOf("") }
    var marketing by remember { mutableStateOf(false) }
    var showRequired by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }

    val nameBlank = fullName.isBlank()
    val emailBlank = email.isBlank()
    val phoneBlank = phone.isBlank()
    val passwordShort = password.length < 8
    val mismatch = confirm != password
    val canSubmit = !nameBlank && !emailBlank && !phoneBlank && !passwordShort && !mismatch

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(AzmnColors.background)
            .verticalScroll(rememberScrollState())
            .padding(AzmnSpacing.screen),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
    ) {
        Text(text = stringResource(R.string.register_title), style = AzmnType.pageTitle.toTextStyle(), color = AzmnColors.textPrimary)
        AzmnField(
            value = fullName,
            onValueChange = { fullName = it },
            label = stringResource(R.string.full_name_hint),
            isError = showRequired && nameBlank,
            supporting = if (showRequired && nameBlank) stringResource(R.string.field_required) else null,
        )
        // Flutter's register screen puts the phone before the email (`sign_in_screen.dart:276-296`) and its hint is
        // `phoneOnlyHint` (`:279`), not the sign-in screen's `phoneHint`.
        AzmnField(
            value = phone,
            onValueChange = { phone = azmnLatinDigits(it) },
            label = stringResource(R.string.phone_only_hint),
            keyboardType = KeyboardType.Phone,
            isError = showRequired && phoneBlank,
            supporting = if (showRequired && phoneBlank) stringResource(R.string.field_required) else null,
        )
        AzmnField(
            value = email,
            onValueChange = { email = it },
            label = stringResource(R.string.email_hint),
            keyboardType = KeyboardType.Email,
            isError = showRequired && emailBlank,
            supporting = if (showRequired && emailBlank) stringResource(R.string.field_required) else null,
        )
        AzmnField(
            value = password,
            onValueChange = { password = it },
            label = stringResource(R.string.password_label),
            obscure = true,
            isError = showRequired && passwordShort,
            supporting = when {
                showRequired && password.isEmpty() -> stringResource(R.string.field_required)
                password.isNotEmpty() && passwordShort -> stringResource(R.string.password_too_short)
                else -> stringResource(R.string.password_rules)
            },
        )
        AzmnField(
            value = confirm,
            onValueChange = { confirm = it },
            label = stringResource(R.string.confirm_password_hint),
            obscure = true,
            isError = confirm.isNotEmpty() && mismatch,
            supporting = if (confirm.isNotEmpty() && mismatch) stringResource(R.string.passwords_do_not_match) else null,
        )
        AzmnCheckboxRow(
            checked = marketing,
            onCheckedChange = { marketing = it },
            label = stringResource(R.string.marketing_consent_label),
        )
        AzmnNotice(message = stringResource(R.string.accept_terms), tone = AzmnTone.Info)
        // The terms themselves, read from the server: the notice above only says that continuing accepts them.
        TextButton(onClick = onLegal) {
            Text(
                stringResource(R.string.legal),
                style = AzmnType.body.toTextStyle(),
                color = AzmnColors.primary,
            )
        }
        val shown = failure ?: state.error
        if (shown != null) {
            AzmnNotice(message = stringResource(errorText(shown)), tone = AzmnTone.Danger)
        }
        AzmnPrimaryButton(
            label = stringResource(R.string.continue_label),
            loading = state.busy,
            onClick = {
                showRequired = true
                if (canSubmit) {
                    failure = null
                    scope.launch {
                        state.register(fullName, email, phone, password, marketing)
                        if (state.session != null) onDone() else failure = state.error
                    }
                }
            },
        )
        AzmnSecondaryButton(label = stringResource(R.string.sign_in), onClick = onBack)
    }
}

/** Forgot password: one identifier in, one recovery link out. The screen says a link was sent, never that it arrived. */
@Composable
fun ForgotPasswordScreen(state: AppState, onBack: () -> Unit, onHaveLink: () -> Unit) {
    val scope = rememberCoroutineScope()
    var identifier by remember { mutableStateOf("") }
    var sent by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(AzmnColors.background)
            .padding(AzmnSpacing.screen),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
    ) {
        Text(text = stringResource(R.string.forgot_title), style = AzmnType.pageTitle.toTextStyle(), color = AzmnColors.textPrimary)
        Text(text = stringResource(R.string.forgot_body), style = AzmnType.body.toTextStyle(), color = AzmnColors.textSecondary)
        if (sent) {
            AzmnNotice(message = stringResource(R.string.reset_link_sent), tone = AzmnTone.Success)
        }
        AzmnField(
            value = identifier,
            onValueChange = { identifier = it },
            label = stringResource(R.string.phone_hint),
            keyboardType = KeyboardType.Email,
        )
        failure?.let { AzmnNotice(message = stringResource(errorText(it)), tone = AzmnTone.Danger) }
        AzmnPrimaryButton(
            label = stringResource(R.string.send_reset_link),
            loading = state.busy,
            onClick = {
                if (identifier.isBlank()) {
                    failure = "validation"
                    return@AzmnPrimaryButton
                }
                scope.launch {
                    failure = state.requestPasswordReset(identifier)
                    sent = failure == null
                }
            },
        )
        AzmnSecondaryButton(label = stringResource(R.string.have_reset_link), onClick = onHaveLink)
        TextButton(onClick = onBack) { Text(text = stringResource(R.string.sign_in), style = AzmnType.secondary.toTextStyle()) }
    }
}

/**
 * The new password, with the token the recovery link carried. The token is the route's parameter, so this screen cannot
 * be reached without one; an expired or used token comes back as a code and is shown as its own line.
 */
@Composable
fun ResetPasswordScreen(state: AppState, token: String?, onBack: () -> Unit, onDone: () -> Unit) {
    val scope = rememberCoroutineScope()
    var newPassword by remember { mutableStateOf("") }
    var confirm by remember { mutableStateOf("") }
    var done by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    val mismatch = confirm.isNotEmpty() && confirm != newPassword
    val usable = !token.isNullOrBlank()

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(AzmnColors.background)
            .verticalScroll(rememberScrollState())
            .padding(AzmnSpacing.screen),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
    ) {
        Text(text = stringResource(R.string.reset_password_title), style = AzmnType.pageTitle.toTextStyle(), color = AzmnColors.textPrimary)
        Text(text = stringResource(R.string.reset_password_body), style = AzmnType.body.toTextStyle(), color = AzmnColors.textSecondary)
        if (!usable) {
            AzmnNotice(message = stringResource(R.string.reset_link_invalid), tone = AzmnTone.Danger)
        }
        if (done) {
            AzmnNotice(message = stringResource(R.string.password_changed), tone = AzmnTone.Success)
        }
        AzmnField(
            value = newPassword,
            onValueChange = { newPassword = it },
            label = stringResource(R.string.new_password_hint),
            obscure = true,
            supporting = stringResource(R.string.password_rules),
        )
        AzmnField(
            value = confirm,
            onValueChange = { confirm = it },
            label = stringResource(R.string.confirm_password_hint),
            obscure = true,
            isError = mismatch,
            supporting = if (mismatch) stringResource(R.string.passwords_do_not_match) else null,
        )
        failure?.let { AzmnNotice(message = stringResource(errorText(it)), tone = AzmnTone.Danger) }
        AzmnPrimaryButton(
            label = stringResource(R.string.save_new_password),
            loading = state.busy,
            enabled = usable,
            onClick = {
                if (newPassword.isEmpty() || mismatch) {
                    failure = "validation"
                    return@AzmnPrimaryButton
                }
                scope.launch {
                    val problem = token?.let { state.resetPassword(it, newPassword) }
                    failure = problem
                    if (problem == null) {
                        done = true
                        onDone()
                    }
                }
            },
        )
        TextButton(onClick = onBack) { Text(text = stringResource(R.string.sign_in), style = AzmnType.secondary.toTextStyle()) }
    }
}

/**
 * The six-digit code, for the phone or for the email. Resending is the same call the screen started with, so a wrong
 * code costs a tap, not a trip back.
 */
@Composable
fun VerifyScreen(state: AppState, channel: String, onBack: () -> Unit, onVerified: () -> Unit) {
    val scope = rememberCoroutineScope()
    var code by remember { mutableStateOf("") }
    var sent by remember { mutableStateOf(false) }
    var verified by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    val isPhone = channel == "PHONE"

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(AzmnColors.background)
            .padding(AzmnSpacing.screen),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
    ) {
        Text(text = stringResource(R.string.verify_title), style = AzmnType.pageTitle.toTextStyle(), color = AzmnColors.textPrimary)
        Text(
            text = stringResource(if (isPhone) R.string.verify_phone_body else R.string.verify_email_body),
            style = AzmnType.body.toTextStyle(),
            color = AzmnColors.textSecondary,
        )
        if (sent) AzmnNotice(message = stringResource(R.string.code_sent), tone = AzmnTone.Success)
        if (verified) AzmnNotice(message = stringResource(R.string.verified), tone = AzmnTone.Success)
        AzmnField(
            value = code,
            onValueChange = { code = azmnLatinDigits(it).take(6) },
            label = stringResource(R.string.code_hint),
            keyboardType = KeyboardType.Number,
            maxLength = 6,
        )
        failure?.let { AzmnNotice(message = stringResource(errorText(it)), tone = AzmnTone.Danger) }
        AzmnPrimaryButton(
            label = stringResource(R.string.verify),
            loading = state.busy,
            enabled = code.length == 6,
            onClick = {
                scope.launch {
                    failure = state.confirmVerification(channel, code)
                    if (failure == null) {
                        verified = true
                        onVerified()
                    }
                }
            },
        )
        AzmnSecondaryButton(
            label = stringResource(R.string.resend_code),
            onClick = {
                scope.launch {
                    failure = state.sendVerification(channel)
                    sent = failure == null
                }
            },
        )
        TextButton(onClick = onBack) { Text(text = stringResource(R.string.continue_label), style = AzmnType.secondary.toTextStyle()) }
    }
}
