package eg.edmn.azmn.admin

import eg.edmn.azmn.core.session.SessionManager
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Flutter parity: `admin_app_test.dart` walks the same path - the login answer asks for a code, the code opens the app,
 * and a refusal from the server sends the user back to the gate instead of leaving a half-signed-in screen.
 */
class AdminModelTest {
    private val store = FakeSessionStore()

    private fun model(
        enrolled: Boolean = true,
        permissions: List<String> = listOf("orders.view"),
        codeAccepted: Boolean = true,
    ): Triple<AdminModel, FakeGateway, FakeAuthFlow> {
        val gateway = FakeGateway(AdminProfile("user-1", "Mona Admin", "mona@edmn.local", permissions))
        val auth = FakeAuthFlow(lastMfaEnrolled = enrolled, codeAccepted = codeAccepted)
        val sessions = SessionManager(store, auth, clock = { 0 })
        return Triple(AdminModel(sessions, gateway, auth, "1.0.0"), gateway, auth)
    }

    @Test
    fun `signing in asks for the code before any screen loads`() = runTest {
        val (model, gateway, auth) = model()

        model.signIn("mona@edmn.local", "pw")

        assertEquals(AdminPhase.needsMfa, model.phase)
        assertEquals(1, auth.signIns)
        assertNull(model.profile)
        assertTrue(gateway.calls.isEmpty())
    }

    @Test
    fun `a verified code loads the profile and opens the app`() = runTest {
        val (model, gateway, auth) = model()

        model.signIn("mona@edmn.local", "pw")
        model.verify("123456")

        assertEquals(AdminPhase.ready, model.phase)
        assertEquals("Mona Admin", model.profile?.fullName)
        assertEquals(1, auth.verifications)
        assertEquals(listOf("me"), gateway.calls)
    }

    @Test
    fun `an account with no authenticator is shown the enrolment secret once`() = runTest {
        val (model, _, auth) = model(enrolled = false)

        model.signIn("mona@edmn.local", "pw")

        assertEquals(AdminPhase.needsMfa, model.phase)
        assertEquals("JBSWY3DPEHPK3PXP", model.totpSecret)
        assertEquals(1, auth.enrollments)
    }

    @Test
    fun `a wrong code stays on the gate with the server's sentence`() = runTest {
        val (model, _, _) = model(codeAccepted = false)

        model.signIn("mona@edmn.local", "pw")
        model.verify("000000")

        assertEquals(AdminPhase.needsMfa, model.phase)
        assertEquals("validation", model.failure?.code)
    }

    @Test
    fun `mfa_required from a screen sends the user back to the gate`() = runTest {
        val (model, _, _) = model()
        model.signIn("mona@edmn.local", "pw")
        model.verify("123456")

        model.onRefusal(AdminFailure("mfa_required"))

        assertEquals(AdminPhase.needsMfa, model.phase)
        assertEquals("mfa_required", model.failure?.code)
    }

    @Test
    fun `unauthenticated ends the session and goes home`() = runTest {
        val (model, _, _) = model()
        model.signIn("mona@edmn.local", "pw")
        model.verify("123456")
        model.push(AdminRoute.Dashboard)

        model.onRefusal(AdminFailure("unauthenticated"))

        assertEquals(AdminPhase.signedOut, model.phase)
        assertEquals(AdminRoute.Home, model.route)
        assertNull(model.profile)
        assertFalse(model.pop())
    }

    @Test
    fun `only a profile that may manage customers can revoke their sessions`() = runTest {
        val (allowed, _, _) = model(permissions = listOf("customers.manage"))
        allowed.signIn("mona@edmn.local", "pw")
        allowed.verify("123456")

        val (denied, _, _) = model(permissions = listOf("orders.view"))
        denied.signIn("mona@edmn.local", "pw")
        denied.verify("123456")

        assertTrue(allowed.canRevokeOtherAccounts())
        assertFalse(denied.canRevokeOtherAccounts())
    }

    @Test
    fun `back walks the stack the model keeps`() = runTest {
        val (model, _, _) = model()
        model.signIn("mona@edmn.local", "pw")
        model.verify("123456")

        model.push(AdminRoute.Monitor("orders"))
        model.push(AdminRoute.Detail(kind = "orders", id = "row-1"))

        assertEquals(AdminRoute.Detail(kind = "orders", id = "row-1"), model.route)
        assertTrue(model.pop())
        assertEquals(AdminRoute.Monitor("orders"), model.route)
        assertTrue(model.pop())
        assertEquals(AdminRoute.Home, model.route)
        assertFalse(model.pop())
    }

    @Test
    fun `the session list and the classifieds queue are reachable and go back home`() = runTest {
        val (model, _, _) = model()
        model.signIn("mona@edmn.local", "pw")
        model.verify("123456")

        model.push(AdminRoute.Sessions)
        assertEquals(AdminRoute.Sessions, model.route)
        model.push(AdminRoute.Classifieds)
        assertEquals(AdminRoute.Classifieds, model.route)
        assertTrue(model.pop())
        assertTrue(model.pop())
        assertEquals(AdminRoute.Home, model.route)
    }

    @Test
    fun `signing out clears the session and the screen`() = runTest {
        val (model, _, _) = model()
        model.signIn("mona@edmn.local", "pw")
        model.verify("123456")

        model.signOut()

        assertEquals(AdminPhase.signedOut, model.phase)
        assertNull(model.profile)
        assertNull(store.read())
    }

    @Test
    fun `the legal screen opens from the gate and closes back to it`() {
        val (model, gateway, _) = model()

        assertFalse(model.legalVisible)
        model.openLegal()
        assertTrue(model.legalVisible)
        // Still signed out: the terms are public, so opening them is not a way into the app.
        assertEquals(AdminPhase.signedOut, model.phase)
        assertTrue(gateway.calls.isEmpty())

        model.closeLegal()
        assertFalse(model.legalVisible)
    }
}
