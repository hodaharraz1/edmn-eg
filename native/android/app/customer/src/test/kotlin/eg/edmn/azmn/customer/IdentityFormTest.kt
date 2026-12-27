package eg.edmn.azmn.customer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The buyer's National ID form. The server refuses an order, a payment receipt and a withdrawal until it is approved, so
 * the form has to accept what the server accepts and say no to what it refuses, before anything is sent.
 */
class IdentityFormTest {
    @Test
    fun `a three-word name and fourteen digits pass`() {
        assertEquals(emptySet<String>(), identityFormErrors("أحمد محمد علي", "29001011234567"))
    }

    @Test
    fun `Arabic-Indic digits count as digits`() {
        assertEquals(emptySet<String>(), identityFormErrors("أحمد محمد علي", "٢٩٠٠١٠١١٢٣٤٥٦٧"))
    }

    @Test
    fun `a two-word name is refused`() {
        assertEquals(setOf("name"), identityFormErrors("أحمد محمد", "29001011234567"))
    }

    @Test
    fun `a number that is not fourteen digits is refused`() {
        assertEquals(setOf("number"), identityFormErrors("أحمد محمد علي", "2900101123456"))
        assertEquals(setOf("number"), identityFormErrors("أحمد محمد علي", "29001011234567 8"))
    }

    @Test
    fun `the form shows only while the server takes a submission`() {
        assertTrue(identityTakesSubmission("INCOMPLETE"))
        assertTrue(identityTakesSubmission("MORE_INFO_REQUIRED"))
        assertTrue(identityTakesSubmission("REVERIFICATION_REQUIRED"))
        assertFalse(identityTakesSubmission("PENDING_REVIEW"))
        assertFalse(identityTakesSubmission("APPROVED"))
        assertFalse(identityTakesSubmission("REJECTED"))
    }
}
