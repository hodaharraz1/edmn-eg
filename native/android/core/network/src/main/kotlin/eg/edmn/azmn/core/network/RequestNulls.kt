package eg.edmn.azmn.core.network

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import okhttp3.Interceptor
import okhttp3.RequestBody.Companion.toRequestBody
import okio.Buffer

/**
 * The generated client writes every unset optional field as an explicit `null`, and the server reads a missing field and
 * a `null` differently: an optional field (`z.string().optional()`) accepts the first and refuses the second with
 * validation_failed. That refused sign-up and sign-in (`device.deviceName`) and the address a first order is delivered
 * to (`label`, `district`, `floor`, `apartment`, `landmark`), found by the Android purchase tour.
 *
 * A JSON request therefore leaves out a `null` field, except the fields the contracts declare nullable, where `null`
 * means "clear this value" (a coupon's limit, a product's brand, a store's free-shipping threshold). A global
 * `explicitNulls = false` would have dropped those too and quietly stopped a seller from clearing them.
 */
object RequestNulls {
    /**
     * Every request field that `openapi/mobile.v1.json` and `openapi/admin.v1.json` declare nullable, by name.
     * `tests/unit/native-request-nulls.test.ts` derives the list from both contracts and fails when this one differs.
     */
    val nullableFields: Set<String> = setOf(
        "acceptsVoluntaryReturns",
        "brandId",
        "compareAtPrice",
        "enumValue",
        "fixedPiastres",
        "freeShippingThreshold",
        "heightCm",
        "intValue",
        "lengthCm",
        "maxDiscountPiastres",
        "percentBps",
        "processingDays",
        "returnShippingPayer",
        "usageLimitTotal",
        "usedGrade",
        "variantId",
        "voluntaryReturnDays",
        "weightGrams",
        "widthCm",
    )

    private val json = Json

    /** The same document without the `null` fields the server would refuse; anything that is not JSON is returned as is. */
    fun strip(body: String): String {
        val parsed = try {
            json.parseToJsonElement(body)
        } catch (_: Exception) {
            return body
        }
        return json.encodeToString(JsonElement.serializer(), strip(parsed))
    }

    private fun strip(element: JsonElement): JsonElement = when (element) {
        is JsonObject -> JsonObject(
            element.entries
                .filter { (key, value) -> value !is JsonNull || key in nullableFields }
                .associate { (key, value) -> key to strip(value) },
        )
        is JsonArray -> JsonArray(element.map { strip(it) })
        else -> element
    }

    /** Rewrites JSON request bodies only; uploads and forms go through untouched. */
    val interceptor = Interceptor { chain ->
        val request = chain.request()
        val body = request.body
        val type = body?.contentType()
        if (body == null || type == null || type.subtype != "json") return@Interceptor chain.proceed(request)
        val buffer = Buffer()
        body.writeTo(buffer)
        val stripped = strip(buffer.readUtf8())
        chain.proceed(request.newBuilder().method(request.method, stripped.toRequestBody(type)).build())
    }
}
