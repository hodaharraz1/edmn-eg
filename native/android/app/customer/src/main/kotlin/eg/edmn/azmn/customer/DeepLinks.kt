package eg.edmn.azmn.customer

import android.net.Uri

/**
 * One mapping from a path to a screen, shared by app links and by push taps: the server sends `link` on every
 * notification that has a destination (the same field the Flutter app reads), and the app-link filters carry the same
 * paths, so both arrive here as a string.
 *
 * An unknown path returns null and the app stays where it is; a wrong guess would open the wrong screen, which is worse
 * than not moving.
 */
object DeepLinks {
    /**
     * The hosts an app link may name. Both spellings, because the server prints the bare domain in some places and the
     * `www` one in others, and a link the app itself generated must open the app (LINK-HOST-01).
     */
    val HOSTS: Set<String> = setOf("edmneg.com", "www.edmneg.com")

    /** The host the app prints in a link it shares (the product share sheet), unchanged from before LINK-HOST-01. */
    const val SHARE_HOST: String = "www.edmneg.com"

    fun routeFor(uri: Uri): Route? = when (uri.scheme?.lowercase()) {
        "https", "http" -> if (uri.host?.lowercase() in HOSTS) routeForPath(uri.path.orEmpty(), uri.fragment) else null
        "edmn" -> routeForPath("/" + listOfNotNull(uri.host).plus(uri.pathSegments).joinToString("/"), uri.fragment)
        else -> null
    }

    /**
     * A notification's `link`: the server sends a full URL on some notices and a bare path on others, and both name the
     * same screen. A tap used to open nothing because only the path form was read (LINK-PUSH-01).
     *
     * Parsed as text rather than through `Uri` so the rule is the same on both platforms and can be tested off-device.
     */
    fun routeForLink(link: String?): Route? {
        val parts = splitLink(link) ?: return null
        return when (parts.scheme) {
            null -> routeForPath(parts.path, parts.fragment)
            "https", "http" -> if (parts.host in HOSTS) routeForPath(parts.path, parts.fragment) else null
            "edmn" -> routeForPath(parts.edmnPath(), parts.fragment)
            else -> null
        }
    }

    /**
     * A link split into its scheme, host, path and fragment; a bare path has no scheme and no host. The fragment is kept
     * apart from the path because `/product/{slug}#qa` used to hand the screen a slug ending in `#qa` (LINK-QA-01).
     */
    data class LinkParts(val scheme: String?, val host: String, val path: String, val fragment: String? = null) {
        /**
         * The path an `edmn://` link names. Its first segment sits where a host would (`edmn://deal-invite/abc`), so it is
         * put back in front of the rest, the same way [routeFor] reads it from a `Uri`.
         */
        fun edmnPath(): String = "/" + listOf(host, path.trim('/')).filter { it.isNotEmpty() }.joinToString("/")
    }

    fun splitLink(link: String?): LinkParts? {
        val trimmed = link?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        // The anchor is split off first, so no path below can end up carrying a `#`.
        val text = trimmed.substringBefore('#')
        val fragment = trimmed.substringAfter('#', "").takeIf { it.isNotEmpty() }
        val marker = text.indexOf("://")
        if (marker <= 0) return LinkParts(null, "", text, fragment)
        val scheme = text.substring(0, marker).lowercase()
        val rest = text.substring(marker + 3)
        val slash = rest.indexOf('/')
        val authority = if (slash < 0) rest else rest.substring(0, slash)
        val path = if (slash < 0) "" else rest.substring(slash)
        return LinkParts(scheme, authority.substringBefore(':').lowercase(), path, fragment)
    }

