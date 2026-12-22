package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource

/**
 * The store: the centre, its orders, one order, the catalogue, and the inbox where the seller answers buyers. The inbox is
 * the messaging module's own screens over the store's routes (`SellerMessagesScreen`).
 */
object SellerFeature : AzmnFeature {
    override val id: String = "seller"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        when (route.screen) {
            "root" -> SellerCenterScreen(env.state, env.navigator)
            "orders" -> SellerOrdersScreen(env.state, env.navigator)
            "order" -> SellerOrderScreen(env.state, env.navigator, route.args["sellerOrderId"].orEmpty())
            "products" -> SellerProductsScreen(env.state, env.navigator)
            "product" -> SellerProductEditorScreen(
                env.state,
                env.navigator,
                route.args["productId"].orEmpty(),
            )
            "dashboard" -> SellerDashboardScreen(env.state, env.navigator)
            "apply" -> SellerApplicationScreen(env.state, env.navigator)
            "identity" -> IdentityScreen(env.state, env.navigator)
            "store" -> StoreSettingsScreen(env.state, env.navigator)
            "shipping" -> ShippingRatesScreen(env.state, env.navigator)
            "funds" -> SellerFundsScreen(env.state, env.navigator)
            "payouts" -> SellerPayoutsScreen(env.state, env.navigator)
            "statement" -> SellerStatementScreen(env.state, env.navigator)
            "promotions" -> SellerPromotionsScreen(env.state, env.navigator)
            "csv" -> SellerCsvScreen(env.state, env.navigator)
            "questions" -> SellerQuestionsScreen(env.state, env.navigator)
            "returns" -> StoreReturnsScreen(env.state, env.navigator)
            "return" -> StoreReturnScreen(env.state, env.navigator, route.args["returnId"].orEmpty())
            "disputes" -> StoreDisputesScreen(env.state, env.navigator)
            "dispute" -> StoreDisputeScreen(env.state, env.navigator, route.args["disputeId"].orEmpty())
            "messages" -> SellerMessagesScreen(route, env)
            "message" -> SellerMessagesScreen(route, env)
            else -> eg.edmn.azmn.core.design.AzmnMessageState(title = stringResource(R.string.unavailable))
        }
    }
}
