package eg.edmn.azmn.customer

import java.util.UUID
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * CART-WISHLIST-02: the wishlist row's «أضف للسلة». The decision is a pure function so a JVM test can drive it: a wrong
 * branch adds the wrong variant or adds a sold-out product that the server then refuses.
 */
class WishlistAddTest {

    private val variant = UUID.fromString("11111111-1111-4111-8111-111111111111")

    @Test
    fun oneVariantInStockIsAddedStraightToTheCart() {
        assertEquals(WishlistAdd.Add(variant), wishlistAddTarget(inStock = true, defaultVariantId = variant, variantCount = 1))
    }

    @Test
    fun aProductWithChoicesOpensItsPage() {
        assertEquals(WishlistAdd.OpenProduct, wishlistAddTarget(inStock = true, defaultVariantId = variant, variantCount = 3))
    }

    @Test
    fun aSoldOutProductOpensItsPage() {
        assertEquals(WishlistAdd.OpenProduct, wishlistAddTarget(inStock = false, defaultVariantId = variant, variantCount = 1))
    }

    @Test
    fun aProductWithNoVariantOpensItsPage() {
        assertEquals(WishlistAdd.OpenProduct, wishlistAddTarget(inStock = true, defaultVariantId = null, variantCount = 1))
    }

    @Test
    fun theAddedVariantIsTheDefaultOne() {
        val add = wishlistAddTarget(inStock = true, defaultVariantId = variant, variantCount = 1)
        assertTrue(add is WishlistAdd.Add)
        assertEquals(variant, (add as WishlistAdd.Add).variantId)
    }
}
