package eg.edmn.azmn.admin

import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The registration rules: one request per token, a new intent for a new token, a dropped connection keeps the key, and a
 * build with no provider sends nothing at all. The iOS twin is `AdminPushRegistration`, driven the same way.
 */
class AdminPushTest {
    private class FakeSource(var next: String?) : AdminPushTokenSource {
        override suspend fun token(): String? = next
    }

    private class FakePort : AdminPushPort {
        val saved = mutableListOf<Pair<String, String>>()
        val deleted = mutableListOf<String>()
        var failure: AdminFailure? = null

        override suspend fun savePushToken(token: String, idempotencyKey: String) {
            failure?.let { throw it }
            saved += token to idempotencyKey
        }

        override suspend fun deletePushToken(idempotencyKey: String) {
            failure?.let { throw it }
            deleted += idempotencyKey
        }
    }

    @Test
    fun aTokenIsSentOnce() = runTest {
        val port = FakePort()
        val push = AdminPush(FakeSource("token-a"), port)

        push.register()
        push.register()

        assertEquals(1, port.saved.size)
        assertEquals("token-a", port.saved.single().first)
        assertEquals("token-a", push.registeredToken)
    }

    @Test
    fun aChangedTokenIsANewIntent() = runTest {
        val port = FakePort()
        val source = FakeSource("token-a")
        val push = AdminPush(source, port)

        push.register()
        source.next = "token-b"
        push.register()

        assertEquals(listOf("token-a", "token-b"), port.saved.map { it.first })
        assertTrue(port.saved[0].second != port.saved[1].second)
    }

    @Test
    fun aDroppedConnectionKeepsTheKeySoTheRetryReplays() = runTest {
        val port = FakePort()
        val push = AdminPush(FakeSource("token-a"), port)

        port.failure = AdminFailure("network", transient = true)
        push.register()
        assertNull(push.registeredToken)

        port.failure = null
        push.register()

        assertEquals(1, port.saved.size)
        assertEquals("token-a", push.registeredToken)
    }

    @Test
    fun signOutDeletesTheTokenItRegistered() = runTest {
        val port = FakePort()
        val push = AdminPush(FakeSource("token-a"), port)

        push.register()
        push.unregister()

        assertEquals(1, port.deleted.size)
        assertNull(push.registeredToken)
    }

    @Test
    fun aBuildWithNoProviderSendsNothing() = runTest {
        val port = FakePort()
        val push = AdminPush(null, port)

        push.register()
        push.unregister()

        assertTrue(port.saved.isEmpty())
        assertTrue(port.deleted.isEmpty())
    }
}
