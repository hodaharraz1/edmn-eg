package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.apis.FilesApi
import eg.edmn.azmn.core.network.api.apis.MessagingApi
import eg.edmn.azmn.core.network.api.infrastructure.ApiResponse
import eg.edmn.azmn.core.network.api.infrastructure.ClientError
import eg.edmn.azmn.core.network.api.infrastructure.ServerError
import eg.edmn.azmn.core.network.api.infrastructure.Success
import eg.edmn.azmn.core.network.api.models.GetConversation200Response
import eg.edmn.azmn.core.network.api.models.GetStoreConversation200Response
import eg.edmn.azmn.core.network.api.models.GetStoreUnreadMessages200Response
import eg.edmn.azmn.core.network.api.models.ListStoreConversations200Response
import eg.edmn.azmn.core.network.api.models.ReportMessageRequest
import eg.edmn.azmn.core.network.api.models.ReportStoreMessage200Response
import eg.edmn.azmn.core.network.api.models.SendStoreMessage200Response
import eg.edmn.azmn.core.network.api.models.ListConversations200Response
import eg.edmn.azmn.core.network.api.models.MarkConversationSeen200Response
import eg.edmn.azmn.core.network.api.models.MarkConversationSeenRequest
import eg.edmn.azmn.core.network.api.models.MessageClassifiedAdvertiser200Response
import eg.edmn.azmn.core.network.api.models.SendMessage200Response
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.util.Collections
import java.util.UUID
import java.util.WeakHashMap

/**
 * Messaging: the inbox, one conversation, sending, and the seen cursor. The chat is a conversation with a context (an
 * order, a deal, a listing), so nothing here decides who may write: [GetConversation200Response.canWrite] and
 * [GetConversation200Response.readOnlyReason] come from the server and the screen obeys them.
 *
 * The generated client is built once per [AzmnApi] and kept in a weak map, the same way the classifieds client is, so the
 * OkHttp client, its timeouts, its pinning and its bearer interceptor stay the ones [AzmnApi.create] installed.
 */
private val messagingApis: MutableMap<AzmnApi, MessagingApi> =
    Collections.synchronizedMap(WeakHashMap<AzmnApi, MessagingApi>())

private fun AzmnApi.messagingApi(): MessagingApi = synchronized(messagingApis) {
    messagingApis.getOrPut(this) { MessagingApi(basePath = baseUrl, client = http) }
}

private val fileApis: MutableMap<AzmnApi, FilesApi> =
    Collections.synchronizedMap(WeakHashMap<AzmnApi, FilesApi>())

private fun AzmnApi.filesApi(): FilesApi = synchronized(fileApis) {
    fileApis.getOrPut(this) { FilesApi(basePath = baseUrl, client = http) }
}

private fun <T> unwrapMessaging(response: ApiResponse<*>): T = when (response) {
    is ClientError<*> -> throw AuthFailure(AzmnApi.codeFor(response.statusCode), response.message)
    is ServerError<*> -> throw AuthFailure("server_error", response.message, transient = true)
    is Success<*> -> response.data as? T ?: throw AuthFailure("invalid_response", "empty body")
    else -> throw AuthFailure("unexpected_response")
}

/** The inbox tabs the server knows. "all" is the whole list; the others narrow it. */
enum class ConversationFilter(val wire: String) {
    All("all"),
    Unread("unread"),
    Orders("orders"),
    Deals("deals"),
    Listings("listings"),
    ;

    internal fun api(): MessagingApi.FilterListConversations = when (this) {
        All -> MessagingApi.FilterListConversations.all
        Unread -> MessagingApi.FilterListConversations.unread
        Orders -> MessagingApi.FilterListConversations.orders
        Deals -> MessagingApi.FilterListConversations.deals
        Listings -> MessagingApi.FilterListConversations.listings
    }
}

suspend fun AzmnApi.listConversations(
    filter: ConversationFilter = ConversationFilter.All,
    query: String? = null,
): ListConversations200Response = withContext(Dispatchers.IO) {
    unwrapMessaging(messagingApi().listConversationsWithHttpInfo(filter = filter.api(), q = query?.trim()?.takeIf { it.isNotEmpty() }))
}

/**
 * One conversation with its messages. Reading never marks anything seen: the screen sends [markConversationSeen] with the
 * newest message it actually showed, so a thread that is opened and left at the bottom does not clear the badge for
 * messages the user never saw.
 */
suspend fun AzmnApi.conversation(conversationId: UUID): GetConversation200Response = withContext(Dispatchers.IO) {
    unwrapMessaging(messagingApi().getConversationWithHttpInfo(conversationId))
}

/**
 * Send one message. [clientKey] is the retry key: the same key sent twice returns the first message instead of posting a
 * second, so the caller keeps it across retries and only makes a new one after a success.
 */
suspend fun AzmnApi.sendMessage(
    conversationId: UUID,
    clientKey: String,
    body: String,
    attachments: List<File> = emptyList(),
): SendMessage200Response = withContext(Dispatchers.IO) {
    unwrapMessaging(
        messagingApi().sendMessageWithHttpInfo(
            conversationId = conversationId,
            clientKey = clientKey,
            body = body,
            attachments = attachments.takeIf { it.isNotEmpty() },
        ),
    )
}

/** Move the seen cursor to [upToMessageId], or to the newest message when it is null. Returns the unread count left. */
suspend fun AzmnApi.markConversationSeen(
    conversationId: UUID,
    upToMessageId: UUID? = null,
): MarkConversationSeen200Response = withContext(Dispatchers.IO) {
    unwrapMessaging(
        messagingApi().markConversationSeenWithHttpInfo(
            conversationId = conversationId,
            markConversationSeenRequest = MarkConversationSeenRequest(upToMessageId = upToMessageId),
        ),
    )
}

