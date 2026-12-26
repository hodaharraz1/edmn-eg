package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState

/**
 * Manual payment. The route carries `paymentId`, which the order detail and the protected deal both know, so this screen
 * is reached from either one the same way.
 */
object PaymentsFeature : AzmnFeature {
    override val id: String = "payments"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        when (route.screen) {
            "payment" -> PaymentScreen(env.state, env.navigator, route.args["paymentId"].orEmpty())
            else -> AzmnMessageState(title = stringResource(R.string.unavailable))
        }
    }
}
