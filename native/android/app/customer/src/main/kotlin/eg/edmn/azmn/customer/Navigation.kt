package eg.edmn.azmn.customer

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import eg.edmn.azmn.core.network.api.apis.CatalogApi

/**
 * The five bottom tabs. `Services` is the protected-deal home for service providers and the people who pay them
 * (SERVICES-TAB-01). The cart opens from the button beside the account button (CART-TOP-01), and the categories from
 * the row at the top of home (CATEGORIES-TOP-01).
 */
enum class Tab { Home, Wallet, Orders, Services }

/**
 * Every screen the app can show. Plain data, so a route can be compared, restored and handed to a feature without the
 * feature importing the screens. A feature that a later package owns uses [Feature] with its own name and arguments.
 */
sealed interface Route {
    data object Login : Route
    data object Register : Route
    data object ForgotPassword : Route
    data class ResetPassword(val token: String?) : Route
    data class Verify(val channel: String) : Route

    data object Home : Route
    data object Categories : Route
    data class Category(val id: String, val slug: String, val name: String) : Route
    /** [sort] is Flutter's `/search?sort=newest` (`catalog_home_screen.dart:100`): the list opens with the sort chosen. */
    data class Search(val query: String, val sort: CatalogApi.SortSearchProducts? = null) : Route
    data class Product(val slug: String) : Route
    /**
     * A `/wallet` link names the wallet TAB, not a screen: the shell selects the tab and clears its stack, the same answer
     * [Home] gives a `/` link. Pushing the wallet root left the tab bar on another tab while the wallet was showing.
     */
    data object Wallet : Route
    /** `/product/{slug}#qa`: the same page opened at its questions section (LINK-QA-01). */
    data class ProductQA(val slug: String) : Route
    data class Store(val slug: String) : Route
    data class Questions(val productId: String, val title: String) : Route
    data object RecentlyViewed : Route
    data object Account : Route

    /** A screen owned by a later package. [feature] picks the registry entry, [args] carry its parameters. */
    data class Feature(val feature: String, val screen: String, val args: Map<String, String> = emptyMap()) : Route
}

/**
 * One back stack per tab, so a tab keeps its own place and scroll when the user switches away and back (the Flutter
 * shell does the same with branches), and one overlay stack for sign-in, which sits above every tab.
 */
class AzmnNavigator {
    var tab: Tab by mutableStateOf(Tab.Home)
        private set
    private val stacks: Map<Tab, MutableList<Route>> = Tab.entries.associateWith { mutableStateListOf<Route>() }
    private val overlay = mutableStateListOf<Route>()

    fun current(): Route? = overlay.lastOrNull() ?: stacks.getValue(tab).lastOrNull()
    fun inOverlay(): Boolean = overlay.isNotEmpty()
    fun depth(): Int = overlay.size + stacks.getValue(tab).size

    fun select(target: Tab) {
        if (target == tab) stacks.getValue(tab).clear() else tab = target
    }

    /**
     * A `/` link: the home tab from its top, whether or not it is the tab already showing. The Flutter router's `go('/')`
     * does the same. [select] alone cannot, because the tab bar shares it and there a tab keeps its place.
     */
    fun openHome() {
        tab = Tab.Home
        stacks.getValue(Tab.Home).clear()
    }

    /** A `/wallet` link: the wallet tab from its top, the answer [openHome] gives the home tab. */
    fun openWallet() {
        tab = Tab.Wallet
        stacks.getValue(Tab.Wallet).clear()
    }

    /**
     * An order notice: the orders tab from its top. Orders are a tab, so pushing an order screen left the bar on whatever
     * tab the notice was read on; messages are not a tab and stay a push (owner's decision, NOTIF-ORDERS-01).
     */
    fun openOrders() {
        tab = Tab.Orders
        stacks.getValue(Tab.Orders).clear()
    }

    fun push(route: Route) {
        when (route) {
            Route.Login, Route.Register, Route.ForgotPassword, is Route.ResetPassword, is Route.Verify -> overlay.add(route)
            else -> stacks.getValue(tab).add(route)
        }
    }

    /** Back: overlay first, then the tab's stack. False when there is nothing left to pop (the system handles it). */
    fun pop(): Boolean {
        if (overlay.isNotEmpty()) {
            overlay.removeAt(overlay.lastIndex)
            return true
        }
        val stack = stacks.getValue(tab)
        if (stack.isNotEmpty()) {
            stack.removeAt(stack.lastIndex)
            return true
        }
        if (tab != Tab.Home) {
            tab = Tab.Home
            return true
        }
        return false
    }

    fun closeOverlay() = overlay.clear()
}
