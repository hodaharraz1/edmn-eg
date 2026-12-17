package eg.edmn.azmn.core.design

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** What a number field answers: empty, not a number, too small, or the range upside down. Nothing is ever defaulted. */
class AzmnNumbersTest {
    @Test
    fun `an empty field is empty, not zero`() {
        assertEquals(AzmnNumberProblem.Empty, azmnWholeNumberProblem(""))
        assertEquals(AzmnNumberProblem.Empty, azmnWholeNumberProblem("   "))
        assertEquals(AzmnNumberProblem.Empty, azmnAmountProblem(""))
    }

    @Test
    fun `letters are not a number`() {
        assertEquals(AzmnNumberProblem.NotANumber, azmnWholeNumberProblem("abc"))
        assertEquals(AzmnNumberProblem.NotANumber, azmnAmountProblem("12.3.4"))
    }

    @Test
    fun `zero days is too small and zero pounds is allowed`() {
        assertEquals(AzmnNumberProblem.TooSmall, azmnWholeNumberProblem("0"))
        assertNull(azmnAmountProblem("0"))
        assertEquals(AzmnNumberProblem.TooSmall, azmnAmountProblem("0", allowZero = false))
        assertEquals(AzmnNumberProblem.TooSmall, azmnWholeNumberProblem("2", minimum = 3))
    }

    @Test
    fun `a day range is inverted only when the low end passes the high one`() {
        assertNull(azmnDaysRangeProblem("1", "3"))
        assertNull(azmnDaysRangeProblem("3", "3"))
        assertEquals(AzmnNumberProblem.RangeInverted, azmnDaysRangeProblem("4", "3"))
        assertEquals(AzmnNumberProblem.Empty, azmnDaysRangeProblem("", "3"))
        assertEquals(AzmnNumberProblem.NotANumber, azmnDaysRangeProblem("1", "x"))
    }

    @Test
    fun `arabic digits are read before the check`() {
        assertNull(azmnWholeNumberProblem("\u0663"))
        assertEquals(AzmnNumberProblem.TooSmall, azmnWholeNumberProblem("\u0660"))
        assertNull(azmnDaysRangeProblem("\u0661", "\u0663"))
    }

    @Test
    fun `an amount keeps its decimals`() {
        assertNull(azmnAmountProblem("12.50"))
        assertNull(azmnAmountProblem("\u0661\u0662\u066b\u0665\u0660"))
        assertEquals(AzmnNumberProblem.NotANumber, azmnAmountProblem("12,50"))
    }
}
