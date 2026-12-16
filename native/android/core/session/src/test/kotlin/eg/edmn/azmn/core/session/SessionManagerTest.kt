package eg.edmn.azmn.core.session

import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException

/**
 * Flutter parity: the Flutter app keeps one session and refreshes it through the same single-use refresh token, so the
 * cases that matter are the ones where a second refresh would revoke the session, and the ones where being offline must
 * not sign the user out.
 */
class SessionManagerTest {
    @Test
    fun `sign in stores the session and the installation id from the device`() = runTest {
        val store = FakeSessionStore()
        val manager = SessionManager(store, FakeAuthGateway(refreshAnswer = { tokens("a", "r") }), clock = { 0 })

        val session = manager.signIn("mona@demo.edmn.local", "pw", device)

        assertEquals("access-1", session.accessToken)
        assertEquals("installation-0000000001", session.installationId)
        assertEquals(1, store.writes)
        assertEquals(session, manager.current())
    }

    @Test
    fun `sign in carries the captcha answer to the gateway`() = runTest {
        val gateway = FakeAuthGateway(refreshAnswer = { tokens("a", "r") })
        val manager = SessionManager(FakeSessionStore(), gateway, clock = { 0 })

        manager.signIn("mona@demo.edmn.local", "pw", device, captchaToken = "turnstile-1")

        assertEquals("turnstile-1", gateway.lastCaptcha)
    }

    @Test
    fun `sign in without a captcha sends null, not an empty string`() = runTest {
        val gateway = FakeAuthGateway(refreshAnswer = { tokens("a", "r") })
        val manager = SessionManager(FakeSessionStore(), gateway, clock = { 0 })

        manager.signIn("mona@demo.edmn.local", "pw", device)

        assertNull(gateway.lastCaptcha)
    }

    @Test
    fun `registration stores the session the server returned, with the installation id from the device`() = runTest {
        val store = FakeSessionStore()
        val manager = SessionManager(store, FakeAuthGateway(refreshAnswer = { tokens("a", "r") }), clock = { 0 })

        val session = manager.register("Mona Ali", "mona@demo.edmn.local", "01012345678", "Passw0rd!", true, device)

        assertEquals("access-1", session.accessToken)
        assertEquals("installation-0000000001", session.installationId)
        assertEquals(1, store.writes)
        assertEquals(session, manager.current())
    }

    @Test
    fun `a fresh access token is used as it is, with no refresh call`() = runTest {
        val gateway = FakeAuthGateway(refreshAnswer = { tokens("access-2", "refresh-2") })
        val manager = SessionManager(FakeSessionStore(session(accessExpiresAt = 600_000)), gateway, clock = { 0 })

        val valid = manager.validSession()

        assertNotNull(valid)
        assertEquals("access-1", valid!!.accessToken)
        assertEquals(0, gateway.refreshCalls)
    }

    @Test
    fun `an expired access token is refreshed once and the new tokens are stored`() = runTest {
        val store = FakeSessionStore(session(accessExpiresAt = 1_000))
        val gateway = FakeAuthGateway(refreshAnswer = { tokens("access-2", "refresh-2", accessExpiresAt = 605_000) })
        val manager = SessionManager(store, gateway, clock = { 5_000 })

        val valid = manager.validSession()

        assertEquals("access-2", valid!!.accessToken)
        assertEquals("refresh-2", valid.refreshToken)
        assertEquals(1, gateway.refreshCalls)
        assertEquals(1, store.writes)
        assertEquals("access-2", store.read()!!.accessToken)
    }

    @Test
    fun `concurrent callers share one refresh, because a second refresh would revoke the session`() = runTest {
        val store = FakeSessionStore(session(accessExpiresAt = 1_000))
        val gateway = FakeAuthGateway(refreshAnswer = { tokens("access-2", "refresh-2", accessExpiresAt = 605_000) })
        val manager = SessionManager(store, gateway, clock = { 5_000 })

        val results = (1..5).map { async { manager.validSession() } }.awaitAll()

        assertEquals(1, gateway.refreshCalls)
        assertTrue(results.all { it?.accessToken == "access-2" })
    }

    @Test
    fun `a refused refresh clears the session`() = runTest {
        val store = FakeSessionStore(session(accessExpiresAt = 1_000))
        val gateway = FakeAuthGateway(refreshAnswer = { throw AuthFailure("unauthenticated") })
        val manager = SessionManager(store, gateway, clock = { 5_000 })

        assertNull(manager.validSession())
        assertEquals(1, store.clears)
        assertNull(manager.current())
    }

    @Test
    fun `a network failure during refresh keeps the session and rethrows`() = runTest {
        val store = FakeSessionStore(session(accessExpiresAt = 1_000))
        val gateway = FakeAuthGateway(refreshAnswer = { throw IOException("offline") })
        val manager = SessionManager(store, gateway, clock = { 5_000 })

        val failure = runCatching { manager.validSession() }

        assertTrue(failure.exceptionOrNull() is IOException)
        assertEquals(0, store.clears)
        assertNotNull(manager.current())
    }

    @Test
    fun `an ended session is dropped without a refresh call`() = runTest {
        val store = FakeSessionStore(session(accessExpiresAt = 1_000, sessionExpiresAt = 2_000))
        val gateway = FakeAuthGateway(refreshAnswer = { tokens("access-2", "refresh-2") })
        val manager = SessionManager(store, gateway, clock = { 5_000 })

        assertNull(manager.validSession())
        assertEquals(0, gateway.refreshCalls)
        assertEquals(1, store.clears)
    }

