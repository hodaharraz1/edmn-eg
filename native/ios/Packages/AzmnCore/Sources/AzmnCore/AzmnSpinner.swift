import SwiftUI

/// Flutter's indeterminate `CircularProgressIndicator`: the geometry and the motion, not an approximation of them.
///
/// Every number comes from `packages/flutter/lib/src/material/progress_indicator.dart` in the pinned SDK 3.47.8. The full
/// cycle is `1333 * 2222` ms: the path advances once per 1333 ms and the ring turns once per 2222 ms. The head sweeps the
/// first half of each path cycle and the tail the second half, both on `Curves.fastOutSlowIn`, so the arc grows and
/// shrinks instead of holding one length. It is `max((head - tail) * 3/2 * pi, 0.001)` long and starts at
/// `-pi/2 + tail * 3/2 * pi + rotation * 2 * pi + offset * pi/2`. The stroke cap is square.
public enum AzmnSpinnerGeometry {
    /// One path per 1333 ms: `_kIndeterminateCircularDuration ~/ 1333`.
    public static let pathCycle: Double = 1.333
    /// One turn of the ring per 2222 ms: `_kIndeterminateCircularDuration ~/ 2222`.
    public static let rotationCycle: Double = 2.222
    /// The longest the arc gets: `3/2 * pi`, 270 degrees.
    public static let maxSweep: Double = 3 * Double.pi / 2
    /// `kMinArcSweep`, the sliver the arc keeps at the moment the head meets the tail.
    public static let minSweep: Double = 0.001

    /// `Curves.fastOutSlowIn`: the cubic Bezier (0.4, 0, 0.2, 1), solved for `x` and read on `y`.
    public static func fastOutSlowIn(_ x: Double) -> Double {
        let x1 = 0.4, y1 = 0.0, x2 = 0.2, y2 = 1.0
        var lower = 0.0
        var upper = 1.0
        for _ in 0 ..< 60 {
            let mid = (lower + upper) / 2
            let bx = 3 * (1 - mid) * (1 - mid) * mid * x1 + 3 * (1 - mid) * mid * mid * x2 + mid * mid * mid
            if bx < x { lower = mid } else { upper = mid }
        }
        let t = (lower + upper) / 2
        return 3 * (1 - t) * (1 - t) * t * y1 + 3 * (1 - t) * t * t * y2 + t * t * t
    }

    /// The head and the tail inside one path cycle: `Interval(0.0, 0.5)` and `Interval(0.5, 1.0)` on the same curve.
    public static func headTail(pathProgress: Double) -> (head: Double, tail: Double) {
        let progress = min(max(pathProgress, 0), 1)
        let head = fastOutSlowIn(min(progress, 0.5) / 0.5)
        let tail = fastOutSlowIn(max(progress - 0.5, 0) / 0.5)
        return (head, tail)
    }

    /// Where the arc starts and how far it runs, in radians, at an elapsed time in seconds.
    public static func arc(elapsed: Double) -> (start: Double, sweep: Double) {
        let path = (elapsed / pathCycle).truncatingRemainder(dividingBy: 1)
        let rotation = (elapsed / rotationCycle).truncatingRemainder(dividingBy: 1)
        let (head, tail) = headTail(pathProgress: path)
        let sweep = max((head - tail) * maxSweep, minSweep)
        let start = -Double.pi / 2 + tail * maxSweep + rotation * 2 * Double.pi + path * Double.pi / 2
        return (start, sweep)
    }
}

/// The spinner itself: one arc with a square cap, redrawn every frame from the geometry above.
///
/// The defaults are Flutter's own for a bare `CircularProgressIndicator()`: 36 across and a 4 stroke, in the colour of
/// `progressIndicatorTheme` (`packages/edmn_design/lib/src/theme.dart:143-145`, `EdmnColors.primary`). The button and
/// splash call sites pass their own numbers, exactly as their Flutter counterparts do.
public struct AzmnSpinner: View {
    public var size: CGFloat
    public var stroke: CGFloat
    public var color: Color

    public init(size: CGFloat = 36, stroke: CGFloat = 4, color: Color = AzmnColors.primary) {
        self.size = size
        self.stroke = stroke
        self.color = color
    }

    public var body: some View {
        TimelineView(.animation) { context in
            Canvas { graphics, canvasSize in
                let arc = AzmnSpinnerGeometry.arc(elapsed: context.date.timeIntervalSinceReferenceDate)
                let radius = (min(canvasSize.width, canvasSize.height) - stroke) / 2
                var path = Path()
                path.addArc(
                    center: CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2),
                    radius: radius,
                    startAngle: .radians(arc.start),
                    endAngle: .radians(arc.start + arc.sweep),
                    clockwise: false
                )
                graphics.stroke(
                    path,
                    with: .color(color),
                    style: StrokeStyle(lineWidth: stroke, lineCap: .square)
                )
            }
            .frame(width: size, height: size)
        }
        .accessibilityHidden(true)
    }
}
