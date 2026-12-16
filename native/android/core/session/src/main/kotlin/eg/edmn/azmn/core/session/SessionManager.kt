package eg.edmn.azmn.core.session

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * The one place that decides whether the app is signed in.
 *
 * Two rules are the whole point of this class:
 *  - a refresh happens **once**, not once per caller: five screens that all need the session at the same time produce
 *    one refresh call, because the server's refresh token is single-use and a second call would revoke the session;
 *  - a refusal clears the session, but a network failure does not: being offline is not being signed out.
 */
class SessionManager(
    private val store: SessionStore,
    private val gateway: AuthGateway,
    private val clock: () -> Long = { System.currentTimeMillis() },
) {
    private val refreshLock = Mutex()

    /** The installation id every auth call carries. Generated once, kept across sign-outs. */
    fun installationId(): String = store.installationId()

    /** The stored session, without any network call. Used for the first frame, not for a decision. */
    fun current(): AzmnSession? = store.read()

    /**
     * [captchaToken] is the answer to the login captcha when the screen had one, and null when it did not: the server
     * treats a missing token as "no captcha on this platform" and the call is otherwise unchanged.
     */
    suspend fun signIn(
        identifier: String,
        password: String,
        device: Device,
        captchaToken: String? = null,
    ): AzmnSession {
        val tokens = gateway.signIn(identifier, password, device, captchaToken)
        return persist(tokens, device.installationId)
    }

    /**
     * Create the account and keep the session the server returns. No second sign-in call: the registration answer is a
     * full session (the Flutter app uses it the same way).
     */
    suspend fun register(
        fullName: String,
        email: String,
        phone: String,
        password: String,
        marketingConsent: Boolean,
        device: Device,
    ): AzmnSession {
        val tokens = gateway.register(fullName, email, phone, password, marketingConsent, device)
        return persist(tokens, device.installationId)
    }

    /**
     * The session to make a request with: the stored one while its access token is fresh, a refreshed one when it is
     * not, and null when the user has to sign in again. Throws only when the failure was transient (no network).
     */
    suspend fun validSession(): AzmnSession? {
        val stored = store.read() ?: return null
        if (stored.isSessionOver(clock())) {
            store.clear()
            return null
        }
        if (!stored.isAccessExpired(clock())) return stored

        return refreshLock.withLock {
            // Someone else may have refreshed while this caller waited for the lock: re-read before calling the server.
            val latest = store.read() ?: return@withLock null
            if (latest.isSessionOver(clock())) {
                store.clear()
                return@withLock null
            }
            if (!latest.isAccessExpired(clock())) return@withLock latest
            val tokens = try {
                gateway.refresh(latest.refreshToken, latest.installationId)
            } catch (failure: AuthFailure) {
                // A 5xx is not a refusal: the session stays and the caller decides what to show.
                if (failure.transient) throw failure
                store.clear()
                return@withLock null
            }
            // A refresh answer has no user block: keep the identity the device already holds.
            persist(tokens.copy(userId = latest.userId, fullName = latest.fullName), latest.installationId)
        }
    }

    /**
     * A request came back 401 carrying [staleToken]. Answer the session to retry it with, or null when the server refused
     * the refresh (the user signs in again).
     *
     * REFRESH-01: the app used to send whatever token the store held and treat a 401 as a dead session, so a ten-minute
     * access token signed people out mid-use. This is the second half of the fix (the first is asking for the token
     * through [validSession] before the request): the server refused the token we sent, so its own expiry is not to be
     * trusted and the refresh happens even while the stored token still looks fresh.
     *
     * Single-flight on the same lock as [validSession], because the refresh token is single-use: a caller that arrives
     * after another one already refreshed with a newer token gets that token and no second call is made.
     */
    suspend fun refreshAfterUnauthorized(staleToken: String?): AzmnSession? {
        val stored = store.read() ?: return null
        if (stored.isSessionOver(clock())) {
            store.clear()
            return null
        }
        if (staleToken != null && stored.accessToken != staleToken && !stored.isAccessExpired(clock())) return stored
        return refreshLock.withLock {
            val latest = store.read() ?: return@withLock null
            if (latest.isSessionOver(clock())) {
                store.clear()
                return@withLock null
            }
            if (staleToken != null && latest.accessToken != staleToken && !latest.isAccessExpired(clock())) {
                return@withLock latest
            }
            val tokens = try {
                gateway.refresh(latest.refreshToken, latest.installationId)
            } catch (failure: AuthFailure) {
                if (failure.transient) throw failure
                store.clear()
                return@withLock null
            }
            persist(tokens.copy(userId = latest.userId, fullName = latest.fullName), latest.installationId)
        }
    }

    /**
     * Sign out. The local session goes first and the server call is best effort: a failed logout must not leave the
     * user signed in on this device.
     *
     * FIX-SIGNOUT-01: the answer says whether the SERVER confirmed the logout. The catch used to swallow it, so a call
     * that never arrived was indistinguishable from a revoked session and no screen could tell the user that the session
     * may still be open on the server. The local session is cleared either way.
     */
    suspend fun signOut(): Boolean {
        val current = store.read()
        if (current == null) {
            store.clear()
            return true
        }
        // The API client reads the bearer token from this store, so the server call has to go out before the store is
        // cleared; clearing first sent the logout without a token and left the session open on the server. The local
        // clear still always runs, whatever the call does.
        return try {
            gateway.signOut(current.accessToken)
            true
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            false
        } finally {
            store.clear()
        }
    }

    private fun persist(tokens: TokenSet, installationId: String): AzmnSession {
        val session = AzmnSession(
            userId = tokens.userId,
            fullName = tokens.fullName,
            accessToken = tokens.accessToken,
            accessTokenExpiresAt = tokens.accessTokenExpiresAt,
            refreshToken = tokens.refreshToken,
            sessionExpiresAt = tokens.sessionExpiresAt,
            installationId = installationId,
        )
        store.write(session)
        return session
    }
}
