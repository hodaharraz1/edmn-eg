package eg.edmn.azmn.admin

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnTheme

/**
 * The app's root: the theme, the gate, and the route stack.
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

    AzmnTheme {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(AzmnColors.background),
        ) {
            when (model.phase) {
                AdminPhase.signedOut -> LoginScreen(model)
                AdminPhase.needsMfa -> MfaScreen(model)
                AdminPhase.ready -> AdminShell(model)
            }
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
    }
}
