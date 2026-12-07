package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState

/** Returns: the buyer's list, one return, and a new one opened from a seller order. */
object ReturnsFeature : AzmnFeature {
    override val id: String = "returns"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        when (route.screen) {
            "root" -> ReturnsScreen(env.state, env.navigator)
            "detail" -> ReturnScreen(env.state, env.navigator, route.args["returnId"].orEmpty())
            "new" -> ReturnCreateScreen(env.state, env.navigator, route.args["sellerOrderId"].orEmpty())
            else -> AzmnMessageState(title = stringResource(R.string.unavailable))
        }
    }
}
