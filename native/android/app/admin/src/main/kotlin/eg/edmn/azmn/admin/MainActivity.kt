package eg.edmn.azmn.admin

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnTheme
import eg.edmn.azmn.core.network.ApiEnvironment
import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.network.CertificatePinning
import eg.edmn.azmn.core.network.GeneratedAuthGateway
import eg.edmn.azmn.core.session.KeystoreSessionStore
import eg.edmn.azmn.core.session.SessionManager
import okhttp3.OkHttpClient

class MainActivity : ComponentActivity() {
    // Built here and kept for the login screen NATIVE-09 adds: the HTTP stack, the session and the API share one
    // lifetime with the activity.
    private lateinit var api: AzmnApi
    private lateinit var sessions: SessionManager

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // The admin HTTP stack, built here so the pins are impossible to forget: production host, pinned with the two
        // certificates the build was given. A build with no pins logs nothing and pins nothing (debug only).
        val pins = CertificatePinning.pinner(BuildConfig.AZMN_CERT_PINS)
        val http = OkHttpClient.Builder().apply {
            if (pins != null) certificatePinner(pins)
        }.build()
        val store = KeystoreSessionStore(this)
        api = AzmnApi.create(
            ApiEnvironment.PRODUCTION,
            http,
            token = { store.read()?.accessToken },
            installationId = { store.installationId() },
        )
        sessions = SessionManager(store, GeneratedAuthGateway(api))

        setContent {
            AzmnTheme { AzmnRoot() }
        }
    }
}

/** Phase 0.1 has no screen. The admin login (with its separate TOTP step) is the first screen, in 0.2. */
@Composable
private fun AzmnRoot() {
    Surface(modifier = Modifier.fillMaxSize(), color = AzmnColors.background) {}
}
