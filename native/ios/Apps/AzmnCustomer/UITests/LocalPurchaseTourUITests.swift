import XCTest

/// The whole purchase, as a buyer does it in the app: sign-up, a product into the cart, checkout refused until the
/// National ID is verified, the ID sent from the identity screen, the order placed, the transfer receipt uploaded, then
/// receipt confirmed once the order ships. It runs against the tour's own local server
/// (native-ci.yml starts it with seeded demo data on the simulator's machine), never against staging. Between the
/// buyer's steps, scripts/native/tour-operator.ts plays the people the app waits for: a staff member approves the ID,
/// two staff members review and confirm the transfer, and the seller confirms and ships the order, through the server's own service functions.
///
/// `-azmnServerURL` points this Debug build at that server, and `-azmnUITestFiles` makes every upload button take a
/// small generated image instead of a system picker, which runs outside the app and has nothing to pick on a simulator.
final class LocalPurchaseTourUITests: TourTestCase {
    func testPurchaseTour() {
        launch(["-azmnServerURL", "http://127.0.0.1:3000", "-azmnUITestFiles", "YES"])
        guard signUp(prefix: "purchase") else { return }
        addFirstProductToCart(prefix: "purchase")
        checkoutToConfirm(prefix: "purchase", methodCode: "INSTAPAY")

        // The recipient comes from the account; the street and city are typed for this first order.
        fillIfEmpty("checkout.street", "شارع التحرير ١٢")
        fillIfEmpty("checkout.city", "القاهرة")
        shoot("purchase 13 checkout address filled")
        // The keyboard is still up from the city field: close it first, so the tap reaches the place-order button
        // instead of landing while the bar moves.
        element("checkout.city").typeText("\n")
        sleep(1)
        tap("checkout.continue")

        // A new account has no approved National ID, and the server refuses the order until it has one. The refusal
        // offers the way to the identity screen, which is where a real buyer goes next.
        let refused = element("checkout.verifyIdentity").waitForExistence(timeout: 30)
        shoot("purchase 14 order refused until identity is verified")
        if !refused { noteScreen() }
        XCTAssertTrue(refused, "the checkout did not offer the identity check after the server asked for it")
        guard refused else { return }
        tap("checkout.verifyIdentity")
        sleep(4)
        shoot("purchase 15 identity form")
        type("identity.name", "اختبار الشاشات تجربة")
        typeDigits("identity.number", "29001011234567")
        tap("identity.front")
        tap("identity.back")
        app.swipeUp()
        sleep(1)
        shoot("purchase 16 identity filled")
        tap("identity.submit")
        sleep(5)
        shoot("purchase 17 identity sent for review")
        noteScreen()

        // The operator approves within seconds; the screen is opened again until the server says so.
        var approved = false
        for _ in 0..<10 where !approved {
            goBack()
            sleep(2)
            let row = app.buttons["توثيق الهوية"].firstMatch
            if row.waitForExistence(timeout: 5) { row.tap() } else { openIdentityFromAccount() }
            sleep(3)
            // The status chip's words: «الهوية موثّقة» once approved (idApproved).
            approved = app.staticTexts["الهوية موثّقة"].firstMatch.waitForExistence(timeout: 4)
        }
        shoot("purchase 18 identity approved")
        XCTAssertTrue(approved, "the identity was not approved")

        // Back to the cart, and this time the order goes through. The identity screen may have been reopened from the
        // account page, so the home tab is chosen first and then emptied back to its root.
        tap("tab.0")
        sleep(1)
        backToRoot()
        sleep(2)
        checkoutToConfirm(prefix: "purchase again", methodCode: "INSTAPAY")
        fillIfEmpty("checkout.street", "شارع التحرير ١٢")
        fillIfEmpty("checkout.city", "القاهرة")
        // As on the first attempt: the city field's keyboard covers the place-order button (the tap computed no hit
        // point, run 52215910392), so it is closed first.
        if app.keyboards.count > 0 {
            element("checkout.city").typeText("\n")
            sleep(1)
        }
        tap("checkout.continue")
        let placed = element("checkout.orderDetails").waitForExistence(timeout: 30)
        shoot("purchase 19 order placed")
        if !placed { noteScreen() }
        XCTAssertTrue(placed, "the order was not placed")
        guard placed else { return }
        tap("checkout.orderDetails")
        sleep(4)
        shoot("purchase 20 order awaiting payment")

        tap("order.payNow")
        sleep(4)
        shoot("purchase 21 payment instructions")
        let due = element("payment.amountDue")
        XCTAssertTrue(due.waitForExistence(timeout: 20), "the payment screen shows no amount due")
        let amount = Self.plainAmount(due.label)
        note("amount due: \(due.label) → \(amount)")
        tap("payment.upload")
        typeAmount(amount)
        app.swipeUp()
        sleep(1)
        shoot("purchase 22 receipt filled")
        tap("payment.submit")
        sleep(5)
        shoot("purchase 23 receipt submitted")

        // The operator confirms the transfer and the seller ships within seconds; the order screen is opened again
        // from «طلباتي» until the receipt button shows, up to two minutes.
        var shipped = false
        for attempt in 0..<12 where !shipped {
            backToRoot()
            tap("tab.2")
            sleep(3)
            if attempt == 0 { shoot("purchase 24 orders list") }
            tap("orders.row")
            shipped = element("order.confirmReceipt").waitForExistence(timeout: 6)
            if !shipped { sleep(4) }
        }
        shoot("purchase 25 order shipped")
        XCTAssertTrue(shipped, "the order never reached the receipt step (payment confirmed and shipped)")
        guard shipped else { return }
        element("order.confirmReceipt").swipeUpUntilHittable(in: app)
        tap("order.confirmReceipt")
        sleep(3)
        shoot("purchase 26 confirm receipt")
        tap("receipt.confirm")
        sleep(5)
        shoot("purchase 27 receipt confirmed")
        goBack()
        sleep(4)
        shoot("purchase 28 order after receipt")

        backToRoot()
        tap("tab.1")
        sleep(4)
        shoot("purchase 29 wallet after purchase")
    }

