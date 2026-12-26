package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable

/** What a feature screen gets: navigation, the signed-in state and the API. Nothing else crosses the boundary. */
class FeatureEnv(val navigator: AzmnNavigator, val state: AppState)

/**
 * A group of screens that a later package owns. The shell asks each feature whether it handles a route and lets it draw.
 * A package replaces its own stub file and adds nothing to the shell; the list below is the one line each package
 * relies on and it already names them all.
 */
interface AzmnFeature {
    val id: String

    @Composable
    fun Screen(route: Route.Feature, env: FeatureEnv)
}

object FeatureRegistry {
    val features: List<AzmnFeature> = listOf(
        WalletFeature,
        CartFeature,
        OrdersFeature,
        ClassifiedsFeature,
        MessagesFeature,
        NotificationsFeature,
        DealsFeature,
        ReturnsFeature,
        DisputesFeature,
        SellerFeature,
        AccountFeature,
        SupportFeature,
        PaymentsFeature,
    )

    fun find(id: String): AzmnFeature? = features.firstOrNull { it.id == id }
}
