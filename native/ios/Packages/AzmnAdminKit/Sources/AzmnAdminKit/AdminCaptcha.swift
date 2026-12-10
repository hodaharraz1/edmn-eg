import Foundation

/**
 SEC-194 on the admin app, the rules without the web view: the page to open, which navigations are allowed, which
 messages count as a token, and the one-retry rule.

 The Flutter twin is `packages/edmn_design/lib/src/captcha_challenge.dart` (`captchaPageUrl`, `captchaNavigationAllowed`,
 `captchaTokenFromMessage`) and the retry is the `captchaToken == nil` branch in the admin sign-in screen. Everything here
 is pure so it can be tested without a device; the WKWebView that feeds it lives in the app target.
 */
public enum AdminCaptcha {
    /// The page the server serves the provider's widget from. Same origin as the API: the server holds the public site key
    /// and the provider choice, so the app carries no key, no secret and no tracking SDK.
    public static let pagePath = "/captcha/mobile"

    /// The name of the JavaScript channel the page hands the token back on. One name on both platforms.
    public static let handlerName = "EdmnCaptcha"

    /// The server rejects a longer answer, and so does the app, so a nonsense message is never sent as a token.
    public static let maxTokenLength = 4096

    /// `<apiBase>/captcha/mobile`, resolved on the API origin the way Flutter resolves it (`Uri.resolve('/captcha/mobile')`):
    /// an absolute path, so a base that ends in `/api/v1` does not produce `/api/v1/captcha/mobile`.
    public static func pageURL(apiBase: String) -> URL? {
        guard var components = URLComponents(string: apiBase), components.host != nil else { return nil }
        components.path = pagePath
        components.query = nil
        components.fragment = nil
        return components.url
    }

    /// Main-frame navigation stays on the page's own origin. The provider's own frames load inside the page, so a
    /// subframe is always allowed; the web view never browses anywhere else.
    public static func navigationAllowed(page: URL, target: String, isMainFrame: Bool = true) -> Bool {
        if !isMainFrame { return true }
        guard let page = URLComponents(url: page, resolvingAgainstBaseURL: false),
              let other = URL(string: target).flatMap({ URLComponents(url: $0, resolvingAgainstBaseURL: false) })
        else { return false }
        return page.scheme?.lowercased() == other.scheme?.lowercased()
            && page.host?.lowercased() == other.host?.lowercased()
            && effectivePort(page) == effectivePort(other)
    }

    /// A token from the page, or nil when it is empty or implausibly long. Trimmed, like Flutter trims it.
    public static func token(from message: String?) -> String? {
        let trimmed = (message ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.count > maxTokenLength ? nil : trimmed
    }

    private static func effectivePort(_ components: URLComponents) -> Int? {
        if let port = components.port { return port }
        switch components.scheme?.lowercased() {
        case "https": return 443
        case "http": return 80
        default: return nil
        }
    }
}

/**
 The one-retry rule, kept apart from the screen so it can be tested: the challenge is shown once for a sign-in, and a
 second refusal is shown to the operator instead of looping back into another challenge.
 */
public struct AdminCaptchaAttempt: Equatable, Sendable {
    private var used = false

    public init() {}

    /// True the first time only: that is the retry that carries the token.
    public mutating func begin() -> Bool {
        if used { return false }
        used = true
        return true
    }

    public var alreadyUsed: Bool { used }
}
