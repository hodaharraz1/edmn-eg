package eg.edmn.azmn.admin

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * ADMIN-NOTECLEAR-01: the one rule both screens call when a reviewer opens a row's note field.
 *
 * Safety keeps its note in `note` and Classifieds keeps its reason in `reason`; the two screens now ask the same question
 * before they open a row, so a single test holds both.
 */
class RowDraftTest {

    @Test
    fun openingADifferentRowStartsEmpty() {
        // Safety: a note written on report A must not follow the reviewer to report B.
        assertTrue(rowFieldStartsEmpty("report-a", "report-b"))
        // Classifieds: the same rule for a rejection reason.
        assertTrue(rowFieldStartsEmpty("listing-a", "listing-b"))
        // The first row opened on a fresh screen has nothing to keep either way.
        assertTrue(rowFieldStartsEmpty(null, "report-a"))
        assertTrue(rowFieldStartsEmpty(null, "listing-a"))
    }

    @Test
    fun reopeningTheSameRowKeepsWhatWasTyped() {
        // Tapping the row that is already open is not a new draft: it must not wipe the words under the reviewer's eyes.
        assertFalse(rowFieldStartsEmpty("report-a", "report-a"))
        assertFalse(rowFieldStartsEmpty("listing-a", "listing-a"))
    }
}
