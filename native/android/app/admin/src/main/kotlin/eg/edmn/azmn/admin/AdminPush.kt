package eg.edmn.azmn.admin

import android.content.Context
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import kotlin.coroutines.resume
import kotlinx.coroutines.suspendCancellableCoroutine

/** Where a device push token comes from. The live one is FCM; a test scripts it. */
interface AdminPushTokenSource {
    /** The token, or null when this build has no push provider. */
    suspend fun token(): String?
}

/** The two admin operations registration needs, so [AdminPush] names no generated type. */
interface AdminPushPort {
    suspend fun savePushToken(token: String, idempotencyKey: String)

    suspend fun deletePushToken(idempotencyKey: String)
}

/**
 * The admin app's push registration: the parity audit's last admin gap was that `adminSaveMyPushToken` was never called.
 *
 * A token is sent once per value: the intent string carries the token, so a repeated callback for the same token is not a
 * second request, and a changed token is a new intent with its own key. Sign-out deletes the token, so a device nobody is
 * signed in on stops receiving.
 *
 * A build with no push provider is not an error: [source] answers null, nothing is sent, and the rest of the app is
 * unchanged - the same fail-closed shape the Flutter app has without its google-services secret.
 */
class AdminPush(private val source: AdminPushTokenSource?, private val port: AdminPushPort) {
    /** The token the server already holds for this installation; null before the first successful save. */
    var registeredToken: String? = null
        private set

    /** The keys the two writes keep, one per intent. See [IdempotencyKeys]. */
    private val idempotency = IdempotencyKeys()

    /** Asks the provider for the token and sends it. Called once the admin is signed in. */
    suspend fun register() {
        val token = source?.token() ?: return
        if (token == registeredToken) return
        val intent = "push-token:$token"
        try {
            port.savePushToken(token, idempotency.key(intent))
            idempotency.settleIfFinal(intent, null)
            registeredToken = token
        } catch (e: AdminFailure) {
            // A dropped connection keeps the key, so the next attempt replays the same request instead of acting twice.
            idempotency.settleIfFinal(intent, e)
        }
    }

    /** Deletes the token on sign-out, while the session that owns it is still valid. */
    suspend fun unregister() {
        val token = registeredToken ?: return
        val intent = "push-token-delete:$token"
        try {
            port.deletePushToken(idempotency.key(intent))
            idempotency.settleIfFinal(intent, null)
            registeredToken = null
        } catch (e: AdminFailure) {
            idempotency.settleIfFinal(intent, e)
            registeredToken = null
        }
    }
}

/**
 * Firebase Cloud Messaging, initialised here from the four `BuildConfig` values the build writes out of
 * `google-services.json` - the same four the Flutter driver takes as dart-defines. They are empty in a build without that
 * file, and then this source answers null: no Firebase, no token, no prompt.
 */
class FcmAdminPushTokenSource(private val context: Context) : AdminPushTokenSource {
    override suspend fun token(): String? {
        if (BuildConfig.FIREBASE_APP_ID.isEmpty()) return null
        return try {
            if (FirebaseApp.getApps(context).isEmpty()) {
                FirebaseApp.initializeApp(
                    context,
                    FirebaseOptions.Builder()
                        .setApplicationId(BuildConfig.FIREBASE_APP_ID)
                        .setApiKey(BuildConfig.FIREBASE_API_KEY)
                        .setProjectId(BuildConfig.FIREBASE_PROJECT_ID)
                        .setGcmSenderId(BuildConfig.FIREBASE_SENDER_ID)
                        .build(),
                )
            }
            suspendCancellableCoroutine { continuation ->
                FirebaseMessaging.getInstance().token
                    .addOnSuccessListener { token -> continuation.resume(token) }
                    .addOnFailureListener { continuation.resume(null) }
            }
        } catch (e: IllegalStateException) {
            // No FirebaseApp: a build without the secret, or a device that refused the configuration.
            null
        }
    }
}
