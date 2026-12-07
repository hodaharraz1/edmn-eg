package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState

/** Placeholder until the package that owns "messaging" replaces this file. It shows the honest "not available yet" state. */
object MessagesFeature : AzmnFeature {
    override val id: String = "messaging"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        AzmnMessageState(title = stringResource(R.string.unavailable))
    }
}
