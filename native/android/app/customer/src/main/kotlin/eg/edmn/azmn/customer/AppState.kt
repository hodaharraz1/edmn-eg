package eg.edmn.azmn.customer

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import eg.edmn.azmn.core.network.AzmnApi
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
    private val api: AzmnApi,
    private val appVersion: String,
) {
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

    /** First frame: use the stored session if it is still good, and fetch /me so the app shows the server's answer. */
    suspend fun restore() {
        session = runCatching { sessions.validSession() }.getOrNull()
        ready = true
        if (session != null) loadProfile()
    }

    suspend fun signIn(identifier: String, password: String) {
        busy = true
        error = null
        try {
            session = sessions.signIn(
                identifier = identifier.trim(),
                password = password,
                device = Device(
                    installationId = sessions.installationId(),
                    platform = "ANDROID",
                    deviceName = null,
                    appVersion = appVersion,
                ),
            )
            loadProfile()
        } catch (refused: AuthFailure) {
            error = refused.code
        } catch (_: Exception) {
            error = "network"
        } finally {
            busy = false
        }
    }

    suspend fun signOut() {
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
    }
}
