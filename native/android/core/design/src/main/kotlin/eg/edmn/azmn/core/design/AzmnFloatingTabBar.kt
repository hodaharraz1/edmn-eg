package eg.edmn.azmn.core.design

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
 */
@Composable
fun AzmnFloatingTabBar(
    items: List<AzmnFloatingTabItem>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val travel by animateFloatAsState(
        targetValue = selectedIndex.toFloat(),
        animationSpec = tween(durationMillis = 460, easing = CubicBezierEasing(0.45f, 0.05f, 0.25f, 1f)),
        label = "navCircle",
    )
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    BoxWithConstraints(
        modifier
            .fillMaxWidth()
            .windowInsetsPadding(WindowInsets.navigationBars)
            .padding(start = AzmnSpacing.md, end = AzmnSpacing.md, bottom = AzmnSpacing.sm)
            .height(AzmnFloatingTabBarHeight)
            .azmnFloatingShadow(radius = AzmnFloatingTabBarHeight / 2)
            .clip(CircleShape)
            .background(AzmnColors.surface.copy(alpha = 0.82f))
            .border(width = 1.dp, color = AzmnColors.surface.copy(alpha = 0.9f), shape = CircleShape),
    ) {
        val slot = if (items.isEmpty()) 0.dp else (maxWidth - 2.dp) / items.size
        val circleCentre = { index: Float ->
            val drawn = if (rtl) items.size - 1 - index else index
            slot * drawn + slot / 2 + 1.dp
        }
        Box(Modifier.fillMaxSize()) {
            Box(
                Modifier
                    .offset {
                        IntOffset(x = (circleCentre(travel) - 22.dp).roundToPx(), y = 2.dp.roundToPx())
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
