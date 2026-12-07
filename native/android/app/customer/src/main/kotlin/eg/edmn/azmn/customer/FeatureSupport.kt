package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState

/** Support: the tickets and one ticket. The report form lives where its target is (a product, a store, a person). */
object SupportFeature : AzmnFeature {
    override val id: String = "support"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        when (route.screen) {
            "tickets" -> SupportTicketsScreen(env.state, env.navigator)
            "ticket" -> SupportTicketScreen(env.state, env.navigator, route.args["ticketId"].orEmpty())
            else -> AzmnMessageState(title = stringResource(R.string.unavailable))
        }
    }
}
