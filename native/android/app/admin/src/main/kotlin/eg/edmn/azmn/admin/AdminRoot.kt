package eg.edmn.azmn.admin

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.LayoutDirection
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnTheme
import eg.edmn.azmn.core.design.AzmnType
import kotlinx.coroutines.launch

/**
 * The app's root: the theme, the server gate, and the route stack.
 *
 * [AdminModel] owns the state and this composable only draws it. The model calls back through `onChange` after every
 * change, which bumps a counter; reading that counter in this scope is what makes Compose redraw. Nothing else in the app
 * observes the model, so there is no second source of truth to keep in step.
 */
@Composable
fun AdminRoot(model: AdminModel) {
    val revision = remember { mutableStateOf(0) }
    DisposableEffect(model) {
        model.onChange = { revision.value += 1 }
        onDispose { model.onChange = null }
    }
    val version = revision.value
    val scope = rememberCoroutineScope()

    // The language in force, and the context every screen below reads its strings from: the home screen's button flips
    // it and this tree redraws in the new language without a restart (AppLanguage explains why not recreate()).
    val language = AppLanguage.current
    val baseContext = LocalContext.current
    val localizedContext = remember(language) { AppLanguage.wrap(baseContext, language) }

    // One read per launch, before any screen: the server decides whether this build may run at all, and whether the
    // platform is in maintenance. A failed read blocks nothing and the app carries on.
    LaunchedEffect(model) { model.loadAppConfig() }

    CompositionLocalProvider(
        LocalContext provides localizedContext,
        LocalLayoutDirection provides if (language == AppLanguage.ENGLISH) LayoutDirection.Ltr else LayoutDirection.Rtl,
    ) {
        AzmnTheme {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .background(AzmnColors.background),
            ) {
                when (model.block) {
                    AdminBlock.UpdateRequired -> BlockedScreen(
                        titleRes = R.string.update_required_title,
                        bodyRes = R.string.update_required_body,
                    )
                    AdminBlock.Maintenance -> BlockedScreen(
                        titleRes = R.string.maintenance_title,
                        bodyRes = R.string.maintenance_body,
                        onRetry = { scope.launch { model.loadAppConfig() } },
                    )
                    AdminBlock.None -> if (model.legalVisible) {
                        // Above the gate on purpose: the terms are public, and Back leaves this screen first.
                        BackHandler { model.closeLegal() }
                        LegalScreen(model, onBack = { model.closeLegal() })
                    } else when (model.phase) {
                        AdminPhase.signedOut -> LoginScreen(model)
                        AdminPhase.needsMfa -> MfaScreen(model)
                        AdminPhase.ready -> AdminShell(model)
                    }
                }
            }
        }
    }
}

/**
 * The screen a blocked app shows: the update notice the Flutter app also shows, or the maintenance notice with a retry
 * that re-reads the config. [bodyRes] 0 means a title on its own.
 */
@Composable
private fun BlockedScreen(titleRes: Int, bodyRes: Int = 0, onRetry: (() -> Unit)? = null) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(AzmnSpacing.screen),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(stringResource(titleRes), style = AzmnType.pageTitle.textStyle(), color = AzmnColors.textPrimary)
        if (bodyRes != 0) {
            Spacer(Modifier.height(AzmnSpacing.xs))
            Text(stringResource(bodyRes), style = AzmnType.body.textStyle(), color = AzmnColors.textSecondary)
        }
        if (onRetry != null) {
            Spacer(Modifier.height(AzmnSpacing.xl))
            AdminButton(R.string.retry, onRetry)
        }
    }
}

/** The signed-in app: one screen per route, and Back walks the stack the model keeps. */
@Composable
private fun AdminShell(model: AdminModel) {
    BackHandler(enabled = model.route !is AdminRoute.Home) { model.pop() }
    when (val route = model.route) {
        AdminRoute.Home -> HomeScreen(model)
        AdminRoute.Dashboard -> DashboardScreen(model, onBack = { model.pop() })
        is AdminRoute.Monitor -> MonitorScreen(model, spec = monitorSpec(route.specId), onBack = { model.pop() })
        is AdminRoute.Detail -> DetailScreen(model, kind = route.kind, id = route.id, onBack = { model.pop() })
        AdminRoute.Safety -> SafetyScreen(model, onBack = { model.pop() })
        AdminRoute.RevokeSessions -> RevokeSessionsScreen(model, onBack = { model.pop() })
        AdminRoute.Sessions -> SessionsScreen(model, onBack = { model.pop() })
        AdminRoute.Classifieds -> ClassifiedsScreen(model, onBack = { model.pop() })
        AdminRoute.DealReleaseQueue -> DealReleaseQueueScreen(model, onBack = { model.pop() })
        AdminRoute.DealReports -> DealReportsScreen(model, onBack = { model.pop() })
        AdminRoute.SafeDealsSettings -> SafeDealsSettingsScreen(model, onBack = { model.pop() })
    }
}
