package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.models.CancelDealRequest
import eg.edmn.azmn.core.network.api.models.ClaimDealInvitationRequest
import eg.edmn.azmn.core.network.api.models.CreateDealRequest
import eg.edmn.azmn.core.network.api.models.CreateProviderDealRequest
import eg.edmn.azmn.core.network.api.models.CreateProviderDeal201Response
import eg.edmn.azmn.core.network.api.models.DeclineDealInvitation200Response
import eg.edmn.azmn.core.network.api.models.GetDealCommission200Response
import eg.edmn.azmn.core.network.api.models.GetDealDeliveryCode200Response
import eg.edmn.azmn.core.network.api.models.InviteDealSeller200Response
import eg.edmn.azmn.core.network.api.models.InviteDealSellerRequest
import eg.edmn.azmn.core.network.api.models.ListDeals200Response
import eg.edmn.azmn.core.network.api.models.ProtectedDeal
import eg.edmn.azmn.core.network.api.models.ReportDealNotReceivedRequest
import eg.edmn.azmn.core.network.api.models.ReportDealRequest
import eg.edmn.azmn.core.network.api.models.RespondDealChangeRequestRequest
import eg.edmn.azmn.core.network.api.models.RespondDealOfferRequest
import eg.edmn.azmn.core.network.api.models.SaveDealStepRequestValue
import eg.edmn.azmn.core.network.api.models.StartDealPayment200Response
import eg.edmn.azmn.core.network.api.models.StartDealPaymentRequest
import eg.edmn.azmn.core.network.api.models.VerifyDealDeliveryCodeRequest
import eg.edmn.azmn.core.network.api.infrastructure.Serializer
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.File
import java.util.UUID

/**
 * The Protected Deal calls. A deal is two people and EDMN in the middle: the money is held, the delivery code proves the
 * handover, and every state change is the server's decision. Nothing here computes a price or a deadline.
 *
 * Every write takes its idempotency key from the caller, so a retry after a lost response is the same logical step.
 *
 * One write is built by hand: the offer's body is a set of free-form objects whose values are strings or numbers in the
 * document, and the generator turns that into an empty class, so a typed call would send `{}` where a price goes. See
 * [submitDealOffer] for how the body is written instead.
 */
suspend fun AzmnApi.listDeals(): ListDeals200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(deal.listDealsWithHttpInfo())
}

suspend fun AzmnApi.getDeal(dealId: UUID): ProtectedDeal = withContext(Dispatchers.IO) {
    unwrapCatalog(deal.getDealWithHttpInfo(dealId))
}

suspend fun AzmnApi.createDeal(request: CreateDealRequest, idempotencyKey: String): ProtectedDeal =
    withContext(Dispatchers.IO) {
        unwrapCatalog(deal.createDealWithHttpInfo(idempotencyKey, request))
    }

/**
 * SAFE-DEALS: the provider starts a SERVICE/ADVANCE deal and gets the share link back once, in the same answer. The price
 * sent here becomes the offer the other side must accept — nothing is charged, and the money rules stay on the server.
 */
suspend fun AzmnApi.createProviderDeal(
    request: CreateProviderDealRequest,
    idempotencyKey: String,
): CreateProviderDeal201Response = withContext(Dispatchers.IO) {
    unwrapCatalog(deal.createProviderDealWithHttpInfo(idempotencyKey, request))
}

/** SAFE-DEALS: the commission a new SERVICE/ADVANCE deal is created with, shown before the provider sets a price. */
suspend fun AzmnApi.getDealCommission(): GetDealCommission200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(deal.getDealCommissionWithHttpInfo())
}

suspend fun AzmnApi.inviteDealSeller(dealId: UUID, request: InviteDealSellerRequest): InviteDealSeller200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(deal.inviteDealSellerWithHttpInfo(dealId, request))
    }

suspend fun AzmnApi.refreshDealInvitation(dealId: UUID): InviteDealSeller200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(deal.refreshDealInvitationWithHttpInfo(dealId))
}

suspend fun AzmnApi.revokeDealInvitation(dealId: UUID, idempotencyKey: String): InviteDealSeller200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(deal.revokeDealInvitationWithHttpInfo(dealId, idempotencyKey))
    }

/** The invited side claims the invitation with the code they were sent; the answer is the deal they now share. */
suspend fun AzmnApi.claimDealInvitation(request: ClaimDealInvitationRequest): ProtectedDeal = withContext(Dispatchers.IO) {
    unwrapCatalog(deal.claimDealInvitationWithHttpInfo(request))
}

suspend fun AzmnApi.declineDealInvitation(
    dealId: UUID,
    request: CancelDealRequest,
    idempotencyKey: String,
): DeclineDealInvitation200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(deal.declineDealInvitationWithHttpInfo(dealId, idempotencyKey, request))
}

