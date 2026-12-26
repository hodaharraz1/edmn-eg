package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.feature.messaging.MessagingEnv
import eg.edmn.azmn.feature.messaging.MessagingInbox
import eg.edmn.azmn.feature.messaging.MessagingNav
import eg.edmn.azmn.feature.messaging.MessagingSide
import eg.edmn.azmn.feature.messaging.MessagingThread
import eg.edmn.azmn.feature.messaging.StoreMessagingCalls

/**
 * The store's inbox, wired to the shell. Same screens as the buyer's chat, over the store's own routes: a seller answers
 * the buyers who wrote to them, and the thread behaves exactly as it does on the other side (the same tabs, the same seen
 * cursor, the same retry key). The routes live under the seller feature because that is where the row opens it and where
 * a `/seller/messages/{id}` notice lands.
 */
@Composable
fun SellerMessagesScreen(route: Route.Feature, env: FeatureEnv) {
    val resources = LocalResources.current
    val save = rememberFileSaver()

    val nav = remember(env.navigator) {
        object : MessagingNav {
            override fun back() {
                env.navigator.pop()
            }

            override fun thread(conversationId: String) {
                env.navigator.push(Route.Feature("seller", "message", mapOf("threadId" to conversationId)))
            }

            override fun openOrder(orderId: String) {
                env.navigator.push(Route.Feature("seller", "order", mapOf("sellerOrderId" to orderId)))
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
            calls = StoreMessagingCalls(env.state.api),
            side = MessagingSide.Store,
            nav = nav,
            // The shell composes only the route the user is on, so a composed thread is a thread on screen (the same note
            // FeatureMessages carries).
            foreground = true,
            save = save,
            text = { id -> resources.getString(id) },
        )
    }

    when (route.screen) {
        "message" -> {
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
