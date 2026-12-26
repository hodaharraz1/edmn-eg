package eg.edmn.azmn.core.design

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The floating bar's hide-on-scroll rule, checked against the numbers in
 * `packages/edmn_design/lib/src/components/floating_nav.dart:166-240`.
 */
class AzmnNavBarScrollTest {
    @Test
    fun hidesAfterFortyEightDownward() {
        val state = AzmnNavBarScroll()
        state.scroll(30f)
        assertFalse(state.hidden)
        state.scroll(30f)
        assertTrue(state.hidden)
    }

    @Test
    fun comesBackAfterTwentyFourUpward() {
        val state = AzmnNavBarScroll()
        state.scroll(30f)
        state.scroll(30f)
        assertTrue(state.hidden)
        state.scroll(-10f)
        assertTrue(state.hidden)
        state.scroll(-20f)
        assertFalse(state.hidden)
    }

    @Test
    fun startsTheCountAgainWhenTheDirectionChanges() {
        val state = AzmnNavBarScroll()
        state.scroll(40f)
        state.scroll(-20f)
        assertFalse(state.hidden)
        assertEquals(-20f, state.accumulated, 0f)
        state.scroll(20f)
        assertEquals(20f, state.accumulated, 0f)
        assertFalse(state.hidden)
    }

    @Test
    fun ignoresHorizontalMovement() {
        val state = AzmnNavBarScroll()
        state.scroll(100f, vertical = false)
        assertFalse(state.hidden)
        assertEquals(0f, state.accumulated, 0f)
    }

    @Test
    fun showsAtTheTopOfTheScroll() {
        val state = AzmnNavBarScroll()
        state.scroll(60f)
        assertTrue(state.hidden)
        state.end(0f, 0f)
        assertFalse(state.hidden)
        // Flutter leaves `_travel` alone when the top shows the bar.
        assertEquals(60f, state.accumulated, 0f)
    }

    @Test
    fun showsWhenTheTopIsReachedWithoutAScrollEnd() {
        val state = AzmnNavBarScroll()
        state.scroll(60f)
        state.topReached()
        assertFalse(state.hidden)
        assertEquals(60f, state.accumulated, 0f)
    }

    @Test
    fun staysHiddenWhenTheScrollEndsPartWayDown() {
        val state = AzmnNavBarScroll()
        state.scroll(60f)
        state.end(400f, 0f)
        assertTrue(state.hidden)
    }

    @Test
    fun alwaysShowsOnATabChange() {
        val state = AzmnNavBarScroll()
        state.scroll(60f)
        state.tabChanged()
        assertFalse(state.hidden)
        assertEquals(60f, state.accumulated, 0f)
    }

    @Test
    fun keepsTheCountSoOnePixelHidesItAgainAfterATabChange() {
        // Flutter does not reset `_travel` in `didUpdateWidget`: hidden at +60, a tab change shows the bar, and the next
        // single pixel downward is over 48 again, so the bar hides at once.
        val state = AzmnNavBarScroll()
        state.scroll(60f)
        assertTrue(state.hidden)
        state.tabChanged()
        assertFalse(state.hidden)
        state.scroll(1f)
        assertTrue(state.hidden)
    }

    @Test
    fun keepsTheCountSoOnePixelHidesItAgainAfterTheTop() {
        val state = AzmnNavBarScroll()
        state.scroll(60f)
        state.end(0f, 0f)
        assertFalse(state.hidden)
        state.scroll(1f)
        assertTrue(state.hidden)
    }
}