    @Test
    fun `the access token is treated as expired within the skew window`() = runTest {
        // 500 ms of life left, which is inside the 60 s skew: this is the case the name describes.
        val store = FakeSessionStore(session(accessExpiresAt = 10_000))
        val gateway = FakeAuthGateway(refreshAnswer = { tokens("access-2", "refresh-2", accessExpiresAt = 90_000) })
        val manager = SessionManager(store, gateway, clock = { 9_500 })

        assertEquals("access-2", manager.validSession()!!.accessToken)
        assertEquals(1, gateway.refreshCalls)
    }

    @Test
    fun `sign out calls the server and clears locally`() = runTest {
        val store = FakeSessionStore(session())
        val gateway = FakeAuthGateway(refreshAnswer = { tokens("a", "r") })
        val manager = SessionManager(store, gateway, clock = { 0 })

        val confirmed = manager.signOut()

        assertTrue(confirmed)
        assertNull(manager.current())
        assertEquals(1, store.clears)
        assertEquals(1, gateway.signOutCalls)
    }

    @Test
    fun `the logout call goes out while the session is still stored`() = runTest {
        val store = FakeSessionStore(session())
        var storedDuringCall: AzmnSession? = null
        val gateway = object : AuthGateway {
            override suspend fun signIn(identifier: String, password: String, device: Device) = tokens("a", "r")
            override suspend fun refresh(refreshToken: String, installationId: String) = tokens("a", "r")
            override suspend fun signOut(accessToken: String) {
                storedDuringCall = store.read()
            }
        }
        val manager = SessionManager(store, gateway, clock = { 0 })

        assertTrue(manager.signOut())
        assertNotNull(storedDuringCall)
        assertNull(manager.current())
    }

    @Test
    fun `a failing logout still leaves the device signed out`() = runTest {
        val store = FakeSessionStore(session())
        val gateway = object : AuthGateway {
            override suspend fun signIn(identifier: String, password: String, device: Device) = tokens("a", "r")
            override suspend fun refresh(refreshToken: String, installationId: String) = tokens("a", "r")
            override suspend fun signOut(accessToken: String) = throw IOException("offline")
        }
        val manager = SessionManager(store, gateway, clock = { 0 })

        val confirmed = manager.signOut()

        assertFalse(confirmed)
        assertNull(manager.current())
    }

    // == REFRESH-01: a 401 from a request that already carried a token ==

    @Test
    fun `a 401 on a token that still looks fresh refreshes it once`() = runTest {
        // The stored token has 1,000,000 ms of life left, so nothing here is "expired": the server refused it, and that
        // is what counts. Without this the app signed people out every ten minutes.
        val store = FakeSessionStore(session(accessExpiresAt = 1_000_000, sessionExpiresAt = 2_000_000))
        val gateway = FakeAuthGateway(
            refreshAnswer = {
                tokens("access-2", "refresh-2", accessExpiresAt = 3_000_000, sessionExpiresAt = 4_000_000)
            },
        )
        val manager = SessionManager(store, gateway, clock = { 0 })

        val refreshed = manager.refreshAfterUnauthorized("access-1")

        assertEquals("access-2", refreshed?.accessToken)
        assertEquals("منى", refreshed?.fullName)
        assertEquals(1, gateway.refreshCalls)
        assertEquals("access-2", store.read()?.accessToken)
    }

    @Test
    fun `a 401 that arrives after another caller refreshed reuses that token and calls nothing`() = runTest {
        // Five screens see 401 with the same stale token. The first refresh answers; the rest must not spend the
        // single-use refresh token again, because a second call would revoke the session.
        val store = FakeSessionStore(
            session(access = "access-2", refresh = "refresh-2", accessExpiresAt = 1_000_000, sessionExpiresAt = 2_000_000),
        )
        val gateway = FakeAuthGateway(refreshAnswer = { tokens("access-3", "refresh-3") })
        val manager = SessionManager(store, gateway, clock = { 0 })

        val refreshed = manager.refreshAfterUnauthorized("access-1")

        assertEquals("access-2", refreshed?.accessToken)
        assertEquals(0, gateway.refreshCalls)
    }

    @Test
    fun `a refused refresh after a 401 clears the session`() = runTest {
        val store = FakeSessionStore(session(accessExpiresAt = 1_000_000, sessionExpiresAt = 2_000_000))
        val gateway = FakeAuthGateway(refreshAnswer = { throw AuthFailure("unauthenticated", "no") })
        val manager = SessionManager(store, gateway, clock = { 0 })

        val refreshed = manager.refreshAfterUnauthorized("access-1")

        assertNull(refreshed)
        assertEquals(1, store.clears)
        assertNull(manager.current())
    }

    @Test
    fun `an offline refresh after a 401 keeps the session and says so`() = runTest {
        val store = FakeSessionStore(session(accessExpiresAt = 1_000_000, sessionExpiresAt = 2_000_000))
        val gateway = FakeAuthGateway(refreshAnswer = { throw AuthFailure("server_error", "offline", transient = true) })
        val manager = SessionManager(store, gateway, clock = { 0 })

        var thrown: AuthFailure? = null
        try {
            manager.refreshAfterUnauthorized("access-1")
        } catch (failure: AuthFailure) {
            thrown = failure
        }

        assertNotNull(thrown)
        assertEquals(0, store.clears)
        assertNotNull(manager.current())
    }
}
