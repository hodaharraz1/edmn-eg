package eg.edmn.azmn.customer

/**
 * The server's rule, copied from the Flutter app's `version.dart` so both apps answer the same question the same way: take
 * the three numeric parts before any `+`, compare them in order, and a build equal to the minimum is still supported.
 */
internal fun isVersionSupported(current: String, minimum: String): Boolean {
    fun parse(version: String): List<Int> =
        version.substringBefore('+').split('.').map { it.toIntOrNull() ?: 0 }.let { it + listOf(0, 0, 0) }

    val mine = parse(current)
    val floor = parse(minimum)
    for (index in 0..2) {
        if (mine[index] != floor[index]) return mine[index] > floor[index]
    }
    return true
}
