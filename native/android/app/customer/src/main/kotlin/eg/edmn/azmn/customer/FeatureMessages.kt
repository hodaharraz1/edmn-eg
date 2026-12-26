package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.platform.LocalResources
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.feature.messaging.BuyerMessagingCalls
import eg.edmn.azmn.feature.messaging.MessagingEnv
import eg.edmn.azmn.feature.messaging.MessagingInbox
import eg.edmn.azmn.feature.messaging.MessagingNav
import eg.edmn.azmn.feature.messaging.MessagingSide
import eg.edmn.azmn.feature.messaging.MessagingThread

/**
 * The chat screens, wired to the shell. The module owns everything the user sees; this file is the seam: it maps a route to
 * a screen, hands the module the app's navigator and the app's document saver, and nothing else.
 *
 * The feature id is "messaging", not "messages": DeepLinks maps /messages/{id} and /chat/{id} to this id, so the stub's old
 * id could never be reached from a link.
 */
object MessagesFeature : AzmnFeature {
    override val id: String = "messaging"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        val resources = LocalResources.current
        val save = rememberFileSaver()

        val nav = remember(env.navigator) {
            object : MessagingNav {
                override fun back() {
                    env.navigator.pop()
                }

                override fun thread(conversationId: String) {
                    env.navigator.push(Route.Feature("messaging", "thread", mapOf("threadId" to conversationId)))
                }

                override fun openOrder(orderId: String) {
                    env.navigator.push(Route.Feature("orders", "detail", mapOf("orderId" to orderId)))
                }

                override fun openDeal(dealId: String) {
                    env.navigator.push(Route.Feature("deals", "detail", mapOf("dealId" to dealId)))
                }

                override fun openListing(listingId: String) {
                    env.navigator.push(Route.Feature("classifieds", "listing", mapOf("id" to listingId)))
                }
            }
        }

        val moduleEnv = remember(env.state, nav, resources) {
            MessagingEnv(
                calls = BuyerMessagingCalls(env.state.api),
                side = MessagingSide.Buyer,
                nav = nav,
                // The shell composes only the route the user is on, so a composed chat is a chat on screen. Pausing the
                // poll when the whole app goes to the background needs a lifecycle source the shell does not expose yet;
                // it is the one line this seam will gain when it does.
                foreground = true,
                save = save,
                text = { id -> resources.getString(id) },
            )
        }

        when (route.screen) {
            "thread" -> {
                val id = route.args["threadId"]
                if (id == null) {
                    AzmnMessageState(title = stringResource(R.string.no_messages_yet))
                } else {
                    MessagingThread(moduleEnv, id)
                }
            }
            else -> MessagingInbox(moduleEnv)
        }
    }
}
