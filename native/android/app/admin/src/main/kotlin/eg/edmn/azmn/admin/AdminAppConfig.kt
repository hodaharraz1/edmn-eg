package eg.edmn.azmn.admin

import java.io.IOException
import java.time.Duration
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.SerializationException
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.OkHttpClient
import okhttp3.Request

/**
 * The two fields of `GET /api/v1/app/config` the admin app acts on.
 *
 * `getAppConfig` is the mobile spec's public operation (security: [], no bearer needed) and its `AppConfig` carries the
 * minimum version per app plus the maintenance switch. The admin app reads the `admin` half only: the customer minimum
 * says nothing about this build.
 */
data class AdminAppConfig(
    /** The lowest admin build the server still accepts; empty means it names no minimum. */
    val minAdminVersion: String,
    /** True while the platform is in maintenance, when every write is refused. */
    val maintenanceMode: Boolean,
)

/** What the root shows instead of the app's screens, or [None] when nothing blocks it. */
enum class AdminBlock { None, Maintenance, UpdateRequired }

/**
 * Semantic version comparison, the same rules as the Flutter app (apps/customer_mobile/lib/src/version.dart): drop the
 * build suffix after "+", compare the first three numeric parts, and read anything unparseable as zero.
 */
fun isVersionSupported(current: String, minimum: String): Boolean {
    fun parse(version: String): List<Int> =
        (version.substringBefore('+').split('.').map { it.trim().toIntOrNull() ?: 0 } + listOf(0, 0, 0)).take(3)

    val have = parse(current)
    val need = parse(minimum)
    for (i in 0 until 3) {
        if (have[i] != need[i]) return have[i] > need[i]
    }
    return true
}

/**
 * The gate the root draws.
 *
 * Maintenance comes first: while the platform is down an update would not help, and the update screen comes back on the
 * first launch after maintenance ends. A missing config blocks nothing: the call failing, or a build with no source, must
 * never lock an admin out of a working app.
 */
fun adminBlock(config: AdminAppConfig?, currentVersion: String): AdminBlock = when {
    config == null -> AdminBlock.None
    config.maintenanceMode -> AdminBlock.Maintenance
    !isVersionSupported(currentVersion, config.minAdminVersion) -> AdminBlock.UpdateRequired
    else -> AdminBlock.None
}

/** Reads the admin half of an `AppConfig` body. A body that is not JSON, or not this shape, is no config. */
object AdminAppConfigParser {
    private val json = Json { ignoreUnknownKeys = true }

    fun parse(body: String): AdminAppConfig? = try {
        val root = json.parseToJsonElement(body).jsonObject
        AdminAppConfig(
            minAdminVersion = (root["minSupportedVersion"] as? JsonObject)
                ?.get("admin")?.jsonPrimitive?.contentOrNull.orEmpty(),
            maintenanceMode = root["maintenanceMode"]?.jsonPrimitive?.booleanOrNull ?: false,
        )
    } catch (e: SerializationException) {
        null
    } catch (e: IllegalArgumentException) {
        null
    }
}

/** Where the app gets its config. The live one is [AdminAppConfigClient]; a test scripts it. */
interface AdminConfigSource {
    suspend fun load(): AdminAppConfig?
}

/**
 * `GET /api/v1/app/config` over the app's own OkHttp client, so the certificate pinning and the installation header are
 * the ones every other call already uses. The operation is public, so the bearer the interceptor adds is ignored by the
 * server, and the short call timeout keeps a slow socket from holding the gate open.
 */
class AdminAppConfigClient(baseUrl: String, http: OkHttpClient) : AdminConfigSource {
    private val url = baseUrl.trimEnd('/') + "/api/v1/app/config"
    private val http = http.newBuilder().callTimeout(Duration.ofSeconds(5)).build()

    override suspend fun load(): AdminAppConfig? = withContext(Dispatchers.IO) {
        try {
            http.newCall(Request.Builder().url(url).get().build()).execute().use { response ->
                if (!response.isSuccessful) return@use null
                response.body?.string()?.let(AdminAppConfigParser::parse)
            }
        } catch (e: IOException) {
            null
        } catch (e: IllegalArgumentException) {
            null
        }
    }
}