/** The badge count for the whole app, across every conversation. */
suspend fun AzmnApi.unreadMessages(): MarkConversationSeen200Response = withContext(Dispatchers.IO) {
    unwrapMessaging(messagingApi().getUnreadMessagesWithHttpInfo())
}

/**
 * The bytes of one private file the signed-in user may read (`GET /files/{fileId}`). The generated client streams it to
 * a temporary file, so the caller reads it, hands the bytes on and deletes the file: nothing is left in the cache. A chat
 * attachment and an order receipt both arrive this way.
 */
suspend fun AzmnApi.fileBytes(fileId: UUID): File = withContext(Dispatchers.IO) {
    unwrapMessaging(filesApi().getFileWithHttpInfo(fileId))
}

/** The bytes of one attachment: the same files route, under the name the inbox calls it by. */
suspend fun AzmnApi.messageAttachment(fileId: UUID): File = fileBytes(fileId)

/**
 * Opens the conversation behind one of the buyer's orders and hands back its id. The server reuses the conversation it
 * already has for that order, so pressing the button twice does not open two.
 */
suspend fun AzmnApi.openOrderConversation(sellerOrderId: UUID): String = withContext(Dispatchers.IO) {
    val body = unwrapMessaging<MessageClassifiedAdvertiser200Response>(
        messagingApi().openOrderConversationWithHttpInfo(sellerOrderId),
    )
    body.conversationId.toString()
}

/** The same conversation from the store's side: the buyer of one order this store is fulfilling. */
suspend fun AzmnApi.openStoreOrderConversation(sellerOrderId: UUID): String = withContext(Dispatchers.IO) {
    val body = unwrapMessaging<MessageClassifiedAdvertiser200Response>(
        messagingApi().openStoreOrderConversationWithHttpInfo(sellerOrderId),
    )
    body.conversationId.toString()
}

/* ───────── The store side (PKG-STOREMSG-01) ───────── */

/**
 * The same inbox seen from the store: the seller answers the buyers who wrote to them.
 *
 * The six calls are the buyer ones under the server's store paths, and they share the same generated `MessagingApi`
 * (the operations carry the `Messaging` tag), so nothing new is built here. The filter is the server's own five values;
 * the store screen shows three of them, which is a screen decision, not a client restriction.
 */
suspend fun AzmnApi.listStoreConversations(
    filter: ConversationFilter = ConversationFilter.All,
    query: String? = null,
): ListStoreConversations200Response = withContext(Dispatchers.IO) {
    unwrapMessaging(
        messagingApi().listStoreConversationsWithHttpInfo(
            filter = storeFilterOf(filter),
            q = query?.trim()?.takeIf { it.isNotEmpty() },
        ),
    )
}

/** One store conversation with its messages. Reading marks nothing seen: the screen moves the cursor explicitly. */
suspend fun AzmnApi.storeConversation(conversationId: UUID): GetStoreConversation200Response = withContext(Dispatchers.IO) {
    unwrapMessaging(messagingApi().getStoreConversationWithHttpInfo(conversationId))
}

/** Send one message as the store. [clientKey] is the retry key, exactly as on the buyer side. */
suspend fun AzmnApi.sendStoreMessage(
    conversationId: UUID,
    clientKey: String,
    body: String,
    attachments: List<File> = emptyList(),
): SendStoreMessage200Response = withContext(Dispatchers.IO) {
    unwrapMessaging(
        messagingApi().sendStoreMessageWithHttpInfo(
            conversationId = conversationId,
            clientKey = clientKey,
            body = body,
            attachments = attachments.takeIf { it.isNotEmpty() },
        ),
    )
}

/** Move the store's seen cursor to [upToMessageId], or to the newest message when it is null. */
suspend fun AzmnApi.markStoreConversationSeen(
    conversationId: UUID,
    upToMessageId: UUID? = null,
): MarkStoreConversationSeen200Response = withContext(Dispatchers.IO) {
    unwrapMessaging(
        messagingApi().markStoreConversationSeenWithHttpInfo(
            conversationId = conversationId,
            markConversationSeenRequest = MarkConversationSeenRequest(upToMessageId = upToMessageId),
        ),
    )
}

/** The store's unread count, for the row's badge. */
suspend fun AzmnApi.storeUnreadMessages(): GetStoreUnreadMessages200Response = withContext(Dispatchers.IO) {
    unwrapMessaging(messagingApi().getStoreUnreadMessagesWithHttpInfo())
}

/** Report one message in a store conversation: a record for Operations, with one of the server's four reasons. */
suspend fun AzmnApi.reportStoreMessage(
    messageId: UUID,
    reason: String,
    note: String?,
): ReportStoreMessage200Response = withContext(Dispatchers.IO) {
    unwrapMessaging(
        messagingApi().reportStoreMessageWithHttpInfo(
            messageId = messageId,
            reportMessageRequest = ReportMessageRequest(reason = reason, note = note?.trim()?.takeIf { it.isNotEmpty() }),
        ),
    )
}

/** The buyer's filter values, as the store listing names them. */
internal fun storeFilterOf(filter: ConversationFilter): MessagingApi.FilterListStoreConversations = when (filter) {
    ConversationFilter.All -> MessagingApi.FilterListStoreConversations.all
    ConversationFilter.Unread -> MessagingApi.FilterListStoreConversations.unread
    ConversationFilter.Orders -> MessagingApi.FilterListStoreConversations.orders
    ConversationFilter.Deals -> MessagingApi.FilterListStoreConversations.deals
    ConversationFilter.Listings -> MessagingApi.FilterListStoreConversations.listings
}
