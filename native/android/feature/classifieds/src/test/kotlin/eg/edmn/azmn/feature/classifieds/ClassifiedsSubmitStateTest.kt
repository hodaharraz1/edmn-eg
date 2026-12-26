package eg.edmn.azmn.feature.classifieds

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * The wizard's create-then-publish keys. The bug this guards: a publish that failed used to leave a draft behind while the
 * create key had already changed, so the next tap made a second ad.
 */
class ClassifiedsSubmitStateTest {
    private fun state(): ClassifiedsSubmitState {
        var n = 0
        return ClassifiedsSubmitState { "key-${++n}" }
    }

    @Test
    fun aDraftKeepsTheCreateKeySoARetryCannotMakeASecondAd() {
        val state = state()
        val createKey = state.submitKey
        state.onCreated("ad-1")
        assertEquals("ad-1", state.createdId)
        assertEquals(createKey, state.submitKey)
    }

    @Test
    fun thePublishKeyIsTheSameForRetriesOfTheSameDraft() {
        val state = state()
        val publishKey = state.publishKey
        state.onCreated("ad-1")
        assertEquals(publishKey, state.publishKey)
    }

    @Test
    fun publishingClearsTheDraftAndStartsNewKeys() {
        val state = state()
        val createKey = state.submitKey
        val publishKey = state.publishKey
        state.onCreated("ad-1")
        state.onPublished()
        assertNull(state.createdId)
        assertNotEquals(createKey, state.submitKey)
        assertNotEquals(publishKey, state.publishKey)
    }

    @Test
    fun aSecondAdDoesNotReuseTheFirstOnesKeys() {
        val state = state()
        state.onCreated("ad-1")
        state.onPublished()
        state.onCreated("ad-2")
        assertEquals("ad-2", state.createdId)
        assertNotEquals("key-1", state.submitKey)
    }
}
