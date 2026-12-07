package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState

/** The wallet tab. The screen lives in WalletScreens.kt; this file only routes to it. */
object WalletFeature : AzmnFeature {
    override val id: String = "wallet"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        when (route.screen) {
            "root" -> WalletScreen(env.state, env.navigator)
            else -> AzmnMessageState(title = stringResource(R.string.unavailable))
        }
    }
}
