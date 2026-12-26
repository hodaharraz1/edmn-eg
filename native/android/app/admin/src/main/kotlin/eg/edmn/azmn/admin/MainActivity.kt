package eg.edmn.azmn.admin

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import eg.edmn.azmn.core.network.ApiEnvironment
import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.session.KeystoreSessionStore
import eg.edmn.azmn.core.session.SessionManager
import java.util.concurrent.atomic.AtomicReference
import kotlinx.coroutines.runBlocking

/**
 * The admin app's single activity, and the only place the object graph is built: one Keystore-backed session store, one
 * OkHttp client that adds the bearer token and the installation header, one generated admin client, one model.
 *
 * The token is read from the store on every request rather than captured once, so a refresh or a sign-out takes effect on
 * the next call without rebuilding anything - the same rule :core:network's AzmnApi follows for the customer app.
 *
 * REFRESH-ADMIN-01: the client is built through [AzmnApi.authenticated] with the session behind it, so a request asks for
 * a fresh token before it goes out and a 401 that means "expired" is refreshed once and retried instead of signing the
 * operator out. The session needs the client (its refresh call goes through the same gateway), so the client is given a
 * holder that the session is put into a moment later.
 *
 * Staging is the default target while the native app is not shipped; NATIVE-11 adds the flavour that switches it (D7).
 */
class MainActivity : ComponentActivity() {
    /**
     * The language is applied before anything is laid out: a phone set to English still starts Arabic, which is the
     * language the Flutter app always started in, and nothing is stored between launches (`AppLanguage` explains why).
     */
    override fun attachBaseContext(newBase: Context) {
        super.attachBaseContext(AppLanguage.wrap(newBase))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val store = KeystoreSessionStore(this)
        val sessions = AtomicReference<SessionManager?>(null)
        val http = AzmnApi.authenticated(
            // REFRESH-01: asked for through the session, so a request does not go out with a token the server has already
            // stopped accepting; the 401 path below stays as the fallback for a token refused for any other reason.
            token = {
                val live = runCatching { runBlocking { sessions.get()?.validSession() } }.getOrNull()
                live?.accessToken ?: store.read()?.accessToken
            },
            installationId = { store.installationId() },
            // A 401 that means "this access token expired": refresh once, then retry the same request with the new
            // token. `step_up_required` and `mfa_required` are 401 too, and the interceptor leaves those alone.
            refresh = { stale -> sessions.get()?.refreshAfterUnauthorized(stale)?.accessToken },
        )

        val appContext = applicationContext
        // ADMIN-ENV-01: the server comes from the build (BuildConfig.API_FLAVOR, default staging).
        val baseUrl = ApiEnvironment.fromBuildConfig(BuildConfig.API_FLAVOR).baseUrl
        val gateway = AdminLiveGateway(baseUrl, http)
        val auth = AdminAuthGateway(gateway)
        val manager = SessionManager(store, auth)
        sessions.set(manager)
        val push = AdminPush(FcmAdminPushTokenSource(appContext), gateway)
        val model = AdminModel(
            manager,
            gateway,
            auth,
            BuildConfig.VERSION_NAME,
            AdminAppConfigClient(baseUrl, http),
            push,
            AdminCaptcha.pageUrl(baseUrl),
        )

        setContent { AdminRoot(model) }
    }
}
