package eg.edmn.azmn.customer

import eg.edmn.azmn.core.network.api.models.CheckoutPaymentMethodsInner
import eg.edmn.azmn.core.network.api.models.PlaceOrderRequest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.UUID

/**
 * The rules the cart and the checkout screens used to keep inside their Composables: the stepper that has to reach zero to
 * delete a line, the money the buyer is asked to approve (cash-on-delivery fee included), the one key that covers an
 * attempt, and what makes the order button live. A wrong branch here is a wrong charge or a second order, and nothing at
 * compile time catches it.
 */
class CartCheckoutRulesTest {
    @Test
    fun `the stored international phone is the same line as the local one the buyer typed`() {
        assertTrue(CheckoutRules.samePhone("+201012345678", "01012345678"))
        assertTrue(CheckoutRules.samePhone("201012345678", " 01012345678 "))
        assertTrue(CheckoutRules.samePhone("01012345678", "01012345678"))
        assertFalse(CheckoutRules.samePhone("+201012345678", "01112345678"))
        assertFalse(CheckoutRules.samePhone(null, "01012345678"))
        assertFalse(CheckoutRules.samePhone("", ""))
    }

    private val instapay = CheckoutPaymentMethodsInner.Code.INSTAPAY
    private val cod = CheckoutPaymentMethodsInner.Code.COD

    @Test
    fun `a line of one steps down to zero so the server removes it`() {
        assertEquals(2, CartQuantity.minus(3))
        assertEquals(0, CartQuantity.minus(1))
        assertEquals(0, CartQuantity.minus(0))
    }

    @Test
    fun `plus always adds one`() {
        assertEquals(2, CartQuantity.plus(1))
        assertEquals(1, CartQuantity.plus(0))
    }

    @Test
    fun `the cash on delivery fee is in the total only when cash on delivery is chosen`() {
        assertEquals(250500, CheckoutIntent.totalPiastres(245500, 5000, cod))
        assertEquals(245500, CheckoutIntent.totalPiastres(245500, 5000, instapay))
        assertEquals(245500, CheckoutIntent.totalPiastres(245500, 5000, null))
        assertEquals(245500, CheckoutIntent.totalPiastres(245500, 0, cod))
    }

    @Test
    fun `the fee is drawn as its own line only for cash on delivery and only when it is not zero`() {
        assertTrue(CheckoutRules.showsCodFee(cod, 5000))
        assertFalse(CheckoutRules.showsCodFee(cod, 0))
        assertFalse(CheckoutRules.showsCodFee(instapay, 5000))
        assertFalse(CheckoutRules.showsCodFee(null, 5000))
    }

    @Test
    fun `a retry carries the same checkout key`() {
        val intent = CheckoutIntent("key-1")
        val address = UUID.randomUUID()
        val first = intent.request(address, cod, 250500, null, null)
        val retry = intent.request(address, cod, 250500, null, null)
        assertEquals("key-1", first.checkoutKey)
        assertEquals(first.checkoutKey, retry.checkoutKey)
    }

    @Test
    fun `only a moved quote renews the key`() {
        val intent = CheckoutIntent("key-1")
        intent.onFailure("network")
        assertEquals("key-1", intent.key)
        intent.onFailure(null)
        assertEquals("key-1", intent.key)
        intent.onFailure("rate_limited")
        assertEquals("key-1", intent.key)
        intent.onFailure("conflict")
        assertNotEquals("key-1", intent.key)
        val afterConflict = intent.key
        intent.onFailure("invalid_state")
        assertNotEquals(afterConflict, intent.key)
    }

    @Test
    fun `an order still running on the server keeps the key`() {
        val intent = CheckoutIntent("key-1")
        // 409 idempotency_in_progress: the first attempt may still place the order, so a new key would place a second one.
        intent.onFailure("idempotency_in_progress")
        assertEquals("key-1", intent.key)
    }

    @Test
    fun `a validation failure keeps the key`() {
        val intent = CheckoutIntent("key-1")
        // 422 validation_failed: nothing was placed, and the Flutter client keeps the key here too.
        intent.onFailure("validation_failed")
        assertEquals("key-1", intent.key)
    }

    @Test
    fun `the test-money notice follows the server flag`() {
        assertTrue(CheckoutRules.showsTestMoneyNotice(false))
        assertFalse(CheckoutRules.showsTestMoneyNotice(true))
    }

    @Test
    fun `two intents never share a key`() {
        assertNotEquals(CheckoutIntent().key, CheckoutIntent().key)
    }

    @Test
    fun `the request carries the number the screen printed, the pricing version and the coupon`() {
        val address = UUID.randomUUID()
        val version = UUID.randomUUID()
        val request = CheckoutIntent("key-1").request(address, cod, 250500, version, "EID10")
        assertEquals(address, request.addressId)
        assertEquals(PlaceOrderRequest.PaymentMethod.COD, request.paymentMethod)
        assertEquals(250500, request.expectedTotalPiastres ?: -1)
        assertEquals(version, request.expectedPricingVersionId)
        assertEquals("EID10", request.couponCode)
    }

    @Test
    fun `an order with no coupon or quote version sends neither`() {
        val request = CheckoutIntent("key-1").request(UUID.randomUUID(), instapay, 245500, null, null)
        assertNull(request.expectedPricingVersionId)
        assertNull(request.couponCode)
        assertEquals(PlaceOrderRequest.PaymentMethod.INSTAPAY, request.paymentMethod)
    }

    @Test
    fun `nothing is placed without an address and a method`() {
        assertFalse(CheckoutRules.canPlaceOrder(null, instapay))
        assertFalse(CheckoutRules.canPlaceOrder(UUID.randomUUID(), null))
        assertFalse(CheckoutRules.canPlaceOrder(null, null))
        assertTrue(CheckoutRules.canPlaceOrder(UUID.randomUUID(), instapay))
    }

    @Test
    fun `the address the form just created is selected when nothing else is`() {
        val chosen = UUID.randomUUID()
        val handed = UUID.randomUUID()
        val fromServer = UUID.randomUUID()
        assertEquals(chosen, CheckoutRules.addressToSelect(chosen, handed, fromServer))
        assertEquals(handed, CheckoutRules.addressToSelect(null, handed, fromServer))
        assertEquals(fromServer, CheckoutRules.addressToSelect(null, null, fromServer))
        assertNull(CheckoutRules.addressToSelect(null, null, null))
    }

    @Test
    fun `a chosen method survives a reload and the server's first is only the fallback`() {
        val methods = listOf(instapay, cod)
        assertEquals(cod, CheckoutRules.methodToSelect(cod, methods))
        assertEquals(instapay, CheckoutRules.methodToSelect(null, methods))
        assertNull(CheckoutRules.methodToSelect(null, emptyList()))
    }
}
