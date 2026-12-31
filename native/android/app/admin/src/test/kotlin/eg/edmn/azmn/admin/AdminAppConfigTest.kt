package eg.edmn.azmn.admin

import eg.edmn.azmn.core.session.SessionManager
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Flutter parity: the customer app's `AppShell` blocks a build the server no longer supports from the same payload
 * (apps/customer_mobile/lib/src/features/bootstrap/app_shell.dart), and the admin app adds the maintenance switch.
 */
class AdminAppConfigTest {
    private val body = """
        {"minSupportedVersion":{"customer":"1.4.0","admin":"1.2.0"},"defaultLocale":"ar","locales":["ar","en"],
         "currency":"EGP","realMoneyEnabled":false,"maintenanceMode":false,"deliveryOtp":{"inApp":true,"sms":true}}
    """.trimIndent()

    @Test
    fun readsTheAdminMinimumAndTheSwitch() {
        val config = AdminAppConfigParser.parse(body)!!
        assertEquals("1.2.0", config.minAdminVersion)
        assertFalse(config.maintenanceMode)
    }

    @Test
    fun aBodyWithoutTheAdminHalfNamesNoMinimum() {
        val config = AdminAppConfigParser.parse(
            """{"minSupportedVersion":{"customer":"1.4.0"},"maintenanceMode":true}""",
        )!!
        assertEquals("", config.minAdminVersion)
        assertTrue(config.maintenanceMode)
    }

    @Test
    fun aBodyThatIsNotAnAppConfigIsNoConfig() {
        assertNull(AdminAppConfigParser.parse("<html>503 Service Unavailable</html>"))
        assertNull(AdminAppConfigParser.parse(""))
    }

    @Test
    fun versionComparisonFollowsTheFlutterRules() {
        assertTrue(isVersionSupported("1.2.0", "1.0.0"))
        assertFalse(isVersionSupported("1.2.0+7", "1.10.0"))
        assertTrue(isVersionSupported("1.0.0", "1.0.0"))
        assertTrue(isVersionSupported("1.0", "1.0.0"))
        assertTrue(isVersionSupported("2", "1.9.9"))
        assertFalse(isVersionSupported("", "1.0.0"))
    }

    @Test
    fun aMissingConfigBlocksNothing() {
        assertEquals(AdminBlock.None, adminBlock(null, "1.0.0"))
        assertEquals(AdminBlock.None, adminBlock(AdminAppConfig("", false), "1.0.0"))
    }

    @Test
    fun anOldBuildIsSentToTheUpdateScreen() {
        assertEquals(AdminBlock.UpdateRequired, adminBlock(AdminAppConfig("1.2.0", false), "1.1.9"))
        assertEquals(AdminBlock.None, adminBlock(AdminAppConfig("1.2.0", false), "1.2.0"))
    }

    @Test
    fun maintenanceOutranksAnOldBuild() {
        assertEquals(AdminBlock.Maintenance, adminBlock(AdminAppConfig("1.2.0", true), "1.1.9"))
    }

    @Test
    fun theModelReadsTheConfigAndKeepsTheLastGoodAnswer() = runTest {
        val source = FakeConfigSource(AdminAppConfig("9.0.0", false))
        val auth = FakeAuthFlow()
        val sessions = SessionManager(FakeSessionStore(), auth, clock = { 0 })
        val gateway = FakeGateway(AdminProfile("user-1", "Mona Admin", "mona@edmn.local", listOf("orders.view")))
        val model = AdminModel(sessions, gateway, auth, "1.0.0", source)

        assertEquals(AdminBlock.None, model.block)
        model.loadAppConfig()
        assertEquals(AdminBlock.UpdateRequired, model.block)

        source.next = null
        model.loadAppConfig()
        assertEquals(AdminBlock.UpdateRequired, model.block)
    }
}

/** The config call, scripted: the next answer, or null for a failed read. */
private class FakeConfigSource(var next: AdminAppConfig?) : AdminConfigSource {
    override suspend fun load(): AdminAppConfig? = next
}
