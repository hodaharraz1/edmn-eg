package eg.edmn.azmn.customer

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.network.addWishlistItem
import eg.edmn.azmn.core.network.removeWishlistItem
import eg.edmn.azmn.core.network.wishlist
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import java.util.UUID

/**
 * The saved products the whole app shares, the same shape as `CartState`: the server is the only source of truth, so
 * every write replaces the set with the server's answer instead of patching a local copy, and a heart never claims a
 * save the server refused.
 *
 * A failure is a code, never a sentence: the screen picks its own string.
 */
class WishlistState(private val api: AzmnApi) {
    var ids: Set<String> by mutableStateOf(emptySet())
        private set
    var error: String? by mutableStateOf(null)
        private set

    // One key per product, kept per target: a retry of one save never rides under another product's key.
    private val intents = mutableMapOf<UUID, MoneyIntent>()
    // A second tap while the first is in flight is ignored, as the Flutter notifier does.
    private val inFlight = mutableSetOf<UUID>()

    fun isSaved(productId: UUID): Boolean = ids.contains(productId.toString())

    /** Read when a session appears: signed out there is no list, and an empty set is the right answer. */
    suspend fun refresh() {
        error = null
        try {
            ids = api.wishlist().items.map { it.id.toString() }.toSet()
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            error = refused.code ?: "network"
        } catch (_: Exception) {
            error = "network"
        }
    }

    /**
     * Adds without toggling, for the cart's «نقل للمفضلة»: a product that is already saved must stay saved, and the
     * server's PUT is idempotent, so this can never remove anything. True when the product is saved now.
     */
    suspend fun add(productId: UUID): Boolean {
        if (isSaved(productId)) return true
        if (!inFlight.add(productId)) return false
        error = null
        val intent = intents.getOrPut(productId) { MoneyIntent() }
        return try {
            val answer = api.addWishlistItem(productId, intent.key)
            ids = answer.items.map { it.id.toString() }.toSet()
            intent.onSuccess()
            intents.remove(productId)
            true
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            intent.onFailure(refused.code)
            error = refused.code ?: "network"
            false
        } catch (_: Exception) {
            error = "network"
            false
        } finally {
            inFlight.remove(productId)
        }
    }

    /** The new state, or null when the write failed. The set always comes from the server's answer. */
    suspend fun toggle(productId: UUID): Boolean? {
        if (!inFlight.add(productId)) return null
        error = null
        val intent = intents.getOrPut(productId) { MoneyIntent() }
        val wasSaved = isSaved(productId)
        return try {
            val answer = if (wasSaved) {
                api.removeWishlistItem(productId, intent.key)
            } else {
                api.addWishlistItem(productId, intent.key)
            }
            ids = answer.items.map { it.id.toString() }.toSet()
            intent.onSuccess()
            intents.remove(productId)
            !wasSaved
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            intent.onFailure(refused.code)
            error = refused.code ?: "network"
            null
        } catch (_: Exception) {
            error = "network"
            null
        } finally {
            inFlight.remove(productId)
        }
    }

    fun reset() {
        ids = emptySet()
        error = null
        intents.clear()
        inFlight.clear()
    }
}
