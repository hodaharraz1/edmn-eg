package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.models.CancelDealRequest
import eg.edmn.azmn.core.network.api.models.ClaimDealInvitationRequest
import eg.edmn.azmn.core.network.api.models.CreateDealRequest
import eg.edmn.azmn.core.network.api.models.DeclineDealInvitation200Response
import eg.edmn.azmn.core.network.api.models.GetDealDeliveryCode200Response
import eg.edmn.azmn.core.network.api.models.InviteDealSeller200Response
import eg.edmn.azmn.core.network.api.models.InviteDealSellerRequest
import eg.edmn.azmn.core.network.api.models.ListDeals200Response
import eg.edmn.azmn.core.network.api.models.ProtectedDeal
import eg.edmn.azmn.core.network.api.models.ReportDealNotReceivedRequest
import eg.edmn.azmn.core.network.api.models.RespondDealOfferRequest
import eg.edmn.azmn.core.network.api.models.SaveDealStepRequestValue
import eg.edmn.azmn.core.network.api.models.StartDealPayment200Response
import eg.edmn.azmn.core.network.api.models.StartDealPaymentRequest
import eg.edmn.azmn.core.network.api.models.VerifyDealDeliveryCodeRequest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.UUID

/**
 * The Protected Deal calls. A deal is two people and EDMN in the middle: the money is held, the delivery code proves the
 * handover, and every state change is the server's decision. Nothing here computes a price or a deadline.
 *
 * Every write takes its idempotency key from the caller, so a retry after a lost response is the same logical step.
 *
 * Two writes are not here yet: the offer and the change-request answer take a map-shaped body in the generated client
 * (the terms and the return policy are free-form objects in the document), and the screen that owns them lands with the
 * rest of the wizard so the two are written together.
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
