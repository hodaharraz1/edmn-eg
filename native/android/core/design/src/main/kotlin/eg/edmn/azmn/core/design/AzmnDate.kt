package eg.edmn.azmn.core.design

import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * The one date formatter in the app, so a later package never writes a second one.
 *
 * Same output as the Flutter `formatDateTime`: the long Arabic date, then the time after a hyphen, in the device's own
 * zone. The Arabic locale gives Arabic-Indic digits, which is what the Flutter screen shows. An unparsable or missing
 * value gives the same dash as [AzmnMoney], so a missing figure never looks like today.
 */
object AzmnDate {
    private val LOCALE: Locale = Locale.forLanguageTag("ar-EG")
    private val DATE: DateTimeFormatter = DateTimeFormatter.ofPattern("d MMMM yyyy", LOCALE)
    private val TIME: DateTimeFormatter = DateTimeFormatter.ofPattern("h:mm a", LOCALE)
    private val DASH: String = String(Character.toChars(0x2014))

    fun date(iso: String?): String = parse(iso)?.let { DATE.format(it) } ?: DASH

    fun dateTime(iso: String?): String {
        val at = parse(iso) ?: return DASH
        return DATE.format(at) + " - " + TIME.format(at)
    }

    fun fromInstant(instant: Instant?): String =
        instant?.let { DATE.format(it.atZone(ZoneId.systemDefault())) } ?: DASH

    private fun parse(iso: String?): OffsetDateTime? {
        if (iso.isNullOrBlank()) return null
        return runCatching { OffsetDateTime.parse(iso).atZoneSameInstant(ZoneId.systemDefault()).toOffsetDateTime() }
            .recoverCatching { Instant.parse(iso).atZone(ZoneId.systemDefault()).toOffsetDateTime() }
            .getOrNull()
    }
}
