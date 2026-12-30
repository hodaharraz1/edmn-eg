import XCTest

/// What the two signed-in tours share: the sign-up through the app's own form, a product into the cart, the checkout up
/// to its confirm step, and the helpers that find, tap, type and photograph. SignedInTourUITests runs it against
/// staging and stops before the order; LocalPurchaseTourUITests runs it against the tour's own local server and goes on
/// to place the order, pay and confirm receipt.
@MainActor
class TourTestCase: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
    }

    /// Launches the app signed out, past onboarding. `-azmnDiagnostics` keeps the real cause of an auth failure where
    /// the test can read it (auth.failureReason).
    func launch(_ extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments += ["-onboarded", "YES", "-azmnDiagnostics", "YES"] + extra
        app.launch()
        XCTAssertTrue(element("home.search").waitForExistence(timeout: 60), "the home screen never appeared")
    }

    /// A fresh account through the app's sign-up screen (the server signs the device in on that call, no message is
    /// sent). The address is example.com, which no mailbox receives. Returns whether home came back signed in.
    @discardableResult
    func signUp(prefix: String) -> Bool {
        // The cart button opens the sign-in cover for a guest, and the cover links to the form.
        tap("home.cartTitle")
        tap("login.createAccount")
        sleep(2)
        shoot("\(prefix) 01 sign-up form")
        let stamp = String(Int(Date().timeIntervalSince1970))
        type("register.name", "اختبار الشاشات")
        type("register.phone", "015" + String(stamp.suffix(8)))
        type("register.email", "uitest.\(stamp)@example.com")
        // The Arabic keyboard drops Latin letters (see ReportedProblemsUITests): Arabic letters and digits, key by key.
        typeKeys("register.password", "كلمةسرقوية12")
        typeKeys("register.confirm", "كلمةسرقوية12")
        // The confirmation's typing can still have touched the password (focus moving under the tap): both are
        // checked, and a short password is typed again.
        if length("register.password") != 12 { typeKeys("register.password", "كلمةسرقوية12") }
        // A secure field hides its text in screenshots, so the lengths go in the bundle (typeKeys already retried).
        note("password \(length("register.password")) · confirm \(length("register.confirm")) · expected 12")
        shoot("\(prefix) 02 sign-up filled")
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
        shoot("\(prefix) 03 home signed in")
        return signedUp
    }

    /// The first product card on home, into the cart, then back to home.
    func addFirstProductToCart(prefix: String) {
        let card = app.descendants(matching: .any).matching(identifier: "product.card.title").firstMatch
        guard card.waitForExistence(timeout: 20) else {
            noteLastProblem()
            return shoot("missing product.card.title")
        }
        card.tap()
        sleep(4)
        shoot("\(prefix) 04 product")
        tap("product.addToCart")
        sleep(3)
        shoot("\(prefix) 05 added to cart")
        goBack()
        sleep(2)
    }

    /// The cart, then the checkout's three steps up to (not including) the order button. `methodCode` picks a payment
    /// method by its code; nil takes the first one shown.
    func checkoutToConfirm(prefix: String, methodCode: String? = nil) {
        tap("home.cartTitle")
        sleep(4)
        shoot("\(prefix) 06 cart")
        let checkout = element("cart.checkout")
        XCTAssertTrue(checkout.waitForExistence(timeout: 20) && checkout.isEnabled, "the cart's checkout button is disabled")
        tap("cart.checkout")
        sleep(5)
        shoot("\(prefix) 07 checkout step one")
        // Where the order goes: a governorate prices the shipping, then the stores' shipping shows.
        let governorate = app.descendants(matching: .any).matching(identifier: "checkout.governorate").firstMatch
        if governorate.waitForExistence(timeout: 20) {
            governorate.tap()
            sleep(4)
            shoot("\(prefix) 08 checkout governorate picked")
            app.swipeUp()
            sleep(1)
            shoot("\(prefix) 09 checkout shipping from stores")
        } else {
            note("tree for missing checkout.governorate: " + String(app.debugDescription.prefix(8000)))
            shoot("missing checkout.governorate")
        }
        tap("checkout.continue")
        sleep(3)
        shoot("\(prefix) 10 checkout payment methods")
        let method = methodCode.map { element("checkout.method.\($0)") } ?? app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'checkout.method.'")).firstMatch
        if method.waitForExistence(timeout: 15) {
            method.tap()
            sleep(2)
            shoot("\(prefix) 11 checkout method picked")
            tap("checkout.continue")
            sleep(3)
            shoot("\(prefix) 12 checkout confirm")
        } else {
            shoot("missing checkout.method")
        }
    }

    func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    func tap(_ id: String) {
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
            // Only an element already on screen, with no keyboard over it, is tapped at its centre; anything else
            // (below the fold, under the keyboard) still goes through XCTest's own scroll-to-visible tap.
            let onScreen = app.windows.firstMatch.frame.contains(target.frame) && app.keyboards.count == 0
            if target.isHittable || !onScreen {
                target.tap()
            } else {
                // A screen's fixed bottom button (checkout's «تأكيد الطلب») sits outside its scroll view, and XCTest's
                // "scroll to visible" then computes no hit point and taps nothing (run 52224712493). A tap at the
                // button's own centre is the tap a person makes.
                target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            }
        } else {
            note("tree for missing \(id): " + String(app.debugDescription.prefix(8000)))
            shoot("missing \(id)")
        }
    }

    func type(_ id: String, _ text: String) {
        let field = element(id)
        guard field.waitForExistence(timeout: 10) else {
            // The screenshot can show a field the query does not find (the identity form after the checkout sheet
            // closed): the accessibility tree says which window and elements the query actually sees.
            note("tree for missing \(id): " + String(app.debugDescription.prefix(8000)))
            return shoot("missing \(id)")
        }
        field.tap()
        field.typeText(text)
    }

    func typeKeys(_ id: String, _ text: String) {
        let field = element(id)
        guard field.waitForExistence(timeout: 10) else { return shoot("missing \(id)") }
        // The first key after a tap was sometimes lost (11 of 12 in run 51804829115): a field that comes out short is
        // cleared and typed again, up to three times.
        // Keys and deletes go out only while this field holds the keyboard: when the confirmation's tap did not take
        // focus, its keys went into the password and the clean-up deletes then emptied the password (run 52739866668:
        // "password 0 · confirm 12").
        for _ in 0..<3 {
            guard focus(field) else { continue }
            for key in text { field.typeText(String(key)) }
            if length(id) == text.count { return }
            if focus(field) { field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 40)) }
        }
    }

    /// Taps until the field really holds the keyboard. Right after the password field, the confirmation's tap landed
    /// while focus was still moving, and its keys went into the password: the confirmation stayed empty.
    @discardableResult
    func focus(_ field: XCUIElement) -> Bool {
        for _ in 0..<5 {
            field.tap()
            for _ in 0..<10 {
                if (field.value(forKey: "hasKeyboardFocus") as? Bool) == true { return true }
                usleep(200_000)
            }
        }
        return false
    }

    /// Pops pushed screens until the home header shows again.
    func backToRoot() {
        for _ in 0..<4 where !element("home.search").isHittable {
            guard backButton.exists else { break }
            backButton.tap()
            sleep(1)
        }
    }

    /// The navigation bar's back button. The bar's first button is not always it: a screen with a «؟» help button
    /// lists that one first, and tapping it opened the help instead of going back (purchase tour, second checkout).
    var backButton: XCUIElement {
        let back = app.navigationBars.buttons.matching(NSPredicate(format: "label IN %@", ["رجوع", "Back"])).firstMatch
        return back.exists ? back : app.navigationBars.buttons.firstMatch
    }

    func goBack() {
        backButton.tap()
    }

    /// A secure field's value is one dot per character.
    func length(_ id: String) -> Int {
        (element(id).value as? String)?.count ?? -1
    }

    /// The app's last failed call (a diagnostics launch keeps it under `diag.lastProblem`), so a screen that shows the
    /// network error says why in the result bundle.
    func noteLastProblem() {
        let trace = element("diag.lastProblem")
        note("last failed call: " + (trace.waitForExistence(timeout: 3) ? trace.label : "none recorded"))
    }

    /// Every text on screen and the app's last failed calls, for a step that did not get the answer it expected.
    func noteScreen() {
        let texts = app.staticTexts.allElementsBoundByIndex.prefix(60).map(\.label).filter { !$0.isEmpty }
        note("screen: " + texts.joined(separator: " / "))
        noteLastProblem()
    }

    func note(_ text: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = "note"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