    /**
     * `/product/{slug}`, `/account/orders/{id}`, `/account/deals`, `/account/returns`, `/account/disputes`,
     * `/account/support`, `/deal/invite/{token}`, `/deals/{id}`, `/store/{slug}`, `/seller/messages/{id}`.
     * `/category/{slug}` is resolved by the shell (see [categorySlugForLink]).
     */
    fun routeForPath(path: String?, fragment: String? = null): Route? {
        val parts = path.orEmpty().trim('/').split('/').filter { it.isNotEmpty() }
        if (parts.isEmpty()) return Route.Home
        return when {
            // LINK-QA-01: `/product/{slug}#qa` is a question notice; it opens the page at its questions section. Any
            // other anchor keeps the plain page.
            parts[0] == "product" && parts.size >= 2 && fragment == "qa" -> Route.ProductQA(parts[1])
            parts[0] == "product" && parts.size >= 2 -> Route.Product(parts[1])
            parts[0] == "store" && parts.size >= 2 -> Route.Store(parts[1])
            // LINK-CATEGORY-01: a slug is all the link carries, and the id behind it is the server's. A blank id opened
            // the whole catalog instead of the category; the shell asks the catalog for the real one.
            parts[0] == "category" && parts.size >= 2 -> null
            // LINK-ACCOUNT-01: the server's account notices (`/account`, four of them) opened nothing.
            parts[0] == "account" && parts.size == 1 -> Route.Account
            parts[0] == "account" && parts.getOrNull(1) == "orders" -> {
                val id = parts.getOrNull(2)
                if (id == null) Route.Feature("orders", "root") else Route.Feature("orders", "detail", mapOf("orderId" to id))
            }
            // The server's deal notices link `/account/deals/{id}` (deals/service.ts): the number is the deal to open.
            parts[0] == "account" && parts.getOrNull(1) == "deals" -> {
                val id = parts.getOrNull(2)
                if (id == null) Route.Feature("deals", "root") else Route.Feature("deals", "detail", mapOf("dealId" to id))
            }
            parts[0] == "account" && parts.getOrNull(1) == "returns" -> {
                val id = parts.getOrNull(2)
                if (id == null) Route.Feature("returns", "root") else Route.Feature("returns", "detail", mapOf("returnId" to id))
            }
            parts[0] == "account" && parts.getOrNull(1) == "disputes" -> {
                val id = parts.getOrNull(2)
                if (id == null) Route.Feature("disputes", "root") else Route.Feature("disputes", "detail", mapOf("disputeId" to id))
            }
            parts[0] == "account" && parts.getOrNull(1) == "wallet" -> Route.Wallet
            // LINK-EARNINGS-01: temporary landing - there is no earnings screen; the payout screen is the closest one.
            parts[0] == "account" && parts.getOrNull(1) == "earnings" -> Route.Feature("wallet", "payout")
            parts[0] == "account" && parts.getOrNull(1) == "support" -> {
                // LINK-ACCOUNT-01: a support notice names the ticket; it opened the list and dropped the id.
                val id = parts.getOrNull(2)
                if (id == null) {
                    Route.Feature("support", "tickets")
                } else {
                    Route.Feature("support", "ticket", mapOf("ticketId" to id))
                }
            }
            // The invitation link the server prints is `/deal/invite/{token}` (`invitationPath`, deals/service.ts). Read
            // as a deal, the token was taken for a deal id and the invite never opened.
            parts[0] == "deal" && parts.getOrNull(1) == "invite" ->
                parts.getOrNull(2)?.let { Route.Feature("deals", "invite", mapOf("token" to it)) }
            parts[0] == "deals" || parts[0] == "deal" -> {
                val id = parts.getOrNull(2) ?: parts.getOrNull(1)
                if (id == null) null else Route.Feature("deals", "detail", mapOf("dealId" to id))
            }
            // The invitation link carries the token the claim call takes, not a deal id (LINK-INVITE-01).
            parts[0] == "deal-invite" && parts.size >= 2 -> Route.Feature("deals", "invite", mapOf("token" to parts[1]))
            parts[0] == "classifieds" -> Route.Feature("classifieds", parts.getOrNull(1) ?: "root", parts.drop(2).let { rest ->
                if (rest.isEmpty()) emptyMap() else mapOf("id" to rest.first())
            })
            parts[0] == "messages" || parts[0] == "chat" -> Route.Feature("messaging", "thread", parts.getOrNull(1)?.let { mapOf("threadId" to it) } ?: emptyMap())
            // LINK-SELLER-01: the nine paths the server prints for the store side (`grep "link: " src/server`).
            parts[0] == "seller" -> {
                val second = parts.getOrNull(1)
                val id = parts.getOrNull(2)
                when {
                    second == null -> Route.Feature("seller", "root")
                    second == "orders" && id != null -> Route.Feature("seller", "order", mapOf("sellerOrderId" to id))
                    second == "orders" -> Route.Feature("seller", "orders")
                    second == "products" && id != null -> Route.Feature("seller", "product", mapOf("productId" to id))
                    second == "products" -> Route.Feature("seller", "products")
                    second == "returns" && id != null -> Route.Feature("seller", "return", mapOf("returnId" to id))
                    second == "returns" -> Route.Feature("seller", "returns")
                    second == "questions" -> Route.Feature("seller", "questions")
                    second == "withdrawals" -> Route.Feature("seller", "payouts")
                    second == "finance" -> Route.Feature("seller", "funds")
                    second == "promotions" -> Route.Feature("seller", "promotions")
                    // STOREMSG-01: the notice the server sends a seller when a buyer writes (`/seller/messages/{id}`,
                    // messaging/service.ts and messaging/live.ts), and the inbox behind it.
                    second == "messages" && id != null -> Route.Feature("seller", "message", mapOf("threadId" to id))
                    second == "messages" -> Route.Feature("seller", "messages")
                    second == "settings" -> Route.Feature("seller", "store")
                    // `reviews` and anything else the store side prints without a screen of its own lands on the centre.
                    else -> Route.Feature("seller", "root")
                }
            }
            // LINK-WALLET-01: a top-up notice. The wallet is a tab; the root is pushed inside the current one, which is the
            // smallest change and the easiest to undo if the owner wants a tab switch instead.
            parts[0] == "wallet" -> Route.Wallet
            parts[0] == "notifications" -> Route.Feature("notifications", "root")
            else -> null
        }
    }

    /** The slug a `/category/{slug}` link names, or null for every other link. */
    fun categorySlugForPath(path: String?): String? {
        val parts = path.orEmpty().trim('/').split('/').filter { it.isNotEmpty() }
        return if (parts.size >= 2 && parts[0] == "category") parts[1] else null
    }

    fun categorySlugFor(uri: Uri): String? = when (uri.scheme?.lowercase()) {
        "https", "http" -> if (uri.host?.lowercase() in HOSTS) categorySlugForPath(uri.path) else null
        "edmn" -> categorySlugForPath("/" + listOfNotNull(uri.host).plus(uri.pathSegments).joinToString("/"))
        else -> null
    }

    fun categorySlugForLink(link: String?): String? {
        val parts = splitLink(link) ?: return null
        return when (parts.scheme) {
            null -> categorySlugForPath(parts.path)
            "https", "http" -> if (parts.host in HOSTS) categorySlugForPath(parts.path) else null
            "edmn" -> categorySlugForPath(parts.edmnPath())
            else -> null
        }
    }
}
