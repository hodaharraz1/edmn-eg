package eg.edmn.azmn.core.design

/**
 * Where the floating bar's 44dp circle sits. Flutter places it with `Positioned(left:)`
 * (`packages/edmn_design/lib/src/motion/motion_navigation.dart:133`), which no layout direction can move, and `centerOf`
 * (`:107`) flips the index exactly once. Both native bars flipped the index *and* let a direction-aware container place the
 * circle (`Alignment.TopStart`, SwiftUI `.topLeading`), so in Arabic the two mirrors cancelled and the circle sat on the
 * wrong tab. These functions return the offset from the bar's own middle, which a centred container reproduces identically
 * in both directions. `index` is a Float because the bar animates between two tabs.
 */
internal fun azmnTabBarDrawnIndex(index: Float, count: Int, rtl: Boolean): Float =
    if (count <= 0) 0f else if (rtl) (count - 1).toFloat() - index else index

/** The circle's centre from the bar's leading edge: Flutter's `centerOf`, `motion_navigation.dart:107`. */
internal fun azmnTabBarCircleCentre(
    index: Float,
    count: Int,
    slotPx: Float,
    insetPx: Float,
    rtl: Boolean,
): Float = if (count <= 0) 0f else slotPx * azmnTabBarDrawnIndex(index, count, rtl) + slotPx / 2f + insetPx

/**
 * The same centre as an offset from the middle of a bar `widthPx` wide. A centred container applies this without mirroring
 * it again, which is the fix: the only direction-dependent step left is the single index flip above.
 */
internal fun azmnTabBarCircleOffsetFromCentre(
    index: Float,
    count: Int,
    widthPx: Float,
    slotPx: Float,
    insetPx: Float,
    rtl: Boolean,
): Float = azmnTabBarCircleCentre(index, count, slotPx, insetPx, rtl) - widthPx / 2f
