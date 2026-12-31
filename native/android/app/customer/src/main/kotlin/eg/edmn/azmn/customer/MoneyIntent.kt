package eg.edmn.azmn.customer

import java.util.UUID

/**
 * One idempotency key per user action, held by the screen rather than minted inside the network call.
 *
 * A key minted per call makes a retry a new request: the server replays only for the same key, so a payout that already
 * reached the ledger is requested again. The key is renewed when the action is done, and when the server says the intent
 * itself is dead (`conflict` / `invalid_state`); a network failure and `idempotency_in_progress` keep it, because the first
 * attempt may still be running.
 */
internal class MoneyIntent(private val mint: () -> String = { UUID.randomUUID().toString() }) {
    var key: String = mint()
        private set

    /** The action finished, so the next one is a new intent. */
    fun onSuccess() {
        key = mint()
    }

    fun onFailure(code: String?) {
        if (code == "conflict" || code == "invalid_state") key = mint()
    }
}
