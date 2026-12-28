package eg.edmn.azmn.core.network

import com.sun.net.httpserver.HttpServer
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.junit.Assert.assertEquals
import org.junit.Test
import java.net.InetSocketAddress

class RequestNullsTest {
    @Test
    fun `an unset optional field is left out instead of sent as null`() {
        val body = """{"recipientName":"اختبار","floor":null,"landmark":null,"device":{"deviceName":null,"platform":"ANDROID"}}"""
        assertEquals(
            """{"recipientName":"اختبار","device":{"platform":"ANDROID"}}""",
            RequestNulls.strip(body),
        )
    }

    @Test
    fun `a field the contract declares nullable keeps its null, at any depth`() {
        val body = """{"brandId":null,"variants":[{"compareAtPrice":null,"sku":null,"price":100}]}"""
        assertEquals(
            """{"brandId":null,"variants":[{"compareAtPrice":null,"price":100}]}""",
            RequestNulls.strip(body),
        )
    }

    @Test
    fun `numbers and text are sent exactly as written, and a body that is not JSON is untouched`() {
        assertEquals("""{"amount":1899900,"rate":4.5,"ok":true}""", RequestNulls.strip("""{"amount":1899900,"rate":4.5,"ok":true}"""))
        assertEquals("not json", RequestNulls.strip("not json"))
    }

    @Test
    fun `the client every call shares sends the stripped body`() {
        var received: String? = null
        val server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.createContext("/") { exchange ->
            received = exchange.requestBody.readBytes().toString(Charsets.UTF_8)
            val answer = "{}".toByteArray()
            exchange.sendResponseHeaders(200, answer.size.toLong())
            exchange.responseBody.use { it.write(answer) }
        }
        server.start()
        try {
            val json = """{"street":"شارع التحرير","floor":null}""".toRequestBody("application/json; charset=utf-8".toMediaType())
            val url = "http://127.0.0.1:${server.address.port}/api/v1/me/addresses"
            AzmnApi.authenticated().newCall(Request.Builder().url(url).post(json).build()).execute().close()
            assertEquals("""{"street":"شارع التحرير"}""", received)
        } finally {
            server.stop(0)
        }
    }
}
