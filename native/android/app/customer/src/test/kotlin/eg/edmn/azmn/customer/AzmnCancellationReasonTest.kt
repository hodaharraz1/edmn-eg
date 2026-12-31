package eg.edmn.azmn.customer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The rule the accept-cancellation form follows: `reasonSchema` in `src/server/modules/_shared.ts` is
 * `z.string().trim().min(3)`, so two characters are refused and three are accepted, both counted after trimming.
 */
class AzmnCancellationReasonTest {
    @Test
    fun aReasonShorterThanThreeIsNotSent() {
        assertNull(AzmnCancellationReason.note(""))
        assertNull(AzmnCancellationReason.note("   "))
        assertNull(AzmnCancellationReason.note("no"))
        assertNull(AzmnCancellationReason.note(" no "))
    }

    @Test
    fun aReasonOfExactlyThreeIsSentTrimmed() {
        assertEquals("why", AzmnCancellationReason.note(" why "))
    }

    @Test
    fun theWholeReasonIsKept() {
        assertEquals("customer asked to cancel", AzmnCancellationReason.note("  customer asked to cancel  "))
    }

    @Test
    fun theMinimumIsTheServersThree() {
        assertEquals(3, AzmnCancellationReason.minimumLength)
    }
}
