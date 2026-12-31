package eg.edmn.azmn.customer

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * CATEGORIES-TOP-01 / CART-TOP-01: the bar carries exactly four tabs (home, wallet, orders, services). A fifth tab was the
 * cause of the iOS "More" tab the owner reported, so the count is a rule the build keeps, not a passing detail.
 */
class TabBarTest {

    @Test
    fun theBarHasExactlyFourTabs() {
        assertEquals(4, Tab.entries.size)
    }

    @Test
    fun theTabsAreInTheOrderTheOwnerAskedFor() {
        assertEquals(listOf(Tab.Home, Tab.Wallet, Tab.Orders, Tab.Services), Tab.entries)
    }
}
