import XCTest

/// The phone report "the keyboard comes up but nothing is typed": a field must show what the user types. Runs on the CI
/// simulator against staging, and keeps a screenshot of the field after typing so a failure shows what the screen drew.
@MainActor
final class TypingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testSearchFieldShowsWhatIsTyped() {
        let app = XCUIApplication()
        // UserDefaults' argument domain: start past the onboarding pages, as a returning buyer would.
        app.launchArguments += ["-onboarded", "YES"]
        app.launch()

        let pill = app.descendants(matching: .any)["home.search"]
        XCTAssertTrue(pill.waitForExistence(timeout: 60), "the home search pill never appeared")
        pill.tap()

        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20), "the search screen shows no text field")
        field.tap()
        field.typeText("iphone")

        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "search-after-typing"
        shot.lifetime = .keepAlways
        add(shot)

        XCTAssertEqual(field.value as? String, "iphone", "the field does not hold what was typed")
    }
}
