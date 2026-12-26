package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.infrastructure.ApiResponse
import eg.edmn.azmn.core.network.api.infrastructure.ClientError
import eg.edmn.azmn.core.network.api.infrastructure.ServerError
import eg.edmn.azmn.core.network.api.infrastructure.Success
import eg.edmn.azmn.core.network.api.models.GetPayment200Response
import eg.edmn.azmn.core.network.api.models.Ok
import eg.edmn.azmn.core.session.AuthFailure
import java.io.File
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Manual payment. The buyer transfers to one of the accounts the server hands out, then uploads a receipt. The upload
 * never marks the payment paid: it is queued for EDMN review, and the screen says so. Same flow as the Flutter
 * `payment_screen.dart`.
 */
private fun <T> unwrapPayments(response: ApiResponse<*>): T = when (response) {
    is ClientError<*> -> throw AuthFailure(AzmnApi.codeFor(response.statusCode), response.message)
    is ServerError<*> -> throw AuthFailure("server_error", response.message, transient = true)
    is Success<*> -> response.data as? T ?: throw AuthFailure("invalid_response", "empty body")
    else -> throw AuthFailure("unexpected_response")
}

/** One account the buyer may transfer to. [details] keeps the server's keys and order, and an unknown key is shown as sent. */
data class PaymentDestination(
    val label: String,
    val details: List<Pair<String, String>>,
    val instructionsAr: String?,
    val isTest: Boolean,
)

/** One receipt already sent, and where its review stands. */
data class PaymentSubmission(
    val id: String,
    val status: String,
    val claimedAmountPiastres: Int,
    val submittedAt: String,
    val reviewReasonAr: String?,
)

/**
 * The payment as the buyer's screen draws it. [canSubmitProof] is the server's own word on whether a receipt may be
 * uploaded now; a payment that is already confirmed, or one whose receipt is under review, says no.
 */
data class PaymentDetail(
    val id: String,
    val status: String,
    val amountDuePiastres: Int,
    val dueAt: String,
    val isTest: Boolean,
    val destinations: List<PaymentDestination>,
    val submissions: List<PaymentSubmission>,
    val lastRejectionReasonAr: String?,
    val canSubmitProof: Boolean,
    val orderNumber: String?,
)

suspend fun AzmnApi.payment(paymentId: UUID): PaymentDetail = withContext(Dispatchers.IO) {
    val body = unwrapPayments<GetPayment200Response>(payments.getPaymentWithHttpInfo(paymentId))
    PaymentDetail(
        id = body.id.toString(),
        status = body.status,
        amountDuePiastres = body.amountDuePiastres,
        dueAt = body.dueAt.toString(),
        isTest = body.isTest,
        destinations = body.destinations.map { row ->
            PaymentDestination(
                label = row.label,
                details = row.details.entries.map { it.key to it.value.toString() },
                instructionsAr = row.instructionsAr,
                isTest = row.isTest,
            )
        },
        submissions = body.submissions.map { row ->
            PaymentSubmission(
                id = row.id.toString(),
                status = row.status,
                claimedAmountPiastres = row.claimedAmountPiastres,
                submittedAt = row.submittedAt.toString(),
                reviewReasonAr = row.reviewReasonAr,
            )
        },
        lastRejectionReasonAr = body.lastRejectionReasonAr,
        canSubmitProof = body.allowedActions.any { it.toString() == "SUBMIT_PROOF" },
        orderNumber = body.orderNumber,
    )
}

/**
 * Sends the receipt. `clientKey` is the idempotency key the screen holds: a retry after a lost response must not file the
 * same receipt twice.
 *
 * The generated client sends a `File`, so the picked bytes go to one temporary file that is deleted in the same call.
 * Nothing the user picked stays on disk after the upload.
 */
suspend fun AzmnApi.submitPaymentProof(
    paymentId: UUID,
    proof: ByteArray,
    fileName: String,
    claimedAmount: String,
    reference: String?,
    payerName: String?,
    notes: String?,
    clientKey: String,
): Unit = withContext(Dispatchers.IO) {
    val suffix = fileName.substringAfterLast('.', "").takeIf { it.isNotEmpty() }?.let { ".$it" } ?: ".bin"
    val temp = File.createTempFile("payment-proof-", suffix)
    try {
        temp.writeBytes(proof)
        // Named arguments: the generated client puts the required parts first, and this call must not depend on that
        // order. The server answers 201 with `Ok`, which is the whole body this screen needs.
        unwrapPayments<Ok>(
            payments.submitPaymentProofWithHttpInfo(
                paymentId = paymentId,
                claimedAmount = claimedAmount,
                reference = reference,
                payerName = payerName,
                notes = notes,
                clientKey = clientKey,
                proof = temp,
            ),
        )
    } finally {
        temp.delete()
    }
}
