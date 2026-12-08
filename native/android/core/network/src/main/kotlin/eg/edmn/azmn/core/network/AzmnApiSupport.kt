package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.apis.QAApi
import eg.edmn.azmn.core.network.api.apis.SafetyApi
import eg.edmn.azmn.core.network.api.apis.SupportApi
import eg.edmn.azmn.core.network.api.models.CreateReport200Response
import eg.edmn.azmn.core.network.api.models.CreateReportRequest
import eg.edmn.azmn.core.network.api.models.GetSupportTicket200Response
import eg.edmn.azmn.core.network.api.models.ListReportReasons200Response
import eg.edmn.azmn.core.network.api.models.ListSupportTickets200Response
import eg.edmn.azmn.core.network.api.models.MyQuestionsPage
import eg.edmn.azmn.core.network.api.models.OpenSupportTicket200Response
import eg.edmn.azmn.core.network.api.models.RateSupportTicketRequest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.UUID

/**
 * Support, reports and the questions this account asked.
 *
 * A support ticket is a conversation with people: the app opens it, replies to it and rates it, and every state it can
 * move to is in the server's `allowedActions`. The attachment on a reply is a file and the picker is not in this
 * package, so replies are text; a text reply is a complete reply.
 */
private fun supportIntent(): String = UUID.randomUUID().toString()

suspend fun AzmnApi.supportTickets(): ListSupportTickets200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(support.listSupportTicketsWithHttpInfo())
}

suspend fun AzmnApi.supportTicket(ticketId: UUID): GetSupportTicket200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(support.getSupportTicketWithHttpInfo(ticketId))
}

suspend fun AzmnApi.openSupportTicket(
    type: SupportApi.TypeOpenSupportTicket,
    subject: String,
    body: String,
    relatedType: String? = null,
    relatedId: UUID? = null,
    idempotencyKey: String,
): OpenSupportTicket200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(
        support.openSupportTicketWithHttpInfo(idempotencyKey, type, subject, body, relatedType, relatedId, null),
    )
}

suspend fun AzmnApi.replySupportTicket(
    ticketId: UUID,
    body: String,
    idempotencyKey: String,
): OpenSupportTicket200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(support.replySupportTicketWithHttpInfo(ticketId, idempotencyKey, body, null))
}

suspend fun AzmnApi.rateSupportTicket(
    ticketId: UUID,
    rating: Int,
    comment: String? = null,
): OpenSupportTicket200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(
        support.rateSupportTicketWithHttpInfo(ticketId, supportIntent(), RateSupportTicketRequest(rating, comment)),
    )
}

// MARK: reports

suspend fun AzmnApi.reportReasons(): ListReportReasons200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(safety.listReportReasonsWithHttpInfo(null))
}

/** A report names its target: a product, a store or a person. The caller supplies the id or the store slug. */
suspend fun AzmnApi.createReport(request: CreateReportRequest): CreateReport200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(safety.createReportWithHttpInfo(supportIntent(), request))
}

// MARK: the questions this account asked

suspend fun AzmnApi.myQuestions(page: Int? = null): MyQuestionsPage = withContext(Dispatchers.IO) {
    unwrapCatalog(qa.listMyQuestionsWithHttpInfo(page))
}
