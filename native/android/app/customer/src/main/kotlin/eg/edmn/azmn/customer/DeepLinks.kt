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
    const val HOST: String = "www.edmneg.com"

    fun routeFor(uri: Uri): Route? = when (uri.scheme) {
        "https", "http" -> if (uri.host == HOST) routeForPath(uri.path.orEmpty()) else null
        "edmn" -> routeForPath("/" + listOfNotNull(uri.host).plus(uri.pathSegments).joinToString("/"))
        else -> null
    }

    /** `/product/{slug}`, `/account/orders/{id}`, `/deal/invite/{id}`, `/deals/{id}`, `/store/{slug}`, `/category/{slug}`. */
    fun routeForPath(path: String?): Route? {
        val parts = path.orEmpty().trim('/').split('/').filter { it.isNotEmpty() }
        if (parts.isEmpty()) return Route.Home
        return when {
            parts[0] == "product" && parts.size >= 2 -> Route.Product(parts[1])
            parts[0] == "store" && parts.size >= 2 -> Route.Store(parts[1])
            parts[0] == "category" && parts.size >= 2 -> Route.Category(id = "", slug = parts[1], name = parts[1])
            parts[0] == "account" && parts.getOrNull(1) == "orders" -> {
                val id = parts.getOrNull(2)
                if (id == null) Route.Feature("orders", "root") else Route.Feature("orders", "detail", mapOf("orderId" to id))
            }
            parts[0] == "deals" || parts[0] == "deal" -> {
                val id = parts.getOrNull(2) ?: parts.getOrNull(1)
                if (id == null) null else Route.Feature("deals", "detail", mapOf("dealId" to id))
            }
            parts[0] == "deal-invite" && parts.size >= 2 -> Route.Feature("deals", "invite", mapOf("dealId" to parts[1]))
            parts[0] == "classifieds" -> Route.Feature("classifieds", parts.getOrNull(1) ?: "root", parts.drop(2).let { rest ->
                if (rest.isEmpty()) emptyMap() else mapOf("id" to rest.first())
            })
            parts[0] == "messages" || parts[0] == "chat" -> Route.Feature("messaging", "thread", parts.getOrNull(1)?.let { mapOf("threadId" to it) } ?: emptyMap())
            parts[0] == "notifications" -> Route.Feature("notifications", "root")
            else -> null
        }
    }
}
