package eg.edmn.azmn.feature.classifieds

import java.util.UUID

/**
 * FIX-CLSPUBLISH-01: the wizard created and published in one try and minted a fresh create key the moment the create
 * returned, so a publish that failed left the draft on the server and the next tap created a second ad: a duplicate the
 * seller never asked for, or a draft they could not see. This keeps the created id and both keys across retries: a retry
 * publishes the draft it already made, and the keys only change once the ad is actually live.
 */
class ClassifiedsSubmitState(private val newKey: () -> String = { UUID.randomUUID().toString() }) {
    /** The create key. It stays the same until the ad is published, so a retry cannot create a second listing. */
    var submitKey: String = newKey()
        private set

    /** The publish key for the draft in hand. It stays the same across retries of the same draft. */
    var publishKey: String = newKey()
        private set

    /** The draft the server already created, or null when nothing exists yet. */
    var createdId: String? = null
        private set

    /** The draft exists now: the next attempt publishes it instead of creating another. */
    fun onCreated(id: String) {
        createdId = id
    }

    /** The ad is live: the next ad starts with new keys and no draft. */
    fun onPublished() {
        createdId = null
        submitKey = newKey()
        publishKey = newKey()
    }
}
