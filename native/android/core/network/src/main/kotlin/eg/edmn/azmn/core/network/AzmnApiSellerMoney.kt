package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.apis.SellerApi
import eg.edmn.azmn.core.network.api.apis.SellerDashboardApi
import eg.edmn.azmn.core.network.api.apis.SellerQAApi
import eg.edmn.azmn.core.network.api.models.AddSellerPayoutAccountRequest
import eg.edmn.azmn.core.network.api.models.AnswerProductQuestion200Response
import eg.edmn.azmn.core.network.api.models.AnswerProductQuestionRequest
import eg.edmn.azmn.core.network.api.models.CancelSellerPayoutRequest200Response
import eg.edmn.azmn.core.network.api.models.CreateSellerCouponRequest
import eg.edmn.azmn.core.network.api.models.CreateSellerPayoutRequestRequest
import eg.edmn.azmn.core.network.api.models.CreateSellerPayoutRequest201Response
import eg.edmn.azmn.core.network.api.models.DisputeCase
import eg.edmn.azmn.core.network.api.models.EscalatedReturn
import eg.edmn.azmn.core.network.api.models.GetSellerFunds200Response
import eg.edmn.azmn.core.network.api.models.GetSellerPayoutAccount200Response
import eg.edmn.azmn.core.network.api.models.GetSellerStatement200Response
import eg.edmn.azmn.core.network.api.models.ListMyDisputes200Response
import eg.edmn.azmn.core.network.api.models.ListMyReturns200Response
import eg.edmn.azmn.core.network.api.models.ListSellerCouponsResponse
import eg.edmn.azmn.core.network.api.models.ListSellerFlashDealsResponse
import eg.edmn.azmn.core.network.api.models.ListSellerPayoutRequests200Response
import eg.edmn.azmn.core.network.api.models.PreviewSellerPayoutRequest200Response
import eg.edmn.azmn.core.network.api.models.PreviewSellerPayoutRequestRequest
import eg.edmn.azmn.core.network.api.models.ReportDealNotReceivedRequest
import eg.edmn.azmn.core.network.api.models.ReturnCase
import eg.edmn.azmn.core.network.api.models.RunStoreReturnStepRequest
import eg.edmn.azmn.core.network.api.models.SellerApplication
import eg.edmn.azmn.core.network.api.models.SellerCoupon
import eg.edmn.azmn.core.network.api.models.SellerOrdersCsv
import eg.edmn.azmn.core.network.api.models.SellerQaInbox
import eg.edmn.azmn.core.network.api.models.SetSellerCouponPausedRequest
import eg.edmn.azmn.core.network.api.models.SubmitSellerFlashDeal200Response
import eg.edmn.azmn.core.network.api.models.SubmitSellerFlashDealRequest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.UUID

/**
 * The store's money and its inbox: the balance, the statement, the payout account and the payout requests, the coupons,
 * the flash deals, the customer questions, and the store side of returns and disputes.
 *
 * Every number here is the server's, including the preview of a payout: the app asks what a request would pay and shows
 * that answer, it never divides anything itself. No call here moves money; a payout request is a request a person
 * approves later, which is why the answer says what state it landed in.
 */
// MARK: the balance and the statement

suspend fun AzmnApi.sellerFunds(): GetSellerFunds200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.getSellerFundsWithHttpInfo())
}

suspend fun AzmnApi.sellerStatement(): GetSellerStatement200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.getSellerStatementWithHttpInfo())
}

/** The orders as a CSV file: the server renders the document, the app only opens the file it returns. */
suspend fun AzmnApi.exportSellerOrdersCsv(
    period: SellerDashboardApi.PeriodExportSellerOrdersCsv? = null,
    from: String? = null,
    to: String? = null,
): SellerOrdersCsv = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerDashboard.exportSellerOrdersCsvWithHttpInfo(period, from, to))
}

// MARK: the payout account and the payout requests

suspend fun AzmnApi.sellerPayoutAccount(): GetSellerPayoutAccount200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.getSellerPayoutAccountWithHttpInfo())
}

suspend fun AzmnApi.addSellerPayoutAccount(
    request: AddSellerPayoutAccountRequest,
    idempotencyKey: String,
): SellerApplication = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.addSellerPayoutAccountWithHttpInfo(idempotencyKey, request))
}

