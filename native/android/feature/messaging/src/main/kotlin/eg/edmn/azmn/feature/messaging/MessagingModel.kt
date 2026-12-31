package eg.edmn.azmn.feature.messaging

import eg.edmn.azmn.core.network.ConversationFilter
import eg.edmn.azmn.core.strings.R
import java.util.UUID

/**
 * The inbox tabs, in the order the Flutter inbox shows them. The label is a string resource id: no copy in this file.
 * The buyer shows all five; the store shows three, and [MessagingSide.tabs] is the one place that decides which.
 */
enum class InboxTab(val filter: ConversationFilter, val labelRes: Int) {
    All(ConversationFilter.All, R.string.messages),
    Unread(ConversationFilter.Unread, R.string.unread),
    Orders(ConversationFilter.Orders, R.string.orders_to_handle),
    Deals(ConversationFilter.Deals, R.string.deals_active),
    Listings(ConversationFilter.Listings, R.string.classifieds),
}

/**
 * The retry key of one send. The server deduplicates on it, so the same key must survive every retry of the same message
 * and a new key must follow a success; otherwise a retry posts a duplicate or a new message replays the old one.
 *
 * This is the whole Flutter rule, kept out of the composable so a test can drive it: [key] is what the send uses,
 * [succeeded] rotates it, and a failure leaves it alone.
 */
class Outbox {
    private var current: String = UUID.randomUUID().toString()

    val key: String get() = current

    /** The send landed: the next message is a new message. */
    fun succeeded() {
        current = UUID.randomUUID().toString()
    }

    /** A failed send keeps its key, so the retry is the same logical message and cannot post twice. */
    fun failed() = Unit
}

/**
 * When a conversation may move its seen cursor. Flutter marks a thread read only for the newest message actually inside
 * the viewport, only while the thread is the route the user is on and the app is in the foreground. Anything else and a
 * thread that is merely open in the back stack would clear a badge for messages nobody saw.
 */
object SeenCursor {
    fun next(
        routeActive: Boolean,
        foreground: Boolean,
        newestVisible: UUID?,
        alreadyMarked: UUID?,
    ): UUID? {
        if (!routeActive || !foreground) return null
        val target = newestVisible ?: return null
        if (target == alreadyMarked) return null
        return target
    }
}

/** The three states a send can be in, as the bubble draws them. */
enum class SendState { Sending, Sent, Failed }

/** Why a conversation is read only. The server sends a code; the screen picks the sentence. */
fun readOnlyTextRes(reason: String?): Int = when (reason) {
    "blocked" -> R.string.blocked_list_title
    "closed" -> R.string.deals_closed
    else -> R.string.conversation_read_only
}