    /// Account → «حسابي» → «توثيق الهوية», for when the identity screen was left from somewhere else.
    private func openIdentityFromAccount() {
        backToRoot()
        tap("home.accountTitle")
        sleep(2)
        for title in ["حسابي", "توثيق الهوية"] {
            let row = app.buttons[title].firstMatch
            if row.waitForExistence(timeout: 8) { row.tap(); sleep(2) } else { shoot("missing \(title)") }
        }
    }

    /// Digits into a number pad that follows the Arabic locale: Latin first, then Arabic-Indic if the field did not
    /// take them. The server reads both.
    private func typeDigits(_ id: String, _ digits: String) {
        let field = element(id)
        guard field.waitForExistence(timeout: 10) else { return shoot("missing \(id)") }
        for attempt in [digits, Self.arabicDigits(digits)] {
            focus(field)
            field.typeText(attempt)
            if Self.plainAmount((field.value as? String) ?? "") == digits { return }
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20))
        }
        note("\(id) reads \(String(describing: field.value)), expected \(digits)")
    }

    private func fillIfEmpty(_ id: String, _ text: String) {
        let field = element(id)
        guard field.waitForExistence(timeout: 5) else { return }
        let value = (field.value as? String) ?? ""
        if value.isEmpty || value == field.placeholderValue { type(id, text) }
    }

    /// The decimal pad follows the app's Arabic locale, whose separator is «٫» and whose digits may be Arabic-Indic;
    /// the server reads both. Latin first, then the Arabic form if the field did not take it.
    private func typeAmount(_ amount: String) {
        let field = element("payment.claimed")
        guard field.waitForExistence(timeout: 10) else { return shoot("missing payment.claimed") }
        for attempt in [amount, Self.arabicDigits(amount)] {
            focus(field)
            field.typeText(attempt)
            if Self.plainAmount((field.value as? String) ?? "") == amount { return }
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20))
        }
        note("claimed amount field reads \(String(describing: field.value)), expected \(amount)")
    }

    /// "1033.25" → "١٠٣٣٫٢٥": the same number as the Arabic keyboard types it.
    static func arabicDigits(_ text: String) -> String {
        String(text.map { char -> Character in
            if char == "." { return "٫" }
            if let digit = char.wholeNumberValue { return Array("٠١٢٣٤٥٦٧٨٩")[digit] }
            return char
        })
    }

    /// "1,033.25 ج.م" → "1033.25": Latin digits and the dot only, whatever digits and separators the label used.
    /// "1,033.25 ج.م" → "1033.25". A separator counts only between two digits: the dot in «ج.م» was read as one, the
    /// tour typed "1033.25." and the receipt form refused it (run 52249563408).
    static func plainAmount(_ text: String) -> String {
        let chars = Array(text)
        var out = ""
        for (i, char) in chars.enumerated() {
            if let digit = char.wholeNumberValue, char.isNumber {
                out.append(String(digit))
            } else if char == "." || char == "٫", i > 0, i + 1 < chars.count,
                      chars[i - 1].isNumber, chars[i + 1].isNumber {
                out.append(".")
            }
        }
        return out
    }
}

@MainActor
private extension XCUIElement {
    /// Scrolls the screen up a few times until this element can be tapped.
    func swipeUpUntilHittable(in app: XCUIApplication) {
        for _ in 0..<4 where !isHittable {
            app.swipeUp()
            sleep(1)
        }
    }
}
