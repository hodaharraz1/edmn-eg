package eg.edmn.azmn.customer

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import kotlinx.coroutines.launch

/**
 * The board's "البداية": three pages, the dots, the white start pill and the sign-in link, on the brand gradient.
 * Flutter draws the same screen in `apps/customer_mobile/lib/src/features/auth/splash_onboarding.dart`
 * (`OnboardingScreen`), with the same three titles, the same buttons in the same order and the same generated words.
 */
@Composable
fun OnboardingScreen(onFinish: (Boolean) -> Unit) {
    val pager = rememberPagerState { 3 }
    val scope = rememberCoroutineScope()
    val titles = listOf(
        R.string.onboarding_shop_title,
        R.string.onboarding_protect_title,
        R.string.onboarding_deal_title,
    )
    val last = pager.currentPage == titles.lastIndex

    Box(Modifier.fillMaxSize()) {
        AzmnBrandBackground()
        Column(Modifier.fillMaxSize().padding(horizontal = AzmnSpacing.xl)) {
            Row(Modifier.fillMaxWidth().padding(top = AzmnSpacing.sm), horizontalArrangement = Arrangement.End) {
                TextButton(onClick = { onFinish(false) }) {
                    Text(
                        text = stringResource(R.string.skip),
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.onPrimary,
                    )
                }
            }
            HorizontalPager(state = pager, modifier = Modifier.weight(1f)) { page ->
                Column(
                    modifier = Modifier.fillMaxSize(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    AzmnMarketLockup(height = 150.dp)
                    Spacer(Modifier.height(AzmnSpacing.xxl))
                    Text(
                        text = stringResource(titles[page]),
                        style = AzmnType.pageTitle.toTextStyle().copy(fontSize = 28.sp),
                        color = AzmnColors.onPrimary,
                        textAlign = TextAlign.Center,
                    )
                }
            }
            AzmnPageDots(count = titles.size, index = pager.currentPage, onDark = true)
            Spacer(Modifier.height(AzmnSpacing.xl))
            AzmnPrimaryButton(
                label = stringResource(if (last) R.string.start_now else R.string.next),
                color = AzmnColors.surface,
                contentColor = AzmnColors.primary,
            ) {
                if (last) onFinish(false) else scope.launch { pager.animateScrollToPage(pager.currentPage + 1) }
            }
            Spacer(Modifier.height(AzmnSpacing.sm))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = stringResource(R.string.have_account),
                    style = AzmnType.body.toTextStyle(),
                    color = AzmnColors.onPrimary,
                )
                TextButton(onClick = { onFinish(true) }) {
                    Text(
                        text = stringResource(R.string.sign_in),
                        style = AzmnType.bodyStrong.toTextStyle(),
                        color = AzmnColors.accent,
                        textDecoration = TextDecoration.Underline,
                    )
                }
            }
            Spacer(Modifier.height(AzmnSpacing.md))
        }
    }
}

/** `EdmnPageDots`: one 8 dp circle per page, the current one in white and the rest in the accent, three points apart. */
@Composable
fun AzmnPageDots(count: Int, index: Int, onDark: Boolean = false) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.Center,
    ) {
        repeat(count) { dot ->
            Box(
                Modifier
                    .padding(horizontal = 3.dp)
                    .size(8.dp)
                    .clip(CircleShape)
                    .background(
                        when {
                            dot == index && onDark -> AzmnColors.onPrimary
                            dot == index -> AzmnColors.primary
                            onDark -> AzmnColors.accent
                            else -> AzmnColors.disabled
                        }
                    )
            )
        }
    }
}

/**
 * The onboarding flag, kept the way the language choice is kept (`AppLanguage`): one boolean in the app's own
 * SharedPreferences, so the app remembers that the buyer has already seen the board's three pages.
 */
object AppOnboarding {
    private const val PREFS = "azmn.customer"
    private const val KEY = "onboarded"

    fun isOnboarded(context: Context): Boolean =
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY, false)

    fun finish(context: Context) {
        context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY, true).apply()
    }
}
