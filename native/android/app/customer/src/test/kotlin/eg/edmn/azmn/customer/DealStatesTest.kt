package eg.edmn.azmn.customer

import eg.edmn.azmn.core.design.AzmnTone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The words the wallet and the protected deal show for a server status. These functions are the only place a status word
 * becomes something a person reads, so a wrong branch is a wrong screen with no compile error to catch it.
 *
 * The statuses below are the ones the API documents. The server may add more, which is why every function has to land on
 * something safe for a word it does not know instead of throwing.
 */
class DealStatesTest {
    private val documented = listOf(
        "DRAFT", "INVITED", "SELLER_JOINED", "OFFER_PENDING_BUYER", "CHANGE_REQUESTED", "ACCEPTED",
        "PAYMENT_PENDING", "PAYMENT_UNDER_REVIEW", "ACTIVE", "DELIVERED", "DELIVERY_HANDOVER_VERIFIED",
        "BUYER_CONFIRMATION_PENDING", "BUYER_CONFIRMED_RECEIPT", "ENTITLED_AWAITING_RELEASE", "COMPLETED",
        "DISPUTED", "REFUND_PENDING", "REFUNDED", "CANCELLED",
    )

    @Test
    fun `the two sides of the same state read differently where the server tells them apart`() {
        assertEquals(R.string.deal_offer_pending, dealStatusText("OFFER_PENDING_BUYER", "BUYER"))
        assertEquals(R.string.deal_awaiting_buyer, dealStatusText("OFFER_PENDING_BUYER", "SELLER"))
        assertEquals(R.string.deal_awaiting_seller, dealStatusText("CHANGE_REQUESTED", "BUYER"))
        assertEquals(R.string.deal_change_requested, dealStatusText("CHANGE_REQUESTED", "SELLER"))
    }

    @Test
    fun `a state both sides share reads the same for both`() {
        assertEquals(R.string.deal_funds_held, dealStatusText("ACTIVE", "BUYER"))
        assertEquals(R.string.deal_funds_held, dealStatusText("ACTIVE", "SELLER"))
        assertEquals(R.string.deal_awaiting_release, dealStatusText("ENTITLED_AWAITING_RELEASE", "SELLER"))
    }

    @Test
    fun `every documented state has a word and an unknown one is not silently shown as a real state`() {
        for (status in documented) {
            for (role in listOf("BUYER", "SELLER")) {
                assertTrue("$status/$role", dealStatusText(status, role) != 0)
            }
        }
        assertEquals(R.string.error_unknown, dealStatusText("SOMETHING_NEW", "BUYER"))
    }

    @Test
    fun `the tone separates a dispute from a deal in flight`() {
        assertEquals(AzmnTone.Danger, dealStatusTone("DISPUTED"))
        assertEquals(AzmnTone.Danger, dealStatusTone("CANCELLED"))
        assertEquals(AzmnTone.Warning, dealStatusTone("CHANGE_REQUESTED"))
        assertEquals(AzmnTone.Warning, dealStatusTone("PAYMENT_UNDER_REVIEW"))
        assertEquals(AzmnTone.Success, dealStatusTone("COMPLETED"))
        assertEquals(AzmnTone.Info, dealStatusTone("ACTIVE"))
    }

    @Test
    fun `the timeline ranks the steps in the order the server moves through them`() {
        val ordered = listOf(
            "DRAFT", "INVITED", "SELLER_JOINED", "OFFER_PENDING_BUYER", "ACCEPTED", "PAYMENT_UNDER_REVIEW",
            "ACTIVE", "DELIVERED", "DELIVERY_HANDOVER_VERIFIED", "BUYER_CONFIRMED_RECEIPT", "COMPLETED",
        )
        for (index in 1 until ordered.size) {
            assertTrue(
                "${ordered[index - 1]} before ${ordered[index]}",
                dealRank(ordered[index - 1]) < dealRank(ordered[index]),
            )
        }
    }

    @Test
    fun `a terms version reads as proposed accepted rejected or replaced`() {
        assertEquals(R.string.terms_proposed, termsStatusText("PROPOSED"))
        assertEquals(R.string.terms_accepted, termsStatusText("ACCEPTED"))
        assertEquals(R.string.terms_rejected, termsStatusText("REJECTED"))
        assertEquals(R.string.terms_superseded, termsStatusText("SUPERSEDED"))
        assertEquals(R.string.error_unknown, termsStatusText("SOMETHING_NEW"))
    }

    @Test
    fun `a payout says why it is blocked`() {
        assertEquals(R.string.payout_block_identity, payoutBlockText("IDENTITY"))
        assertEquals(R.string.payout_block_no_account, payoutBlockText("NO_DESTINATION"))
        assertEquals(R.string.payout_block_debt, payoutBlockText("DEBT"))
        assertEquals(R.string.payout_block_nothing, payoutBlockText("NOTHING_AVAILABLE"))
        assertEquals(R.string.payout_block_unknown, payoutBlockText("SOMETHING_NEW"))
    }

    @Test
    fun `an activity row has a word per kind and none for a kind it does not know`() {
        assertEquals(R.string.status_pending_payment, activityStatusText("PAYMENT", "PENDING"))
        assertEquals(R.string.status_paid, activityStatusText("PAYMENT", "PAID"))
        assertEquals(R.string.status_completed, activityStatusText("REFUND", "COMPLETED"))
        assertEquals(R.string.payout_paid, activityStatusText("PAYOUT", "PAID"))
        assertEquals(R.string.payout_uncertain, activityStatusText("PAYOUT", "TRANSFER_UNCERTAIN"))
        assertNull(activityStatusText("PAYMENT", "SOMETHING_NEW"))
        assertNull(activityStatusText("SOMETHING_NEW", "SOMETHING_NEW"))
    }

    @Test
    fun `an activity tone never shows a failure as a success`() {
        assertEquals(AzmnTone.Success, activityStatusTone("PAID"))
        assertEquals(AzmnTone.Danger, activityStatusTone("REJECTED"))
        assertEquals(AzmnTone.Danger, activityStatusTone("CANCELLED"))
        assertEquals(AzmnTone.Warning, activityStatusTone("TRANSFER_UNCERTAIN"))
        assertEquals(AzmnTone.Info, activityStatusTone("SOMETHING_NEW"))
    }
}
