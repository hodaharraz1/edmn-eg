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
 */
object ShellHooks {
    /** The route waiting to be opened, or null. The shell clears it once it has navigated. */
    var pending: Route? by mutableStateOf(null)
        private set

    /** A push tap: the server's `link` field, or a path built from the payload. */
    fun openLink(link: String?) {
        DeepLinks.routeForPath(link)?.let { pending = it }
    }

    /** An app link (an intent with a `data` uri). */
    fun openUri(uri: android.net.Uri?) {
        if (uri == null) return
        DeepLinks.routeFor(uri)?.let { pending = it }
    }

    /** A route the owning package built itself, when it knows more than the path does. */
    fun open(route: Route) {
        pending = route
    }

    fun consume(): Route? = pending.also { pending = null }
}
