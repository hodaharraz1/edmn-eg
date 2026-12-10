package eg.edmn.azmn.admin

import java.net.URI

/**
 * SEC-194 on the admin app, the rules without the web view: the page to open, which navigations are allowed, which
 * messages count as a token, and the one-retry rule.
 *
 * The Flutter twin is `packages/edmn_design/lib/src/captcha_challenge.dart` (`captchaPageUrl`, `captchaNavigationAllowed`,
 * `captchaTokenFromMessage`), the iOS twin is `AdminCaptcha` in AzmnAdminKit, and the retry is the `captchaToken == null`
 * branch in the admin sign-in screen. Everything here is plain JVM code so it is unit-tested without a device; the WebView
 * that feeds it lives in the screen.
 */
object AdminCaptcha {
    /** The page the server serves the provider's widget from. Same origin as the API, which holds the public site key. */
    const val PAGE_PATH = "/captcha/mobile"

    /** The JavaScript interface name the page hands the token back on. One name on both platforms. */
    const val HANDLER = "EdmnCaptcha"

    /** The server rejects a longer answer, and so does the app, so a nonsense message is never sent as a token. */
    const val MAX_TOKEN_LENGTH = 4096

    /**
     * `<apiBase>/captcha/mobile`, resolved on the API origin the way Flutter resolves it (`Uri.resolve('/captcha/mobile')`):
     * an absolute path, so a base that ends in `/api/v1` does not produce `/api/v1/captcha/mobile`.
     */
    fun pageUrl(apiBase: String): String? = runCatching {
        val base = URI(apiBase)
        if (base.host.isNullOrBlank()) null
        else URI(base.scheme, base.userInfo, base.host, base.port, PAGE_PATH, null, null).toString()
    }.getOrNull()

    /**
     * Main-frame navigation stays on the page's own origin. The provider's own frames load inside the page, so a subframe
     * is always allowed; the web view never browses anywhere else.
     */
    fun navigationAllowed(page: String, target: String, isMainFrame: Boolean = true): Boolean {
        if (!isMainFrame) return true
        val from = runCatching { URI(page) }.getOrNull() ?: return false
        val to = runCatching { URI(target) }.getOrNull() ?: return false
        if (to.scheme.isNullOrBlank() || to.host.isNullOrBlank()) return false
        return from.scheme.equals(to.scheme, ignoreCase = true) &&
            from.host.equals(to.host, ignoreCase = true) &&
            effectivePort(from) == effectivePort(to)
    }

    /** A token from the page, or null when it is empty or implausibly long. Trimmed, like Flutter trims it. */
    fun token(message: String?): String? {
        val trimmed = message?.trim().orEmpty()
        return if (trimmed.isEmpty() || trimmed.length > MAX_TOKEN_LENGTH) null else trimmed
    }

    private fun effectivePort(uri: URI): Int {
        if (uri.port != -1) return uri.port
        return when (uri.scheme?.lowercase()) {
            "https" -> 443
            "http" -> 80
            else -> -1
        }
    }
}

/**
 * The one-retry rule, kept apart from the screen so it can be tested: the challenge is shown once for a sign-in, and a
 * second refusal is shown to the operator instead of looping back into another challenge.
 */
class AdminCaptchaAttempt {
    private var used = false

    /** True the first time only: that is the retry that carries the token. */
    fun begin(): Boolean {
        if (used) return false
        used = true
        return true
    }

    val alreadyUsed: Boolean get() = used
}
