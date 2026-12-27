import XCTest

/// CHROME-01: the screens only a signed-in buyer reaches, one screenshot each, so their look can be reviewed from the CI
/// result bundle. The test opens a fresh staging account through the app's own sign-up screen, puts one product in the
/// cart and walks the checkout to its confirm step: nothing is ordered, so staging stock and money are untouched. The
/// order, payment proof and receipt steps run against a local server instead (LocalPurchaseTourUITests).
final class SignedInTourUITests: TourTestCase {
    func testSignedInTour() {
        launch()
        signUp(prefix: "signed-in")
        addFirstProductToCart(prefix: "signed-in")
        checkoutToConfirm(prefix: "signed-in")
        // Stops before «تأكيد الطلب»: placing an order holds stock and writes an order on the shared staging, which the
        // owner has not allowed.
        backToRoot()
        backToRoot()

        tap("tab.1")
        sleep(4)
        shoot("signed-in 13 wallet")
        app.swipeUp()
        sleep(1)
        shoot("signed-in 14 wallet scrolled")
        tap("tab.2")
        sleep(4)
        shoot("signed-in 15 orders")
        tap("tab.3")
        sleep(4)
        shoot("signed-in 16 services")
        tap("tab.0")
        sleep(2)
        tap("home.classifieds")
        sleep(4)
        shoot("signed-in 17 classifieds")
        backToRoot()
        tap("home.accountTitle")
        sleep(4)
        shoot("signed-in 18 account")
        for (index, title) in ["أضمن صفقة", "مركز البائع"].enumerated() {
            let row = app.buttons[title].firstMatch
            if row.waitForExistence(timeout: 10) {
                row.tap()
                sleep(4)
                shoot("signed-in \(19 + index) \(title)")
                app.navigationBars.buttons.firstMatch.tap()
                sleep(2)
            } else {
                shoot("missing \(title)")
            }
        }
    }
}
