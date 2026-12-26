package eg.edmn.azmn.admin

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * MONITOR-CODES-01: the codes the console used to print raw - an audit action, who did it, a dispute reason, a carrier.
 * Parity: the iOS `AdminCodeLabelTests` asserts the same cases against the same ARB keys.
 */
class AdminCodesTest {
    @Test
    fun `audit actions carry the sentence the app ships`() {
        assertEquals(R.string.admin_action_deal_created, adminActionLabel("deal.created"))
        assertEquals(R.string.admin_action_auth_login_failed, adminActionLabel("auth.login_failed"))
        assertEquals(R.string.admin_action_shipment_carrier_status_applied, adminActionLabel("shipment.carrier_status_applied"))
    }

    @Test
    fun `an action this build does not know is the neutral label`() {
        assertEquals(R.string.admin_code_unknown, adminActionLabel("future.thing"))
    }

    @Test
    fun `audit actor is translated and a status is not an actor`() {
        assertEquals(R.string.admin_actor_admin, auditActorLabel("ADMIN"))
        assertEquals(R.string.admin_actor_anonymous, auditActorLabel("ANONYMOUS"))
        assertNull(auditActorLabel("PAID"))
    }

    @Test
    fun `dispute reasons and carriers are translated`() {
        assertEquals(R.string.dispute_reason_not_received, disputeReasonLabel("NOT_RECEIVED"))
        assertEquals(R.string.dispute_reason_seller_unresponsive, disputeReasonLabel("SELLER_UNRESPONSIVE"))
        assertEquals(R.string.admin_code_unknown, disputeReasonLabel("FUTURE_REASON"))
        assertEquals(R.string.carrier_bosta, carrierLabel("bosta"))
        assertEquals(R.string.admin_code_unknown, carrierLabel("future_carrier"))
    }

    @Test
    fun `record kinds, channels and tickets are translated`() {
        assertEquals(R.string.admin_kind_deal, disputeKindLabel("DEAL"))
        assertEquals(R.string.admin_entity_seller_order, adminEntityLabel("seller_order"))
        assertEquals(R.string.admin_channel_adminmobile, auditChannelLabel("ADMIN_MOBILE"))
        assertEquals(R.string.admin_ticket_type_withdrawal, ticketTypeLabel("WITHDRAWAL"))
        assertEquals(R.string.admin_priority_urgent, ticketPriorityLabel("URGENT"))
        assertEquals(R.string.admin_code_unknown, adminEntityLabel("future_entity"))
    }
}
