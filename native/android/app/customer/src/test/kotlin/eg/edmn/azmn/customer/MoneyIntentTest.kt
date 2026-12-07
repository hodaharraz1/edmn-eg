package eg.edmn.azmn.customer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test

/**
 * The key a money write carries. A fresh key on a retry is a second payout, so the rule below is the whole safety of the
 * retry path and nothing else can catch it at compile time.
 */
class MoneyIntentTest {
    private fun freshIntent(): MoneyIntent {
        var n = 0
        return MoneyIntent { "k${++n}" }
    }

    @Test
    fun `a retry after a network failure reuses the key`() {
        val intent = freshIntent()
        val first = intent.key
        intent.onFailure(null)
        assertEquals(first, intent.key)
        intent.onFailure("network")
        assertEquals(first, intent.key)
    }

    @Test
    fun `an attempt still running on the server keeps the key`() {
        val intent = freshIntent()
        val first = intent.key
        intent.onFailure("idempotency_in_progress")
        assertEquals(first, intent.key)
    }

    @Test
    fun `a dead intent renews the key`() {
        val intent = freshIntent()
        val first = intent.key
        intent.onFailure("conflict")
        assertNotEquals(first, intent.key)
        val second = intent.key
        intent.onFailure("invalid_state")
        assertNotEquals(second, intent.key)
    }

    @Test
    fun `a finished action renews the key so the next one is a new intent`() {
        val intent = freshIntent()
        val first = intent.key
        intent.onSuccess()
        assertNotEquals(first, intent.key)
    }

    @Test
    fun `every other code keeps the key`() {
        val intent = freshIntent()
        val first = intent.key
        for (code in listOf("validation_failed", "insufficient_balance", "insufficient_stock", "forbidden", "http_409")) {
            intent.onFailure(code)
            assertEquals(code, first, intent.key)
        }
    }
}
