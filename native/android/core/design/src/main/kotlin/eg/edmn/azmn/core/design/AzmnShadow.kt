package eg.edmn.azmn.core.design

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * `EdmnShadows.card` and `EdmnShadows.floating` for Compose.
 *
 * The board's tokens are `0x0F0B1340` (6% navy, blur 12, offset (0, 4)) for a card and `0x1F0B1340` (12%, blur 20,
 * offset (0, 6)) for a floating bar. `Modifier.shadow` is not used: it draws a Material elevation shadow, which is a
 * different picture from Flutter's `BoxShadow`, so the shadow is painted by hand with Flutter's own blur radius.
 *
 * The shadow goes on the filled shape, never on the view that holds it, so a transparent gap does not cast one.
 */
fun Modifier.azmnCardShadow(radius: Dp = AzmnRadii.chip): Modifier =
    azmnShadow(blur = 12.dp, dy = 4.dp, argb = 0x0F0B1340, radius = radius)

/** `EdmnShadows.floating`: the tab bar and the bars that float above the content. */
fun Modifier.azmnFloatingShadow(radius: Dp = AzmnRadii.card): Modifier =
    azmnShadow(blur = 20.dp, dy = 6.dp, argb = 0x1F0B1340, radius = radius)

/**
 * Flutter's blur radius straight through: `setShadowLayer` takes the same sigma `BoxShadow.blurRadius` does, so no
 * conversion is needed on this platform.
 */
fun Modifier.azmnShadow(blur: Dp, dy: Dp, argb: Int, radius: Dp): Modifier = drawBehind {
    drawIntoCanvas { canvas ->
        val paint = Paint()
        val framework = paint.asFrameworkPaint()
        framework.color = android.graphics.Color.TRANSPARENT
        framework.setShadowLayer(blur.toPx(), 0f, dy.toPx(), argb)
        canvas.nativeCanvas.drawRoundRect(
            0f,
            0f,
            size.width,
            size.height,
            radius.toPx(),
            radius.toPx(),
            paint,
        )
    }
}
