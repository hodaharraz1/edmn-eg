package eg.edmn.azmn.customer

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import eg.edmn.azmn.core.network.ApiEnvironment
import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.network.savePushToken
import eg.edmn.azmn.core.session.KeystoreSessionStore
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import okhttp3.OkHttpClient

/**
 * The two things FCM needs from the app, in the one place the system can reach without a running activity.
 *
 * A refreshed token arrives here and nowhere else: `FirebaseMessaging.getInstance().token` gives the token at sign-in,
 * but a rotation while the app is closed would otherwise never reach the server. The service builds its own small object
 * graph because a service has no activity to borrow one from; it is the same store and the same API factory, so pinning,
 * the bearer interceptor and the installation id are the app's, not a second set.
 *
 * A data message carries the server's `link`, the same path an app link carries; tapping it starts the activity with that
 * path as the intent's data, which is the route the shell already handles. Nothing here invents a route.
 */
class AzmnMessagingService : FirebaseMessagingService() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    /** A new token for this install: send it for the account that is signed in, and do nothing when nobody is. */
    override fun onNewToken(token: String) {
        if (!BuildConfig.PUSH_ENABLED) return
        val store = KeystoreSessionStore(this)
        // Signed out: there is no account to attach the token to, and the next sign-in registers the token itself.
        if (store.read() == null) return
        val api = AzmnApi.create(
            ApiEnvironment.fromBuildConfig(BuildConfig.API_FLAVOR),
            OkHttpClient(),
            token = { store.read()?.accessToken },
            installationId = { store.installationId() },
        )
        scope.launch {
            // Best effort, like every push call: a failure here costs a notification, never a sign-in.
            runCatching { api.savePushToken(token, PROVIDER, UUID.randomUUID().toString()) }
        }
    }

    /** A message while the app is in the background or open: show it, and carry its link to the activity. */
    override fun onMessageReceived(message: RemoteMessage) {
        val link = message.data["link"] ?: message.data["url"] ?: message.data["path"] ?: return
        val title = message.data["title"] ?: message.notification?.title ?: return
        val body = message.data["body"] ?: message.notification?.body.orEmpty()
        show(title, body, link)
    }

    private fun show(title: String, body: String, link: String) {
        // Android 13+: the user may have refused POST_NOTIFICATIONS. Not an error: the centre still lists everything when
        // the app opens, so the banner is simply skipped.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val manager = NotificationManagerCompat.from(this)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, getString(R.string.notifications), NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
        // The tap is an app link: the activity reads it with the same code path a browser link takes.
        val tap = Intent(Intent.ACTION_VIEW, Uri.parse(link), this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val pending = PendingIntent.getActivity(
            this,
            link.hashCode(),
            tap,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(pending)
            .build()
        // A notification the user refused is not an error: the centre still shows everything when the app opens.
        runCatching { manager.notify(link.hashCode(), notification) }
    }

    private companion object {
        /** The server's own vocabulary for the provider: FCM on Android, APNS on iOS. */
        const val PROVIDER = "FCM"
        const val CHANNEL = "azmn_push"
    }
}
