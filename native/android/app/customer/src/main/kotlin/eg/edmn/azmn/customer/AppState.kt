package eg.edmn.azmn.customer

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.network.api.models.AppConfig
import eg.edmn.azmn.core.network.appConfig
import eg.edmn.azmn.core.network.confirmVerificationCode
import eg.edmn.azmn.core.network.forgotPassword
import eg.edmn.azmn.core.network.resetPassword
import eg.edmn.azmn.core.network.sendVerificationCode
import eg.edmn.azmn.core.network.api.models.ConfirmVerificationCodeRequest
import eg.edmn.azmn.core.network.api.models.SendVerificationCodeRequest
import eg.edmn.azmn.core.network.api.models.Profile
import eg.edmn.azmn.core.session.AuthFailure
import eg.edmn.azmn.core.session.AzmnSession
import eg.edmn.azmn.core.session.Device
import eg.edmn.azmn.core.session.SessionManager

/**
 * The signed-in state of the app, in one place and out of the composables: the screens read it and call it, they do not
 * decide anything themselves. Kept as a plain class with Compose state so the whole thing can be driven from a test
 * without a view model factory.
 *
 * Errors are carried as codes, not sentences: the sentence is a string resource (rule 7 — no hand-written copy).
 */
class AppState(
    private val sessions: SessionManager,
    val api: AzmnApi,
    private val appVersion: String,
) {
    /** The id the API wants on every request, the same one the session module keeps. */
    fun installationId(): String = sessions.installationId()

    /** The cart is shared by the product page, the cart tab and checkout. */
    val cart: CartState = CartState(api)

    /** The saved products, shared by the hearts on the home hero and the wishlist screen for the same reason. */
    val wishlist: WishlistState = WishlistState(api)

    var session: AzmnSession? by mutableStateOf(null)
        private set
    var profile: Profile? by mutableStateOf(null)
        private set
    var busy: Boolean by mutableStateOf(false)
        private set
    var error: String? by mutableStateOf(null)
        private set
    var ready: Boolean by mutableStateOf(false)
        private set

    /** The server's configuration: which versions it still supports, and whether it is under maintenance. */
    var config: AppConfig? by mutableStateOf(null)
        private set

    /**
     * Why the app must not go any further: the store needs an update, or the platform is under maintenance.
     *
     * Null while the config has not arrived, and null when the read failed: a network blip is not a product decision, so
     * a missing answer never blocks the app.
     */
    val blockReason: String?
        get() {
            val current = config ?: return null
            if (!isVersionSupported(appVersion, current.minSupportedVersion.customer)) return "update"
            return if (current.maintenanceMode) "maintenance" else null
        }

    /** Read on the first frame, signed in or not: the gate is the server's, not the session's. */
    suspend fun loadAppConfig() {
        config = runCatching { api.appConfig(installationId()) }.getOrNull()
    }

    /** First frame: use the stored session if it is still good, and fetch /me so the app shows the server's answer. */
    suspend fun restore() {
        session = runCatching { sessions.validSession() }.getOrNull()
        ready = true
        if (session != null) {
            loadProfile()
            // The token belongs to the signed-in account, so it goes after the session, not before.
            PushRegistration.register(this)
        }
    }

    suspend fun signIn(identifier: String, password: String) {
        busy = true
        error = null
        try {
            session = sessions.signIn(
                identifier = identifier.trim(),
                password = password,
                device = device(),
            )
            loadProfile()
            PushRegistration.register(this)
        } catch (refused: AuthFailure) {
            error = refused.code
        } catch (_: Exception) {
            error = "network"
        } finally {
            busy = false
        }
    }

    /**
     * Create the account. The server answers with a session, so the app is signed in on the same frame the registration
     * succeeds, exactly as in the Flutter app; the profile is then fetched so the screen shows the server's name.
     */
    suspend fun register(
        fullName: String,
        email: String,
        phone: String,
        password: String,
        marketingConsent: Boolean,
    ) {
        busy = true
        error = null
        try {
            session = sessions.register(
                fullName = fullName.trim(),
                email = email.trim(),
                phone = phone.trim(),
                password = password,
                marketingConsent = marketingConsent,
                device = device(),
            )
            loadProfile()
            PushRegistration.register(this)
        } catch (refused: AuthFailure) {
            error = refused.code
        } catch (_: Exception) {
            error = "network"
        } finally {
            busy = false
        }
    }

    /** A recovery link is mailed; the screen says so and never claims the message arrived. */
    suspend fun requestPasswordReset(identifier: String): String? = call { api.forgotPassword(identifier.trim()) }

    suspend fun resetPassword(token: String, newPassword: String): String? =
        call { api.resetPassword(token.trim(), newPassword) }

    suspend fun sendVerification(channel: String): String? = call {
        api.sendVerificationCode(
            if (channel == "PHONE") SendVerificationCodeRequest.Channel.PHONE else SendVerificationCodeRequest.Channel.EMAIL,
        )
    }

    suspend fun confirmVerification(channel: String, code: String): String? = call {
        profile = api.confirmVerificationCode(
            if (channel == "PHONE") ConfirmVerificationCodeRequest.Channel.PHONE else ConfirmVerificationCodeRequest.Channel.EMAIL,
            code.trim(),
        )
        null
    }

    /**
     * One shape for the small auth calls: the screens get back the problem code, or null when it worked. They never see
     * an exception, and a code (not a sentence) is what they hold, so the sentence stays a string resource.
     */
    private suspend fun call(block: suspend () -> Any?): String? {
        busy = true
        error = null
        return try {
            block()
            null
        } catch (refused: AuthFailure) {
            refused.code.also { error = it }
        } catch (_: Exception) {
            "network".also { error = it }
        } finally {
            busy = false
        }
    }

    private fun device(): Device = Device(
        installationId = sessions.installationId(),
        platform = "ANDROID",
        deviceName = eg.edmn.azmn.core.network.androidDeviceName(),
        appVersion = appVersion,
    )

    suspend fun signOut() {
        cart.reset()
        wishlist.reset()
        // FIX-SPEED-01: the catalog cache is per account; signing out must not leave the last one's reads behind.
        CatalogCache.clear()
        // PUSH-UNREG-01: before the session goes, because the delete needs the token that session registered with.
        PushRegistration.unregister(this)
        sessions.signOut()
        session = null
        profile = null
        error = null
    }

    private suspend fun loadProfile() {
        profile = try {
            api.me()
        } catch (refused: AuthFailure) {
            // A refused /me means the token is no longer good: drop the session instead of showing a stale name.
            if (refused.code == "unauthenticated") {
                sessions.signOut()
                session = null
            }
            null
        } catch (_: Exception) {
            null
        }
        // A session that reads its profile can read its wishlist: one place, so no screen has to ask.
        if (profile != null) wishlist.refresh()
    }
}
