package eg.edmn.azmn.customer

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnTheme
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import kotlinx.coroutines.launch
import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.session.SessionManager

/**
 * The root of the app: the theme, then one of two surfaces.
 *
 * Arabic is the default and RTL is forced here, not left to the device locale — the Flutter app is Arabic-first and the
 * generated strings are Arabic in `values/`, so a phone set to English must still lay out right-to-left (D1: same
 * structure, native idiom).
 */
@Composable
fun AzmnApp(sessions: SessionManager, api: AzmnApi, appVersion: String) {
    val state = remember { AppState(sessions, api, appVersion) }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    // The onboarding flag is read once, at first composition, the way Flutter reads appPrefs at boot.
    var onboarded by remember { mutableStateOf(AppOnboarding.isOnboarded(context)) }
    var openLogin by remember { mutableStateOf(false) }
    LaunchedEffect(state) { state.restore() }
    // The gate is read on the first frame, before anyone signs in: the server decides, the app only obeys.
    LaunchedEffect(state) { state.loadAppConfig() }

    // Right to left in Arabic, left to right in English. Always right to left, English screens came out mirrored:
    // text on the right, the back arrow pointing away, the tabs in reverse and "?Forgot your password"
    // (the English screens tour, run 52512071433). The language is the one AppLanguage.wrap gave the activity.
    val direction = if (eg.edmn.azmn.core.design.AzmnLocale.languageCode == AppLanguage.ENGLISH) LayoutDirection.Ltr else LayoutDirection.Rtl
    CompositionLocalProvider(LocalLayoutDirection provides direction) {
        AzmnTheme {
            Surface(modifier = Modifier.fillMaxSize()) {
                when {
                    !state.ready -> AzmnSplash()

                    // Flutter sends a buyer who has never finished the board's pages to /onboarding before the app:
                    // a signed-in buyer skips it, because the pages are an introduction, not a gate.
                    !onboarded && state.session == null -> OnboardingScreen(
                        onFinish = { wantsLogin ->
                            AppOnboarding.finish(context)
                            onboarded = true
                            openLogin = wantsLogin
                        }
                    )

                    state.blockReason != null -> BlockedSurface(
                        reason = state.blockReason.orEmpty(),
                        onRetry = { scope.launch { state.loadAppConfig() } },
                    )

                    else -> AppShell(state, startAtLogin = openLogin)
                }
            }
        }
    }
}

/**
 * The whole app, replaced by one sentence: the store needs an update, or the platform is under maintenance. The update
 * case has no retry - nothing on the phone can make the store carry a newer build - and maintenance does, because it is
 * the only way out of that screen without restarting the app.
 */
@Composable
private fun BlockedSurface(reason: String, onRetry: () -> Unit) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Column(
            modifier = Modifier.padding(AzmnSpacing.screen),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            Text(
                text = stringResource(if (reason == "update") R.string.update_required_title else R.string.maintenance_title),
                style = AzmnType.pageTitle.toTextStyle(),
                color = AzmnColors.textPrimary,
                textAlign = TextAlign.Center,
            )
            Text(
                text = stringResource(if (reason == "update") R.string.update_required_body else R.string.maintenance_body),
                style = AzmnType.body.toTextStyle(),
                color = AzmnColors.textSecondary,
                textAlign = TextAlign.Center,
            )
            if (reason != "update") {
                AzmnSecondaryButton(label = stringResource(R.string.retry), modifier = Modifier.fillMaxWidth(), onClick = onRetry)
            }
        }
    }
}
