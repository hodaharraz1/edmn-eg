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

/** The two ends of a day range: each end must be usable, and the low end must not pass the high one. */
fun azmnDaysRangeProblem(minText: String, maxText: String): AzmnNumberProblem? {
    azmnWholeNumberProblem(minText)?.let { return it }
    azmnWholeNumberProblem(maxText)?.let { return it }
    val min = azmnLatinDigits(minText).trim().toInt()
    val max = azmnLatinDigits(maxText).trim().toInt()
    return if (min > max) AzmnNumberProblem.RangeInverted else null
}
