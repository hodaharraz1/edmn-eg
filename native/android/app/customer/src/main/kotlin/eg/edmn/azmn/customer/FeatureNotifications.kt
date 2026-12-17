package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalResources
import eg.edmn.azmn.feature.notifications.NotificationDestination
import eg.edmn.azmn.feature.notifications.NotificationsEnv
import eg.edmn.azmn.feature.notifications.NotificationsNav
import eg.edmn.azmn.feature.notifications.NotificationsScreen
import eg.edmn.azmn.feature.notifications.PushState

/**
 * The notification centre, wired to the shell. This file is the seam: it turns a destination into a route and hands the
 * module the navigator.
 *
 * Only routes this build can reach are pushed. A target for a screen another package owns (payments, returns, disputes,
 * support, the seller console, identity) marks the notification read and opens nothing yet, which is better than a route
 * the registry does not know. Push registration is the app's: no credentials in this build means [PushState.Unavailable]
 * and the centre shows the plain notice.
 */
object NotificationsFeature : AzmnFeature {
    override val id: String = "notifications"

    @Composable
    override fun Screen(route: Route.Feature, env: FeatureEnv) {
        val resources = LocalResources.current

        val nav = remember(env.navigator) {
            object : NotificationsNav {
                override fun back() {
                    env.navigator.pop()
                }

                override fun open(destination: NotificationDestination) {
                    when (destination) {
                        // NOTIF-ORDERS-01: orders are a tab. The tab is selected first, then the one order is pushed onto
                        // that tab's stack, so the bar and the screen agree. Messages are not a tab and stay a push.
                        is NotificationDestination.Order -> {
                            env.navigator.openOrders()
                            env.navigator.push(Route.Feature("orders", "detail", mapOf("orderId" to destination.id)))
                        }
                        is NotificationDestination.Conversation ->
                            env.navigator.push(Route.Feature("messaging", "thread", mapOf("threadId" to destination.id)))
                        // NOTIF-WALLET-01: the wallet is a TAB. Pushing its root left the tab bar on whatever tab the
                        // notification was read on, so the bar and the screen disagreed - the same defect the link
                        // package fixed for `/wallet`, and the notification list is the other way in.
                        NotificationDestination.Wallet -> env.navigator.openWallet()
                        NotificationDestination.ReceivingAccounts -> {
                            // The accounts screen sits on the wallet tab, so the tab is selected first and the screen is
                            // pushed onto its stack.
                            env.navigator.openWallet()
                            env.navigator.push(Route.Feature("wallet", "accounts"))
                        }
                        NotificationDestination.Orders -> env.navigator.openOrders()
                        else -> Unit
                    }
                }
            }
        }

        val moduleEnv = remember(env.state, nav, resources) {
            NotificationsEnv(
                api = env.state.api,
                nav = nav,
                push = PushState.Unavailable,
                text = { id -> resources.getString(id) },
            )
        }

        NotificationsScreen(moduleEnv)
    }
}
