package eg.edmn.azmn.admin

import eg.edmn.azmn.core.session.SessionManager
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test

/**
 * The rule every admin write follows: one key per intent, kept across a network failure and retired on a final answer.
 * The iOS twin is `AdminIdempotencyTests` in AzmnAdminKit, with the same cases and the same intent strings.
 */
class IdempotencyTest {
    private fun model(): AdminModel {
        val store = FakeSessionStore()
        val auth = FakeAuthFlow()
        return AdminModel(SessionManager(store, auth, clock = { 0 }), FakeGateway(), auth, "1.0.0")
    }

    @Test
    fun `an intent keeps its key until it is settled`() {
        val keys = IdempotencyKeys()
        val first = keys.key("safety.start:r1")
        assertEquals(first, keys.key("safety.start:r1"))
        keys.settle("safety.start:r1")
        assertNotEquals(first, keys.key("safety.start:r1"))
    }

    @Test
    fun `different intents get different keys`() {
        val keys = IdempotencyKeys()
        val minted = listOf(
            keys.key("safety.start:r1"),
            keys.key("safety.start:r2"),
            keys.key("dispute.note:d1:a"),
            keys.key("dispute.note:d1:b"),
        )
        assertEquals(4, minted.toSet().size)
        assertEquals(4, keys.pendingIntents)
    }

    @Test
    fun `only a final answer retires the key`() {
        val keys = IdempotencyKeys()
        keys.key("support.reply:t1:hello")
        keys.settleIfFinal("support.reply:t1:hello", AdminFailure(null, "connection reset"))
        assertEquals(1, keys.pendingIntents)
        keys.settleIfFinal("support.reply:t1:hello", AdminFailure("invalid_state"))
        assertEquals(0, keys.pendingIntents)
    }

    @Test
    fun `a write keeps its key after a network failure and renews it after a final answer`() = runTest {
        val model = model()
        val sent = mutableListOf<String>()
        runCatching {
            model.write<Unit>("support.reply:t1:hello") { key ->
                sent += key
                throw IllegalStateException("offline")
            }
        }
        runCatching {
            model.write<Unit>("support.reply:t1:hello") { key ->
                sent += key
                throw AdminFailure("conflict")
            }
        }
        model.write("support.reply:t1:hello") { key -> sent += key }
        model.write("support.reply:t1:hello") { key -> sent += key }
        assertEquals(4, sent.size)
        assertEquals(sent[0], sent[1])
        assertNotEquals(sent[1], sent[2])
        assertNotEquals(sent[2], sent[3])
    }
}
