package eg.edmn.azmn.admin

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.azmnLatinDigits
import kotlinx.coroutines.launch

/**
 * Flutter's `AppBar` at its own measurements: 56 high, `primaryDark` behind it, the title centred at
 * `EdmnType.headerTitle` in `onPrimary` (`packages/edmn_design/lib/src/theme.dart`, `appBarTheme`: backgroundColor
 * `EdmnColors.primaryDark`, foreground `onPrimary`, `centerTitle: true`, `elevation: 0`, titleTextStyle
 * `EdmnType.headerTitle` = 20 / w700 / h1.35).
 */
@Composable
private fun AdminBar(titleRes: Int) {
    Box(
        modifier = Modifier.fillMaxWidth().height(56.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = stringResource(titleRes),
            style = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.W700, lineHeight = 27.sp),
            color = AzmnColors.onPrimary,
        )
    }
}

/**
 * Email + password, then the code. The password screen never says whether an account exists: a wrong pair and an unknown
 * address are the same answer, exactly like the Flutter screen.
 *
 * Laid out as the Flutter screen is: `Scaffold(appBar: AppBar(title: Text(t.appNameAdmin)))` over a `ListView` with 16 of
 * padding that starts at the top (`apps/admin_mobile/lib/src/features/auth/sign_in_screen.dart`).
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

    Column(modifier = Modifier.fillMaxSize()) {
        AdminBar(titleRes = R.string.app_name_admin)
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(AzmnSpacing.screen),
        ) {
            AdminTextField(
                value = identifier.value,
                onValueChange = { identifier.value = it },
                labelRes = R.string.identifier_label,
                enabled = !model.busy,
                ltr = true,
            )
            if (attempted.value && identifier.value.isBlank()) RequiredMessage()
            // Flutter's `SizedBox(height: 12)` between the two fields.
            Spacer(Modifier.height(AzmnSpacing.sm))
            AdminTextField(
                value = password.value,
                onValueChange = { password.value = it },
                labelRes = R.string.password_label,
                enabled = !model.busy,
                ltr = true,
                // PASSWORD-ADMIN-01: the password is a secret on the screen, not just in the request.
                secure = true,
            )
            if (attempted.value && password.value.isEmpty()) RequiredMessage()
            model.failure?.let {
                // Flutter: `SizedBox(height: 12)` then the sentence in `colorScheme.error`.
                Spacer(Modifier.height(AzmnSpacing.sm))
                Text(
                    text = stringResource(errorMessageRes(it.code)),
                    style = AzmnType.body.textStyle(),
                    color = AzmnColors.error,
                )
            }
            // Flutter's `SizedBox(height: 16)` before the button.
            Spacer(Modifier.height(AzmnSpacing.md))
            // Flutter's submit: validate, then send. The button stays enabled until the request starts (and is disabled
            // while it runs), so an empty field is a sentence under it rather than a button that does nothing and says
            // nothing.
            AdminButton(
                textRes = R.string.sign_in,
                onClick = {
                    attempted.value = true
                    if (identifier.value.isNotBlank() && password.value.isNotEmpty()) {
                        scope.launch {
                            model.signIn(identifier.value, password.value)
                            // The server wants a captcha answer: show the challenge, then retry the same sign-in once
                            // with the token. A second refusal, or a closed challenge, leaves the error on the form.
                            val refusal = model.failure
                            if (refusal != null && refusal.captchaRequired && captchaAttempt.begin()) {
                                captchaPage.value = model.captchaPageUrl
                            }
                        }
                    }
                },
                enabled = !model.busy,
            )
            // Declared exception (owner, Issue #7): the privacy policy must be reachable before sign-in for store review,
            // and a reviewer has no admin account. Flutter's admin sign-in has no such button.
            Spacer(Modifier.height(AzmnSpacing.sm))
            AdminButton(textRes = R.string.legal, onClick = { model.openLegal() }, primary = false)
        }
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
 *
 * Order, type and spacing copy `apps/admin_mobile/lib/src/features/auth/mfa_screen.dart`: the enrolment block first
 * (`mfaEnrollHint` in `secondary`, then the secret in a monospace 16 that can be selected, then 16), then
 * `mfaEnterCode`, 8, the code field, the error, 8, and the verify button. Flutter draws no spinner while it submits -- it
 * only disables the button -- so there is none here either.
 */
@Composable
fun MfaScreen(model: AdminModel) {
    val scope = rememberCoroutineScope()
    val code = remember { mutableStateOf("") }

    Column(modifier = Modifier.fillMaxSize()) {
        AdminBar(titleRes = R.string.mfa_title)
        Column(
            modifier = Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(AzmnSpacing.screen),
        ) {
            val secret = model.totpSecret
            if (secret != null) {
                Text(
                    text = stringResource(R.string.mfa_enroll_hint),
                    style = AzmnType.secondary.textStyle(),
                    color = AzmnColors.textSecondary,
                )
                Spacer(Modifier.height(AzmnSpacing.xs))
                // Flutter: `SelectableText(secret, style: TextStyle(fontFamily: 'monospace', fontSize: 16))`.
                SelectionContainer {
                    Text(
                        text = secret,
                        style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp),
                        color = AzmnColors.textPrimary,
                    )
                }
                Spacer(Modifier.height(AzmnSpacing.md))
            }
            Text(
                text = stringResource(R.string.mfa_enter_code),
                style = AzmnType.body.textStyle(),
                color = AzmnColors.textPrimary,
            )
            Spacer(Modifier.height(AzmnSpacing.xs))
            AdminTextField(
                value = code.value,
                // ADMIN-CODES-01: the number pad types ٠١٢٣ on an Arabic keyboard and the server takes ^\d{6}$.
                onValueChange = { code.value = azmnLatinDigits(it).filter { c -> c in '0'..'9' }.take(AdminLimits.MFA_CODE_LENGTH) },
                labelRes = R.string.code_hint,
                enabled = !model.busy,
                numeric = true,
            )
            // ADMIN-CODES-01: the button stays off for a code that is not six digits, and this says why instead of
            // leaving a dead button with no explanation.
            if (code.value.isNotEmpty() && !AdminLimits.isMfaCode(code.value)) {
                Text(
                    text = stringResource(R.string.admin_code_not_six),
                    style = AzmnType.secondary.textStyle(),
                    color = AzmnColors.error,
                )
            }
            model.failure?.let {
                Text(
                    text = stringResource(errorMessageRes(it.code)),
                    style = AzmnType.body.textStyle(),
                    color = AzmnColors.error,
                )
                // ADMIN-REVIEW b.2: a refused code is most often one that rolled over while it was typed; say what to do.
                Text(
                    text = stringResource(R.string.mfa_code_changes_hint),
                    style = AzmnType.secondary.textStyle(),
                    color = AzmnColors.textSecondary,
                )
            }
            // Flutter's `SizedBox(height: 8)` before the button.
            Spacer(Modifier.height(AzmnSpacing.xs))
            AdminButton(
                textRes = R.string.verify,
                onClick = { scope.launch { model.verify(code.value) } },
                enabled = !model.busy && AdminLimits.isMfaCode(code.value),
            )
            // Declared exception (owner, Issue #7): a user stuck at MFA keeps a way out. Flutter's MFA screen has only the
            // code field and the verify button.
            Spacer(Modifier.height(AzmnSpacing.sm))
            AdminButton(
                textRes = R.string.sign_out,
                onClick = { scope.launch { model.signOut() } },
                primary = false,
            )
        }
    }
}
