package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.session.Device
import eg.edmn.azmn.core.session.SessionManager
import eg.edmn.azmn.core.session.SessionStore
import eg.edmn.azmn.core.session.AzmnSession
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.util.UUID

/**
 * The 0.2 acceptance gate: the **generated** client signs in against staging with a real account and reads `/me` with
 * the token it got. Nothing is mocked — that is the point, it is the only test that proves the spec, the generator, the
 * serialization and the session wiring agree with the server.
 *
 * It runs only when the two secrets are present (`EDMN_STAGING_TEST_EMAIL`, `EDMN_STAGING_TEST_PASSWORD`). When they
 * are not, the test is *skipped* and the package meta says "gate not run: secret not set in the repo" — a skip is never
 * reported as a pass.
 */
class StagingLoginTest {
    @Test
    fun `the generated client signs in on staging and reads me`() = runBlocking {
        val email = System.getenv("EDMN_STAGING_TEST_EMAIL")
        val password = System.getenv("EDMN_STAGING_TEST_PASSWORD")
        assumeTrue(
            "EDMN_STAGING_TEST_EMAIL / EDMN_STAGING_TEST_PASSWORD are not set: staging login gate not run",
            !email.isNullOrBlank() && !password.isNullOrBlank(),
        )

        var token: String? = null
        val store = object : SessionStore {
            private var session: AzmnSession? = null
            override fun read(): AzmnSession? = session
            override fun write(session: AzmnSession) {
                this.session = session
                token = session.accessToken
            }
            override fun clear() {
                session = null
                token = null
            }
            override fun installationId(): String = "ci-native-" + UUID.randomUUID().toString().replace("-", "").take(20)
        }
        val api = AzmnApi.create(
            ApiEnvironment.STAGING,
            token = { token },
            installationId = { store.installationId() },
        )
        val sessions = SessionManager(store, GeneratedAuthGateway(api))

        val signed = sessions.signIn(
            identifier = email!!,
            password = password!!,
            device = Device(store.installationId(), "ANDROID", "ci", "0.2.0"),
        )

        assertTrue("no access token", signed.accessToken.isNotBlank())
        assertTrue("no refresh token", signed.refreshToken.isNotBlank())
        assertTrue("access token already expired", signed.accessTokenExpiresAt > System.currentTimeMillis())

        val profile = api.me()
        assertEquals(email.lowercase(), profile.email?.lowercase())
    }
}
