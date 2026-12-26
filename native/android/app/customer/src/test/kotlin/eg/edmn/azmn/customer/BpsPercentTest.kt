package eg.edmn.azmn.customer

import org.junit.Assert.assertEquals
import org.junit.Test

/** The commission line prints basis points the way the web form does: Latin digits, at most two decimals. */
class BpsPercentTest {
    @Test
    fun wholePercent() = assertEquals("3%", bpsPercent(300))

    @Test
    fun oneDecimal() = assertEquals("2.5%", bpsPercent(250))

    @Test
    fun twoDecimals() = assertEquals("1.25%", bpsPercent(125))

    @Test
    fun underOnePercent() = assertEquals("0.05%", bpsPercent(5))

    @Test
    fun zero() = assertEquals("0%", bpsPercent(0))
}
