package eg.edmn.azmn.feature.messaging

import eg.edmn.azmn.core.network.ConversationFilter
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.util.UUID

/**
 * The two rules that are easy to get wrong and impossible to see in a screenshot: the retry key of a send, and when a
 * conversation may move its seen cursor. Both are plain classes so a JVM test can drive them.
 */
class MessagingModelTest {

    @Test
    fun outboxKeepsItsKeyAcrossRetries() {
        val outbox = Outbox()
        val first = outbox.key
        outbox.failed()
        assertEquals(first, outbox.key)
        outbox.failed()
        assertEquals(first, outbox.key)
    }

    @Test
    fun outboxRotatesItsKeyAfterASuccess() {
        val outbox = Outbox()
        val first = outbox.key
        outbox.succeeded()
        assertNotEquals(first, outbox.key)
    }

    @Test
    fun seenCursorIsQuietOffRouteOrInTheBackground() {
        val newest = UUID.randomUUID()
        assertNull(SeenCursor.next(routeActive = false, foreground = true, newestVisible = newest, alreadyMarked = null))
        assertNull(SeenCursor.next(routeActive = true, foreground = false, newestVisible = newest, alreadyMarked = null))
    }

    @Test
    fun seenCursorNeedsAMessageOnScreen() {
        assertNull(SeenCursor.next(routeActive = true, foreground = true, newestVisible = null, alreadyMarked = null))
    }

    @Test
    fun seenCursorDoesNotRepeatTheSameMark() {
        val newest = UUID.randomUUID()
        assertEquals(newest, SeenCursor.next(routeActive = true, foreground = true, newestVisible = newest, alreadyMarked = null))
        assertNull(SeenCursor.next(routeActive = true, foreground = true, newestVisible = newest, alreadyMarked = newest))
    }

    /** The store inbox shows three tabs, the buyer five; the server accepts all five on both routes. */
    @Test
    fun eachSideShowsItsOwnTabs() {
        assertEquals(5, MessagingSide.Buyer.tabs.size)
        assertEquals(listOf(InboxTab.All, InboxTab.Unread, InboxTab.Orders), MessagingSide.Store.tabs)
    }

    @Test
    fun inboxTabsMapToTheServerFilters() {
        assertEquals(ConversationFilter.All, InboxTab.All.filter)
        assertEquals(ConversationFilter.Unread, InboxTab.Unread.filter)
        assertEquals(ConversationFilter.Orders, InboxTab.Orders.filter)
        assertEquals(ConversationFilter.Deals, InboxTab.Deals.filter)
        assertEquals(ConversationFilter.Listings, InboxTab.Listings.filter)
        assertEquals(5, InboxTab.entries.size)
    }
}
