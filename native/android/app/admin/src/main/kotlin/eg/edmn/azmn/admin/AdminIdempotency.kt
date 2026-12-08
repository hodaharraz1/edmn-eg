package eg.edmn.azmn.admin

/**
 * One key per intent, kept until the server has answered for good.
 *
 * Every admin write carries an `Idempotency-Key`. The rule the screens follow: a key belongs to an intent - "remove
 * safety report r1 with this note" - not to a tap. A retry after a dropped connection must send the same key so the
 * server replays its first answer instead of acting twice, so a network failure keeps the key. The key is retired only
 * when the server has given a final answer: success, or one of the two refusals that mean the state the request assumed
 * has moved on (`conflict`, `invalid_state`), because the next attempt is then a new intent.
 *
 * The intent string carries the parameters that make it that intent - the ids and the text - so a second note on the
 * same dispute is a new intent with its own key, never a replay of the first one.
 *
 * The iOS twin is `AdminIdempotency` in AzmnAdminKit, with the same rule and the same intent strings.
 */
class IdempotencyKeys {
    private val keys = mutableMapOf<String, String>()

    /** The key for [intent]: minted once, then the same string until the intent is settled. */
    fun key(intent: String): String = keys.getOrPut(intent) { newIdempotencyKey() }

    /** The server answered for good: the next attempt at this intent is a new intent. */
    fun settle(intent: String) {
        keys.remove(intent)
    }

    /** What the key does after [failure]: success (`null`) settles it, a final refusal settles it, anything else keeps it. */
    fun settleIfFinal(intent: String, failure: AdminFailure?) {
        if (failure == null || failure.retiresIdempotencyKey) settle(intent)
    }

    /** How many intents are still holding a key. The tests read it; nothing in the app needs it. */
    val pendingIntents: Int get() = keys.size
}

/** The answers that end an intent: the state the request assumed has moved on, so the next attempt is a new intent. */
val AdminFailure.retiresIdempotencyKey: Boolean
    get() = code == "conflict" || code == "invalid_state"
