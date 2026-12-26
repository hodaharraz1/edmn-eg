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
            // LINK-INVITE-01: an invitation link carries the token the claim takes, so the screen opens with it filled in
            // and claims it once, instead of showing an empty field that looks like a dead screen.
            "join", "invite" -> JoinDealScreen(
                env.state, env.navigator,
                initialToken = route.args["token"] ?: route.args["dealId"],
            )
            "new" -> NewDealScreen(env.state, env.navigator)
            // SAFE-DEALS: the provider's SERVICE/ADVANCE deal, then the link the server returns.
            "new-service" -> NewServiceDealScreen(
                env.state, env.navigator,
                initialType = route.args["type"] ?: "SERVICE",
                initialTitle = route.args["title"].orEmpty(),
            )
            // SAFE-DEALS: the price a provider set, shown before any payment exists.
            "price" -> DealPriceScreen(env.state, env.navigator, route.args["dealId"].orEmpty())
            "offer" -> DealOfferScreen(env.state, env.navigator, route.args["dealId"].orEmpty())
            else -> AzmnMessageState(title = stringResource(R.string.unavailable))
        }
    }
}
