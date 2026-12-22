package eg.edmn.azmn.feature.messaging

import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.network.ConversationFilter
import eg.edmn.azmn.core.network.conversation
import eg.edmn.azmn.core.network.listConversations
import eg.edmn.azmn.core.network.listStoreConversations
import eg.edmn.azmn.core.network.markConversationSeen
import eg.edmn.azmn.core.network.markStoreConversationSeen
import eg.edmn.azmn.core.network.messageAttachment
import eg.edmn.azmn.core.network.sendMessage
import eg.edmn.azmn.core.network.sendStoreMessage
import eg.edmn.azmn.core.network.storeConversation
import eg.edmn.azmn.core.network.storeUnreadMessages
import eg.edmn.azmn.core.network.unreadMessages
import java.io.File
import java.time.OffsetDateTime
import java.util.UUID

/**
 * The same inbox, seen from one of its two sides. A conversation is bound to a store order, a protected deal or a
 * listing, and both people in it read the same thread through different routes: the buyer under `/conversations`, the
 * store under `/seller/conversations`. The screens do not care which side they are drawing, so everything that differs
 * between the two lives in [MessagingCalls] and the side only decides the tabs.
 */
enum class MessagingSide {
    Buyer,
    Store,
    ;

    /** The store inbox shows three tabs, the buyer inbox five; the server accepts all five on both routes. */
    val tabs: List<InboxTab>
        get() = when (this) {
            Buyer -> InboxTab.entries
            Store -> InboxTab.entries.filter { it != InboxTab.Deals && it != InboxTab.Listings }
        }
}

/**
 * One row of the inbox, in the module's own words. The screen reads this, never a generated model: the two sides answer
 * with different generated types over the same fields, and the generated client is not in the tree until the build runs.
 */
data class ConversationRow(
    val id: UUID,
    val title: String,
    val otherParty: String,
    val preview: String,
    val lastMessageAt: OffsetDateTime?,
    val unread: Int,
)

/** One attachment of a message: the private file the app downloads, and what it is. */
data class AttachmentRow(val fileId: UUID, val mimeType: String)

/** One message in a thread, as a bubble draws it. [mine] is the server's answer, not a guess from the side. */
data class MessageRow(
    val id: UUID,
    val body: String,
    val mine: Boolean,
    val hidden: Boolean,
    val createdAt: OffsetDateTime?,
    val attachments: List<AttachmentRow>,
)

/** One conversation with its messages. [canWrite] and [readOnlyReason] come from the server; the screen obeys them. */
data class ThreadView(
    val id: UUID,
    val title: String,
    val otherParty: String,
    val canWrite: Boolean,
    val readOnlyReason: String?,
    val messages: List<MessageRow>,
)

/**
 * What a messaging screen needs from the server. Two implementations: the buyer's calls and the store's. Keeping the
 * shape here means the buyer screens keep calling exactly what they called before, and the store screens get the same
 * behaviour over the store routes.
 */
interface MessagingCalls {
    suspend fun list(filter: ConversationFilter): List<ConversationRow>
    suspend fun conversation(id: UUID): ThreadView
    suspend fun send(id: UUID, clientKey: String, body: String)
    suspend fun markSeen(id: UUID, upToMessageId: UUID?)
    suspend fun unread(): Int
    suspend fun attachment(fileId: UUID): File
}

/** The buyer's inbox: `GET /api/v1/conversations`, unchanged. */
class BuyerMessagingCalls(private val api: AzmnApi) : MessagingCalls {
    override suspend fun list(filter: ConversationFilter): List<ConversationRow> =
        api.listConversations(filter).items.map {
            ConversationRow(
                id = it.id,
                title = it.title,
                otherParty = it.otherParty,
                preview = it.preview,
                lastMessageAt = it.lastMessageAt,
                unread = it.unread,
            )
        }

    override suspend fun conversation(id: UUID): ThreadView {
        val body = api.conversation(id)
        return ThreadView(
            id = body.id,
            title = body.title,
            otherParty = body.otherParty,
            canWrite = body.canWrite,
            readOnlyReason = body.readOnlyReason,
            messages = body.messages.map {
                MessageRow(
                    id = it.id,
                    body = it.body,
                    mine = it.mine,
                    hidden = it.hidden,
                    createdAt = it.createdAt,
                    attachments = it.attachments.map { file -> AttachmentRow(file.fileId, file.mimeType) },
                )
            },
        )
    }

    override suspend fun send(id: UUID, clientKey: String, body: String) {
        api.sendMessage(id, clientKey, body)
    }

    override suspend fun markSeen(id: UUID, upToMessageId: UUID?) {
        api.markConversationSeen(id, upToMessageId)
    }

    override suspend fun unread(): Int = api.unreadMessages().unread

    override suspend fun attachment(fileId: UUID): File = api.messageAttachment(fileId)
}

/** The store's inbox: `GET /api/v1/seller/conversations`, same fields, seller actor. */
class StoreMessagingCalls(private val api: AzmnApi) : MessagingCalls {
    override suspend fun list(filter: ConversationFilter): List<ConversationRow> =
        api.listStoreConversations(filter).items.map {
            ConversationRow(
                id = it.id,
                title = it.title,
                otherParty = it.otherParty,
                preview = it.preview,
                lastMessageAt = it.lastMessageAt,
                unread = it.unread,
            )
        }

    override suspend fun conversation(id: UUID): ThreadView {
        val body = api.storeConversation(id)
        return ThreadView(
            id = body.id,
            title = body.title,
            otherParty = body.otherParty,
            canWrite = body.canWrite,
            readOnlyReason = body.readOnlyReason,
            messages = body.messages.map {
                MessageRow(
                    id = it.id,
                    body = it.body,
                    mine = it.mine,
                    hidden = it.hidden,
                    createdAt = it.createdAt,
                    attachments = it.attachments.map { file -> AttachmentRow(file.fileId, file.mimeType) },
                )
            },
        )
    }

    override suspend fun send(id: UUID, clientKey: String, body: String) {
        api.sendStoreMessage(id, clientKey, body)
    }

    override suspend fun markSeen(id: UUID, upToMessageId: UUID?) {
        api.markStoreConversationSeen(id, upToMessageId)
    }

    override suspend fun unread(): Int = api.storeUnreadMessages().unread

    override suspend fun attachment(fileId: UUID): File = api.messageAttachment(fileId)
}
