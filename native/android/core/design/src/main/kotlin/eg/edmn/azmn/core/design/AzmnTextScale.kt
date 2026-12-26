package eg.edmn.azmn.core.design

/**
 * The range the app lets the reader's text size reach, clamped exactly as the Flutter app clamps it.
 *
 * `apps/customer_mobile/lib/src/app.dart:28` wraps the whole app in
 * `MediaQuery(textScaler: MediaQuery.textScalerOf(context).clamp(minScaleFactor: 0.85, maxScaleFactor: 1.35))`, so no
 * screen in the product has ever drawn text outside 85%-135% of its size. Compose reads the system font scale straight
 * from `Density.fontScale`, so the clamp is applied to that in [AzmnTheme].
 */
object AzmnTextScale {
    /** Flutter's `minScaleFactor`. */
    const val Min: Float = 0.85f

    /** Flutter's `maxScaleFactor`. */
    const val Max: Float = 1.35f

    /** The system scale, held inside the range the product draws in. */
    fun clamp(scale: Float): Float = scale.coerceIn(Min, Max)
}
