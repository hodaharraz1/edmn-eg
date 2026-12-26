package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState

/** The orders tab and one order. The screens live in OrderScreens.kt; this file only routes to them. */
object OrdersFeature : AzmnFeature {
    override val id: String = "orders"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        when (route.screen) {
            "root" -> OrdersScreen(env.state, env.navigator)
            "reorder" -> ReorderScreen(env.state, env.navigator)
            "detail" -> OrderDetailScreen(env.state, env.navigator, route.args["orderId"].orEmpty())
            "problem" -> OrderActionScreen(
                env.state,
                env.navigator,
                route.args["sellerOrderId"].orEmpty(),
                OrderAction.Problem,
            )
            "cancelRequest" -> OrderActionScreen(
                env.state,
                env.navigator,
                route.args["sellerOrderId"].orEmpty(),
                OrderAction.Cancel,
            )
            "confirmReceipt" -> OrderActionScreen(
                env.state,
                env.navigator,
                route.args["sellerOrderId"].orEmpty(),
                OrderAction.Confirm,
            )
            "review" -> WriteReviewScreen(env.state, env.navigator, route.args["sellerOrderId"].orEmpty())
            else -> AzmnMessageState(title = stringResource(R.string.unavailable))
        }
    }
}
