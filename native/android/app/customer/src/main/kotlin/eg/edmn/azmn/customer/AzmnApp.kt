package eg.edmn.azmn.customer

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import eg.edmn.azmn.core.design.AzmnTheme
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
    LaunchedEffect(state) { state.restore() }

    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
        AzmnTheme {
            Surface(modifier = Modifier.fillMaxSize()) {
                when {
                    !state.ready -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator()
                    }

                    state.session == null -> LoginScreen(state)
                    else -> MeScreen(state)
                }
            }
        }
    }
}
