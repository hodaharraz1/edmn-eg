package eg.edmn.azmn.customer

import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The ship date the seller picks: today by default, never more than two days ahead (the server's own limit), and no lower
 * bound because a shipment is often marked after it went out.
 */
class AzmnShipDateTest {
    private val today: LocalDate = LocalDate.of(2026, 12, 12)

    @Test
    fun todayAndTheTwoDaysAheadAreAccepted() {
        assertTrue(AzmnShipDate.allows(today, today))
        assertTrue(AzmnShipDate.allows(today.plusDays(1), today))
        assertTrue(AzmnShipDate.allows(today.plusDays(2), today))
    }

    @Test
    fun theThirdDayAheadIsRefusedBecauseTheServerRefusesIt() {
        assertFalse(AzmnShipDate.allows(today.plusDays(3), today))
    }

    @Test
    fun aDayInThePastIsAccepted() {
        assertTrue(AzmnShipDate.allows(today.minusDays(30), today))
    }

    @Test
    fun theWireValueCarriesThePickedDayInThePhonesZone() {
        val value = AzmnShipDate.wire(today, LocalTime.of(9, 30), ZoneId.of("Africa/Cairo"))
        assertEquals("2026-12-12T09:30+02:00", value)
    }
}
