package eg.edmn.azmn.admin

import eg.edmn.azmn.core.session.AuthFailure
import eg.edmn.azmn.core.session.AuthGateway
import eg.edmn.azmn.core.session.Device
import eg.edmn.azmn.core.session.SessionManager
import eg.edmn.azmn.core.session.TokenSet
import kotlinx.coroutines.CancellationException

/** signedOut -> (password) -> needsMfa -> (TOTP) -> ready. Every admin call is refused by the server before `ready`. */
enum class AdminPhase { signedOut, needsMfa, ready }

/**
 * The auth calls the MFA gate needs beyond [AuthGateway]: enrolment (the secret is shown once, never stored) and the
 * TOTP check. [AdminAuthGateway] implements it over the generated client; the tests implement it with a script.
 */
interface AdminAuthFlow : AuthGateway {
    /** Whether the account already has an authenticator, as the login answer said. */
    val lastMfaEnrolled: Boolean

    suspend fun enrollTotp(): String

    suspend fun verifyTotp(code: String)
}

/** The screens the app can show. A stack, not a graph: every screen has one back destination. */
sealed interface AdminRoute {
    data object Home : AdminRoute
    data object Dashboard : AdminRoute
    data class Monitor(val specId: String) : AdminRoute
    data class Detail(val kind: String, val id: String) : AdminRoute
    data object Safety : AdminRoute
    data object RevokeSessions : AdminRoute
    data object Sessions : AdminRoute
    data object Classifieds : AdminRoute

    /// SAFE-DEALS: the deals waiting for release, and the reports filed on deals.
    data object DealReleaseQueue : AdminRoute
    data object DealReports : AdminRoute

    /// SAFE-DEALS: the six settings, read and changed with a written reason.
    data object SafeDealsSettings : AdminRoute
}

/**
 * The app's state: who is signed in, how far the MFA gate got, and where the user is.
 *
 * Plain Kotlin on purpose - no Compose types and no ViewModel - so the whole sign-in -> MFA -> ready path, including the
 * "offline is not signed out" rule the session module owns, is testable as ordinary code. The Compose root subscribes
 * through [onChange] and re-reads the fields.
 *
 * The app asks for credentials at every launch, exactly as the Flutter app does (its session notifier starts at
 * signedOut): a stored session is never treated as a signed-in admin before the TOTP check of this launch.
 */
