import XCTest
import UIKit

/// One test for each problem the owner reported from his phone (APP-04 to APP-10). Each runs the real app on the CI
/// simulator against staging and keeps a screenshot, so the answer is something to look at and not only a green tick.
///
/// The simulator runs in English, which is the case APP-04 came from: a phone in English opening an Arabic app.
@MainActor
final class ReportedProblemsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    /// Every test starts here, inside its own main-actor body: `setUp` is not isolated, so the launch cannot live there
    /// under Swift 6.
    private func launch() {
        app = XCUIApplication()
        // UserDefaults' argument domain: start past the onboarding pages, as a returning buyer would.
        app.launchArguments += ["-onboarded", "YES"]
        app.launch()
        XCTAssertTrue(element("home.search").waitForExistence(timeout: 60), "the home screen never appeared")
    }

    // MARK: APP-04: Arabic reads right to left

    func testHomeIsRightToLeft() {
        launch()
        waitForLoading()
        shoot("APP-04 home")
        // The first tab (home) must sit on the right and the last (services) on the left.
        let home = element("tab.0")
        let services = element("tab.3")
        XCTAssertTrue(home.exists && services.exists, "the tab bar is missing")
        XCTAssertGreaterThan(home.frame.midX, services.frame.midX, "the tab bar runs left to right")
    }

    // MARK: CART-TOP-01: the cart is a button in the header, not a tab

    /// The cart left the bottom bar and became the header's circle button (CART-TOP-01). Signed out the tap is a way into
    /// sign-in, which is the branch this test can reach without an account: the button must exist, be tappable, and the
    /// sign-in form must be what opens — not the cart, and not nothing. The identifier comes from `HomeHeader`
    /// (`home.<labelKey>`, added in ac3650d2), so nothing new is invented here.
    func testCartButtonOpensSignInForAGuest() {
        launch()
        let cart = element("home.cartTitle")
        XCTAssertTrue(cart.waitForExistence(timeout: 30), "the cart button is missing from the header")
        XCTAssertTrue(cart.isHittable, "something covers the cart button")
        cart.tap()
        shoot("cart button tapped as a guest")
        XCTAssertTrue(
            element("login.identifier").waitForExistence(timeout: 30),
            "the cart button did not open sign-in for a guest"
        )
    }

    // MARK: the blue circle sits on the tab that is selected

    func testTabCircleSitsOnTheSelectedTab() {
        launch()
        waitForLoading()
        // Home is selected at launch: the circle must be behind home (on the right), not behind services (on the left).
        // The four tabs are home, wallet, orders and services (CATEGORIES-TOP-01); services needs no account.
        XCTAssertTrue(circleIsBehind("tab.0"), "home is selected but the blue circle is not behind it")
        XCTAssertFalse(circleIsBehind("tab.3"), "the blue circle is behind services while home is selected")
        element("tab.3").tap()
        sleep(2)
        shoot("tab bar after choosing services")
        XCTAssertTrue(circleIsBehind("tab.3"), "services was chosen but the blue circle did not move to it")
        XCTAssertFalse(circleIsBehind("tab.0"), "the blue circle stayed behind home after choosing services")
    }

    // MARK: APP-09: search finds the product in Arabic and in English

    func testSearchInArabicFindsTheIphone() {
        launch()
        search("ايفون")
        XCTAssertTrue(firstIphoneTitle().waitForExistence(timeout: 30), "searching ايفون shows no iPhone")
        shoot("APP-09 search ايفون")
    }

    func testSearchInEnglishFindsTheIphone() {
        launch()
        search("iphone")
        XCTAssertTrue(firstIphoneTitle().waitForExistence(timeout: 30), "searching iphone shows no iPhone")
        shoot("APP-09 search iphone")
    }

    // MARK: APP-05, APP-06, APP-10: the product page

    func testProductPageBuyButtonsAreClear() {
        launch()
        search("iphone")
        let title = firstIphoneTitle()
        XCTAssertTrue(title.waitForExistence(timeout: 30), "no iPhone to open")
        // APP-10: the photos on the results, after giving them time to arrive.
        sleep(4)
        shoot("APP-10 photos on the results")
        title.tap()

        let buy = element("product.buyNow")
        let add = element("product.addToCart")
        XCTAssertTrue(buy.waitForExistence(timeout: 30), "the product page shows no buy button")
        sleep(3)
        shoot("APP-05 product page")
        XCTAssertTrue(buy.isHittable, "something covers the buy button")
        XCTAssertTrue(add.isHittable, "something covers the add-to-cart button")
        // APP-05: the floating tab pill must not sit on the buy buttons.
        for index in 0..<5 {
            let tab = element("tab.\(index)")
            if tab.exists && tab.isHittable {
                XCTAssertFalse(tab.frame.intersects(buy.frame), "tab \(index) covers buy now")
                XCTAssertFalse(tab.frame.intersects(add.frame), "tab \(index) covers add to cart")
            }
        }

        // APP-06: each specification appears once, with the chosen variant's value.
        let storage = app.staticTexts["سعة التخزين"]
        for _ in 0..<8 where !storage.exists || !storage.isHittable {
            app.swipeUp()
        }
        shoot("APP-06 specifications")
        XCTAssertTrue(storage.exists, "the specifications never showed")
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", "سعة التخزين")).count, 1,
                       "the storage spec is listed more than once")
    }

    // MARK: APP-07: classifieds open

    func testClassifiedsOpen() {
        launch()
        let strip = element("home.classifieds")
        XCTAssertTrue(strip.waitForExistence(timeout: 30), "no classifieds entry on home")
        strip.tap()
        waitForLoading()
        sleep(2)
        shoot("APP-07 classifieds")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "404")).firstMatch.exists,
                       "classifieds shows a 404")
    }

    // MARK: APP-08: the deals hub does not spin for ever

    func testDealsHubLoadsSignedOut() {
        launch()
        let banner = element("home.deals")
        XCTAssertTrue(banner.waitForExistence(timeout: 30), "no deals banner on home")
        for _ in 0..<4 where !banner.isHittable {
            app.swipeUp()
        }
        banner.tap()
        waitForLoading()
        sleep(2)
        shoot("APP-08 deals signed out")
    }

    // MARK: typing on the sign-in screen

    func testSignInFieldsShowWhatIsTyped() {
        launch()
        let wallet = element("tab.1")
        XCTAssertTrue(wallet.waitForExistence(timeout: 20), "the tab bar is missing")
        wallet.tap()
        let identifier = element("login.identifier")
        XCTAssertTrue(identifier.waitForExistence(timeout: 20), "the sign-in screen never opened")
        identifier.tap()
        identifier.typeText("01012345678")
        let password = element("login.password")
        password.tap()
        // The app runs in Arabic, so the keyboard that opens on the password field is the Arabic one (the phone field
        // asks for the e-mail keyboard, which is Latin). Latin letters sent to it are dropped: "secret12" kept only
        // "12", on CI and on a local simulator alike, while a person typing on that keyboard keeps every key (checked
        // by hand with the eye button, Dec 18). The server takes Arabic letters in a password
        // (`src/server/auth/password.ts`), so the test types what an Egyptian user types on that keyboard: Arabic
        // letters and digits, one key at a time. The check below still wants all 8.
        for key in "كلمةسر12" {
            password.typeText(String(key))
        }
        shoot("typing on sign-in")
        XCTAssertEqual(identifier.value as? String, "01012345678", "the phone field does not hold what was typed")
        XCTAssertEqual((password.value as? String)?.count, 8, "the password field does not hold what was typed")
    }

    // MARK: helpers

    /// Whether the brand-blue circle is drawn inside a tab's frame: counts strongly blue pixels in a shot of that tab.
    /// The inactive icons and labels are dark navy or grey, so only the circle makes a tab this blue.
    private func circleIsBehind(_ id: String) -> Bool {
        let tab = element(id)
        guard tab.waitForExistence(timeout: 10), let cg = tab.screenshot().image.cgImage else { return false }
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let drawn: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(
                data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return false }
        var blue = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            let r = Int(px[i]), g = Int(px[i + 1]), b = Int(px[i + 2])
            if b > 170 && r < 110 && g < 120 && b - r > 90 { blue += 1 }
        }
        // The 44pt circle covers well over a tenth of a tab's frame; a stray blue edge does not.
        return blue * 10 > w * h
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func search(_ text: String) {
        element("home.search").tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20), "the search screen shows no text field")
        field.tap()
        // One key at a time, like a person and like the sign-in test above: on the slower Intel simulator a whole
        // Arabic word sent in one typeText lost its last keys («ايفون» arrived as «ايف», Dec 29), while the field
        // itself only holds local state and never rewrites what is typed. The check below still wants every letter.
        for key in text {
            field.typeText(String(key))
        }
        XCTAssertEqual(field.value as? String, text, "the search field does not hold what was typed")
        field.typeText("\n")
    }

    private func firstIphoneTitle() -> XCUIElement {
        app.descendants(matching: .any)
            .matching(identifier: "product.card.title")
            .matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS[c] %@", "آيفون", "iphone"))
            .firstMatch
    }

    /// Waits for every skeleton on screen to go, and fails if one is still there after 30 seconds (APP-08's symptom).
    private func waitForLoading() {
        let loading = app.descendants(matching: .any).matching(identifier: "loading").firstMatch
        let gone = NSPredicate(format: "exists == false")
        let wait = XCTNSPredicateExpectation(predicate: gone, object: loading)
        let result = XCTWaiter().wait(for: [wait], timeout: 30)
        if result != .completed { shoot("still loading") }
        XCTAssertEqual(result, .completed, "the screen is still loading after 30 seconds")
    }

    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
