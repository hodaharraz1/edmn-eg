package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.apis.DisputesApi
import eg.edmn.azmn.core.network.api.apis.ReturnsApi
import eg.edmn.azmn.core.network.api.models.ConfirmReceipt200Response
import eg.edmn.azmn.core.network.api.models.DisputeCase
import eg.edmn.azmn.core.network.api.models.EscalatedReturn
import eg.edmn.azmn.core.network.api.models.GetOrderReceipt200Response
import eg.edmn.azmn.core.network.api.models.GetReturnOptions200Response
import eg.edmn.azmn.core.network.api.models.ListMyDisputes200Response
import eg.edmn.azmn.core.network.api.models.ListMyReturns200Response
import eg.edmn.azmn.core.network.api.models.Ok
import eg.edmn.azmn.core.network.api.models.ReportDealNotReceivedRequest
import eg.edmn.azmn.core.network.api.models.ReportOrderProblemRequest
import eg.edmn.azmn.core.network.api.models.RequestCancellation200Response
import eg.edmn.azmn.core.network.api.models.RequestCancellationRequest
import eg.edmn.azmn.core.network.api.models.ReturnCase
import eg.edmn.azmn.core.network.api.models.ReviewOptions
import eg.edmn.azmn.core.network.api.models.ReviewSellerRequest
import eg.edmn.azmn.core.network.api.models.ShipBackReturnRequest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.util.UUID

/**
 * What happens after the order: a return, a dispute, a problem report, a cancellation request, the receipt, and the two
 * reviews. Every one of these is the server's decision - which window is open, what may be returned, whether a review is
 * still allowed - so the screens draw what these calls answer and never a rule of their own.
 *
 * Every write takes the idempotency key the screen holds: a retry after a lost response is the same logical step, so the
 * screen keeps one key per action and hands it back in.
 *
 * The three multipart writes (return, dispute, product review) send their text fields and leave the photo list null: the
 * picker is not in this package, and a text-only return is a complete return.
 */
// MARK: returns

suspend fun AzmnApi.myReturns(): ListMyReturns200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(returns.listMyReturnsWithHttpInfo())
}

suspend fun AzmnApi.myReturn(returnId: UUID): ReturnCase = withContext(Dispatchers.IO) {
    unwrapCatalog(returns.getMyReturnWithHttpInfo(returnId))
}

/** What may be returned on one seller order: the window, the reasons and how many of each item are still returnable. */
suspend fun AzmnApi.returnOptions(sellerOrderId: UUID): GetReturnOptions200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(returns.getReturnOptionsWithHttpInfo(sellerOrderId))
}

/**
 * Opens a return. `itemsJson` is the JSON array the endpoint expects in a multipart field
 * (`[{"orderItemId":"...","quantity":1}]`), built by the screen from the quantities the buyer picked.
 */
suspend fun AzmnApi.createReturn(
    sellerOrderId: UUID,
    reason: ReturnsApi.ReasonCreateReturn,
    description: String,
    itemsJson: String,
    idempotencyKey: String,
): ReturnCase = withContext(Dispatchers.IO) {
    unwrapCatalog(returns.createReturnWithHttpInfo(idempotencyKey, sellerOrderId, reason, description, itemsJson, null))
}

suspend fun AzmnApi.shipBackReturn(
    returnId: UUID,
    request: ShipBackReturnRequest,
    idempotencyKey: String,
): ReturnCase = withContext(Dispatchers.IO) {
    unwrapCatalog(returns.shipBackReturnWithHttpInfo(returnId, idempotencyKey, request))
}

/** Escalating a return turns it into a dispute, which is why the answer is the dispute's id and nothing else. */
suspend fun AzmnApi.escalateMyReturn(
    returnId: UUID,
    description: String,
    idempotencyKey: String,
): EscalatedReturn = withContext(Dispatchers.IO) {
    unwrapCatalog(returns.escalateMyReturnWithHttpInfo(returnId, idempotencyKey, ReportDealNotReceivedRequest(description)))
}

