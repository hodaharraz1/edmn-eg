package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState

/** The wallet tab. The screen lives in WalletScreens.kt; this file only routes to it. */
object WalletFeature : AzmnFeature {
    override val id: String = "wallet"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        when (route.screen) {
            "root" -> WalletScreen(env.state, env.navigator)
            "activity" -> WalletActivityScreen(env.state, env.navigator)
            "activityDetail" -> WalletActivityDetailScreen(env.state, env.navigator, route.args["activityId"].orEmpty())
            "payout" -> PayoutScreen(env.state, env.navigator)
            "accounts" -> ReceivingAccountsScreen(env.state, env.navigator)
            "deposit" -> AzmnMessageState(
                title = stringResource(R.string.deposit_title),
                body = stringResource(R.string.no_prepaid_balance),
            )
            else -> AzmnMessageState(title = stringResource(R.string.unavailable))
        }
    }
}
