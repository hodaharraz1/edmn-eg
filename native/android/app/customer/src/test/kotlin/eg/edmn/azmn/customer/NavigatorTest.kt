package eg.edmn.azmn.customer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The two ways the app can go home. The tab bar calls [AzmnNavigator.select], where a tab keeps its own place and a
 * second tap on the tab already showing clears it; a `/` link calls [AzmnNavigator.openHome], which goes to the home tab
 * from its top whether or not it is already showing. The two are one character apart at the call site and a wrong one is
 * a wrong screen with no compile error, so the difference is pinned here.
 */
class NavigatorTest {
    private fun navigator(): AzmnNavigator = AzmnNavigator()

    @Test
    fun `a wallet link goes to the wallet tab from its top`() {
        // NOTIF-WALLET-01: the wallet is a tab. Selecting it without clearing its stack would drop the buyer in the middle
        // of whatever they left there, and pushing its root would leave the bar on another tab.
        val nav = navigator()
        nav.select(Tab.Wallet)
        nav.push(Route.Product("a"))
        nav.select(Tab.Home)
        nav.push(Route.Product("b"))

        nav.openWallet()

        assertEquals(Tab.Wallet, nav.tab)
        assertNull(nav.current())
        nav.select(Tab.Home)
        assertEquals(Route.Product("b"), nav.current())
    }

    @Test
    fun `an order notice goes to the orders tab from its top`() {
        // NOTIF-ORDERS-01: orders are a tab, so the notice selects it before it pushes the one order onto its stack.
        val nav = navigator()
        nav.select(Tab.Orders)
        nav.push(Route.Product("a"))
        nav.select(Tab.Home)

        nav.openOrders()

        assertEquals(Tab.Orders, nav.tab)
        assertNull(nav.current())
    }

    @Test
    fun `a tab keeps its own place when the user switches away and back`() {
        val nav = navigator()
        nav.push(Route.Product("a"))
        nav.select(Tab.Wallet)
        nav.push(Route.Product("b"))

        nav.select(Tab.Home)

        assertEquals(Tab.Home, nav.tab)
        assertEquals(Route.Product("a"), nav.current())
    }

    @Test
    fun `a second tap on the tab already showing clears it`() {
        val nav = navigator()
        nav.push(Route.Product("a"))

        nav.select(Tab.Home)

        assertNull(nav.current())
        assertEquals(0, nav.depth())
    }

    @Test
    fun `select on another tab does not clear the tab it leaves`() {
        val nav = navigator()
        nav.push(Route.Product("a"))

        nav.select(Tab.Services)

        assertNull(nav.current())
        nav.select(Tab.Home)
        assertEquals(Route.Product("a"), nav.current())
    }

    @Test
    fun `a slash link from another tab lands on the top of home and keeps the other tab`() {
        val nav = navigator()
        nav.push(Route.Product("a"))
        nav.select(Tab.Wallet)
        nav.push(Route.Product("b"))

        nav.openHome()

        assertEquals(Tab.Home, nav.tab)
        assertNull(nav.current())
        nav.select(Tab.Wallet)
        assertEquals(Route.Product("b"), nav.current())
    }

    @Test
    fun `a slash link while already on home still goes to its top`() {
        val nav = navigator()
        nav.push(Route.Product("a"))
        nav.push(Route.Store("s"))

        nav.openHome()

        assertEquals(Tab.Home, nav.tab)
        assertNull(nav.current())
        assertEquals(0, nav.depth())
    }

    @Test
    fun `the sign-in overlay sits above every tab and pops first`() {
        val nav = navigator()
        nav.push(Route.Product("a"))
        nav.push(Route.Login)

        assertTrue(nav.inOverlay())
        assertEquals(Route.Login, nav.current())
        assertEquals(2, nav.depth())

        assertTrue(nav.pop())
        assertFalse(nav.inOverlay())
        assertEquals(Route.Product("a"), nav.current())
    }

    @Test
    fun `a feature route is a normal route on the tab that pushed it`() {
        val nav = navigator()
        nav.push(Route.Feature(feature = "seller", screen = "dashboard", args = mapOf("period" to "7d")))

        assertEquals(Route.Feature("seller", "dashboard", mapOf("period" to "7d")), nav.current())

        nav.select(Tab.Orders)

        assertNull(nav.current())
    }

    @Test
    fun `pop on another tab's root returns to home`() {
        val nav = navigator()
        nav.select(Tab.Orders)

        assertTrue(nav.pop())
        assertEquals(Tab.Home, nav.tab)
    }

    @Test
    fun `pop at the top of home reports there is nothing left`() {
        val nav = navigator()

        assertNull(nav.current())
        assertFalse(nav.pop())
        assertEquals(Tab.Home, nav.tab)
    }
}