class AdminModel(
    private val sessions: SessionManager,
    /**
     * The data half of the app, exposed because every screen loads its own content: the model owns who is signed in and
     * where they are, and never holds a screen's rows.
     */
    val gateway: AdminGateway,
    private val auth: AdminAuthFlow,
    private val appVersion: String,
    /** The public app config the gate reads. Null in a test that does not care about it. */
    private val configSource: AdminConfigSource? = null,
    /** Push registration: the token goes up when the admin is signed in and comes down on sign-out. */
    private val push: AdminPush? = null,
    /** The challenge page for a login captcha (SEC-194), resolved once from the API origin the app talks to. */
    val captchaPageUrl: String? = null,
) {
    var phase: AdminPhase = AdminPhase.signedOut
        private set
    var profile: AdminProfile? = null
        private set
    var busy: Boolean = false
        private set
    var failure: AdminFailure? = null
        private set
    var totpSecret: String? = null
        private set
    var mfaEnrolled: Boolean = true
        private set
    var route: AdminRoute = AdminRoute.Home
        private set

    /**
     * The legal screen sits above the phase switch rather than on the route stack: its endpoint is public, so it opens from
     * the sign-in screen before anyone is signed in, and from Home once they are.
     */
    var legalVisible: Boolean = false
        private set

    /** The server-driven config for this launch; null until it arrives, and a failure leaves it as it was. */
    var appConfig: AdminAppConfig? = null
        private set

    /** What the root shows instead of the app: maintenance first, then a build the server no longer accepts. */
    val block: AdminBlock get() = adminBlock(appConfig, appVersion)

    /** The Compose root sets this to bump a counter; the model never touches the UI itself. */
    var onChange: (() -> Unit)? = null

    private val back = ArrayDeque<AdminRoute>()

    /** The keys the write calls keep, one per intent. See [IdempotencyKeys]. */
    val idempotency = IdempotencyKeys()

    /**
     * Runs a write with the key its intent already holds.
     *
     * Every screen sends its writes through here, so no call site mints a key of its own: a retry after a network
     * failure replays with the same key, and a success or a `conflict`/`invalid_state` retires it for the next intent.
     */
    suspend fun <T> write(intent: String, call: suspend (String) -> T): T {
        val key = idempotency.key(intent)
        val value = try {
            call(key)
        } catch (refusal: AdminFailure) {
            idempotency.settleIfFinal(intent, refusal)
            throw refusal
        }
        idempotency.settle(intent)
        return value
    }

    fun push(next: AdminRoute) {
        back.addLast(route)
        route = next
        changed()
    }

    /** Returns false when there is nothing to go back to (the caller then lets the system handle Back). */
    fun pop(): Boolean {
        val previous = back.removeLastOrNull() ?: return false
        route = previous
        changed()
        return true
    }

    fun canRevokeOtherAccounts(): Boolean {
        val permissions = profile?.permissions.orEmpty()
        return permissions.contains("customers.manage") || permissions.contains("roles.manage")
    }

    fun clearFailure() {
        if (failure != null) {
            failure = null
            changed()
        }
    }

    fun openLegal() {
        if (!legalVisible) {
            legalVisible = true
            changed()
        }
    }

    fun closeLegal() {
        if (legalVisible) {
            legalVisible = false
            changed()
        }
    }

    /** [captchaToken] is set only by the retry that follows a `captchaRequired` refusal (SEC-194). */
    suspend fun signIn(identifier: String, password: String, captchaToken: String? = null) {
        busy = true
        failure = null
        changed()
        try {
            sessions.signIn(
                identifier = identifier.trim(),
                password = password,
                device = Device(
                    installationId = sessions.installationId(),
                    platform = "ANDROID",
                    deviceName = eg.edmn.azmn.core.network.androidDeviceName(),
                    appVersion = appVersion,
                ),
                captchaToken = captchaToken,
            )
            mfaEnrolled = auth.lastMfaEnrolled
            totpSecret = null
            phase = AdminPhase.needsMfa
            // An account with no authenticator enrols first: the secret is shown once on the MFA screen.
            if (!mfaEnrolled) enroll()
        } catch (e: AdminFailure) {
            // The live login throws AdminFailure, not AuthFailure: uncaught, a wrong password crashed the app and the
            // captcha retry never saw the refusal.
            failure = e
        } catch (e: AuthFailure) {
            failure = AdminFailure(e.code, e.message, e.transient)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            failure = AdminFailure(code = "network", message = e.message, transient = true)
        } finally {
            busy = false
            changed()
        }
    }

    private suspend fun enroll() {
        try {
            totpSecret = auth.enrollTotp()
        } catch (e: AdminFailure) {
            failure = e
        } catch (e: AuthFailure) {
            failure = AdminFailure(e.code, e.message, e.transient)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            failure = AdminFailure(code = "network", message = e.message, transient = true)
        }
    }

    suspend fun verify(code: String) {
        busy = true
        failure = null
        changed()
        try {
            auth.verifyTotp(code.trim())
            phase = AdminPhase.ready
            // NPAR-TOTPSECRET-01: the enrolment secret is only needed until the code is confirmed; keep it out of
            // memory for the rest of the session (the Flutter admin app drops it the same way).
            totpSecret = null
            profile = gateway.me()
            // Only now is there a session the token can belong to.
            push?.register()
        } catch (e: AdminFailure) {
            failure = e
        } catch (e: AuthFailure) {
            failure = AdminFailure(e.code, e.message, e.transient)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            // A dropped connection used to escape the screen's coroutine and crash the app.
            failure = AdminFailure(code = "network", message = e.message, transient = true)
        } finally {
            busy = false
            changed()
        }
    }

    suspend fun signOut() {
        // Before the session goes: the delete needs the token it was registered with.
        // A failed unregister must not stop the sign-out: it used to throw before the session was cleared.
        try {
            push?.unregister()
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
        }
        val confirmed = sessions.signOut()
        phase = AdminPhase.signedOut
        profile = null
        totpSecret = null
        // FIX-SIGNOUT-01: the device is signed out either way, but a logout the server never confirmed leaves a live
        // session behind, so the sign-in screen says so instead of showing nothing.
        failure = if (confirmed) null else AdminFailure(code = "network")
        back.clear()
        route = AdminRoute.Home
        changed()
    }

    /** A fresh 2FA prompt for a sensitive action. True when the server accepted the code (valid 10 minutes). */
    suspend fun stepUp(code: String): Boolean = try {
        gateway.stepUp(code.trim())
        true
    } catch (e: AdminFailure) {
        failure = e
        changed()
        false
    } catch (e: AuthFailure) {
        failure = AdminFailure(e.code, e.message, e.transient)
        changed()
        false
    } catch (e: CancellationException) {
        throw e
    } catch (e: Exception) {
        failure = AdminFailure(code = "network", message = e.message, transient = true)
        changed()
        false
    }

    /**
     * A refusal seen by a screen: `mfa_required` sends the user back through the gate, `unauthenticated` ends the
     * session. Anything else is shown where it happened.
     */
    fun onRefusal(e: AdminFailure) {
        when (e.code) {
            "mfa_required" -> phase = AdminPhase.needsMfa
            "unauthenticated" -> {
                phase = AdminPhase.signedOut
                profile = null
                back.clear()
                route = AdminRoute.Home
            }
            else -> Unit
        }
        failure = e
        changed()
    }

    /**
     * Reads the public app config once per launch. A failure keeps the last answer, so a retry that cannot reach the
     * server never lifts a block that is already showing.
     */
    suspend fun loadAppConfig() {
        val source = configSource ?: return
        val config = source.load() ?: return
        appConfig = config
        changed()
    }

    private fun changed() {
        onChange?.invoke()
    }
}

