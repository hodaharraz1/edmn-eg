import CoreGraphics

/// Where the floating tab bar's 44pt circle sits, in the one coordinate system the layout direction cannot mirror twice.
///
/// The Flutter bar places the circle with `Positioned(left:)` (`packages/edmn_design/lib/src/motion/motion_navigation.dart:133`),
/// which is absolute: no layout direction moves it, and `centerOf` flips the index exactly once (`:107`). Both native bars
/// flipped the index *and* let a direction-aware container place the circle (SwiftUI `.topLeading`, Compose `Alignment.TopStart`),
/// so in Arabic the two mirrors cancelled into a circle that sat on the wrong tab. These helpers return the offset from the
/// bar's own middle, which a centred container reproduces identically in both directions.
public enum AzmnTabBarGeometry {
    /// The slot the circle is drawn in: `index` counted from the leading edge, flipped once for a right-to-left bar.
    /// `index` is a Double because the bar animates between two tabs.
    public static func drawnIndex(index: Double, count: Int, rtl: Bool) -> Double {
        guard count > 0 else { return 0 }
        return rtl ? Double(count - 1) - index : index
    }

    /// The circle's centre measured from the bar's leading edge: Flutter's `centerOf`, `motion_navigation.dart:107`.
    public static func circleCentre(index: Double, count: Int, slot: CGFloat, inset: CGFloat, rtl: Bool) -> CGFloat {
        guard count > 0 else { return 0 }
        return slot * CGFloat(drawnIndex(index: index, count: count, rtl: rtl)) + slot / 2 + inset
    }

    /// The same centre as an offset from the middle of a bar `width` wide. A centred container applies this without
    /// mirroring it again, which is the fix: the only direction-dependent step left is the single index flip above.
    public static func circleOffsetFromCentre(
        index: Double,
        count: Int,
        width: CGFloat,
        slot: CGFloat,
        inset: CGFloat,
        rtl: Bool
    ) -> CGFloat {
        circleCentre(index: index, count: count, slot: slot, inset: inset, rtl: rtl) - width / 2
    }
}
