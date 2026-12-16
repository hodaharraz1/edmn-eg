package eg.edmn.azmn.core.network

import com.sun.net.httpserver.HttpServer
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.net.InetSocketAddress

/**
 * REFRESH-01, at the layer that owns it: one 401 that means "this access token expired" is refreshed once and the same
 * request is sent again; a 401 that means something else - `step_up_required` and `mfa_required` are answered 401 too
 * (`src/server/api/errors.ts`) - is left alone, because retrying it would send the same write twice and still be
 * refused.
 *
 * The server is the JDK's own HTTP server: no extra dependency, and the test owns every byte on the wire.
 */
class TokenRefreshTest {
    private lateinit var server: HttpServer
    private val authorizations = mutableListOf<String?>()
    private val bodies = mutableListOf<String>()
    private val queued = ArrayDeque<Pair<Int, String>>()

    @Before
    fun start() {
        server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.createContext("/") { exchange ->
            authorizations += exchange.requestHeaders.getFirst("Authorization")
            bodies += exchange.requestBody.readBytes().decodeToString()
            val (status, body) = queued.removeFirstOrNull() ?: (500 to "")
            val bytes = body.toByteArray()
            exchange.responseHeaders.add("Content-Type", "application/problem+json")
            exchange.sendResponseHeaders(status, bytes.size.toLong())
            exchange.responseBody.use { it.write(bytes) }
        }
        server.start()
    }

    @After
    fun stop() {
        server.stop(0)
    }

    private fun client(refresh: (suspend (String?) -> String?)?): OkHttpClient =
        AzmnApi.authenticated(
            OkHttpClient(),
            token = { "access-1" },
            installationId = { "installation-0000000001" },
            refresh = refresh,
        )

    private fun call(http: OkHttpClient): okhttp3.Response =
        http.newCall(
            Request.Builder()
                .url("http://127.0.0.1:${server.address.port}/api/v1/admin/users/x/sessions/revoke")
                .post("""{"reason":"lost device"}""".toRequestBody("application/json".toMediaType()))
                .build(),
        ).execute()

    @Test
    fun `an expired access token is refreshed once and the same request is retried with the new one`() {
        queued += 401 to """{"code":"unauthenticated"}"""
        queued += 200 to """{"revoked":1}"""
        var refreshes = 0
        val http = client { stale ->
            refreshes += 1
            assertEquals("access-1", stale)
            "access-2"
        }

        val answer = call(http)

        assertEquals(200, answer.code)
        assertEquals(1, refreshes)
        assertEquals(2, authorizations.size)
        assertEquals("Bearer access-1", authorizations[0])
        assertEquals("Bearer access-2", authorizations[1])
        // The retry is the same write, not a new one: same body, byte for byte.
        assertEquals(bodies[0], bodies[1])
        answer.close()
    }

    @Test
    fun `a retried request that is refused reports its own code, not the first 401`() {
        queued += 401 to """{"code":"unauthenticated"}"""
        queued += 401 to """{"code":"step_up_required"}"""
        var refreshes = 0
        val http = client { refreshes += 1; "access-2" }

        val answer = call(http)

        assertEquals(401, answer.code)
        assertEquals(1, refreshes)
        assertEquals(2, authorizations.size)
        // Read as the first answer's `unauthenticated`, this signed the operator out instead of asking for a code.
        assertEquals("step_up_required", ProblemCodes.take()?.code)
        answer.close()
    }

    @Test
    fun `a retried request that succeeds leaves no refusal behind`() {
        queued += 401 to """{"code":"unauthenticated"}"""
        queued += 200 to """{"revoked":1}"""
        val http = client { "access-2" }

        val answer = call(http)

        assertEquals(200, answer.code)
        assertNull(ProblemCodes.take())
        answer.close()
    }

    @Test
    fun `a step-up refusal is not refreshed and is sent exactly once`() {
        queued += 401 to """{"code":"step_up_required"}"""
        var refreshes = 0
        val http = client { refreshes += 1; "access-2" }

        val answer = call(http)

        assertEquals(401, answer.code)
        assertEquals(0, refreshes)
        assertEquals(1, authorizations.size)
        assertEquals("step_up_required", ProblemCodes.take()?.code)
        answer.close()
    }

    @Test
    fun `a refused refresh leaves the 401 with the caller`() {
        queued += 401 to """{"code":"unauthenticated"}"""
        var refreshes = 0
        val http = client { refreshes += 1; null }

        val answer = call(http)

        assertEquals(401, answer.code)
        assertEquals(1, refreshes)
        assertEquals(1, authorizations.size)
        assertEquals("unauthenticated", ProblemCodes.take()?.code)
        answer.close()
    }

    @Test
    fun `a 403 keeps its problem code for the gateway`() {
        queued += 403 to """{"code":"forbidden","fieldErrors":{}}"""
        val http = client(null)

        val answer = call(http)

        assertEquals(403, answer.code)
        assertEquals("forbidden", ProblemCodes.take()?.code)
        answer.close()
    }

    @Test
    fun `a request without a token never refreshes`() {
        queued += 401 to """{"code":"unauthenticated"}"""
        var refreshes = 0
        val http = AzmnApi.authenticated(
            OkHttpClient(),
            token = { null },
            installationId = { null },
            refresh = { refreshes += 1; "access-2" },
        )

        val answer = call(http)

        assertEquals(401, answer.code)
        assertEquals(0, refreshes)
        assertNull(authorizations[0])
        assertTrue(bodies.single().contains("lost device"))
        answer.close()
    }
}
