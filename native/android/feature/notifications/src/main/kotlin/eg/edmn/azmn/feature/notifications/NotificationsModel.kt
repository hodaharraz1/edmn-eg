package eg.edmn.azmn.feature.notifications

/**
 * Where a notification opens. The server sends a typed target (a kind and, for most kinds, an id); the app never follows a
 * raw link, so this file is the one place that turns a kind into a destination. The app maps a destination to its own route,
 * which is why this module never names a route.
 */
sealed interface NotificationDestination {
    val id: String

    data class Order(override val id: String) : NotificationDestination
    data class Payment(override val id: String) : NotificationDestination
    data class Deal(override val id: String) : NotificationDestination
    data class Return(override val id: String) : NotificationDestination
    data class StoreReturn(override val id: String) : NotificationDestination
    data class Dispute(override val id: String) : NotificationDestination
    data class Ticket(override val id: String) : NotificationDestination
    data class Conversation(override val id: String) : NotificationDestination
    data class StoreConversation(override val id: String) : NotificationDestination
    data class StoreOrder(override val id: String) : NotificationDestination
    data class StoreProduct(override val id: String) : NotificationDestination

    /** The kinds with no id: they open a list or a page, not one thing. */
    data object Wallet : NotificationDestination {
        override val id: String get() = ""
    }

    data object Identity : NotificationDestination {
        override val id: String get() = ""
    }

    data object ReceivingAccounts : NotificationDestination {
        override val id: String get() = ""
    }

    data object Orders : NotificationDestination {
        override val id: String get() = ""
    }

    data object Deals : NotificationDestination {
        override val id: String get() = ""
    }

    data object Store : NotificationDestination {
        override val id: String get() = ""
    }
}

/**
 * The kind table, exactly the one the Flutter app uses: a kind that needs an id opens nothing when the id is missing, and a
 * kind this app does not know opens nothing at all. Opening the wrong screen is worse than opening none.
 */
object NotificationRouting {
    fun destination(kind: String?, id: String?): NotificationDestination? = when (kind) {
        "ORDER" -> id?.let(NotificationDestination::Order)
        "PAYMENT" -> id?.let(NotificationDestination::Payment)
        "DEAL" -> id?.let(NotificationDestination::Deal)
        "RETURN" -> id?.let(NotificationDestination::Return)
        "STORE_RETURN" -> id?.let(NotificationDestination::StoreReturn)
        "DISPUTE" -> id?.let(NotificationDestination::Dispute)
        "TICKET" -> id?.let(NotificationDestination::Ticket)
        "CONVERSATION" -> id?.let(NotificationDestination::Conversation)
        "STORE_CONVERSATION" -> id?.let(NotificationDestination::StoreConversation)
        "STORE_ORDER" -> id?.let(NotificationDestination::StoreOrder)
        "STORE_PRODUCT" -> id?.let(NotificationDestination::StoreProduct)
        "WALLET" -> NotificationDestination.Wallet
        "IDENTITY" -> NotificationDestination.Identity
        "RECEIVING_ACCOUNTS" -> NotificationDestination.ReceivingAccounts
        "ORDERS" -> NotificationDestination.Orders
        "DEALS" -> NotificationDestination.Deals
        "STORE" -> NotificationDestination.Store
        else -> null
    }
}

/** What the push surface can say. A build with no push credentials is [PushState.Unavailable], never an error. */
enum class PushState { Unavailable, Denied, Registered, Failed }

/** The centre's filter. The server takes one flag, so the screen has one switch, not a list of tabs. */
enum class NotificationFilter { All, Unread }
