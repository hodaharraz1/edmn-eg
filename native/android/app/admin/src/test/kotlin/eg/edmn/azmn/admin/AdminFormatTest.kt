package eg.edmn.azmn.admin

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.OffsetDateTime
import java.time.ZoneId

/**
 * Flutter parity: `formatEgp` in `packages/edmn_core/lib/src/money/money.dart` decides every amount the console shows, so
 * these cases are copied from it: grouping, the dropped trailing zeros, the single decimal, the negative and the null.
 */
class AdminFormatTest {
    private val egp = String(charArrayOf(Char(0x62C), Char(0x2E), Char(0x645)))
    private val dash = String(charArrayOf(Char(0x2014)))

    @Test
    fun `a whole pound prints without decimals`() {
        assertEquals("1,000 $egp", formatEgp(100_000))
    }

    @Test
    fun `a tenth of a pound prints one decimal`() {
        assertEquals("12.5 $egp", formatEgp(1_250))
    }

    @Test
    fun `piastres print two decimals`() {
        assertEquals("123.45 $egp", formatEgp(12_345))
    }

    @Test
    fun `zero prints as zero`() {
        assertEquals("0 $egp", formatEgp(0))
    }

    @Test
    fun `a negative amount keeps its sign`() {
        assertEquals("-1.5 $egp", formatEgp(-150))
    }

    @Test
    fun `no amount is the dash the app uses`() {
        assertEquals(dash, formatEgp(null))
    }

    @Test
    fun `english puts the code before the number`() {
        assertEquals("EGP 1,000", formatEgp(100_000, languageCode = "en"))
    }

    @Test
    fun `a fixed amount always carries two decimals`() {
        assertEquals("1,000.00 $egp", formatEgp(100_000, fixed = true))
    }

    @Test
    fun `time is the detail screens' format in the given zone`() {
        val at = OffsetDateTime.parse("2026-03-04T09:05:00Z")
        assertEquals("2026-03-04 09:05", formatTime(at, ZoneId.of("UTC")))
        assertEquals("2026-03-04", formatDate(at, ZoneId.of("UTC")))
    }

    @Test
    fun `a missing time is empty, not a placeholder`() {
        assertEquals("", formatTime(null))
        assertEquals("", formatDate(null))
    }
}
