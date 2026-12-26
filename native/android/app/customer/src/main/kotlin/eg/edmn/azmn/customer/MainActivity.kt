package eg.edmn.azmn.customer

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import eg.edmn.azmn.core.network.ApiEnvironment
import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.network.GeneratedAuthGateway
import eg.edmn.azmn.core.session.KeystoreSessionStore
import eg.edmn.azmn.core.session.SessionManager
import java.util.concurrent.atomic.AtomicReference
import kotlinx.coroutines.runBlocking
import okhttp3.OkHttpClient

/**
 * The customer app's single activity.
 *
 * The object graph is built here and nowhere else: one OkHttp client (so pinning and timeouts have one home), one
 * generated client, one session manager over the Keystore-backed store. The server comes from `BuildConfig.API_FLAVOR`,
 * which the build sets (`-PazmnApiFlavor=production`); with nothing passed it is staging, which is what CI and the store
 * builds use today.
 */
class MainActivity : ComponentActivity() {
    /**
     * The stored language is applied before anything is laid out: a phone set to English still starts Arabic, which is
     * the language the Flutter app always started in (`AppLanguage` explains the rest).
     */
    override fun attachBaseContext(newBase: Context) {
        super.attachBaseContext(AppLanguage.wrap(newBase))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ShellHooks.openUri(intent?.data)

        val store = KeystoreSessionStore(this)
        val http = OkHttpClient()
        // REFRESH-01: the client is built before the session (the session's own refresh call goes through it), so the
        // token provider reads this holder and the session is put in a moment later.
        val sessions = AtomicReference<SessionManager?>(null)
        val api = AzmnApi.create(
            ApiEnvironment.fromBuildConfig(BuildConfig.API_FLAVOR),
            http,
            token = {
                // Asked for through the session, which refreshes the token when it is near expiry: a request no longer
                // goes out with a token the server has already stopped accepting.
                val live = runCatching { runBlocking { sessions.get()?.validSession() } }.getOrNull()
                live?.accessToken ?: store.read()?.accessToken
            },
            installationId = { store.installationId() },
            refresh = { stale -> sessions.get()?.refreshAfterUnauthorized(stale)?.accessToken },
        )
        val manager = SessionManager(store, GeneratedAuthGateway(api))
        sessions.set(manager)

        setContent {
            AzmnApp(sessions = manager, api = api, appVersion = BuildConfig.VERSION_NAME)
        }
    }

    /** A link that arrives while the app is already open. NATIVE-06 adds the filters; the handler is here already. */
    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        ShellHooks.openUri(intent.data)
    }
}
