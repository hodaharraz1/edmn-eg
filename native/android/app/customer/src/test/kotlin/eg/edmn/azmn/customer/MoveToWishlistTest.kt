package eg.edmn.azmn.customer

import java.util.UUID
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * CART-WISHLIST-02: the move to the wishlist, with fakes standing in for the two writes. The order is the whole point —
 * a remove that runs before the save loses the product when the save is refused — so the fakes record the calls.
 */
class MoveToWishlistTest {

    private val product = UUID.fromString("11111111-1111-4111-8111-111111111111")
    private val variant = UUID.fromString("22222222-2222-4222-8222-222222222222")

    private class Calls {
        val order = mutableListOf<String>()
        var saved = true
        var removed = true
    }

    private fun move(calls: Calls): MoveToWishlist = runBlocking {
        moveToWishlist(
            productId = product,
            variantId = variant,
            save = { calls.order += "save:$it"; calls.saved },
            removeFromCart = { calls.order += "remove:$it"; calls.removed },
        )
    }

    @Test
    fun theWishlistIsSavedBeforeTheCartLineIsRemoved() {
        val calls = Calls()
        assertEquals(MoveToWishlist.Moved, move(calls))
        assertEquals(listOf("save:$product", "remove:$variant"), calls.order)
    }

    @Test
    fun aRefusedSaveLeavesTheLineInTheCart() {
        val calls = Calls().apply { saved = false }
        assertEquals(MoveToWishlist.NotSaved, move(calls))
        assertEquals(listOf("save:$product"), calls.order)
    }

    @Test
    fun aSavedProductTheCartCouldNotDropSaysSo() {
        val calls = Calls().apply { removed = false }
        assertEquals(MoveToWishlist.SavedButStillInCart, move(calls))
        assertEquals(listOf("save:$product", "remove:$variant"), calls.order)
    }
}
