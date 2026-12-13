package eg.edmn.azmn.customer

import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException

/** The three states a network-backed screen can be in. A failure carries the problem code, never a sentence. */
sealed interface Load<out T> {
    data object Loading : Load<Nothing>
    data class Ready<T>(val value: T) : Load<T>
    data class Failed(val code: String) : Load<Nothing>
}

/** Handle a screen keeps to re-run its load after a failure. */
class Retry(val attempt: Int, val again: () -> Unit)

/**
 * Run [block] when [key] changes or the user taps retry. Cancellation is not a failure, and every other exception is
 * mapped to a code so the screen can pick its own string (rule 7: no hand-written copy).
 */
@Composable
fun <T> rememberLoad(
    key: Any?,
    cacheKey: String? = null,
    block: suspend () -> T,
): Pair<State<Load<T>>, Retry> {
    var attempt by remember { mutableIntStateOf(0) }
    val cached = cacheKey?.let { CatalogCache.value<T>(it) }
    val state = produceState<Load<T>>(
        initialValue = cached?.let { Load.Ready(it) } ?: Load.Loading,
        key, attempt,
    ) {
        // FIX-SPEED-01: a return to this screen or a tab switch used to reset to Loading and refetch, so the content
        // disappeared and a spinner flashed. What we already have is drawn at once; a read younger than the cache's
        // fresh window is not fetched at all, and a failed refresh keeps the content on screen.
        val known = cacheKey?.let { CatalogCache.value<T>(it) }
        if (known != null) {
            value = Load.Ready(known)
            if (attempt == 0 && cacheKey != null && CatalogCache.isFresh(cacheKey)) return@produceState
        } else {
            value = Load.Loading
        }
        value = try {
            val fresh = block()
            if (cacheKey != null) (fresh as? Any)?.let { CatalogCache.store(cacheKey, it) }
            Load.Ready(fresh)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            if (known != null) Load.Ready(known) else Load.Failed(refused.code ?: "unknown")
        } catch (_: Exception) {
            if (known != null) Load.Ready(known) else Load.Failed("network")
        }
    }
    return state to Retry(attempt) { attempt += 1 }
}