/** [AdminAuthFlow] over the generated admin client: the login answer carries the MFA state, the tokens go to the session. */
class AdminAuthGateway(private val live: AdminLiveGateway) : AdminAuthFlow {
    override var lastMfaEnrolled: Boolean = true
        private set

    override suspend fun signIn(identifier: String, password: String, device: Device): TokenSet =
        signIn(identifier, password, device, null)

    /// The captcha-aware sign-in (SEC-194): the token reaches the request body and nowhere else.
    override suspend fun signIn(
        identifier: String,
        password: String,
        device: Device,
        captchaToken: String?,
    ): TokenSet {
        val result = live.login(identifier, password, device.installationId, device.appVersion, captchaToken)
        lastMfaEnrolled = result.mfa.enrolled
        return TokenSet(
            userId = result.user.id.toString(),
            fullName = result.user.fullName,
            accessToken = result.tokens.accessToken,
            accessTokenExpiresAt = result.tokens.accessTokenExpiresAt.toInstant().toEpochMilli(),
            refreshToken = result.tokens.refreshToken,
            sessionExpiresAt = result.tokens.sessionExpiresAt.toInstant().toEpochMilli(),
        )
    }

    override suspend fun refresh(refreshToken: String, installationId: String): TokenSet {
        val pair = live.refresh(refreshToken, installationId)
        // A refresh answer carries tokens only; the session keeps the identity it already has.
        return TokenSet(
            userId = "",
            fullName = "",
            accessToken = pair.accessToken,
            accessTokenExpiresAt = pair.accessTokenExpiresAt.toInstant().toEpochMilli(),
            refreshToken = pair.refreshToken,
            sessionExpiresAt = pair.sessionExpiresAt.toInstant().toEpochMilli(),
        )
    }

    override suspend fun signOut(accessToken: String) {
        live.logout()
    }

    override suspend fun enrollTotp(): String = live.enrollTotp().secret

    override suspend fun verifyTotp(code: String) {
        live.verifyTotp(code)
    }
}
