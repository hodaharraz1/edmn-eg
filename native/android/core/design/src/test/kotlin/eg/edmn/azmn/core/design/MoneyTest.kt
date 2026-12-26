package eg.edmn.azmn.core.design

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The one place a number of piastres becomes money a person reads. Every screen that shows an amount goes through this
 * function, so a wrong grouping or a missing fraction is wrong on every screen at once.
 *
 * The currency word is built from code points here for the same reason the function builds it that way: the source files
 * stay plain ASCII.
 */
class MoneyTest {
    private val currency = String(Character.toChars(0x062C)) + "." + String(Character.toChars(0x0645))
    private val dash = String(Character.toChars(0x2014))

    @Test
    fun `a missing amount is the dash and never a zero`() {
        assertEquals(dash, AzmnMoney.egp(null))
    }

    @Test
    fun `zero is drawn as zero`() {
        assertEquals("0 $currency", AzmnMoney.egp(0))
    }

    @Test
    fun `whole pounds carry no fraction`() {
        assertEquals("120 $currency", AzmnMoney.egp(12000))
    }

    @Test
    fun `a ten-piastre step is one digit and the rest are two`() {
        assertEquals("123.45 $currency", AzmnMoney.egp(12345))
        assertEquals("0.01 $currency", AzmnMoney.egp(1))
        assertEquals("0.1 $currency", AzmnMoney.egp(10))
        assertEquals("12.5 $currency", AzmnMoney.egp(1250))
        assertEquals("12.05 $currency", AzmnMoney.egp(1205))
    }

    @Test
    fun `English puts EGP in front of the number`() {
        assertEquals("EGP 12.5", AzmnMoney.egp(1250, languageCode = "en"))
        assertEquals("EGP 1,234.05", AzmnMoney.egp(123405, languageCode = "en"))
        assertEquals("EGP 120.00", AzmnMoney.egp(12000, languageCode = "en", fixed = true))
    }

    @Test
    fun `the fixed form keeps the fraction on whole pounds`() {
        assertEquals("120.00 $currency", AzmnMoney.egp(12000, fixed = true))
    }

    @Test
    fun `a negative amount keeps its sign`() {
        assertEquals("-5 $currency", AzmnMoney.egp(-500))
        assertEquals("-123.45 $currency", AzmnMoney.egp(-12345))
    }

    @Test
    fun `thousands are grouped in threes`() {
        assertEquals("1,234,567.89 $currency", AzmnMoney.egp(123456789))
        assertEquals("1,000 $currency", AzmnMoney.egp(100000))
    }

    @Test
    fun `the largest amount the API can send keeps every digit`() {
        assertEquals("21,474,836.47 $currency", AzmnMoney.egp(Int.MAX_VALUE))
        assertEquals("-21,474,836.47 $currency", AzmnMoney.egp(Int.MIN_VALUE + 1))
    }

    @Test
    fun `the currency word comes last after one space`() {
        val text = AzmnMoney.egp(12345)
        assertTrue(text, text.endsWith(" $currency"))
        assertEquals(1, text.count { it == ' ' })
    }
}
