package eg.edmn.azmn.core.design

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * `EdmnShadows.card` and `EdmnShadows.floating` for Compose.
 *
 * The board's tokens are `0x0F0B1340` (6% navy, blur 12, offset (0, 4)) for a card and `0x1F0B1340` (12%, blur 20,
 * offset (0, 6)) for a floating bar. `Modifier.shadow` is not used: it draws a Material elevation shadow, which is a
 * different picture from Flutter's `BoxShadow`, so the shadow is painted with Flutter's own blur radius instead.
 *
 * The shadow goes on the filled shape, never on the view that holds it, so a transparent gap does not cast one.
 */
fun Modifier.azmnCardShadow(radius: Dp = AzmnRadii.chip): Modifier =
    azmnShadow(blur = 12.dp, dy = 4.dp, argb = 0x0F0B1340, radius = radius)

/** `EdmnShadows.floating`: the tab bar and the bars that float above the content. */
fun Modifier.azmnFloatingShadow(radius: Dp = AzmnRadii.card): Modifier =
    azmnShadow(blur = 20.dp, dy = 6.dp, argb = 0x1F0B1340, radius = radius)

/**
 * Flutter's blur radius straight through, painted on a software canvas.
 *
 * `Canvas.setShadowLayer` is honoured for text on a hardware-accelerated canvas but ignored for shapes, which would draw
 * no shadow at all. So the shape is drawn once into an offscreen bitmap with a software `android.graphics.Canvas`, where
 * the shadow layer is real, and that bitmap is what the modifier draws. The work happens in `drawWithCache`, so it is
 * redone only when the size changes, not on every frame.
 */
fun Modifier.azmnShadow(blur: Dp, dy: Dp, argb: Int, radius: Dp): Modifier = drawWithCache {
    val blurPx = blur.toPx()
    val dyPx = dy.toPx()
    val radiusPx = radius.toPx()
    // The blur spreads past the shape on every side, and the offset adds to the bottom.
    val pad = blurPx + 2f
    val width = (size.width + pad * 2f).toInt().coerceAtLeast(1)
    val height = (size.height + pad * 2f + dyPx).toInt().coerceAtLeast(1)
    val bitmap = android.graphics.Bitmap.createBitmap(width, height, android.graphics.Bitmap.Config.ARGB_8888)
    val software = android.graphics.Canvas(bitmap)
    val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
        color = android.graphics.Color.TRANSPARENT
        setShadowLayer(blurPx, 0f, dyPx, argb)
    }
    software.drawRoundRect(pad, pad, pad + size.width, pad + size.height, radiusPx, radiusPx, paint)
    val image = bitmap.asImageBitmap()
    onDrawBehind { drawImage(image, topLeft = Offset(-pad, -pad)) }
}