// MARK: disputes

suspend fun AzmnApi.myDisputes(): ListMyDisputes200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(disputes.listMyDisputesWithHttpInfo())
}

suspend fun AzmnApi.myDispute(disputeId: UUID): DisputeCase = withContext(Dispatchers.IO) {
    unwrapCatalog(disputes.getMyDisputeWithHttpInfo(disputeId))
}

/** One dispute hangs off either a seller order or a protected deal; the server refuses a body with neither or both. */
suspend fun AzmnApi.openDispute(
    idempotencyKey: String,
    reasonCode: DisputesApi.ReasonCodeOpenDispute,
    description: String,
    sellerOrderId: UUID? = null,
    dealId: UUID? = null,
    claimedAmountPiastres: Int? = null,
): DisputeCase = withContext(Dispatchers.IO) {
    unwrapCatalog(
        disputes.openDisputeWithHttpInfo(
            idempotencyKey,
            reasonCode,
            description,
            sellerOrderId,
            dealId,
            claimedAmountPiastres,
            null,
        ),
    )
}

suspend fun AzmnApi.replyDispute(
    disputeId: UUID,
    body: String,
    idempotencyKey: String,
): DisputeCase = withContext(Dispatchers.IO) {
    unwrapCatalog(disputes.replyDisputeWithHttpInfo(disputeId, idempotencyKey, body, null))
}

// MARK: the order itself

/** The receipt is a file on the server; the screen opens the id, it never builds a document of its own. */
suspend fun AzmnApi.orderReceipt(orderId: UUID): GetOrderReceipt200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(orders.getOrderReceiptWithHttpInfo(orderId))
}

/**
 * The receipt as the file the buyer asked for: the orders route answers with the id of the file it keeps, and the bytes
 * come from the files route - the same two calls Flutter makes (`mobile_client.dart:195-198`). The caller reads the
 * bytes and deletes the file.
 */
suspend fun AzmnApi.orderReceiptFile(orderId: UUID): File = fileBytes(orderReceipt(orderId).fileId)

suspend fun AzmnApi.reportOrderProblem(
    sellerOrderId: UUID,
    request: ReportOrderProblemRequest,
    idempotencyKey: String,
): Ok = withContext(Dispatchers.IO) {
    unwrapCatalog(orders.reportOrderProblemWithHttpInfo(sellerOrderId, idempotencyKey, request))
}

/** A cancellation the store has to accept, so the answer is the status it landed in, not a promise. */
suspend fun AzmnApi.requestCancellation(
    sellerOrderId: UUID,
    request: RequestCancellationRequest,
    idempotencyKey: String,
): RequestCancellation200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(orders.requestCancellationWithHttpInfo(sellerOrderId, idempotencyKey, request))
}

suspend fun AzmnApi.confirmSellerOrderReceipt(
    sellerOrderId: UUID,
    idempotencyKey: String,
): ConfirmReceipt200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(orders.confirmReceiptWithHttpInfo(sellerOrderId, idempotencyKey))
}

// MARK: reviews

suspend fun AzmnApi.reviewOptions(sellerOrderId: UUID): ReviewOptions = withContext(Dispatchers.IO) {
    unwrapCatalog(reviews.getReviewOptionsWithHttpInfo(sellerOrderId))
}

suspend fun AzmnApi.reviewProduct(
    orderItemId: UUID,
    rating: Int,
    title: String? = null,
    body: String? = null,
    idempotencyKey: String,
): ReviewOptions = withContext(Dispatchers.IO) {
    unwrapCatalog(reviews.reviewProductWithHttpInfo(idempotencyKey, orderItemId, rating, title, body, null))
}

suspend fun AzmnApi.reviewSeller(request: ReviewSellerRequest, idempotencyKey: String): ReviewOptions =
    withContext(Dispatchers.IO) {
        unwrapCatalog(reviews.reviewSellerWithHttpInfo(idempotencyKey, request))
    }
