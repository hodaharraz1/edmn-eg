package eg.edmn.azmn.customer

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/**
 * The two places the outside world reaches the shell: a tapped notification and an app link.
 *
 * Neither push nor links are in this package (NATIVE-06 owns them), so both enter here as a plain route request and the
 * shell consumes it on the next frame. The owning package calls [openLink] from its push service and from the activity's
 * intent, and needs nothing else from the shell.
 *
 * A category link is the one case the shell cannot answer on its own: it carries a slug, and the id behind the slug is
 * the server's, so it waits as [pendingCategory] until the shell has asked the catalog for the real category
 * (LINK-CATEGORY-01).
 */
object ShellHooks {
    /** The route waiting to be opened, or null. The shell clears it once it has navigated. */
    var pending: Route? by mutableStateOf(null)
        private set

    /** The slug of a `/category/{slug}` link, waiting for the shell to resolve it. */
    var pendingCategory: String? by mutableStateOf(null)
        private set

    /** A push tap: the server's `link` field, a full URL or a bare path. */
    fun openLink(link: String?) {
        DeepLinks.categorySlugForLink(link)?.let {
            pendingCategory = it
            return
        }
        DeepLinks.routeForLink(link)?.let { pending = it }
    }

    /** An app link (an intent with a `data` uri). */
    fun openUri(uri: android.net.Uri?) {
        if (uri == null) return
        DeepLinks.categorySlugFor(uri)?.let {
            pendingCategory = it
            return
        }
        DeepLinks.routeFor(uri)?.let { pending = it }
    }

    /** A route the owning package built itself, when it knows more than the path does. */
    fun open(route: Route) {
        pending = route
    }

    fun consume(): Route? = pending.also { pending = null }

    fun consumeCategory(): String? = pendingCategory.also { pendingCategory = null }
}
