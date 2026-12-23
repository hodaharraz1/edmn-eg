package eg.edmn.azmn.core.design

import android.provider.Settings
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

/** One tab of the floating bar: the two Material codepoints it draws and the string it names. */
data class AzmnFloatingTabItem(
    val glyph: Int,
    val activeGlyph: Int,
    val label: String,
    val badge: Int = 0,
)

/** The bar's own height, before its margins: `EdmnMotionNavigation.barHeight`. */
val AzmnFloatingTabBarHeight = 64.dp

/**
 * The floating navigation bar, drawn to the same numbers as the Flutter one (`EdmnMotionNavigation` in
 * `packages/edmn_design/lib/src/motion/motion_navigation.dart`): a 64dp pill inset by `md` on each side and `sm` above
 * the system bars, a 44dp circle behind the active tab that travels to the tapped tab over 460ms on the same cubic, and
 * a label that goes from SemiBold to ExtraBold when its tab is active.
 *
 * One difference from Flutter is a platform one: Compose has no backdrop blur that samples what is behind a composable,
 * so the pill's 82% surface sits over the screen background instead of over blurred content. Nothing else changes.
 *
 * `hidden` is the hide-on-scroll state from `AzmnNavBarScroll`: while it is hidden the bar slides away by 1.6 times its
 * own height and fades out over 550ms, and it takes no taps, as `EdmnFloatingNavShell` does in Flutter.
 */
@Composable
fun AzmnFloatingTabBar(
    items: List<AzmnFloatingTabItem>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    hidden: Boolean = false,
) {
    val travel by animateFloatAsState(
        targetValue = selectedIndex.toFloat(),
        animationSpec = tween(durationMillis = 460, easing = CubicBezierEasing(0.45f, 0.05f, 0.25f, 1f)),
        label = "navCircle",
    )
    // 550ms on the two Flutter curves, and no animation at all when the system's animator duration scale is 0, which is
    // what `MediaQuery.disableAnimationsOf` reports in Flutter.
    val context = LocalContext.current
    val animatorScale = remember(context) {
        Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f)
    }
    val durationMillis = if (animatorScale == 0f) 0 else 550
    // easeInOutCubic = cubic(0.645, 0.045, 0.355, 1) for the slide, easeInOut = cubic(0.42, 0, 0.58, 1) for the fade.
    val slide by animateFloatAsState(
        targetValue = if (hidden) 1f else 0f,
        animationSpec = tween(durationMillis = durationMillis, easing = CubicBezierEasing(0.645f, 0.045f, 0.355f, 1f)),
        label = "navSlide",
    )
    val fade by animateFloatAsState(
        targetValue = if (hidden) 0f else 1f,
        animationSpec = tween(durationMillis = durationMillis, easing = CubicBezierEasing(0.42f, 0f, 0.58f, 1f)),
        label = "navFade",
    )
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    BoxWithConstraints(
        modifier
            .fillMaxWidth()
            // 1.6 x the bar's own height, as Flutter's AnimatedSlide(offset = Offset(0, 1.6)). The layer sits first in the
            // chain, so `size` is the bar with its own margins and system-bar inset, which is what Flutter's 1.6 covers.
            .graphicsLayer {
                translationY = slide * size.height * 1.6f
                alpha = fade
            }
            .windowInsetsPadding(WindowInsets.navigationBars)
            .padding(start = AzmnSpacing.md, end = AzmnSpacing.md, bottom = AzmnSpacing.sm)
            .height(AzmnFloatingTabBarHeight)
            .azmnFloatingShadow(radius = AzmnFloatingTabBarHeight / 2)
            .clip(CircleShape)
            .background(AzmnColors.surface.copy(alpha = 0.82f))
            .border(width = 1.dp, color = AzmnColors.surface.copy(alpha = 0.9f), shape = CircleShape)
            // Six items no longer fit edge to edge: the pill's round ends cut the outer labels and the active circle
            // touched the rim. The slots and the circle are laid out inside this margin, the pill is drawn around it.
            .padding(horizontal = AzmnSpacing.xs),
    ) {
        val slot = if (items.isEmpty()) 0.dp else (maxWidth - 2.dp) / items.size
        // FIX-TABBAR-RTL-01: the circle is placed from the middle of the bar (`azmnTabBarCircleOffsetFromCentre`) inside a
        // centred box, so the right-to-left layout cannot move it a second time. Before this the index flip and the
        // direction-aware `Alignment.TopStart` placement both moved it, and in Arabic it sat on the wrong tab.
        val circleOffsetPx = with(LocalDensity.current) {
            azmnTabBarCircleOffsetFromCentre(
                index = travel,
                count = items.size,
                widthPx = maxWidth.toPx(),
                slotPx = slot.toPx(),
                insetPx = 1.dp.toPx(),
                rtl = rtl,
            )
        }
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
            Box(
                Modifier
                    // `absoluteOffset`, not `offset`: `offset` mirrors x in a right-to-left layout, and the index is
                    // already flipped once in `azmnTabBarCircleOffsetFromCentre`, so the circle landed on the opposite
                    // tab in Arabic. This places it in screen terms, as Flutter's `Positioned(left:)` does.
                    .absoluteOffset {
                        IntOffset(x = circleOffsetPx.roundToInt(), y = 2.dp.roundToPx())
                    }
                    .size(44.dp)
                    .clip(CircleShape)
                    .background(AzmnColors.primary),
            )
            Row(Modifier.fillMaxSize()) {
                items.forEachIndexed { index, item ->
                    val selected = index == selectedIndex
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                            .clickable(
                                interactionSource = remember { MutableInteractionSource() },
                                indication = null,
                                // Flutter's IgnorePointer(ignoring: !_visible): a hidden bar takes no taps.
                                enabled = !hidden,
                            ) { onSelect(index) }
                            .semantics {
                                this.selected = selected
                                contentDescription = item.label
                            },
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center,
                    ) {
                        Box(Modifier.size(44.dp), contentAlignment = Alignment.Center) {
                            val iconSize = with(LocalDensity.current) { AzmnSizes.icon.toSp() }
                            Text(
                                text = AzmnIcons.glyph(if (selected) item.activeGlyph else item.glyph),
                                style = TextStyle(
                                    fontFamily = AzmnIcons.fontFamily,
                                    fontSize = iconSize,
                                    color = if (selected) AzmnColors.accent else AzmnColors.sunburstText,
                                ),
                            )
                            if (item.badge > 0) {
                                Box(
                                    Modifier
                                        .align(Alignment.TopEnd)
                                        .offset(x = 2.dp, y = 4.dp)
                                        .clip(CircleShape)
                                        .background(AzmnColors.brandRed)
                                        .padding(horizontal = 4.dp),
                                ) {
                                    Text(
                                        text = item.badge.toString(),
                                        style = AzmnType.caption.toTextStyle().copy(
                                            color = AzmnColors.onPrimary,
                                            fontWeight = FontWeight.W700,
                                        ),
                                    )
                                }
                            }
                        }
                        Text(
                            text = item.label,
                            style = AzmnType.caption.toTextStyle().copy(
                                color = AzmnColors.sunburstText,
                                fontWeight = if (selected) FontWeight.W800 else FontWeight.W600,
                            ),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }
        }
    }
}
