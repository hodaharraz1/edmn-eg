package eg.edmn.azmn.admin

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Flutter parity: `adminStatus` in `monitoring_screens.dart` maps a server code to a sentence and a tone. The unknown code
 * is the case that matters - it must stay visible, neutrally, rather than disappear from the list.
 */
class AdminStatusTest {
    @Test
    fun `known statuses keep the label and tone the Flutter map gives them`() {
        assertEquals(R.string.admin_status_pending_review to Tone.warning, adminStatus("PENDING_REVIEW"))
        assertEquals(R.string.admin_status_approved to Tone.success, adminStatus("APPROVED"))
        assertEquals(R.string.admin_status_open to Tone.danger, adminStatus("OPEN"))
        assertEquals(R.string.admin_status_closed to Tone.neutral, adminStatus("CLOSED"))
        assertEquals(R.string.status_paid to Tone.info, adminStatus("PAID"))
        assertEquals(R.string.admin_stage_overdue to Tone.danger, adminStatus("OVERDUE"))
        assertEquals(R.string.admin_status_cod_collected to Tone.warning, adminStatus("COD_COLLECTED"))
    }

    @Test
    fun `an unknown code is shown as it is, neutrally`() {
        assertEquals(UNKNOWN_LABEL to Tone.neutral, adminStatus("SOMETHING_NEW"))
    }

    @Test
    fun `a return's next step follows its status`() {
        assertEquals(R.string.admin_ret_next_in_transit, adminReturnNextStep("RETURN_IN_TRANSIT"))
        assertEquals(R.string.admin_ret_next_closed, adminReturnNextStep("WHATEVER"))
    }

    @Test
    fun `safety statuses and reasons have their own sentences`() {
        assertEquals(R.string.admin_safety_status_new, safetyStatusLabel("NEW"))
        assertEquals(R.string.admin_safety_status_review, safetyStatusLabel("UNDER_REVIEW"))
        assertEquals(UNKNOWN_LABEL, safetyStatusLabel("APPROVED"))
        assertEquals(R.string.admin_safety_reason_scam, safetyReasonLabel("SCAM"))
        assertEquals(R.string.admin_safety_reason_prohibited_item, safetyReasonLabel("PROHIBITED_ITEM"))
        assertEquals(UNKNOWN_LABEL, safetyReasonLabel("SOMETHING_ELSE"))
    }

    @Test
    fun `classified statuses reuse the customer app's sentences`() {
        assertEquals(R.string.classifieds_status_pending, classifiedStatusLabel("PENDING"))
        assertEquals(R.string.classifieds_status_active, classifiedStatusLabel("ACTIVE"))
        assertEquals(UNKNOWN_LABEL, classifiedStatusLabel("DRAFT"))
    }
}
