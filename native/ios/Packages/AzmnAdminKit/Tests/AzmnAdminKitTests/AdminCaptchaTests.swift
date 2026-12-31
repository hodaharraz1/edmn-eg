import XCTest
@testable import AzmnAdminKit

/// SEC-194: the challenge's rules, and the one field the shared failure type gained for it.
final class AdminCaptchaTests: XCTestCase {

    func testTheChallengePageIsResolvedOnTheApiOrigin() {
        XCTAssertEqual(
            AdminCaptcha.pageURL(apiBase: "https://api.edmn.example")?.absoluteString,
            "https://api.edmn.example/captcha/mobile"
        )
        // A base with a path must not push the page under that path: Flutter resolves an absolute path.
        XCTAssertEqual(
            AdminCaptcha.pageURL(apiBase: "https://api.edmn.example/api/v1")?.absoluteString,
            "https://api.edmn.example/captcha/mobile"
        )
        XCTAssertEqual(
            AdminCaptcha.pageURL(apiBase: "https://api.edmn.example/api/v1?x=1#y")?.absoluteString,
            "https://api.edmn.example/captcha/mobile"
        )
        XCTAssertNil(AdminCaptcha.pageURL(apiBase: "not a url"))
        XCTAssertNil(AdminCaptcha.pageURL(apiBase: ""))
    }

    func testMainFrameNavigationStaysOnThePageOrigin() throws {
        let page = try XCTUnwrap(URL(string: "https://api.edmn.example/captcha/mobile"))
        XCTAssertTrue(AdminCaptcha.navigationAllowed(page: page, target: "https://api.edmn.example/captcha/done"))
        XCTAssertTrue(AdminCaptcha.navigationAllowed(page: page, target: "https://api.edmn.example:443/other"))
        XCTAssertFalse(AdminCaptcha.navigationAllowed(page: page, target: "https://evil.example/captcha/mobile"))
        XCTAssertFalse(AdminCaptcha.navigationAllowed(page: page, target: "http://api.edmn.example/captcha/mobile"))
        XCTAssertFalse(AdminCaptcha.navigationAllowed(page: page, target: "https://api.edmn.example:8443/captcha/mobile"))
        XCTAssertFalse(AdminCaptcha.navigationAllowed(page: page, target: "about:blank"))
        // The provider's own frames load inside the page and are not the app's business.
        XCTAssertTrue(AdminCaptcha.navigationAllowed(page: page, target: "https://provider.example/widget", isMainFrame: false))
    }

    func testOnlyAPlausibleMessageBecomesAToken() {
        XCTAssertEqual(AdminCaptcha.token(from: "  abc123  "), "abc123")
        XCTAssertNil(AdminCaptcha.token(from: ""))
        XCTAssertNil(AdminCaptcha.token(from: "   "))
        XCTAssertNil(AdminCaptcha.token(from: nil))
        XCTAssertNil(AdminCaptcha.token(from: String(repeating: "a", count: AdminCaptcha.maxTokenLength + 1)))
        XCTAssertEqual(AdminCaptcha.token(from: String(repeating: "a", count: AdminCaptcha.maxTokenLength))?.count,
                       AdminCaptcha.maxTokenLength)
    }

    func testTheChallengeIsOfferedOnce() {
        var attempt = AdminCaptchaAttempt()
        XCTAssertFalse(attempt.alreadyUsed)
        XCTAssertTrue(attempt.begin())
        XCTAssertTrue(attempt.alreadyUsed)
        XCTAssertFalse(attempt.begin(), "a second refusal is shown, never looped back into another challenge")
    }

    func testACaptchaRefusalIsReadFromTheFieldErrors() {
        let refusal = AdminFailure("validation_failed", fieldErrors: ["captcha": ["required"]])
        XCTAssertTrue(refusal.captchaRequired)
        // The same code without the field is an ordinary validation failure.
        XCTAssertFalse(AdminFailure("validation_failed").captchaRequired)
        XCTAssertFalse(AdminFailure("validation_failed", fieldErrors: ["password": ["too_short"]]).captchaRequired)
        XCTAssertFalse(AdminFailure("rate_limited", fieldErrors: ["captcha": ["required"]]).captchaRequired)
        // Every existing call site still builds a failure with no field errors at all.
        XCTAssertEqual(AdminFailure("forbidden").fieldErrors.isEmpty, true)
    }
}
