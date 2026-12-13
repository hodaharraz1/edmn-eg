package eg.edmn.azmn.customer

import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

/**
 * The day a shipment went out, chosen by the seller instead of read off the device clock.
 *
 * The screen sent `OffsetDateTime.now()`, so a phone whose clock was wrong wrote a wrong ship date into the order, and that
 * date is what the delivery window and the late-delivery count are measured against. The server refuses a date more than
 * two days ahead (`src/server/modules/mobile/seller.ts`), so the app offers nothing later than that and can never send one
 * the server would reject. There is no lower bound: a shipment can be marked after the fact.
 */
object AzmnShipDate {
    const val maximumDaysAhead = 2

    /** The last day the server accepts. */
    fun latest(today: LocalDate): LocalDate = today.plusDays(maximumDaysAhead.toLong())

    /** Whether the server would accept this day. */
    fun allows(date: LocalDate, today: LocalDate): Boolean = !date.isAfter(latest(today))

    /** The wire value: the picked day at the current time in the phone's own zone, the shape this field always carried. */
    fun wire(date: LocalDate, now: LocalTime = LocalTime.now(), zone: ZoneId = ZoneId.systemDefault()): String =
        date.atTime(now).atZone(zone).toOffsetDateTime().toString()
}
