package eg.edmn.azmn.customer

/**
 * FIX-SPEED-01: one in-memory copy of the catalog reads the app shows again and again.
 *
 * A screen that is reopened (back navigation, tab switch) draws what it already had instead of a spinner, and a read
 * younger than [FRESH_MILLIS] is served without touching the network at all, so the two category loads on Home become
 * one. The cache holds what the server returned, never a computed value, and it is emptied on sign-out so one account
 * never sees another's catalog.
 */
object CatalogCache {
    /** How long a stored read is served without asking the server again. */
    const val FRESH_MILLIS: Long = 60_000

    private class Entry(val value: Any, val storedAt: Long)

    private val entries = mutableMapOf<String, Entry>()

    @Suppress("UNCHECKED_CAST")
    fun <T> value(key: String): T? = entries[key]?.value as? T

    fun isFresh(key: String, now: Long = System.currentTimeMillis()): Boolean =
        entries[key]?.let { now - it.storedAt < FRESH_MILLIS } == true

    fun <T : Any> store(key: String, value: T, now: Long = System.currentTimeMillis()) {
        entries[key] = Entry(value, now)
    }

    fun clear() = entries.clear()
}
