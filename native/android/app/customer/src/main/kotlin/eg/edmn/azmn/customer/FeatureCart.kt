package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState

/** The cart tab and checkout. The screens live in CartScreens.kt and CheckoutScreen.kt; this file only routes to them. */
object CartFeature : AzmnFeature {
    override val id: String = "cart"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        when (route.screen) {
            "root" -> CartScreen(env.state, env.navigator)
            "checkout" -> CheckoutScreen(env.state, env.navigator)
            "address" -> AddressFormScreen(env.state, env.navigator)
            else -> AzmnMessageState(title = stringResource(R.string.unavailable))
        }
    }
}
