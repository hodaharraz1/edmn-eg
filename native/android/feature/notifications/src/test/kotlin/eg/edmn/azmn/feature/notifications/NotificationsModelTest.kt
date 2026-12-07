package eg.edmn.azmn.feature.notifications

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** The kind table is a safety rule, not a preference: a kind we do not know must open nothing. */
class NotificationsModelTest {
    private val id = "8a1f0d64-1c1e-4f0e-9a3c-6d1b3f2e4a10"

    @Test
    fun `every id-carrying kind maps to its destination`() {
        val expected = mapOf(
            "ORDER" to NotificationDestination.Order(id),
            "PAYMENT" to NotificationDestination.Payment(id),
            "DEAL" to NotificationDestination.Deal(id),
            "RETURN" to NotificationDestination.Return(id),
            "STORE_RETURN" to NotificationDestination.StoreReturn(id),
            "DISPUTE" to NotificationDestination.Dispute(id),
            "TICKET" to NotificationDestination.Ticket(id),
            "CONVERSATION" to NotificationDestination.Conversation(id),
            "STORE_CONVERSATION" to NotificationDestination.StoreConversation(id),
            "STORE_ORDER" to NotificationDestination.StoreOrder(id),
            "STORE_PRODUCT" to NotificationDestination.StoreProduct(id),
        )
        expected.forEach { (kind, destination) ->
            assertEquals(kind, destination, NotificationRouting.destination(kind, id))
        }
    }

    @Test
    fun `id-carrying kind without an id opens nothing`() {
        listOf("ORDER", "PAYMENT", "DEAL", "RETURN", "STORE_RETURN", "DISPUTE", "TICKET", "CONVERSATION", "STORE_CONVERSATION", "STORE_ORDER", "STORE_PRODUCT")
            .forEach { kind -> assertNull(kind, NotificationRouting.destination(kind, null)) }
    }

    @Test
    fun `id-less kinds map without an id`() {
        val expected = mapOf(
            "WALLET" to NotificationDestination.Wallet,
            "IDENTITY" to NotificationDestination.Identity,
            "RECEIVING_ACCOUNTS" to NotificationDestination.ReceivingAccounts,
            "ORDERS" to NotificationDestination.Orders,
            "DEALS" to NotificationDestination.Deals,
            "STORE" to NotificationDestination.Store,
        )
        expected.forEach { (kind, destination) ->
            assertEquals(kind, destination, NotificationRouting.destination(kind, null))
        }
    }

    @Test
    fun `unknown and missing kinds open nothing`() {
        assertNull(NotificationRouting.destination("LISTING", id))
        assertNull(NotificationRouting.destination("order", id))
        assertNull(NotificationRouting.destination("", id))
        assertNull(NotificationRouting.destination(null, id))
    }

    @Test
    fun `the table is exactly the server's seventeen kinds`() {
        val kinds = listOf(
            "ORDER", "PAYMENT", "DEAL", "RETURN", "STORE_RETURN", "DISPUTE", "TICKET", "CONVERSATION",
            "STORE_CONVERSATION", "STORE_ORDER", "STORE_PRODUCT", "WALLET", "IDENTITY", "STORE",
            "RECEIVING_ACCOUNTS", "ORDERS", "DEALS",
        )
        assertEquals(17, kinds.size)
        kinds.forEach { kind -> assert(NotificationRouting.destination(kind, id) != null) { kind } }
    }
}
