package eg.edmn.azmn.customer

import android.content.Context
import android.content.res.Resources
import android.graphics.Bitmap
import android.util.Log
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isEnabled
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.swipeDown
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextClearance
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The whole purchase, as a buyer does it in the Android app — the same journey as the iOS LocalPurchaseTourUITests:
 * sign-up, a product into the cart, the order refused until the National ID is approved, the ID sent from the identity
 * screen, the order placed, the transfer receipt uploaded, then receipt confirmed once the order ships.
 *
 * It runs against the tour's own local server (native-ci.yml's android-tour job starts scripts/native/tour-server.sh
 * with the demo seed on the CI machine; the emulator reaches it as 10.0.2.2), never against staging. Between the
 * buyer's steps scripts/native/tour-operator.ts plays the staff and the seller: one staff member approves the ID, two
 * review and confirm the transfer, and the seller confirms and ships the order.
 *
 * Every step is photographed into the app's external files folder (`tour/`), which the job pulls with adb; notes go
 * to logcat under [TAG] and into `tour/notes.txt`. The build must be `-PazmnApiFlavor=local`.
 */
@RunWith(AndroidJUnit4::class)
class LocalPurchaseTourTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    private lateinit var scenario: ActivityScenario<MainActivity>
    private lateinit var res: Resources
    private lateinit var shots: File
    private var shot = 0

    @Before
    fun setUp() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        AppOnboarding.finish(context)
        UiTestFiles.enabled = true
        shots = File(context.getExternalFilesDir(null), "tour").apply { deleteRecursively(); mkdirs() }
        scenario = ActivityScenario.launch(MainActivity::class.java)
        // The activity's own resources: Arabic, as the app draws them, whatever the emulator's locale is.
        scenario.onActivity { res = it.resources }
    }

    @After
    fun tearDown() {
        UiTestFiles.enabled = false
        scenario.close()
    }

    @Test
    fun purchaseTour() {
        assertTrue("the home screen never appeared", waitFor(desc(s(R.string.cart_title)), 90_000))
        sleep(4)
        shoot("purchase 00 home signed out")

        // Where orders go: the governorate the checkout prices shipping on, picked from the home header.
        pickGovernorate()
        assertTrue("sign-up did not return home signed in", signUp())
        addFirstProductToCart()
        checkoutToConfirm("purchase")

        fillRecipientAndAddress()
        shoot("purchase 13 checkout address filled")
        tap(text(s(R.string.place_order)))

        // A new account has no approved National ID and the server refuses the order until it has one. The refusal
        // offers the way to the identity screen, which is where a real buyer goes next.
        val identityButton = text(s(R.string.identity_title)) and hasClickAction()
        val refused = waitFor(identityButton, 30_000)
        shoot("purchase 14 order refused until identity is verified")
        if (!refused) noteScreen()
        assertTrue("the checkout did not offer the identity check after the server asked for it", refused)
        tap(identityButton)
        sleep(4)
        shoot("purchase 15 identity form")
        type(s(R.string.legal_name_hint), "اختبار الشاشات تجربة")
        type(s(R.string.national_id_hint), "29001011234567")
        tapNth(text(s(R.string.pick_image)) and hasClickAction(), 0)
        tapNth(text(s(R.string.pick_image)) and hasClickAction(), 1)
        sleep(1)
        shoot("purchase 16 identity filled")
        tap(text(s(R.string.submit_for_review)) and hasClickAction())
        val sent = waitFor(text(s(R.string.sent_for_review)), 30_000)
        shoot("purchase 17 identity sent for review")
        if (!sent) noteScreen()
        assertTrue("the identity was not sent for review", sent)

        // A staff member approves it on the web admin (tests/native-tour/staff.spec.ts), signing in with a fresh 2FA
        // code first; the screen is opened again from the account page until it says so, up to about eight minutes.
        var approved = false
        for (attempt in 0 until 30) {
            backToHome()
            openIdentityFromAccount()
            approved = waitFor(text(s(R.string.id_approved)), 6_000)
            if (approved) break
            sleep(4)
        }
        shoot("purchase 18 identity approved")
        assertTrue("the identity was not approved", approved)

        // Back to the cart, and this time the order goes through.
        backToHome()
        checkoutToConfirm("purchase again")
        fillRecipientAndAddress()
        tap(text(s(R.string.place_order)))
        val placed = waitFor(text(s(R.string.order_placed_title)), 30_000)
        shoot("purchase 19 order placed")
        if (!placed) noteScreen()
        assertTrue("the order was not placed", placed)
        tap(text(s(R.string.order_details)) and hasClickAction())
        sleep(4)
        shoot("purchase 20 order awaiting payment")

        tap(text(s(R.string.pay_now)) and hasClickAction())
        assertTrue("the payment screen shows no amount due", waitFor(text(s(R.string.amount_due)), 20_000))
        sleep(2)
        shoot("purchase 21 payment instructions")
        val amount = plainAmount(textAfter(s(R.string.amount_due)))
        note("amount due: $amount")
        tap(text(s(R.string.upload_receipt)) and hasClickAction())
        type(s(R.string.claimed_amount_hint), amount)
        sleep(1)
        shoot("purchase 22 receipt filled")
        tap(text(s(R.string.submit_receipt)) and hasClickAction())
        val submitted = waitFor(text(s(R.string.receipt_submitted)), 30_000)
        shoot("purchase 23 receipt submitted")
        if (!submitted) noteScreen()
        assertTrue("the receipt was not accepted for review", submitted)

        // Two staff members review and confirm the transfer on the web admin and the seller ships from the seller
        // dashboard; the order is opened again from «طلباتي» until the receipt button shows, up to about fifteen minutes.
        var shipped = false
        val orderRow = hasText("#", substring = true) and hasClickAction()
        for (attempt in 0 until 30) {
            backToHome()
            openTab(s(R.string.my_orders))
            if (waitFor(orderRow, 15_000)) {
                if (attempt == 0) shoot("purchase 24 orders list")
                tapNth(orderRow, 0)
                shipped = waitFor(text(s(R.string.confirm_receipt)) and hasClickAction(), 8_000)
            }
            if (shipped) break
            sleep(4)
        }
        shoot("purchase 25 order shipped")
        if (!shipped) noteScreen()
        assertTrue("the order never reached the receipt step (payment confirmed and shipped)", shipped)
        tap(text(s(R.string.confirm_receipt)) and hasClickAction())
        sleep(3)
        shoot("purchase 26 confirm receipt")
        tap(text(s(R.string.confirm_receipt)) and hasClickAction())
        sleep(5)
        shoot("purchase 27 receipt confirmed")
        back()
        sleep(4)
        shoot("purchase 28 order after receipt")

        backToHome()
        openTab(s(R.string.wallet))
        sleep(5)
        shoot("purchase 29 wallet after purchase")
    }

    // ---- The journey's shared steps ----

    /** The home header's governorate pill, then Cairo (or the first governorate) in the sheet. */
    private fun pickGovernorate() {
        val pill = text(s(R.string.select_governorate))
        if (!waitFor(pill, 15_000)) return note("no governorate pill on home")
        tap(pill)
        sleep(3)
        shoot("purchase 00a governorate sheet")
        val cairo = hasText("القاهرة") and hasClickAction()
        if (!waitFor(cairo, 45_000)) {
            // The list did not come: the sheet is closed and opened again once, as a buyer would.
            note("no Cairo in the governorate sheet; trying again")
            noteScreen()
            // The sheet's own retry when the load failed; a back press here would leave the app if the sheet is gone.
            val retry = text(s(R.string.retry))
            if (exists(retry)) tap(retry) else if (exists(pill)) tap(pill)
        }
        if (waitFor(cairo, 45_000)) tapNth(cairo, 0) else note("no Cairo in the governorate sheet")
        sleep(2)
    }

    /** A fresh account through the app's own form; the address is example.com, which no mailbox receives. */
    private fun signUp(): Boolean {
        tap(desc(s(R.string.cart_title)))
        tap(text(s(R.string.create_account)))
        sleep(2)
        shoot("purchase 01 sign-up form")
        val stamp = (System.currentTimeMillis() / 1000).toString()
        type(s(R.string.full_name_hint), "اختبار الشاشات")
        type(s(R.string.phone_only_hint), "015" + stamp.takeLast(8))
        type(s(R.string.email_hint), "uitest.$stamp@example.com")
        type(s(R.string.password_label), "StrongPass12")
        type(s(R.string.confirm_password_hint), "StrongPass12")
        shoot("purchase 02 sign-up filled")
        tap(text(s(R.string.continue_label)) and hasClickAction())
        val signedUp = waitGone(text(s(R.string.register_title)), 30_000) && waitFor(desc(s(R.string.cart_title)), 15_000)
        if (!signedUp) noteScreen()
        sleep(4)
        shoot("purchase 03 home signed in")
        return signedUp
    }

    /** The first product card on home, into the cart, then back home. */
    private fun addFirstProductToCart() {
        val card = hasTestTag("product.card")
        if (!waitFor(card, 30_000)) {
            noteScreen()
            return shoot("missing product.card")
        }
        tapNth(card, 0)
        sleep(4)
        shoot("purchase 04 product")
        tap(text(s(R.string.add_to_cart)) and hasClickAction())
        sleep(3)
        shoot("purchase 05 added to cart")
        backToHome()
    }

    /** The cart, then the checkout's three steps up to, not including, the order button. */
    private fun checkoutToConfirm(prefix: String) {
        tap(desc(s(R.string.cart_title)))
        sleep(4)
        shoot("$prefix 06 cart")
        val checkout = text(s(R.string.checkout_cta)) and hasClickAction()
        assertTrue("the cart has no enabled checkout button", waitFor(checkout and isEnabled(), 20_000))
        tap(checkout)
        sleep(5)
        shoot("$prefix 07 checkout delivery")
        val next = text(s(R.string.continue_label)) and hasClickAction() and isEnabled()
        if (!waitFor(next, 20_000)) noteScreen()
        tap(next)
        sleep(3)
        shoot("$prefix 10 checkout payment methods")
        val instapay = hasText("إنستاباي", substring = true) and hasClickAction()
        if (waitFor(instapay, 15_000)) {
            tapNth(instapay, 0)
            sleep(2)
            shoot("$prefix 11 checkout method picked")
        } else {
            note("no InstaPay row; the preselected method stays")
        }
        tap(next)
        sleep(3)
        shoot("$prefix 12 checkout confirm")
    }

    /** Account → «توثيق الهوية». */
    private fun openIdentityFromAccount() {
        tap(desc(s(R.string.account)))
        sleep(2)
        tap(text(s(R.string.identity_title)) and hasClickAction())
        sleep(3)
    }

    /**
     * Back until home's header shows (its account button is on home only). System back on home itself would leave the
     * app, so the header is looked for before every press.
     */
    private fun backToHome() {
        val header = desc(s(R.string.account)) and hasClickAction()
        for (i in 0 until 8) {
            if (exists(header)) return
            back()
            sleep(1)
        }
        if (!exists(header)) openTab(s(R.string.home))
        sleep(2)
    }

    // ---- Finding, tapping, typing ----

    private fun s(id: Int): String = res.getString(id)

    private fun text(value: String): SemanticsMatcher = hasText(value)

    private fun desc(value: String): SemanticsMatcher = hasContentDescription(value)

    private var lastLookupFailure: String? = null

    private fun exists(matcher: SemanticsMatcher): Boolean =
        runCatching { compose.onAllNodes(matcher).fetchSemanticsNodes().isNotEmpty() }
            .onFailure {
                // Said once per kind of failure: a lookup that keeps throwing looks the same as "not on screen" otherwise.
                val line = "${it.javaClass.simpleName}: ${it.message?.take(300)}"
                if (line != lastLookupFailure) { lastLookupFailure = line; note("lookup failed: $line") }
            }
            .getOrDefault(false)

    /**
     * Waits for [matcher]. A row a lazy list has not composed yet never appears by waiting, so after a short wait the
     * lists on screen are scrolled to it once, then the wait goes on.
     */
    private fun waitFor(matcher: SemanticsMatcher, timeoutMs: Long): Boolean {
        val first = minOf(timeoutMs, 3_000L)
        if (poll(matcher, first)) return true
        if (scrollTo(matcher)) return true
        return timeoutMs > first && poll(matcher, timeoutMs - first)
    }

    private fun poll(matcher: SemanticsMatcher, timeoutMs: Long): Boolean = try {
        compose.waitUntil(timeoutMs) { exists(matcher) }
        true
    } catch (_: Throwable) {
        false
    }

    private fun waitGone(matcher: SemanticsMatcher, timeoutMs: Long): Boolean = try {
        compose.waitUntil(timeoutMs) { !exists(matcher) }
        true
    } catch (_: Throwable) {
        false
    }

    /** A node a lazy list has not composed yet is brought in by scrolling the list to it. */
    private fun scrollTo(matcher: SemanticsMatcher): Boolean {
        val lists = runCatching { compose.onAllNodes(hasScrollToNodeAction()).fetchSemanticsNodes().size }.getOrDefault(0)
        for (i in 0 until lists) {
            if (runCatching { compose.onAllNodes(hasScrollToNodeAction())[i].performScrollToNode(matcher) }.isSuccess) {
                return exists(matcher)
            }
        }
        return false
    }

    private fun node(matcher: SemanticsMatcher, index: Int = 0): SemanticsNodeInteraction =
        compose.onAllNodes(matcher)[index]

    private fun tap(matcher: SemanticsMatcher) = tapNth(matcher, 0)

    /**
     * A tab of the floating bar. The bar slides away while a list scrolls down (and the tour's own search scrolls the
     * home list), and a tap on a hidden tab does nothing: the content is pulled back down first so the bar returns.
     */
    private fun openTab(label: String) {
        repeat(3) {
            runCatching { compose.onRoot().performTouchInput { swipeDown() } }
            compose.waitForIdle()
        }
        sleep(1)
        // The tab's own click action, as TalkBack triggers it: it works whether the bar is on screen or slid away.
        val tab = desc(label) and hasClickAction()
        if (!waitFor(tab, 20_000)) return tap(desc(label))
        node(tab, 0).performSemanticsAction(SemanticsActions.OnClick)
        compose.waitForIdle()
    }

    private fun tapNth(matcher: SemanticsMatcher, index: Int) {
        if (!waitFor(matcher, 20_000)) {
            note("missing to tap: $matcher")
            noteScreen()
            return shoot("missing ${matcher.description.take(40)}")
        }
        val target = node(matcher, index)
        runCatching { target.performScrollTo() }
        target.performClick()
        compose.waitForIdle()
    }

    /** The text field whose label is [label], cleared and typed into. */
    private fun type(label: String, value: String) {
        val field = hasSetTextAction() and hasText(label)
        if (!waitFor(field, 15_000)) {
            note("missing field: $label")
            return noteScreen()
        }
        val target = node(field)
        runCatching { target.performScrollTo() }
        target.performTextClearance()
        target.performTextInput(value)
        compose.waitForIdle()
    }

    /** The confirm screen asks for who receives the order and where; each field is typed only when it is empty. */
    private fun fillRecipientAndAddress() {
        fillIfPresent(s(R.string.recipient_hint), "اختبار الشاشات")
        fillIfPresent(s(R.string.phone_only_hint), "01012345678")
        fillIfPresent(s(R.string.street_hint), "شارع التحرير ١٢")
        fillIfPresent(s(R.string.city_hint), "القاهرة")
    }

    /** Typed only when the field is on screen and still empty (the second checkout reuses the first one's address). */
    private fun fillIfPresent(label: String, value: String) {
        val field = hasSetTextAction() and hasText(label)
        if (!waitFor(field, 4_000)) return
        val current = node(field).fetchSemanticsNode().config.getOrNull(SemanticsProperties.EditableText)?.text.orEmpty()
        if (current.isBlank()) type(label, value)
    }

    /** The first text drawn after [label] in reading order: the amount under «المبلغ المطلوب». */
    private fun textAfter(label: String): String {
        val texts = compose.onRoot(useUnmergedTree = true).fetchSemanticsNode().let { root ->
            val out = mutableListOf<String>()
            fun walk(node: androidx.compose.ui.semantics.SemanticsNode) {
                node.config.getOrNull(SemanticsProperties.Text)?.forEach { out += it.text }
                node.children.forEach { walk(it) }
            }
            walk(root)
            out
        }
        val at = texts.indexOfFirst { it == label }
        return if (at >= 0 && at + 1 < texts.size) texts[at + 1] else ""
    }

    // ---- Evidence ----

    private fun shoot(name: String) {
        compose.waitForIdle()
        val bitmap = InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot() ?: return note("no screenshot: $name")
        shot += 1
        File(shots, "%02d %s.png".format(shot, name.replace('/', '-'))).outputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
        }
        bitmap.recycle()
    }

    private fun note(message: String) {
        Log.i(TAG, message)
        File(shots, "notes.txt").appendText(message + "\n")
    }

    /** Every text and description on screen, for a step that did not find what it waited for. */
    private fun noteScreen() {
        val lines = mutableListOf<String>()
        runCatching {
            fun walk(node: androidx.compose.ui.semantics.SemanticsNode) {
                val t = node.config.getOrNull(SemanticsProperties.Text)?.joinToString(" ") { it.text }
                val d = node.config.getOrNull(SemanticsProperties.ContentDescription)?.joinToString(" ")
                val e = node.config.getOrNull(SemanticsProperties.EditableText)?.text
                listOfNotNull(t, d?.let { "[$it]" }, e?.let { "{$it}" }).filter { it.isNotBlank() }.takeIf { it.isNotEmpty() }
                    ?.let { lines += it.joinToString(" ") }
                node.children.forEach { walk(it) }
            }
            // Every window: a bottom sheet or dialog is a second root, and onRoot() refuses more than one.
            compose.onAllNodes(isRoot(), useUnmergedTree = true).fetchSemanticsNodes().forEachIndexed { index, root ->
                lines += "<window $index>"
                walk(root)
            }
        }.onFailure { lines += "unreadable: ${it.javaClass.simpleName} ${it.message?.take(300)}" }
        note("screen: " + lines.joinToString(" | ").take(4000))
    }

    /** System back, as the app's BackHandler receives it. */
    private fun back() {
        scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }
        compose.waitForIdle()
    }

    private fun sleep(seconds: Int) = Thread.sleep(seconds * 1000L)

    companion object {
        const val TAG = "AzmnTour"

        /** "1,033.25 ج.م" → "1033.25": Latin digits and a separator only between two digits (the dot in «ج.م» is not one). */
        fun plainAmount(text: String): String {
            val latin = text.map { c -> if (c in '٠'..'٩') '0' + (c - '٠') else c }
            val out = StringBuilder()
            for ((i, c) in latin.withIndex()) {
                when {
                    c.isDigit() -> out.append(c)
                    (c == '.' || c == '٫') && i > 0 && latin[i - 1].isDigit() && i + 1 < latin.size && latin[i + 1].isDigit() -> out.append('.')
                }
            }
            return out.toString()
        }
    }
}
