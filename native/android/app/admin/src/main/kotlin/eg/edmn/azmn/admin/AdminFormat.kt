package eg.edmn.azmn.admin

import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/**
 * Formats EGP exactly like the web's `formatEGP` and Flutter's `formatEgp`: Western digits, `,` grouping, up to two
 * decimals with trailing zeros dropped, then the Arabic pound suffix in Arabic or `EGP ` in English. Null -> the em dash the app uses for
 * "no amount". Integer arithmetic only: no double ever touches money.
 */
fun formatEgp(piastres: Int?, languageCode: String = "ar", fixed: Boolean = false): String {
    if (piastres == null) return DASH
    val negative = piastres < 0
    val abs = kotlin.math.abs(piastres)
    val whole = abs / 100
    val cents = abs % 100
    val grouped = groupThousands(whole.toString())
    val frac = when {
        fixed -> "." + cents.toString().padStart(2, '0')
        cents == 0 -> ""
        cents % 10 == 0 -> "." + (cents / 10)
        else -> "." + cents.toString().padStart(2, '0')
    }
    val number = (if (negative) "-" else "") + grouped + frac
    return if (languageCode == "en") "EGP $number" else "$number $EGP"
}

/**
 * The currency and the "no amount" dash are built from code points, never typed: the patch that carries this file is
 * ASCII only, and the Arabic suffix must be exactly the one formatEGP prints.
 */
private val EGP: String = String(charArrayOf(Char(0x62C), Char(0x2E), Char(0x645)))
private val DASH: String = String(charArrayOf(Char(0x2014)))

private fun groupThousands(digits: String): String {
    val out = StringBuilder()
    for (i in digits.indices) {
        if (i > 0 && (digits.length - i) % 3 == 0) out.append(',')
        out.append(digits[i])
    }
    return out.toString()
}

private val TIME: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm")
private val DATE: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd")

/** The Flutter detail screens' `fmtTime`: local time, `yyyy-MM-dd HH:mm`, empty when there is no value. */
fun formatTime(value: OffsetDateTime?, zone: ZoneId = ZoneId.systemDefault()): String =
    value?.atZoneSameInstant(zone)?.format(TIME) ?: ""

/** The list rows' `_date`: the day only. */
fun formatDate(value: OffsetDateTime?, zone: ZoneId = ZoneId.systemDefault()): String =
    value?.atZoneSameInstant(zone)?.format(DATE) ?: ""
