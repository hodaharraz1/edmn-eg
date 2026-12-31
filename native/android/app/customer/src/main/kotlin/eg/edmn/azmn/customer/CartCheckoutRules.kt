package eg.edmn.azmn.customer

import eg.edmn.azmn.core.network.api.models.CheckoutPaymentMethodsInner
import eg.edmn.azmn.core.network.api.models.PlaceOrderRequest
import java.util.UUID

/**
 * The cart's stepper. The API has no delete, so a line of one steps down to zero and the server removes it (the Flutter
 * client sends zero for the same reason). Pure on purpose: this is the one rule in the stepper a test can hold.
 */
object CartQuantity {
    fun minus(current: Int): Int = if (current > 1) current - 1 else 0

    fun plus(current: Int): Int = current + 1
}

/** What the checkout screen asks before it lets the buyer place the order. */
object CheckoutRules {
    /**
     * Whether two Egyptian mobile numbers are the same line. The server stores a phone in international form
     * (+201012345678) while the buyer types the local one (01012345678), so a plain string comparison never matched:
     * the address created at confirmation was never found again and the order was refused with "choose a delivery
     * location" (Android purchase tour). The national number (the last ten digits) is compared instead.
     */
    fun samePhone(a: String?, b: String?): Boolean {
        fun national(phone: String?): String? =
            phone?.filter { it.isDigit() }?.takeIf { it.length >= 10 }?.takeLast(10)
        val left = national(a) ?: return false
        return left == national(b)
    }

    fun canPlaceOrder(addressId: UUID?, method: CheckoutPaymentMethodsInner.Code?): Boolean =
        addressId != null && method != null

    /** A form that just created an address hands it over; otherwise the buyer keeps their choice, then the server's. */
    fun addressToSelect(current: UUID?, handedOver: UUID?, serverSelected: UUID?): UUID? =
        current ?: handedOver ?: serverSelected

    /** A chosen method survives a reload; the server's first method is only the fallback when nothing was chosen. */
    fun methodToSelect(
        current: CheckoutPaymentMethodsInner.Code?,
        available: List<CheckoutPaymentMethodsInner.Code>,
    ): CheckoutPaymentMethodsInner.Code? = current ?: available.firstOrNull()

    /** Real money is off on this environment, so the checkout says so before the buyer pays, as Flutter does. */
    fun showsTestMoneyNotice(realMoneyEnabled: Boolean): Boolean = !realMoneyEnabled

    /** Cash on delivery carries a collection fee the buyer pays the courier, so it is drawn as its own line. */
    fun showsCodFee(method: CheckoutPaymentMethodsInner.Code?, codFeePiastres: Int): Boolean =
        method == CheckoutPaymentMethodsInner.Code.COD && codFeePiastres > 0
}

/**
 * The money the buyer approves, and the one key that covers the attempt.
 *
 * The total is the server's own: the cart's grand total plus the cash-on-delivery collection fee when that is the chosen
 * method, which is the number the checkout screen prints. Nothing here adds money the server did not quote.
 *
 * The key belongs to the intent, not to the tap. A retry after a lost response has to reuse it, or the server cannot tell
 * the second attempt from a second order. It is renewed only when the server says the quote moved, because that attempt
 * placed nothing and the next one is a new intent; a network failure keeps it, so the retry replays the same attempt.
 */
class CheckoutIntent(key: String = UUID.randomUUID().toString()) {
    var key: String = key
        private set

    fun renew() {
        key = UUID.randomUUID().toString()
    }

    /**
     * Only a moved quote renews the key, exactly as Flutter does: the server's own `conflict` and `invalid_state`.
     * Every other code keeps it, and so does a network failure. The status is not enough to decide: one 409 carries
     * both `conflict` and `idempotency_in_progress`, and renewing on the second one lets a still-running first attempt
     * become a second order.
     */
    fun onFailure(code: String?) {
        if (code == "conflict" || code == "invalid_state") renew()
    }

    fun request(
        addressId: UUID,
        method: CheckoutPaymentMethodsInner.Code,
        totalPiastres: Int,
        pricingVersionId: UUID?,
        couponCode: String?,
    ): PlaceOrderRequest = PlaceOrderRequest(
        addressId = addressId,
        paymentMethod = PlaceOrderRequest.PaymentMethod.valueOf(method.name),
        checkoutKey = key,
        expectedTotalPiastres = totalPiastres,
        expectedPricingVersionId = pricingVersionId,
        couponCode = couponCode,
    )

    companion object {
        fun totalPiastres(
            grandTotalPiastres: Int,
            codFeePiastres: Int,
            method: CheckoutPaymentMethodsInner.Code?,
        ): Int = grandTotalPiastres + if (method == CheckoutPaymentMethodsInner.Code.COD) codFeePiastres else 0
    }
}
