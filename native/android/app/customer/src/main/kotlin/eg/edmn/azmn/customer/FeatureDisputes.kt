package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState

/** Disputes: the buyer's list, one case with its conversation, and opening one against a seller order. */
object DisputesFeature : AzmnFeature {
    override val id: String = "disputes"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        when (route.screen) {
            "root" -> DisputesScreen(env.state, env.navigator)
            "detail" -> DisputeScreen(env.state, env.navigator, route.args["disputeId"].orEmpty())
            "new" -> DisputeNewScreen(env.state, env.navigator, route.args["sellerOrderId"].orEmpty())
            else -> AzmnMessageState(title = stringResource(R.string.unavailable))
        }
    }
}
