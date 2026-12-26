package eg.edmn.azmn.admin

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * ADMIN-CONFIRM-01: the confirmations every admin write asks for first.
 *
 * The screens pass these to [AdminConfirmHost] before they call the gateway, so a wrong entry here is a wrong sentence in
 * front of a reviewer, and a missing one is an action that runs from the first tap again.
 */
class AdminConfirmationsTest {

    @Test
    fun everyConfirmationHasItsOwnSentenceAndTheOneTitle() {
        val all = AdminConfirmations.all
        assertEquals(12, all.size)
        // One title for all of them: the sentence is what names the action, so the title never repeats it.
        assertEquals(1, all.map { it.titleRes }.distinct().size)
        assertEquals(all.size, all.map { it.messageRes }.distinct().size)
        assertTrue(all.none { it.titleRes == 0 || it.messageRes == 0 })
    }

    @Test
    fun onlyRemovingContentAndCuttingSessionsAreDangerous() {
        // The owner's line: removal and session cuts carry the danger colour; the rest are ordinary confirms.
        assertEquals(
            listOf(
                AdminConfirmations.safetyRemove,
                AdminConfirmations.revokeSession,
                AdminConfirmations.revokeOthers,
                AdminConfirmations.revokeUser,
                // SAFE-DEALS: closing a deal report cannot be undone from the app.
                AdminConfirmations.dealReportClose,
            ),
            AdminConfirmations.all.filter { it.danger },
        )
    }

    @Test
    fun assigningNamesTheColleague() {
        val confirmation = AdminConfirmations.assign("منى")
        assertEquals("منى", confirmation.messageArg)
        assertFalse(confirmation.danger)
        // The message is the one with the placeholder; everything else is a whole sentence.
        assertTrue(AdminConfirmations.all.none { it.messageArg != null })
    }
}
