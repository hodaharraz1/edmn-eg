package eg.edmn.azmn.customer

import eg.edmn.azmn.core.design.AzmnTone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The words a return and a dispute show for a server status, and how far along the six return steps a status sits. A wrong
 * branch here is a wrong screen with nothing at compile time to catch it.
 */
class PostpurchaseStatesTest {
    private val returnStates = listOf(
        "REQUESTED", "APPROVED", "REJECTED", "IN_TRANSIT", "SHIPPED_BACK", "RECEIVED",
        "REFUND_PENDING", "REFUNDED", "DISPUTED",
    )

    @Test
    fun `every documented return state has a word and an unknown one is not shown as a real state`() {
        for (status in returnStates) {
            assertTrue(status, returnStatusText(status) != 0)
        }
        assertEquals(R.string.error_unknown, returnStatusText("SOMETHING_NEW"))
    }

    @Test
    fun `the six steps advance in one direction`() {
        val ordered = listOf("REQUESTED", "APPROVED", "IN_TRANSIT", "RECEIVED", "REFUND_PENDING", "REFUNDED")
        for (index in 1 until ordered.size) {
            assertTrue(
                "${ordered[index - 1]} before ${ordered[index]}",
                returnStepReached(ordered[index - 1]) < returnStepReached(ordered[index]),
            )
        }
        assertEquals(2, returnStepReached("SHIPPED_BACK"))
    }

    @Test
    fun `a refusal and a dispute do not claim a later step`() {
        assertEquals(0, returnStepReached("REJECTED"))
        assertEquals(0, returnStepReached("DISPUTED"))
    }

    @Test
    fun `the return tone separates a refund from a refusal`() {
        assertEquals(AzmnTone.Success, returnStatusTone("REFUNDED"))
        assertEquals(AzmnTone.Danger, returnStatusTone("REJECTED"))
        assertEquals(AzmnTone.Danger, returnStatusTone("DISPUTED"))
        assertEquals(AzmnTone.Warning, returnStatusTone("REFUND_PENDING"))
        assertEquals(AzmnTone.Info, returnStatusTone("REQUESTED"))
    }

    @Test
    fun `a blocked return says why`() {
        assertEquals(R.string.return_not_delivered, returnBlockText("NOT_DELIVERED"))
        assertEquals(R.string.return_window_closed, returnBlockText("WINDOW_CLOSED"))
        assertEquals(R.string.return_nothing_left, returnBlockText("NOTHING_LEFT"))
        assertEquals(R.string.return_nothing_left, returnBlockText(null))
    }

    @Test
    fun `every documented dispute state has a word`() {
        for (status in listOf("OPEN", "AWAITING_INFO", "UNDER_REVIEW", "RESOLVED", "CLOSED")) {
            assertTrue(status, disputeStatusText(status) != 0)
        }
        assertEquals(R.string.error_unknown, disputeStatusText("SOMETHING_NEW"))
        assertEquals(AzmnTone.Success, disputeStatusTone("RESOLVED"))
        assertEquals(AzmnTone.Warning, disputeStatusTone("AWAITING_INFO"))
    }
}
