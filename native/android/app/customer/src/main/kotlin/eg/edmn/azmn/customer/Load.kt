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
fun <T> rememberLoad(key: Any?, block: suspend () -> T): Pair<State<Load<T>>, Retry> {
    var attempt by remember { mutableIntStateOf(0) }
    val state = produceState<Load<T>>(Load.Loading, key, attempt) {
        value = Load.Loading
        value = try {
            Load.Ready(block())
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            Load.Failed(refused.code ?: "network")
        } catch (_: Exception) {
            Load.Failed("network")
        }
    }
    return state to Retry(attempt) { attempt += 1 }
}
