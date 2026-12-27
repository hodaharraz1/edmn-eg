package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState

/** The account's own screens: the wishlist, the address book, the blocked list, the devices, and the deletion request. */
object AccountFeature : AzmnFeature {
    override val id: String = "account"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        when (route.screen) {
            "wishlist" -> WishlistScreen(env.state, env.navigator)
            "addresses" -> AddressBookScreen(env.state, env.navigator)
            "identity" -> IdentityScreen(env.state, env.navigator)
            "blocks" -> BlocksScreen(env.state, env.navigator)
            "sessions" -> SessionsScreen(env.state, env.navigator)
            "deletion" -> AccountDeletionScreen(env.state, env.navigator)
            "legal" -> LegalScreen(env.state, env.navigator, route.args["slug"].orEmpty())
            else -> AzmnMessageState(title = stringResource(R.string.unavailable))
        }
    }
}
