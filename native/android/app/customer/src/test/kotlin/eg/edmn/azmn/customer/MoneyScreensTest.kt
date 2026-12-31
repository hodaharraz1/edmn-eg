package eg.edmn.azmn.customer

import eg.edmn.azmn.core.design.AzmnTone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The words and tones the money screens show for the server's own codes: the wallet's activity lines, the payout block
 * reasons, the cart's line issues and the protected deal's rank and terms. These functions are the only place a code
 * becomes something a person reads, so a wrong branch is a wrong screen with nothing at compile time to catch it.
 *
 * A code this build does not know must never look like a real state: the wallet draws no chip, and the block reasons fall
 * back to the generic error sentence.
 */
class MoneyScreensTest {
    @Test
    fun `every documented payout block has its own sentence and an unknown one is generic`() {
        assertEquals(R.string.payout_block_identity, payoutBlockText("IDENTITY"))
        assertEquals(R.string.payout_block_no_account, payoutBlockText("NO_DESTINATION"))
        assertEquals(R.string.payout_block_debt, payoutBlockText("DEBT"))
        assertEquals(R.string.payout_block_nothing, payoutBlockText("NOTHING_AVAILABLE"))
        assertEquals(R.string.payout_block_unknown, payoutBlockText("SOMETHING_NEW"))
    }

    @Test
    fun `a payment line has exactly its three words`() {
        assertEquals(R.string.status_pending_payment, activityStatusText("PAYMENT", "PENDING"))
        assertEquals(R.string.status_paid, activityStatusText("PAYMENT", "PAID"))
        assertEquals(R.string.status_cancelled, activityStatusText("PAYMENT", "CANCELLED"))
        assertNull(activityStatusText("PAYMENT", "PROCESSING"))
    }

    @Test
    fun `a refund has two words and does not borrow the payout ones`() {
        assertEquals(R.string.status_completed, activityStatusText("REFUND", "COMPLETED"))
        assertEquals(R.string.status_processing, activityStatusText("REFUND", "PENDING"))
        assertNull(activityStatusText("REFUND", "REQUESTED"))
    }

    @Test
    fun `a payout covers every transfer state the server documents`() {
        assertEquals(R.string.payout_under_review, activityStatusText("PAYOUT", "REQUESTED"))
        assertEquals(R.string.payout_processing, activityStatusText("PAYOUT", "PROCESSING"))
        assertEquals(R.string.payout_paid, activityStatusText("PAYOUT", "PAID"))
        assertEquals(R.string.payout_uncertain, activityStatusText("PAYOUT", "TRANSFER_UNCERTAIN"))
        assertEquals(R.string.payout_rejected, activityStatusText("PAYOUT", "REJECTED"))
        assertEquals(R.string.status_cancelled, activityStatusText("PAYOUT", "CANCELLED"))
        assertNull(activityStatusText("PAYOUT", "SOMETHING_NEW"))
    }

    @Test
    fun `an uncertain transfer is never drawn as a failure`() {
        assertEquals(AzmnTone.Warning, activityStatusTone("TRANSFER_UNCERTAIN"))
        assertEquals(AzmnTone.Danger, activityStatusTone("REJECTED"))
        assertEquals(AzmnTone.Success, activityStatusTone("PAID"))
        assertEquals(AzmnTone.Success, activityStatusTone("COMPLETED"))
        assertEquals(AzmnTone.Warning, activityStatusTone("PENDING"))
        assertEquals(AzmnTone.Info, activityStatusTone("SOMETHING_NEW"))
    }

    @Test
    fun `a cart line issue is named`() {
        assertEquals(R.string.issue_insufficient_stock, issueText("INSUFFICIENT_STOCK"))
        assertEquals(R.string.issue_price_changed, issueText("PRICE_CHANGED"))
        assertEquals(R.string.issue_seller_unavailable, issueText("SELLER_UNAVAILABLE"))
        assertEquals(R.string.error_unknown, issueText("SOMETHING_NEW"))
    }

    @Test
    fun `the deal rank advances through the documented states`() {
        assertEquals(0, dealRank("DRAFT"))
        assertEquals(1, dealRank("INVITED"))
        assertEquals(2, dealRank("SELLER_JOINED"))
        assertEquals(3, dealRank("OFFER_PENDING_BUYER"))
        assertEquals(3, dealRank("CHANGE_REQUESTED"))
        assertEquals(4, dealRank("ACCEPTED"))
        assertEquals(4, dealRank("PAYMENT_PENDING"))
        assertEquals(5, dealRank("PAYMENT_UNDER_REVIEW"))
        assertEquals(6, dealRank("ACTIVE"))
        assertEquals(7, dealRank("DELIVERED"))
        assertEquals(8, dealRank("DELIVERY_HANDOVER_VERIFIED"))
        assertEquals(8, dealRank("BUYER_CONFIRMATION_PENDING"))
        assertEquals(9, dealRank("BUYER_CONFIRMED_RECEIPT"))
        assertEquals(9, dealRank("ENTITLED_AWAITING_RELEASE"))
        assertEquals(10, dealRank("COMPLETED"))
    }

    @Test
    fun `the rank never goes backwards along the documented path`() {
        val path = listOf(
            "DRAFT", "INVITED", "SELLER_JOINED", "OFFER_PENDING_BUYER", "ACCEPTED", "PAYMENT_PENDING",
            "PAYMENT_UNDER_REVIEW", "ACTIVE", "DELIVERED", "DELIVERY_HANDOVER_VERIFIED",
            "BUYER_CONFIRMATION_PENDING", "BUYER_CONFIRMED_RECEIPT", "ENTITLED_AWAITING_RELEASE", "COMPLETED",
        )
        for (index in 1 until path.size) {
            assertTrue(
                "${path[index - 1]} before ${path[index]}",
                dealRank(path[index - 1]) <= dealRank(path[index]),
            )
        }
    }

    @Test
    fun `an unknown deal state sits at the start and claims no step`() {
        assertEquals(0, dealRank("SOMETHING_NEW"))
    }

    @Test
    fun `every documented terms state has a word and an unknown one is generic`() {
        assertEquals(R.string.terms_proposed, termsStatusText("PROPOSED"))
        assertEquals(R.string.terms_accepted, termsStatusText("ACCEPTED"))
        assertEquals(R.string.terms_rejected, termsStatusText("REJECTED"))
        assertEquals(R.string.terms_superseded, termsStatusText("SUPERSEDED"))
        assertEquals(R.string.error_unknown, termsStatusText("SOMETHING_NEW"))
    }
}
