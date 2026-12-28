package eg.edmn.azmn.core.design

import androidx.compose.animation.core.withInfiniteAnimationFrameNanos
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.min

/**
 * Flutter's indeterminate `CircularProgressIndicator`: the geometry and the motion, not an approximation of them.
 *
 * Every number comes from `packages/flutter/lib/src/material/progress_indicator.dart` in the pinned SDK 3.47.8. The full
 * cycle is `1333 * 2222` ms: the path advances once per 1333 ms and the ring turns once per 2222 ms. The head sweeps the
 * first half of each path cycle and the tail the second half, both on `Curves.fastOutSlowIn`, so the arc grows and
 * shrinks instead of holding one length. It is `max((head - tail) * 3/2 * pi, 0.001)` long and starts at
 * `-pi/2 + tail * 3/2 * pi + rotation * 2 * pi + path * pi/2`. The stroke cap is square.
 *
 * The same geometry is in `native/ios/Packages/AzmnCore/Sources/AzmnCore/AzmnSpinner.swift`, with the same expected
 * numbers in its tests, so both platforms draw the one widget.
 */
object AzmnSpinnerGeometry {
    /** One path per 1333 ms: `_kIndeterminateCircularDuration ~/ 1333`. */
    const val PATH_CYCLE: Double = 1.333

    /** One turn of the ring per 2222 ms: `_kIndeterminateCircularDuration ~/ 2222`. */
    const val ROTATION_CYCLE: Double = 2.222

    /** The longest the arc gets: `3/2 * pi`, 270 degrees. */
    val MAX_SWEEP: Double = 3 * PI / 2

    /** `kMinArcSweep`, the sliver the arc keeps at the moment the head meets the tail. */
    const val MIN_SWEEP: Double = 0.001

    /** `Curves.fastOutSlowIn`: the cubic Bezier (0.4, 0, 0.2, 1), solved for `x` and read on `y`. */
    fun fastOutSlowIn(x: Double): Double {
        val x1 = 0.4
        val y1 = 0.0
        val x2 = 0.2
        val y2 = 1.0
        var lower = 0.0
        var upper = 1.0
        repeat(60) {
            val mid = (lower + upper) / 2
            val bx = 3 * (1 - mid) * (1 - mid) * mid * x1 + 3 * (1 - mid) * mid * mid * x2 + mid * mid * mid
            if (bx < x) lower = mid else upper = mid
        }
        val t = (lower + upper) / 2
        return 3 * (1 - t) * (1 - t) * t * y1 + 3 * (1 - t) * t * t * y2 + t * t * t
    }

    /** The head and the tail inside one path cycle: `Interval(0.0, 0.5)` and `Interval(0.5, 1.0)` on the same curve. */
    fun headTail(pathProgress: Double): Pair<Double, Double> {
        val progress = min(max(pathProgress, 0.0), 1.0)
        val head = fastOutSlowIn(min(progress, 0.5) / 0.5)
        val tail = fastOutSlowIn(max(progress - 0.5, 0.0) / 0.5)
        return head to tail
    }

    /** Where the arc starts and how far it runs, in radians, at an elapsed time in seconds. */
    fun arc(elapsed: Double): AzmnSpinnerArc {
        val path = (elapsed / PATH_CYCLE) % 1.0
        val rotation = (elapsed / ROTATION_CYCLE) % 1.0
        val (head, tail) = headTail(path)
        val sweep = max((head - tail) * MAX_SWEEP, MIN_SWEEP)
        val start = -PI / 2 + tail * MAX_SWEEP + rotation * 2 * PI + path * PI / 2
        return AzmnSpinnerArc(start, sweep)
    }
}

/** One frame of the spinner: where the arc starts and how far it runs, in radians. */
data class AzmnSpinnerArc(val start: Double, val sweep: Double)

/**
 * The spinner itself: one arc with a square cap, redrawn every frame from the geometry above.
 *
 * The defaults are Flutter's own for a bare `CircularProgressIndicator()`: 36 across and a 4 stroke, in the colour of
 * `progressIndicatorTheme` (`packages/edmn_design/lib/src/theme.dart:143-145`, `EdmnColors.primary`). The button and
 * splash call sites pass their own numbers, exactly as their Flutter counterparts do.
 */
@Composable
fun AzmnSpinner(
    modifier: Modifier = Modifier,
    size: Dp = 36.dp,
    stroke: Dp = 4.dp,
    color: Color = AzmnColors.primary,
) {
    var elapsed by remember { mutableStateOf(0.0) }
    // An endless animation's frames go through withInfiniteAnimationFrameNanos, not withFrameNanos: the same frames on a
    // phone, but they honour Compose's InfiniteAnimationPolicy, so a UI test is not held busy for as long as a spinner
    // shows (the instrumented purchase tour waits for the app to be idle between its steps).
    LaunchedEffect(Unit) {
        val started = withInfiniteAnimationFrameNanos { it }
        while (true) {
            withInfiniteAnimationFrameNanos { now -> elapsed = (now - started) / 1_000_000_000.0 }
        }
    }
    Canvas(modifier = modifier.size(size)) {
        val arc = AzmnSpinnerGeometry.arc(elapsed)
        val strokePx = stroke.toPx()
        val side = this.size.minDimension
        val diameter = side - strokePx
        drawArc(
            color = color,
            startAngle = (arc.start * 180.0 / PI).toFloat(),
            sweepAngle = (arc.sweep * 180.0 / PI).toFloat(),
            useCenter = false,
            topLeft = Offset((this.size.width - diameter) / 2f, (this.size.height - diameter) / 2f),
            size = Size(diameter, diameter),
            style = Stroke(width = strokePx, cap = StrokeCap.Square),
        )
    }
}
