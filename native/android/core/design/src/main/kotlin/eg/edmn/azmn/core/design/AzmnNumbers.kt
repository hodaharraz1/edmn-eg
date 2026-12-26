package eg.edmn.azmn.core.design

/**
 * What is wrong with a number a person typed, or null when the form may send it. A field never decides this on its own:
 * the form asks, and draws the message under the field with the button off. No screen may turn an unusable value into a
 * default, because 0 days or 0 pounds is a value the seller never chose.
 */
enum class AzmnNumberProblem { Empty, NotANumber, TooSmall, RangeInverted }

/** A whole number the form needs, at least [minimum]. Days and quantities are this. */
fun azmnWholeNumberProblem(text: String, minimum: Int = 1): AzmnNumberProblem? {
    val trimmed = azmnLatinDigits(text).trim()
    if (trimmed.isEmpty()) return AzmnNumberProblem.Empty
    val value = trimmed.toIntOrNull() ?: return AzmnNumberProblem.NotANumber
    if (value < minimum) return AzmnNumberProblem.TooSmall
    return null
}

/** An amount of money, which may carry two decimals. [allowZero] is false where zero is not a real answer. */
fun azmnAmountProblem(text: String, allowZero: Boolean = true): AzmnNumberProblem? {
    val trimmed = azmnLatinDigits(text).trim()
    if (trimmed.isEmpty()) return AzmnNumberProblem.Empty
    val value = trimmed.toDoubleOrNull() ?: return AzmnNumberProblem.NotANumber
    if (value < 0.0) return AzmnNumberProblem.TooSmall
    if (!allowZero && value == 0.0) return AzmnNumberProblem.TooSmall
    return null
}

/**
 * The amount problem for a field that has not been touched yet: a form nobody has typed in is not an error, so the message
 * waits for the first keystroke while the button stays off because the value is still unusable.
 */
fun azmnTouchedAmountProblem(text: String, touched: Boolean, allowZero: Boolean = false): AzmnNumberProblem? {
    if (!touched && text.isBlank()) return null
    return azmnAmountProblem(text, allowZero)
}

/** One governorate's shipping numbers as the form holds them, before they are written to the row. */
data class AzmnShippingNumbers(
    val enabled: Boolean,
    val fee: String,
    val minDays: String,
    val maxDays: String,
)

/**
 * The first problem among the rows that are switched on. A switched-off row is not sent, so a half-typed number in it
 * must not block the save; a switched-on row must be complete.
 */
fun azmnShippingProblem(rows: List<AzmnShippingNumbers>): AzmnNumberProblem? {
    for (row in rows) {
        if (!row.enabled) continue
        azmnAmountProblem(row.fee)?.let { return it }
        azmnDaysRangeProblem(row.minDays, row.maxDays)?.let { return it }
    }
    return null
}

/** The two ends of a day range: each end must be usable, and the low end must not pass the high one. */
fun azmnDaysRangeProblem(minText: String, maxText: String): AzmnNumberProblem? {
    azmnWholeNumberProblem(minText)?.let { return it }
    azmnWholeNumberProblem(maxText)?.let { return it }
    val min = azmnLatinDigits(minText).trim().toInt()
    val max = azmnLatinDigits(maxText).trim().toInt()
    return if (min > max) AzmnNumberProblem.RangeInverted else null
}
