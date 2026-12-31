package eg.edmn.azmn.customer

import com.google.firebase.messaging.FirebaseMessaging
import eg.edmn.azmn.core.network.deletePushToken
import eg.edmn.azmn.core.network.savePushToken
import java.util.UUID
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

/**
 * Firebase Cloud Messaging, when the build carries a google-services.json.
 *
 * Optional on purpose, the same way the Flutter delivery build treats it: the workflow writes the file from a secret on
 * the runner and deletes it afterwards. Without it `BuildConfig.PUSH_ENABLED` is false, nothing here runs, and the app
 * builds and signs in exactly as before - no token, no prompt, no failure.
 */
object PushRegistration {
    /** The token this install already registered, so a second registration of the same token is not sent again. */
    @Volatile
    private var lastToken: String? = null

    /** Reads the device token and hands it to the server. Best effort: push is a convenience, never a gate. */
    suspend fun register(state: AppState) {
        if (!BuildConfig.PUSH_ENABLED) return
        val token = runCatching { token() }.getOrNull() ?: return
        if (token == lastToken) return
        runCatching { state.api.savePushToken(token, PROVIDER, UUID.randomUUID().toString()) }
            .onSuccess { lastToken = token }
    }

    /** Signed out: the next sign-in registers again even when the device token itself did not change. */
    fun forget() {
        lastToken = null
    }

    /**
     * PUSH-UNREG-01: sign-out deletes the token the server holds for this installation, so a device nobody is signed in
     * on stops receiving the previous account's notifications. Best effort and before the session is cleared, because
     * the delete needs the token that session was registered with.
     */
    suspend fun unregister(state: AppState) {
        if (!BuildConfig.PUSH_ENABLED) return
        val token = lastToken ?: return
        runCatching { state.api.deletePushToken(UUID.randomUUID().toString()) }
        lastToken = null
    }

    private suspend fun token(): String = suspendCancellableCoroutine { continuation ->
        FirebaseMessaging.getInstance().token.addOnCompleteListener { task ->
            val value = if (task.isSuccessful) task.result else null
            if (value.isNullOrBlank()) {
                continuation.cancel()
            } else {
                continuation.resume(value)
            }
        }
    }

    /** The server's own vocabulary for the provider: FCM on Android, APNS on iOS. */
    private const val PROVIDER = "FCM"
}
