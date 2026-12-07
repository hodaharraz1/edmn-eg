package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.infrastructure.ClientError
import eg.edmn.azmn.core.network.api.infrastructure.ServerError
import eg.edmn.azmn.core.network.api.infrastructure.Success
import eg.edmn.azmn.core.network.api.models.AddCartItemRequest
import eg.edmn.azmn.core.network.api.models.Cart
import eg.edmn.azmn.core.network.api.models.Checkout
import eg.edmn.azmn.core.network.api.models.CreateAddressRequest
import eg.edmn.azmn.core.network.api.models.GetWallet200Response
import eg.edmn.azmn.core.network.api.models.ListAddresses200Response
import eg.edmn.azmn.core.network.api.models.ListOrders200Response
import eg.edmn.azmn.core.network.api.models.ListWalletActivity200Response
import eg.edmn.azmn.core.network.api.models.Order
import eg.edmn.azmn.core.network.api.models.PlaceOrder201Response
import eg.edmn.azmn.core.network.api.models.PlaceOrderRequest
import eg.edmn.azmn.core.network.api.models.SetCartCouponRequest
import eg.edmn.azmn.core.network.api.models.SetCartItemQuantityRequest
import eg.edmn.azmn.core.session.AuthFailure
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Cart, checkout, orders, addresses and wallet. Every one of these needs a session, so a refusal comes back as an
 * `AuthFailure` with the server's code and the screen shows its own sentence.
 *
 * Every write carries a fresh idempotency key: the server treats a retry with the same key as the same logical request,
 * and a new key per user action is what the Flutter client sends.
 */
private fun idempotency(): String = UUID.randomUUID().toString()

suspend fun AzmnApi.cart(governorateId: Int? = null): Cart = withContext(Dispatchers.IO) {
    unwrapCatalog(cart.getCartWithHttpInfo(governorateId))
}

suspend fun AzmnApi.addToCart(variantId: UUID, quantity: Int): Int = withContext(Dispatchers.IO) {
    unwrapCatalog<eg.edmn.azmn.core.network.api.models.AddCartItem200Response>(
        cart.addCartItemWithHttpInfo(
            idempotency(),
            AddCartItemRequest(variantId = variantId, quantity = quantity),
        ),
    ).quantity
}

suspend fun AzmnApi.setCartQuantity(variantId: UUID, quantity: Int): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(cart.setCartItemQuantityWithHttpInfo(variantId, SetCartItemQuantityRequest(quantity)))
    Unit
}

suspend fun AzmnApi.clearCart(): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(cart.clearCartWithHttpInfo(idempotency()))
    Unit
}

suspend fun AzmnApi.setCoupon(code: String, governorateId: Int? = null): Cart = withContext(Dispatchers.IO) {
    unwrapCatalog(cart.setCartCouponWithHttpInfo(SetCartCouponRequest(code = code, governorateId = governorateId)))
}

suspend fun AzmnApi.clearCoupon(governorateId: Int? = null): Cart = withContext(Dispatchers.IO) {
    unwrapCatalog(cart.clearCartCouponWithHttpInfo(idempotency(), governorateId))
}

suspend fun AzmnApi.acknowledgeCartPrices(): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(cart.acknowledgeCartPricesWithHttpInfo())
    Unit
}

suspend fun AzmnApi.checkout(addressId: UUID? = null, governorateId: Int? = null): Checkout = withContext(Dispatchers.IO) {
    unwrapCatalog(checkout.getCheckoutWithHttpInfo(addressId, governorateId))
}

/**
 * Place order. The failure carries the server's own problem code when the body has one, because the retry key turns on
 * that code and not on the status: a 409 is `conflict` (the quote moved, a new key) or `idempotency_in_progress` (the
 * first attempt is still running, the same key), and renewing on the status would place a second order.
 */
suspend fun AzmnApi.placeOrder(request: PlaceOrderRequest): PlaceOrder201Response = withContext(Dispatchers.IO) {
    when (val response = checkout.placeOrderWithHttpInfo(request)) {
        is ClientError<*> -> throw AuthFailure(problemCode(response.body) ?: AzmnApi.codeFor(response.statusCode), response.message)
        is ServerError<*> -> throw AuthFailure("server_error", response.message, transient = true)
        is Success<*> -> response.data as? PlaceOrder201Response ?: throw AuthFailure("invalid_response", "empty body")
        else -> throw AuthFailure("unexpected_response")
    }
}

/**
 * The server's problem code out of the error body (`{"code":"idempotency_in_progress",...}`). The generated client hands
 * the body over as the raw JSON string, so it is read as text and no generated error type is named here.
 */
internal fun problemCode(body: Any?): String? {
    val text = body as? String ?: return null
    return Regex("\"code\"\\s*:\\s*\"([A-Za-z0-9_]+)\"").find(text)?.groupValues?.get(1)
}

suspend fun AzmnApi.orders(page: Int? = null): ListOrders200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(orders.listOrdersWithHttpInfo(page))
}

suspend fun AzmnApi.order(orderId: UUID): Order = withContext(Dispatchers.IO) {
    unwrapCatalog(orders.getOrderWithHttpInfo(orderId))
}

suspend fun AzmnApi.cancelUnpaidOrder(orderId: UUID): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(orders.cancelUnpaidOrderWithHttpInfo(orderId, idempotency()))
    Unit
}

suspend fun AzmnApi.addresses(): ListAddresses200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(addresses.listAddressesWithHttpInfo())
}

suspend fun AzmnApi.createAddress(request: CreateAddressRequest): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(addresses.createAddressWithHttpInfo(idempotency(), request))
    Unit
}

suspend fun AzmnApi.updateAddress(addressId: UUID, request: CreateAddressRequest): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(addresses.updateAddressWithHttpInfo(addressId, request))
    Unit
}

suspend fun AzmnApi.deleteAddress(addressId: UUID): Unit = withContext(Dispatchers.IO) {
    unwrapCatalog<Any>(addresses.deleteAddressWithHttpInfo(addressId, idempotency()))
    Unit
}

suspend fun AzmnApi.wallet(): GetWallet200Response = withContext(Dispatchers.IO) {
    unwrapCatalog(wallet.getWalletWithHttpInfo())
}

suspend fun AzmnApi.walletActivity(page: Int? = null, pageSize: Int? = null, kind: String? = null, q: String? = null): ListWalletActivity200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(
            wallet.listWalletActivityWithHttpInfo(
                kind = kind?.let { eg.edmn.azmn.core.network.api.apis.WalletApi.KindListWalletActivity.valueOf(it) },
                q = q,
                page = page,
                pageSize = pageSize,
            ),
        )
    }

/** The 27 governorates. Public: the address form and the cart both need the id and the name. */
suspend fun AzmnApi.governorates(installationId: String?): eg.edmn.azmn.core.network.api.models.ListGovernorates200Response =
    withContext(Dispatchers.IO) {
        unwrapCatalog(catalog.listGovernoratesWithHttpInfo(installationId))
    }
