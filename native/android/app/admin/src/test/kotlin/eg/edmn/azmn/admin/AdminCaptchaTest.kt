package eg.edmn.azmn.admin

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** SEC-194: the challenge's rules, and the one field the shared failure type gained for it. */
class AdminCaptchaTest {

    @Test
    fun challengePageIsResolvedOnTheApiOrigin() {
        assertEquals(
            "https://api.edmn.example/captcha/mobile",
            AdminCaptcha.pageUrl("https://api.edmn.example"),
        )
        // A base with a path must not push the page under that path: Flutter resolves an absolute path.
        assertEquals(
            "https://api.edmn.example/captcha/mobile",
            AdminCaptcha.pageUrl("https://api.edmn.example/api/v1"),
        )
        assertEquals(
            "https://api.edmn.example/captcha/mobile",
            AdminCaptcha.pageUrl("https://api.edmn.example/api/v1?x=1#y"),
        )
        assertNull(AdminCaptcha.pageUrl("not a url"))
        assertNull(AdminCaptcha.pageUrl(""))
    }

    @Test
    fun mainFrameNavigationStaysOnThePageOrigin() {
        val page = "https://api.edmn.example/captcha/mobile"
        assertTrue(AdminCaptcha.navigationAllowed(page, "https://api.edmn.example/captcha/done"))
        assertTrue(AdminCaptcha.navigationAllowed(page, "https://api.edmn.example:443/other"))
        assertFalse(AdminCaptcha.navigationAllowed(page, "https://evil.example/captcha/mobile"))
        assertFalse(AdminCaptcha.navigationAllowed(page, "http://api.edmn.example/captcha/mobile"))
        assertFalse(AdminCaptcha.navigationAllowed(page, "https://api.edmn.example:8443/captcha/mobile"))
        assertFalse(AdminCaptcha.navigationAllowed(page, "about:blank"))
        // The provider's own frames load inside the page and are not the app's business.
        assertTrue(AdminCaptcha.navigationAllowed(page, "https://provider.example/widget", isMainFrame = false))
    }

    @Test
    fun onlyAPlausibleMessageBecomesAToken() {
        assertEquals("abc123", AdminCaptcha.token("  abc123  "))
        assertNull(AdminCaptcha.token(""))
        assertNull(AdminCaptcha.token("   "))
        assertNull(AdminCaptcha.token(null))
        assertNull(AdminCaptcha.token("a".repeat(AdminCaptcha.MAX_TOKEN_LENGTH + 1)))
        assertEquals(AdminCaptcha.MAX_TOKEN_LENGTH, AdminCaptcha.token("a".repeat(AdminCaptcha.MAX_TOKEN_LENGTH))?.length)
    }

    @Test
    fun challengeIsOfferedOnce() {
        val attempt = AdminCaptchaAttempt()
        assertFalse(attempt.alreadyUsed)
        assertTrue(attempt.begin())
        assertTrue(attempt.alreadyUsed)
        assertFalse(attempt.begin())
    }

    @Test
    fun captchaRefusalIsReadFromTheFieldErrors() {
        assertTrue(AdminFailure("validation_failed", fieldErrors = mapOf("captcha" to listOf("required"))).captchaRequired)
        // The same code without the field is an ordinary validation failure.
        assertFalse(AdminFailure("validation_failed").captchaRequired)
        assertFalse(AdminFailure("validation_failed", fieldErrors = mapOf("password" to listOf("too_short"))).captchaRequired)
        assertFalse(AdminFailure("rate_limited", fieldErrors = mapOf("captcha" to listOf("required"))).captchaRequired)
        // Every existing call site still builds a failure with no field errors at all.
        assertTrue(AdminFailure("forbidden").fieldErrors.isEmpty())
    }
}