/** One wizard step's answers, keyed the way the document names them. */
suspend fun AzmnApi.saveDealStep(dealId: UUID, step: Int, values: Map<String, SaveDealStepRequestValue?>): ProtectedDeal =
    withContext(Dispatchers.IO) {
        unwrapCatalog(deal.saveDealStepWithHttpInfo(dealId, step, values))
    }

suspend fun AzmnApi.startDealPayment(
    dealId: UUID,
    request: StartDealPaymentRequest,
    idempotencyKey: String,
): StartDealPayment200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(deal.startDealPaymentWithHttpInfo(dealId, idempotencyKey, request))
    }

suspend fun AzmnApi.markDealShipped(
    dealId: UUID,
    note: String,
    proof: List<java.io.File>?,
    idempotencyKey: String,
): ProtectedDeal = withContext(Dispatchers.IO) {
    unwrapCatalog(deal.markDealShippedWithHttpInfo(dealId, idempotencyKey, note, proof))
}

suspend fun AzmnApi.dealDeliveryCode(dealId: UUID): GetDealDeliveryCode200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(deal.getDealDeliveryCodeWithHttpInfo(dealId))
}

suspend fun AzmnApi.regenerateDealDeliveryCode(
    dealId: UUID,
    idempotencyKey: String,
): GetDealDeliveryCode200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(deal.regenerateDealDeliveryCodeWithHttpInfo(dealId, idempotencyKey))
}

suspend fun AzmnApi.verifyDealDeliveryCode(dealId: UUID, code: String): ProtectedDeal = withContext(Dispatchers.IO) {
    unwrapCatalog(deal.verifyDealDeliveryCodeWithHttpInfo(dealId, VerifyDealDeliveryCodeRequest(code = code)))
}

suspend fun AzmnApi.confirmDealReceipt(dealId: UUID, idempotencyKey: String): ProtectedDeal =
    withContext(Dispatchers.IO) {
        unwrapCatalog(deal.confirmDealReceiptWithHttpInfo(dealId, idempotencyKey))
    }

suspend fun AzmnApi.reportDealNotReceived(
    dealId: UUID,
    description: String,
    idempotencyKey: String,
): ProtectedDeal = withContext(Dispatchers.IO) {
    unwrapCatalog(
        deal.reportDealNotReceivedWithHttpInfo(
            dealId,
            idempotencyKey,
            ReportDealNotReceivedRequest(description = description),
        ),
    )
}

/**
 * SAFE-DEALS: either party files a report about the deal. A report is a record for Operations — it moves no money and
 * does not hold the deal by itself, which is why it takes no amount and no release decision.
 */
suspend fun AzmnApi.reportDeal(
    dealId: UUID,
    reason: String,
    note: String?,
    idempotencyKey: String,
): ProtectedDeal = withContext(Dispatchers.IO) {
    unwrapCatalog(
        deal.reportDealWithHttpInfo(
            dealId,
            idempotencyKey,
            ReportDealRequest(
                // The five server reasons; an unknown code is a programming error, so it is reported as OTHER.
                reason = ReportDealRequest.Reason.entries.firstOrNull { it.value == reason } ?: ReportDealRequest.Reason.OTHER,
                note = note,
            ),
        ),
    )
}

suspend fun AzmnApi.cancelDeal(dealId: UUID, reason: String, idempotencyKey: String): ProtectedDeal =
    withContext(Dispatchers.IO) {
        unwrapCatalog(deal.cancelDealWithHttpInfo(dealId, idempotencyKey, CancelDealRequest(reason = reason)))
    }

/** The buyer answers an offer: accept or reject. A change request carries its own message and lands with the form. */
suspend fun AzmnApi.respondDealOffer(
    dealId: UUID,
    version: Int,
    decision: RespondDealOfferRequest.Decision,
    idempotencyKey: String,
): ProtectedDeal = withContext(Dispatchers.IO) {
    unwrapCatalog(
        deal.respondDealOfferWithHttpInfo(
            dealId,
            idempotencyKey,
            RespondDealOfferRequest(version = version, decision = decision),
        ),
    )
}

/** The seller answers a change the buyer asked for: accept the new terms or turn them down. */
suspend fun AzmnApi.respondDealChangeRequest(
    dealId: UUID,
    version: Int,
    decision: RespondDealChangeRequestRequest.Decision,
    idempotencyKey: String,
): ProtectedDeal = withContext(Dispatchers.IO) {
    unwrapCatalog(
        deal.respondDealChangeRequestWithHttpInfo(
            dealId,
            idempotencyKey,
            RespondDealChangeRequestRequest(version = version, decision = decision),
        ),
    )
}

