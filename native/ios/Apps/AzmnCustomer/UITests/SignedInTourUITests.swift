import XCTest

/// CHROME-01: the screens only a signed-in buyer reaches, one screenshot each, so their look can be reviewed from the CI
/// result bundle. The test opens a fresh staging account through the app's own sign-up screen (the server signs the
/// device in on that call, no message is sent), puts one product in the cart and stops at the first checkout step:
/// nothing is ordered, so staging stock and money are untouched. The address is example.com, which no mailbox receives.
@MainActor
final class SignedInTourUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
    }

    func testSignedInTour() {
        app = XCUIApplication()
        // `-azmnDiagnostics` keeps the real cause of an auth failure where this test can read it (auth.failureReason).
        app.launchArguments += ["-onboarded", "YES", "-azmnDiagnostics", "YES"]
        app.launch()
        XCTAssertTrue(element("home.search").waitForExistence(timeout: 60), "the home screen never appeared")

        // Sign-up: the cart button opens the sign-in cover for a guest, and the cover links to the form.
        tap("home.cartTitle")
        tap("login.createAccount")
        sleep(2)
        shoot("signed-in 01 sign-up form")
        let stamp = String(Int(Date().timeIntervalSince1970))
        type("register.name", "اختبار الشاشات")
        type("register.phone", "015" + String(stamp.suffix(8)))
        type("register.email", "uitest.\(stamp)@example.com")
        // The Arabic keyboard drops Latin letters (see ReportedProblemsUITests): Arabic letters and digits, key by key.
        typeKeys("register.password", "كلمةسرقوية12")
        typeKeys("register.confirm", "كلمةسرقوية12")
        // A secure field hides its text in screenshots, so the lengths go in the bundle (typeKeys already retried).
        note("password \(length("register.password")) · confirm \(length("register.confirm")) · expected 12")
        shoot("signed-in 02 sign-up filled")
        tap("register.submit")
        // Home stays in the tree under the sign-up sheet, so the sheet has to be gone too: with only home.search, a
        // failed sign-up passed this check and the failure went unrecorded.
        let signedUp = element("register.submit").waitForNonExistence(timeout: 30)
            && element("home.search").waitForExistence(timeout: 10)
        if !signedUp {
            let reason = element("auth.failureReason")
            note("sign-up failure reason: " + (reason.waitForExistence(timeout: 5) ? reason.label : "none shown"))
        }
        XCTAssertTrue(signedUp, "sign-up did not return to home")
        sleep(4)
        shoot("signed-in 03 home signed in")

        // A product into the cart.
        let card = app.descendants(matching: .any).matching(identifier: "product.card.title").firstMatch
        if card.waitForExistence(timeout: 20) {
            card.tap()
            sleep(4)
            shoot("signed-in 04 product")
            tap("product.addToCart")
            sleep(3)
            shoot("signed-in 05 added to cart")
            app.navigationBars.buttons.firstMatch.tap()
            sleep(2)
        }

        tap("home.cartTitle")
        sleep(4)
        shoot("signed-in 06 cart")
        let checkout = element("cart.checkout")
        XCTAssertTrue(checkout.waitForExistence(timeout: 20) && checkout.isEnabled, "the cart's checkout button is disabled")
        tap("cart.checkout")
        sleep(5)
        shoot("signed-in 07 checkout step one")
        // Where the order goes: a governorate prices the shipping, then the stores' shipping shows.
        let governorate = app.descendants(matching: .any).matching(identifier: "checkout.governorate").firstMatch
        if governorate.waitForExistence(timeout: 20) {
            governorate.tap()
            sleep(4)
            shoot("signed-in 08 checkout governorate picked")
            app.swipeUp()
            sleep(1)
            shoot("signed-in 09 checkout shipping from stores")
        } else {
            shoot("missing checkout.governorate")
        }
        tap("checkout.continue")
        sleep(3)
        shoot("signed-in 10 checkout payment methods")
        let method = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'checkout.method.'")).firstMatch
        if method.waitForExistence(timeout: 15) {
            method.tap()
            sleep(2)
            shoot("signed-in 11 checkout method picked")
            tap("checkout.continue")
            sleep(3)
            shoot("signed-in 12 checkout confirm")
        } else {
            shoot("missing checkout.method")
        }
        // Stops before «تأكيد الطلب»: placing an order holds stock and writes an order on the shared staging, which the
        // owner has not allowed. The order, payment proof, receipt and withdrawal steps run on a local server instead.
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

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func tap(_ id: String) {
        let target = element(id)
        // The floating tab bar hides while a screen is scrolled down (run 52108015433: «طلباتي» after the wallet
        // was scrolled); scrolling back up brings it back.
        if id.hasPrefix("tab."), target.waitForExistence(timeout: 5) {
            for _ in 0..<3 where !target.isHittable {
                app.swipeDown()
                sleep(1)
            }
        }
        if target.waitForExistence(timeout: 20) {
            target.tap()
        } else {
            shoot("missing \(id)")
        }
    }

    private func type(_ id: String, _ text: String) {
        let field = element(id)
        guard field.waitForExistence(timeout: 10) else { return shoot("missing \(id)") }
        field.tap()
        field.typeText(text)
    }

    private func typeKeys(_ id: String, _ text: String) {
        let field = element(id)
        guard field.waitForExistence(timeout: 10) else { return shoot("missing \(id)") }
        // The first key after a tap was sometimes lost (11 of 12 in run 51804829115): a field that comes out short is
        // cleared and typed again, up to three times.
        for _ in 0..<3 {
            focus(field)
            for key in text { field.typeText(String(key)) }
            if length(id) == text.count { return }
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 40))
        }
    }

    /// Taps until the field really holds the keyboard. Right after the password field, the confirmation's tap landed
    /// while focus was still moving, and its keys went into the password: the confirmation stayed empty.
    private func focus(_ field: XCUIElement) {
        for _ in 0..<5 {
            field.tap()
            for _ in 0..<10 {
                if (field.value(forKey: "hasKeyboardFocus") as? Bool) == true { return }
                usleep(200_000)
            }
        }
    }

    /// Pops pushed screens until the home header shows again.
    private func backToRoot() {
        for _ in 0..<4 where !element("home.search").isHittable {
            let back = app.navigationBars.buttons.firstMatch
            guard back.exists else { break }
            back.tap()
            sleep(1)
        }
    }

    /// A secure field's value is one dot per character.
    private func length(_ id: String) -> Int {
        (element(id).value as? String)?.count ?? -1
    }

    private func note(_ text: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = "note"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
