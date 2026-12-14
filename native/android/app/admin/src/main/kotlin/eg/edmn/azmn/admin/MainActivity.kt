package eg.edmn.azmn.admin

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.remember
import eg.edmn.azmn.core.network.ApiEnvironment
import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.session.KeystoreSessionStore
import eg.edmn.azmn.core.session.SessionManager
import okhttp3.OkHttpClient

/**
 * The admin app's single activity, and the only place the object graph is built: one Keystore-backed session store, one
 * OkHttp client that adds the bearer token and the installation header, one generated admin client, one model.
 *
 * The token is read from the store on every request rather than captured once, so a refresh or a sign-out takes effect on
 * the next call without rebuilding anything - the same rule :core:network's AzmnApi.create follows for the customer app.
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
        val http = OkHttpClient()
            .newBuilder()
            .addInterceptor { chain ->
                val accessToken = store.read()?.accessToken
                val builder = chain.request().newBuilder()
                if (accessToken.isNullOrBlank()) {
                    builder.removeHeader("Authorization")
                } else {
                    builder.header("Authorization", "Bearer $accessToken")
                }
                builder.header(AzmnApi.INSTALLATION_HEADER, store.installationId())
                chain.proceed(builder.build())
            }
            .build()

        val appContext = applicationContext

        setContent {
            val model = remember {
                // ADMIN-ENV-01: the server comes from the build (BuildConfig.API_FLAVOR, default staging).
                val baseUrl = ApiEnvironment.fromBuildConfig(BuildConfig.API_FLAVOR).baseUrl
                val gateway = AdminLiveGateway(baseUrl, http)
                val auth = AdminAuthGateway(gateway)
                val sessions = SessionManager(store, auth)
                val push = AdminPush(FcmAdminPushTokenSource(appContext), gateway)
                AdminModel(
                    sessions,
                    gateway,
                    auth,
                    BuildConfig.VERSION_NAME,
                    AdminAppConfigClient(baseUrl, http),
                    push,
                    AdminCaptcha.pageUrl(baseUrl),
                )
            }
            AdminRoot(model)
        }
    }
}
