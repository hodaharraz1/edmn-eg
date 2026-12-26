package eg.edmn.azmn.customer

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.network.acknowledgeCartPrices
import eg.edmn.azmn.core.network.addToCart
import eg.edmn.azmn.core.network.api.models.Cart
import eg.edmn.azmn.core.network.cart
import eg.edmn.azmn.core.network.clearCart
import eg.edmn.azmn.core.network.clearCoupon
import eg.edmn.azmn.core.network.setCartQuantity
import eg.edmn.azmn.core.network.setCoupon
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import java.util.UUID

/**
 * The cart the whole app shares: the product page adds to it, the cart tab draws it, checkout reads it. The server is the
 * only source of truth (prices, stock, shipping), so every write replaces the cart with the server's answer instead of
 * patching a local copy.
 *
 * A failure is a code, never a sentence: the screen picks its own string.
 */
class CartState(private val api: AzmnApi) {
    var cart: Cart? by mutableStateOf(null)
        private set
    var loading: Boolean by mutableStateOf(false)
        private set
    var error: String? by mutableStateOf(null)
        private set

    // One key per action: a retry after a lost response has to carry the same key, or the server sees a second write.
    private val addIntents = mutableMapOf<UUID, MoneyIntent>()
    private val couponIntent = MoneyIntent()
    private val clearIntent = MoneyIntent()

    suspend fun refresh(governorateId: Int? = null) {
        loading = true
        error = null
        try {
            cart = api.cart(governorateId)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            error = refused.code ?: "network"
        } catch (_: Exception) {
            error = "network"
        } finally {
            loading = false
        }
    }

    suspend fun add(variantId: UUID, quantity: Int = 1): Boolean {
        val intent = addIntents.getOrPut(variantId) { MoneyIntent() }
        return write(intent) {
            api.addToCart(variantId, quantity, intent.key)
            cart = api.cart()
            true
        }
    }

    /** Zero removes the line: the API has no delete, and the Flutter client sends zero for the same reason. */
    suspend fun setQuantity(variantId: UUID, quantity: Int): Boolean = write {
        api.setCartQuantity(variantId, quantity)
        cart = api.cart()
        true
    }

    suspend fun remove(variantId: UUID): Boolean = setQuantity(variantId, 0)

    suspend fun applyCoupon(code: String): Boolean = write {
        cart = api.setCoupon(code)
        true
    }

    suspend fun removeCoupon(): Boolean = write(couponIntent) {
        cart = api.clearCoupon(idempotencyKey = couponIntent.key)
        true
    }

    /** The whole cart in one request: every line and the coupon, then the server's empty cart replaces ours. */
    suspend fun clear(): Boolean = write(clearIntent) {
        api.clearCart(clearIntent.key)
        cart = api.cart()
        true
    }

    /** After a price change the server refuses to price the cart until the buyer says they saw it. */
    suspend fun acknowledgePrices(): Boolean = write {
        api.acknowledgeCartPrices()
        cart = api.cart()
        true
    }

    fun reset() {
        cart = null
        error = null
    }

    private suspend fun write(intent: MoneyIntent? = null, block: suspend () -> Boolean): Boolean {
        error = null
        return try {
            val done = block()
            intent?.onSuccess()
            done
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            intent?.onFailure(refused.code)
            error = refused.code ?: "network"
            false
        } catch (_: Exception) {
            intent?.onFailure("network")
            error = "network"
            false
        }
    }
}
