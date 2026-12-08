package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState

/** Protected deals: the hub, one deal, joining by invitation and creating a new one. */
object DealsFeature : AzmnFeature {
    override val id: String = "deals"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        when (route.screen) {
            "root" -> DealsHubScreen(env.state, env.navigator)
            "detail" -> DealDetailScreen(env.state, env.navigator, route.args["dealId"].orEmpty())
            "join", "invite" -> JoinDealScreen(env.state, env.navigator)
            "new" -> NewDealScreen(env.state, env.navigator)
            "offer" -> DealOfferScreen(env.state, env.navigator, route.args["dealId"].orEmpty())
            else -> AzmnMessageState(title = stringResource(R.string.unavailable))
        }
    }
}
