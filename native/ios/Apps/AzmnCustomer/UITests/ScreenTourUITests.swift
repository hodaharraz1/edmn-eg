import XCTest

/// CHROME-01: a walk through the screens a signed-out buyer can reach, one screenshot each, so the look of the whole app
/// can be reviewed from the CI result bundle instead of from the phone. It checks nothing but that each screen opens: the
/// screenshots are the product.
@MainActor
final class ScreenTourUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
    }

    private func launch() {
        app = XCUIApplication()
        app.launchArguments += ["-onboarded", "YES"]
        // The App Store screenshot step (native-ci.yml) runs this tour once per language: TOUR_LANGUAGE=en (passed as
        // TEST_RUNNER_TOUR_LANGUAGE) starts the app in English through the same stored key the account screen's
        // language row writes (AppLanguage.storageKey). Unset, the app starts in Arabic, as it always has.
        if ProcessInfo.processInfo.environment["TOUR_LANGUAGE"] == "en" {
            app.launchArguments += ["-locale", "en", "-AppleLanguages", "(en)"]
        }
        app.launch()
        XCTAssertTrue(element("home.search").waitForExistence(timeout: 60), "the home screen never appeared")
        sleep(4)
    }

    func testTourHomeScrolled() {
        launch()
        shoot("tour 01 home top")
        app.swipeUp()
        sleep(2)
        shoot("tour 02 home scrolled once")
        app.swipeUp()
        app.swipeUp()
        sleep(2)
        shoot("tour 03 home scrolled three times")
        app.swipeUp()
        app.swipeUp()
        sleep(2)
        shoot("tour 04 home bottom")
    }

    func testTourCategories() {
        launch()
        tapIfThere("home.allCategories")
        sleep(4)
        shoot("tour 05 all categories")
    }

    func testTourOneCategory() {
        launch()
        tapIfThere("home.category")
        sleep(6)
        shoot("tour 06 one category")
    }

    func testTourAccount() {
        launch()
        tapIfThere("home.accountTitle")
        sleep(4)
        shoot("tour 07 account")
        app.swipeUp()
        sleep(1)
        shoot("tour 08 account scrolled")
    }

    func testTourCart() {
        launch()
        tapIfThere("home.cartTitle")
        sleep(4)
        shoot("tour 09 cart signed out")
    }

    func testTourServices() {
        launch()
        tapIfThere("tab.3")
        sleep(4)
        shoot("tour 10 services")
        app.swipeUp()
        sleep(1)
        shoot("tour 11 services scrolled")
    }

    func testTourWallet() {
        launch()
        tapIfThere("tab.1")
        sleep(4)
        shoot("tour 12 wallet signed out")
    }

    func testTourDeals() {
        launch()
        app.swipeUp()
        tapIfThere("home.deals")
        sleep(5)
        shoot("tour 13 deals")
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tapIfThere(_ id: String) {
        let target = element(id)
        if target.waitForExistence(timeout: 15) {
            target.tap()
        } else {
            shoot("missing \(id)")
        }
    }

    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
