package eg.edmn.azmn.admin

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AdminLimitsTest {

    @Test
    fun mfaCodeIsSixDigitsOnly() {
        assertTrue(AdminLimits.isMfaCode("123456"))
        assertFalse(AdminLimits.isMfaCode("12345"))
        assertFalse(AdminLimits.isMfaCode("1234567"))
        assertFalse(AdminLimits.isMfaCode("12345a"))
        assertFalse(AdminLimits.isMfaCode(""))
        // Arabic-Indic digits look like a code but are not what the server's ^\d{6}$ accepts.
        assertFalse(AdminLimits.isMfaCode("\u0661\u0662\u0663\u0664\u0665\u0666"))
    }

    @Test
    fun lengthsAreMeasuredAfterTrimming() {
        assertTrue(AdminLimits.longEnough("abc", AdminLimits.SAFETY_NOTE_MIN))
        assertTrue(AdminLimits.longEnough("  abc  ", AdminLimits.SAFETY_NOTE_MIN))
        assertFalse(AdminLimits.longEnough("ab", AdminLimits.SAFETY_NOTE_MIN))
        assertFalse(AdminLimits.longEnough("   ", AdminLimits.SAFETY_NOTE_MIN))
        assertTrue(AdminLimits.longEnough("abc", AdminLimits.CLASSIFIED_REASON_MIN))
        assertFalse(AdminLimits.longEnough("abc", AdminLimits.REVOKE_REASON_MIN))
    }

    @Test
    fun userIdIsTheUuidTheSpecDeclares() {
        assertTrue(AdminLimits.isUserId("3f2504e0-4f89-41d3-9a0c-0305e82c3301"))
        assertTrue(AdminLimits.isUserId("  3F2504E0-4F89-41D3-9A0C-0305E82C3301  "))
        assertTrue(AdminLimits.isUserId("00000000-0000-0000-0000-000000000000"))
        assertTrue(AdminLimits.isUserId("ffffffff-ffff-ffff-ffff-ffffffffffff"))
        // A typed id that lost or gained a character: the server refuses it without naming the field.
        assertFalse(AdminLimits.isUserId("3f2504e0-4f89-41d3-9a0c-0305e82c330"))
        assertFalse(AdminLimits.isUserId("3f2504e0-4f89-41d3-9a0c-0305e82c33011"))
        assertFalse(AdminLimits.isUserId(""))
        assertFalse(AdminLimits.isUserId("   "))
        assertFalse(AdminLimits.isUserId("not-a-uuid"))
        // Arabic-Indic digits are not hex digits, so an id typed with them is refused here, not on the server.
        assertFalse(AdminLimits.isUserId("\u0663f2504e0-4f89-41d3-9a0c-0305e82c3301"))
    }

    @Test
    fun theServerMinimumsAreTheOnesTheDocumentDeclares() {
        // adminDecideSafetyReport.note minLength 3, adminDecideClassified reason checked at 3 by the service,
        // adminRevokeUserSessions.reason minLength 5, adminAddDisputeNote.body and adminReplySupportTicket.body 2.
        assertTrue(AdminLimits.SAFETY_NOTE_MIN == 3)
        assertTrue(AdminLimits.CLASSIFIED_REASON_MIN == 3)
        assertTrue(AdminLimits.REVOKE_REASON_MIN == 5)
        assertTrue(AdminLimits.MESSAGE_MIN == 2)
    }
}
