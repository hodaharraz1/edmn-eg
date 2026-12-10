import CoreGraphics

/// The floating bar's hide-on-scroll rule, in one place so it can be tested without a view.
///
/// `packages/edmn_design/lib/src/components/floating_nav.dart:166-240` (`EdmnFloatingNavShell`): only vertical travel
/// counts, the bar hides after 48 of accumulated downward travel and comes back after 24 upward, a change of direction
/// starts the count again, and the bar is always shown at the top of the scroll and on a tab change.
public struct AzmnNavBarScroll: Equatable {
    /// Downward travel that hides the bar.
    public static let hideAfter: CGFloat = 48
    /// Upward travel that brings it back.
    public static let showAfter: CGFloat = 24

    public private(set) var accumulated: CGFloat = 0
    public private(set) var hidden = false

    public init() {}

    /// One scroll delta. Horizontal movement is ignored, as Flutter ignores it.
    public mutating func scroll(delta: CGFloat, vertical: Bool = true) {
        guard vertical, delta != 0 else { return }
        if accumulated != 0, (delta < 0) != (accumulated < 0) {
            accumulated = 0
        }
        accumulated += delta
        if accumulated > Self.hideAfter {
            hidden = true
        } else if accumulated < -Self.showAfter {
            hidden = false
        }
    }

    /// The scroll stopped: at the top the bar is always shown.
    public mutating func end(pixels: CGFloat, minExtent: CGFloat) {
        guard pixels <= minExtent else { return }
        show()
    }

    /// A tab change always shows the bar.
    public mutating func tabChanged() {
        show()
    }

    /// Shows the bar and starts the count again.
    public mutating func show() {
        hidden = false
        accumulated = 0
    }
}
