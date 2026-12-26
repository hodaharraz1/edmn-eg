package eg.edmn.azmn.admin

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Flutter parity: `monitorSpecs` in `monitoring_screens.dart` is the menu. The ids are the gateway's loader keys and the
 * detail kinds, so a typo here is a screen that opens empty - these tests pin the table.
 */
class MonitorSpecsTest {
    @Test
    fun `the table carries every queue the console has`() {
        assertEquals(
            listOf(
                "coupons", "flash-deals", "sellers", "identity", "orders", "deals", "disputes",
                "closures", "audit", "returns", "cod", "customers", "support", "alerts",
            ),
            monitorSpecs.map { it.id },
        )
    }

    @Test
    fun `every spec has at least one tab and a first tab that is a server value`() {
        for (spec in monitorSpecs) {
            assertTrue(spec.id, spec.tabs.isNotEmpty())
            assertTrue(spec.id, spec.tabs.first().key.isNotBlank())
        }
    }

    @Test
    fun `an entry opens for its permission or the second one it accepts`() {
        val closures = monitorSpec("closures")
        assertNotNull(closures)
        assertTrue(closures!!.allowedFor(listOf("customers.view")))
        assertTrue(closures.allowedFor(listOf("customers.manage")))
        assertFalse(closures.allowedFor(listOf("orders.view")))
    }

    @Test
    fun `the audit log's actor tabs keep the server's own words`() {
        val audit = monitorSpec("audit")
        assertNotNull(audit)
        val literals = audit!!.tabs.mapNotNull { it.literal }
        assertEquals(listOf("ADMIN", "SELLER", "CUSTOMER", "SYSTEM"), literals)
    }

    @Test
    fun `the screens that are read-only rows have no detail`() {
        for (id in listOf("flash-deals", "closures", "audit", "cod", "alerts")) {
            assertFalse(id, monitorSpec(id)!!.hasDetail)
        }
        assertTrue(monitorSpec("orders")!!.hasDetail)
    }

    @Test
    fun `an unknown id is not a screen`() {
        assertNull(monitorSpec("nope"))
    }
}
