package eg.edmn.azmn.customer

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import eg.edmn.azmn.core.network.ApiEnvironment
import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.network.GeneratedAuthGateway
import eg.edmn.azmn.core.session.KeystoreSessionStore
import eg.edmn.azmn.core.session.SessionManager
import okhttp3.OkHttpClient

/**
 * The customer app's single activity.
 *
 * The object graph is built here and nowhere else: one OkHttp client (so pinning and timeouts have one home), one
 * generated client, one session manager over the Keystore-backed store. Staging is the default target while the native
 * app is not shipped; NATIVE-11 adds the flavour that switches it (D7: CI builds are the only real builds).
 */
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ShellHooks.openUri(intent?.data)

        val store = KeystoreSessionStore(this)
        val http = OkHttpClient()
        val api = AzmnApi.create(
            ApiEnvironment.STAGING,
            http,
            token = { store.read()?.accessToken },
            installationId = { store.installationId() },
        )
        val sessions = SessionManager(store, GeneratedAuthGateway(api))

        setContent {
            AzmnApp(sessions = sessions, api = api, appVersion = BuildConfig.VERSION_NAME)
        }
    }

    /** A link that arrives while the app is already open. NATIVE-06 adds the filters; the handler is here already. */
    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        ShellHooks.openUri(intent.data)
    }
}
