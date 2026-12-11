package eg.edmn.azmn.admin

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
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
import eg.edmn.azmn.core.design.AzmnSpinner
import eg.edmn.azmn.core.design.AzmnType
import kotlinx.coroutines.launch

/**
 * Email + password, then the code. The password screen never says whether an account exists: a wrong pair and an unknown
 * address are the same answer, exactly like the Flutter screen.
 */
@Composable
fun LoginScreen(model: AdminModel) {
    val scope = rememberCoroutineScope()
    val identifier = remember { mutableStateOf("") }
    val password = remember { mutableStateOf("") }
    // Set by the first submit. From then on an empty field carries the sentence the Flutter form's validator shows under
    // it, and the button is never greyed for a reason the screen does not say.
    val attempted = remember { mutableStateOf(false) }
    // SEC-194: the challenge is offered once per sign-in, and only when the server asks for one.
    val captchaAttempt = remember { AdminCaptchaAttempt() }
    val captchaPage = remember { mutableStateOf<String?>(null) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(AzmnSpacing.screen),
        verticalArrangement = Arrangement.Center,
    ) {
        Text(stringResource(R.string.app_name_admin), style = AzmnType.pageTitle.textStyle(), color = AzmnColors.textPrimary)
        Spacer(Modifier.height(AzmnSpacing.xl))
        AdminTextField(
            value = identifier.value,
            onValueChange = { identifier.value = it },
            labelRes = R.string.identifier_label,
            enabled = !model.busy,
            ltr = true,
        )
        if (attempted.value && identifier.value.isBlank()) RequiredMessage()
        Spacer(Modifier.height(AzmnSpacing.sm))
        AdminTextField(
            value = password.value,
            onValueChange = { password.value = it },
            labelRes = R.string.password_label,
            enabled = !model.busy,
            ltr = true,
        )
        if (attempted.value && password.value.isEmpty()) RequiredMessage()
        model.failure?.let {
            Spacer(Modifier.height(AzmnSpacing.sm))
            Text(
                text = stringResource(errorMessageRes(it.code)),
                style = AzmnType.body.textStyle(),
                color = AzmnColors.error,
            )
        }
        Spacer(Modifier.height(AzmnSpacing.lg))
        // Flutter's submit: validate, then send. The button stays enabled until the request starts (and is disabled while
        // it runs), so an empty field is a sentence under it rather than a button that does nothing and says nothing.
        AdminButton(
            textRes = R.string.sign_in,
            onClick = {
                attempted.value = true
                if (identifier.value.isNotBlank() && password.value.isNotEmpty()) {
                    scope.launch {
                        model.signIn(identifier.value, password.value)
                        // The server wants a captcha answer: show the challenge, then retry the same sign-in once with
                        // the token. A second refusal, or a closed challenge, leaves the error on the form.
                        val refusal = model.failure
                        if (refusal != null && refusal.captchaRequired && captchaAttempt.begin()) {
                            captchaPage.value = model.captchaPageUrl
                        }
                    }
                }
            },
            enabled = !model.busy,
        )
        // The terms are public, so they are readable before signing in: the store review asks for the privacy policy
        // inside the app, and a reviewer has no admin account.
        Spacer(Modifier.height(AzmnSpacing.sm))
        AdminButton(textRes = R.string.legal, onClick = { model.openLegal() }, primary = false)
    }
    captchaPage.value?.let { page ->
        CaptchaSheet(pageUrl = page) { token ->
            captchaPage.value = null
            if (token != null) {
                scope.launch { model.signIn(identifier.value, password.value, token) }
            }
        }
    }
}

/** The sentence the Flutter form's validator puts under an empty field, in the same place. */
@Composable
private fun RequiredMessage() {
    Text(
        text = stringResource(R.string.field_required),
        style = AzmnType.secondary.textStyle(),
        color = AzmnColors.error,
    )
}

/**
 * The second factor. An account with no authenticator sees the enrolment secret once (the server never shows it again),
 * so it is drawn here and only here; the code field is what moves the app to `ready`.
 */
@Composable
fun MfaScreen(model: AdminModel) {
    val scope = rememberCoroutineScope()
    val code = remember { mutableStateOf("") }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(AzmnSpacing.screen),
        verticalArrangement = Arrangement.Center,
    ) {
        Text(stringResource(R.string.mfa_title), style = AzmnType.pageTitle.textStyle(), color = AzmnColors.textPrimary)
        Spacer(Modifier.height(AzmnSpacing.xs))
        Text(stringResource(R.string.mfa_enter_code), style = AzmnType.body.textStyle(), color = AzmnColors.textSecondary)
        val secret = model.totpSecret
        if (secret != null) {
            Spacer(Modifier.height(AzmnSpacing.md))
            AdminCard {
                Column(Modifier.fillMaxWidth()) {
                    Text(stringResource(R.string.mfa_enroll_hint), style = AzmnType.secondary.textStyle(), color = AzmnColors.textSecondary)
                    Spacer(Modifier.height(AzmnSpacing.xs))
                    LtrText(text = secret, style = AzmnType.bodyStrong.textStyle())
                }
            }
        }
        Spacer(Modifier.height(AzmnSpacing.md))
        AdminTextField(
            value = code.value,
            onValueChange = { code.value = it },
            labelRes = R.string.code_hint,
            enabled = !model.busy,
            numeric = true,
        )
        model.failure?.let {
            Spacer(Modifier.height(AzmnSpacing.sm))
            Text(
                text = stringResource(errorMessageRes(it.code)),
                style = AzmnType.body.textStyle(),
                color = AzmnColors.error,
            )
        }
        Spacer(Modifier.height(AzmnSpacing.lg))
        if (model.busy) {
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                // Every admin loading state in Flutter is a bare `CircularProgressIndicator()`
                // (`apps/admin_mobile/lib/src/features/home/home_screen.dart:41`): 36 across, stroke 4, theme primary.
                // NOTE: Flutter's MFA screen draws nothing at all while it submits -- it only disables the button
                // (`apps/admin_mobile/lib/src/features/auth/mfa_screen.dart`, `_busy ? null : _verify`). This block is a
                // native-only addition, and NATIVE-ADMIN-AUTH-2 removes it.
                AzmnSpinner()
            }
        } else {
            AdminButton(
                textRes = R.string.verify,
                onClick = { scope.launch { model.verify(code.value) } },
                enabled = AdminLimits.isMfaCode(code.value),
            )
            Spacer(Modifier.height(AzmnSpacing.sm))
            AdminButton(
                textRes = R.string.sign_out,
                onClick = { scope.launch { model.signOut() } },
                primary = false,
            )
        }
    }
}
