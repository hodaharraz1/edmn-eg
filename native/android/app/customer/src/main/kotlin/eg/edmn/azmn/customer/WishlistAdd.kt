package eg.edmn.azmn.customer

import java.util.UUID

/** What the wishlist row's «أضف للسلة» does with one saved product. */
sealed interface WishlistAdd {
    /** Add this variant to the cart directly. */
    data class Add(val variantId: UUID) : WishlistAdd

    /** Open the product page: the buyer picks a variant, or the page says why it cannot be bought. */
    object OpenProduct : WishlistAdd
}

/**
 * CART-WISHLIST-02: the same rule the product card's add follows (`addOrOpenProduct` on iOS, `productAddAction` here).
 * One variant and in stock goes straight to the cart; a product with choices, or one that is sold out, opens its page —
 * adding a sold-out product would only fail at the server, and guessing a variant would put the wrong thing in the cart.
 */
fun wishlistAddTarget(inStock: Boolean, defaultVariantId: UUID?, variantCount: Int): WishlistAdd =
    if (inStock && defaultVariantId != null && variantCount <= 1) {
        WishlistAdd.Add(defaultVariantId)
    } else {
        WishlistAdd.OpenProduct
    }