/**
 * The seller's offer, as the form holds it. [fullName] and the payout fields are the first offer only: EDMN verifies the
 * payout account once, before it pays anything, and never asks again.
 */
data class DealOfferInput(
    val fullName: String? = null,
    val contactEmail: String? = null,
    val governorateId: Int? = null,
    val city: String? = null,
    val street: String? = null,
    val building: String? = null,
    val payoutHolderName: String? = null,
    val payoutInstapayAddress: String? = null,
    /** Money and fees travel as the decimal strings the seller typed, exactly as the Flutter form sends them. */
    val unitPrice: String? = null,
    val shippingFee: String,
    val deliveryMethod: String,
    val deliveryMinDays: Int,
    val deliveryMaxDays: Int,
    val defects: String,
    /** Null means no returns; a number is the voluntary window, in days. */
    val returnWindowDays: Int? = null,
    val message: String? = null,
)

/**
 * The seller sends the terms of the deal.
 *
 * The generated client cannot express this body: `location`, `offer` and `returnPolicy` are free-form objects in the
 * document (`additionalProperties` over strings and numbers), and the generator emits an empty class for that value, so
 * a typed call would put `{}` where a price goes. The body is built here as JSON and sent on the app's own OkHttp client,
 * so pinning, timeouts and the bearer interceptor are exactly the ones every other call uses; the answer is decoded with
 * the generated [ProtectedDeal], so callers see no difference.
 */
suspend fun AzmnApi.submitDealOffer(dealId: UUID, input: DealOfferInput, idempotencyKey: String): ProtectedDeal =
    withContext(Dispatchers.IO) {
        val json = buildJsonObject {
            if (input.fullName != null) {
                putJsonObject("details") {
                    put("fullName", input.fullName)
                    input.contactEmail?.takeIf { it.isNotBlank() }?.let { put("contactEmail", it) }
                }
            }
            if (input.governorateId != null) {
                putJsonObject("location") {
                    put("governorateId", input.governorateId)
                    put("city", input.city.orEmpty())
                    put("street", input.street.orEmpty())
                    put("building", input.building.orEmpty())
                }
            }
            if (input.payoutHolderName != null) {
                putJsonObject("payout") {
                    put("type", "INSTAPAY")
                    put("holderName", input.payoutHolderName)
                    put("instapayAddress", input.payoutInstapayAddress.orEmpty())
                }
            }
            putJsonObject("offer") {
                input.unitPrice?.takeIf { it.isNotBlank() }?.let { put("unitPrice", it) }
                put("shippingFee", input.shippingFee)
                put("deliveryMethod", input.deliveryMethod)
                put("processingDays", 1)
                put("deliveryMinDays", input.deliveryMinDays)
                put("deliveryMaxDays", input.deliveryMaxDays)
                put("defects", input.defects)
            }
            putJsonObject("returnPolicy") {
                val window = input.returnWindowDays
                if (window == null) {
                    put("type", "NONE")
                } else {
                    put("type", "VOLUNTARY")
                    put("windowDays", window)
                }
            }
            // The server refuses an offer without the seller's acceptance of the deal terms, and the form shows them.
            put("acceptTerms", true)
            input.message?.takeIf { it.isNotBlank() }?.let { put("message", it) }
        }
        val request = Request.Builder()
            .url("$baseUrl/api/v1/deals/$dealId/offer")
            .header("Idempotency-Key", idempotencyKey)
            .post(json.toString().toRequestBody("application/json".toMediaType()))
            .build()
        http.newCall(request).execute().use { response ->
            val body = response.body?.string().orEmpty()
            if (!response.isSuccessful) throw AuthFailure(AzmnApi.codeFor(response.code), body.take(200))
            Serializer.kotlinxSerializationJson.decodeFromString(ProtectedDeal.serializer(), body)
        }
    }

/**
 * The photos the seller attaches: multipart, at most six, as the bytes the picker already bounded and re-encoded.
 *
 * The generated client sends a `File`, so the bytes go to temporary files that are deleted in the same call; nothing the
 * user picked stays on disk after the upload. Same shape as the payment receipt, the other binary upload here.
 */
suspend fun AzmnApi.addDealPhotos(
    dealId: UUID,
    photos: List<Pair<ByteArray, String>>,
    idempotencyKey: String,
): ProtectedDeal = withContext(Dispatchers.IO) {
    val temporary = photos.map { (bytes, name) ->
        val suffix = name.substringAfterLast('.', "").takeIf { it.isNotEmpty() }?.let { ".$it" } ?: ".jpg"
        File.createTempFile("deal-photo-", suffix).also { it.writeBytes(bytes) }
    }
    try {
        unwrapCatalog(deal.addDealPhotosWithHttpInfo(dealId, idempotencyKey, temporary))
    } finally {
        temporary.forEach { it.delete() }
    }
}
