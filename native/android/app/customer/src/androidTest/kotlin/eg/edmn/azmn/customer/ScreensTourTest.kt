package eg.edmn.azmn.customer

import android.content.Context
import android.content.res.Resources
import android.graphics.Bitmap
import android.util.Log
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeDown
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
 * The screens a buyer sees before signing in, in Arabic and then in English, photographed into `tour-screens/`:
 * home, the governorate sheet, the four tabs, a product, the empty cart, a search with results and one with none,
 * the sign-in and sign-up forms. The purchase tour (LocalPurchaseTourTest) covers the signed-in journey in Arabic; this
 * one is what lets the two languages be compared screen by screen.
 *
 * Same local server as the purchase tour (10.0.2.2:3000, demo seed); it signs no one up and changes no data.
 */
@RunWith(AndroidJUnit4::class)
class ScreensTourTest {
    @get:Rule
    val compose = createEmptyComposeRule()

    private lateinit var scenario: ActivityScenario<MainActivity>
    private lateinit var res: Resources
    private lateinit var shots: File
    private var language = AppLanguage.FALLBACK
    private var shot = 0

    @Before
    fun setUp() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        AppOnboarding.finish(context)
        UiTestFiles.enabled = true
        shots = File(context.getExternalFilesDir(null), "tour-screens").apply { mkdirs() }
    }

    @After
    fun tearDown() {
        UiTestFiles.enabled = false
        if (::scenario.isInitialized) scenario.close()
        AppLanguage.save(ApplicationProvider.getApplicationContext(), AppLanguage.FALLBACK)
    }

    @Test
    fun arabicScreens() = screens(AppLanguage.FALLBACK)

    @Test
    fun englishScreens() = screens(AppLanguage.ENGLISH)

    private fun screens(code: String) {
        language = code
        AppLanguage.save(ApplicationProvider.getApplicationContext(), code)
        scenario = ActivityScenario.launch(MainActivity::class.java)
        scenario.onActivity { res = it.resources }
        assertTrue("[$code] the home screen never appeared", waitFor(desc(s(R.string.cart_title)), 90_000))
        // The app draws in the language it was told, not the emulator's.
        assertTrue("[$code] the app is not speaking $code", res.configuration.locales[0].language == code)
        // The rails load after the header: the shot waits for the first product card (run 52732592874's Arabic home
        // was all loading placeholders).
        if (!poll(hasTestTag("product.card"), 30_000)) note("[$code] home had no product card after 30 s")
        sleep(3)
        shoot("home")

        val pill = text(s(R.string.select_governorate))
        if (waitFor(pill, 10_000)) {
            tap(pill)
            sleep(5)
            shoot("governorate sheet")
            // The sheet is its own window: a back press reaches the activity under it and leaves the app, so the
            // sheet is closed the way a buyer closes it, by picking Cairo.
            val cairo = hasText(if (code == AppLanguage.ENGLISH) "Cairo" else "القاهرة") and hasClickAction()
            if (waitFor(cairo, 20_000)) tapNth(cairo, 0) else note("[$code] no Cairo in the governorate sheet")
            sleep(2)
            shoot("home with governorate")
        }

        val card = hasTestTag("product.card")
        if (waitFor(card, 30_000)) {
            tapNth(card, 0)
            // The product's own call answered in 0.4 s but the shot at 5 s still showed placeholders in Arabic.
            sleep(8)
            shoot("product")
            backToHome()
        } else {
            note("[$code] no product card on home")
        }

        tap(desc(s(R.string.cart_title)))
        sleep(3)
        shoot("cart empty")
        backToHome()

        search("سامسونج", "search results")
        search("zzqqxxnothing", "search no results")

        for ((label, name) in listOf(
            R.string.services_tab to "tab services",
            R.string.my_orders to "tab orders signed out",
            R.string.wallet to "tab wallet signed out",
        )) {
            openTab(s(label))
            sleep(3)
            shoot(name)
            // A signed-out tab can open the sign-in screen over the bar; one back press returns to the tabs.
            if (!exists(desc(s(R.string.home)) and hasClickAction())) back()
        }
        openTab(s(R.string.home))
        sleep(2)

        tap(desc(s(R.string.account)))
        sleep(3)
        shoot("account signed out")
        val signIn = text(s(R.string.sign_in)) and hasClickAction()
        if (waitFor(signIn, 10_000)) {
            tap(signIn)
            sleep(2)
            shoot("sign in")
            back()
        }
        val create = text(s(R.string.create_account)) and hasClickAction()
        if (waitFor(create, 10_000)) {
            tap(create)
            sleep(2)
            shoot("sign up")
        }
        backToHome()
    }

    /** The home search field, a query, then its results. */
    private fun search(query: String, name: String) {
        backToHome()
        val field = hasSetTextAction()
        // The home pill's hint cycles through four example searches.
        val box = listOf(R.string.search_hint_phones, R.string.search_hint_watches, R.string.search_hint_consoles, R.string.search_hint_appliances)
            .map { text(s(it)) }.reduce { a, b -> a or b } and hasClickAction()
        if (!waitFor(box, 10_000)) return note("[$language] no search box on home")
        tap(box)
        sleep(1)
        if (!waitFor(field, 10_000)) return note("[$language] the search box took no text")
        compose.onAllNodes(field)[0].performTextInput(query)
        compose.onAllNodes(field)[0].performImeAction()
        // Results, or the empty state, replace the loading rows; the shot is taken either way.
        val settled = poll(hasTestTag("product.card") or hasText(s(R.string.no_products_title)), 20_000)
        if (!settled) note("[$language] search \"$query\" still loading after 20 s")
        // The search is sent, so the keyboard has done its job: a buyer looking at the results has put it away, and
        // with it open it covered half the results in the screenshot.
        scenario.onActivity {
            androidx.core.view.WindowCompat.getInsetsController(it.window, it.window.decorView)
                .hide(androidx.core.view.WindowInsetsCompat.Type.ime())
        }
        sleep(2)
        shoot(name)
    }

    // ---- Finding, tapping ----

    private fun s(id: Int): String = res.getString(id)
    private fun text(value: String): SemanticsMatcher = hasText(value)
    private fun desc(value: String): SemanticsMatcher = hasContentDescription(value)

    private fun exists(matcher: SemanticsMatcher): Boolean =
        runCatching { compose.onAllNodes(matcher).fetchSemanticsNodes().isNotEmpty() }.getOrDefault(false)

    private fun waitFor(matcher: SemanticsMatcher, timeoutMs: Long): Boolean {
        if (poll(matcher, minOf(timeoutMs, 3_000L))) return true
        val lists = runCatching { compose.onAllNodes(hasScrollToNodeAction()).fetchSemanticsNodes().size }.getOrDefault(0)
        for (i in 0 until lists) {
            if (runCatching { compose.onAllNodes(hasScrollToNodeAction())[i].performScrollToNode(matcher) }.isSuccess && exists(matcher)) return true
        }
        return timeoutMs > 3_000L && poll(matcher, timeoutMs - 3_000L)
    }

    private fun poll(matcher: SemanticsMatcher, timeoutMs: Long): Boolean = try {
        compose.waitUntil(timeoutMs) { exists(matcher) }
        true
    } catch (_: Throwable) {
        false
    }

    private fun tap(matcher: SemanticsMatcher) = tapNth(matcher, 0)

    private fun tapNth(matcher: SemanticsMatcher, index: Int) {
        if (!waitFor(matcher, 20_000)) return note("[$language] missing to tap: ${matcher.description.take(80)}")
        val target = compose.onAllNodes(matcher)[index]
        runCatching { target.performScrollTo() }
        target.performClick()
        compose.waitForIdle()
    }

    /** A tab of the floating bar, by its own click action, so a bar slid away by scrolling still answers. */
    private fun openTab(label: String) {
        repeat(3) {
            runCatching { compose.onRoot().performTouchInput { swipeDown() } }
            compose.waitForIdle()
        }
        val tab = desc(label) and hasClickAction()
        if (!waitFor(tab, 20_000)) return note("[$language] no tab: $label")
        compose.onAllNodes(tab)[0].performSemanticsAction(SemanticsActions.OnClick)
        compose.waitForIdle()
    }

    private fun back() {
        scenario.onActivity { it.onBackPressedDispatcher.onBackPressed() }
        compose.waitForIdle()
        sleep(1)
    }

    /** Back until home's account button shows; system back on home itself would leave the app. */
    private fun backToHome() {
        val header = desc(s(R.string.account)) and hasClickAction()
        for (i in 0 until 8) {
            if (exists(header)) return
            back()
        }
    }

    // ---- Evidence ----

    private fun shoot(name: String) {
        compose.waitForIdle()
        val bitmap = InstrumentationRegistry.getInstrumentation().uiAutomation.takeScreenshot() ?: return note("no screenshot: $name")
        shot += 1
        File(shots, "%s %02d %s.png".format(language, shot, name)).outputStream().use {
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)
        }
        bitmap.recycle()
    }

    private fun note(message: String) {
        Log.i(TAG, message)
        File(shots, "notes.txt").appendText(message + "\n")
    }

    private fun sleep(seconds: Int) = Thread.sleep(seconds * 1000L)

    companion object {
        const val TAG = "AzmnScreens"
    }
}