suspend fun AzmnApi.sellerPayoutRequests(): ListSellerPayoutRequests200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.listSellerPayoutRequestsWithHttpInfo())
}

/** What a request would pay, before it is made: the server's own arithmetic, shown as it arrives. */
suspend fun AzmnApi.previewSellerPayout(
    request: PreviewSellerPayoutRequestRequest,
): PreviewSellerPayoutRequest200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.previewSellerPayoutRequestWithHttpInfo(request))
}

suspend fun AzmnApi.createSellerPayoutRequest(
    request: CreateSellerPayoutRequestRequest,
): CreateSellerPayoutRequest201Response = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.createSellerPayoutRequestWithHttpInfo(request))
}

suspend fun AzmnApi.cancelSellerPayoutRequest(
    requestId: UUID,
    idempotencyKey: String,
): CancelSellerPayoutRequest200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerSetup.cancelSellerPayoutRequestWithHttpInfo(requestId, idempotencyKey))
}

// MARK: coupons and flash deals

suspend fun AzmnApi.sellerCoupons(): ListSellerCouponsResponse = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.listSellerCouponsWithHttpInfo())
}

suspend fun AzmnApi.createSellerCoupon(request: CreateSellerCouponRequest): SellerCoupon =
    withContext(Dispatchers.IO) {
        unwrapCatalog(seller.createSellerCouponWithHttpInfo(request))
    }

suspend fun AzmnApi.setSellerCouponPaused(couponId: UUID, request: SetSellerCouponPausedRequest): SellerCoupon =
    withContext(Dispatchers.IO) {
        unwrapCatalog(seller.setSellerCouponPausedWithHttpInfo(couponId, request))
    }

suspend fun AzmnApi.sellerFlashDeals(): ListSellerFlashDealsResponse = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.listSellerFlashDealsWithHttpInfo())
}

suspend fun AzmnApi.submitSellerFlashDeal(
    request: SubmitSellerFlashDealRequest,
): SubmitSellerFlashDeal200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.submitSellerFlashDealWithHttpInfo(request))
}

// MARK: the customers' questions

suspend fun AzmnApi.sellerQaInbox(page: Int? = null): SellerQaInbox = withContext(Dispatchers.IO) {
    unwrapCatalog(sellerQa.sellerQaInboxWithHttpInfo(page))
}

// MARK: the store side of returns and disputes

suspend fun AzmnApi.storeReturns(): ListMyReturns200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.listStoreReturnsWithHttpInfo())
}

suspend fun AzmnApi.storeReturn(returnId: UUID): ReturnCase = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.getStoreReturnWithHttpInfo(returnId))
}

suspend fun AzmnApi.runStoreReturnStep(
    returnId: UUID,
    request: RunStoreReturnStepRequest,
    idempotencyKey: String,
): ReturnCase = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.runStoreReturnStepWithHttpInfo(returnId, idempotencyKey, request))
}

suspend fun AzmnApi.escalateStoreReturn(
    returnId: UUID,
    description: String,
    idempotencyKey: String,
): EscalatedReturn = withContext(Dispatchers.IO) {
    unwrapCatalog(
        seller.escalateStoreReturnWithHttpInfo(returnId, idempotencyKey, ReportDealNotReceivedRequest(description)),
    )
}

suspend fun AzmnApi.storeDisputes(): ListMyDisputes200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.listStoreDisputesWithHttpInfo())
}

suspend fun AzmnApi.storeDispute(disputeId: UUID): DisputeCase = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.getStoreDisputeWithHttpInfo(disputeId))
}

suspend fun AzmnApi.replyStoreDispute(
    disputeId: UUID,
    body: String,
    idempotencyKey: String,
): DisputeCase = withContext(Dispatchers.IO) {
    unwrapCatalog(seller.replyStoreDisputeWithHttpInfo(disputeId, idempotencyKey, body, null))
}

/** The store answers a customer's question. The answer is reviewed by the server like any other public text. */
suspend fun AzmnApi.answerSellerQuestion(
    questionId: UUID,
    answerText: String,
    idempotencyKey: String,
): AnswerProductQuestion200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(
        qa.answerProductQuestionWithHttpInfo(questionId, idempotencyKey, AnswerProductQuestionRequest(answerText)),
    )
}
