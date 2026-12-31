package eg.edmn.azmn.customer

import java.util.UUID

/** What happened when a cart line was asked to move to the wishlist. */
sealed interface MoveToWishlist {
    /** Saved to the wishlist and gone from the cart. */
    object Moved : MoveToWishlist

    /** The wishlist refused: the line is untouched in the cart. */
    object NotSaved : MoveToWishlist

    /** Saved, but the cart refused to drop the line: it is in both places, and the screen says so. */
    object SavedButStillInCart : MoveToWishlist
}

/**
 * CART-WISHLIST-02, as a rule a test can drive: **save first, remove second**.
 *
 * The buyer asked to keep the product, so the line leaves the cart only once the wishlist has it. If the save fails the
 * cart is untouched — a removed line with a failed save would lose the product entirely. The two calls are passed in, so
 * the order is observable without a network.
 */
suspend fun moveToWishlist(
    productId: UUID,
    variantId: UUID,
    save: suspend (UUID) -> Boolean,
    removeFromCart: suspend (UUID) -> Boolean,
): MoveToWishlist {
    if (!save(productId)) return MoveToWishlist.NotSaved
    return if (removeFromCart(variantId)) MoveToWishlist.Moved else MoveToWishlist.SavedButStillInCart
}
