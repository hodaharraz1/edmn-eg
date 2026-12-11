package eg.edmn.azmn.core.design

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The arc Flutter draws, checked against numbers computed from its own formula: the path advances once per 1333 ms, the
 * ring turns once per 2222 ms, and the head and the tail each sweep half a cycle on `Curves.fastOutSlowIn`.
 *
 * These are the same expected numbers as `AzmnSpinnerGeometryTests.swift` on iOS, so a change to one platform's geometry
 * that the other does not share fails here or there.
 */
class AzmnSpinnerGeometryTest {
    @Test
    fun arcAtTheStartOfAPathCycleIsTheMinimumSliver() {
        val arc = AzmnSpinnerGeometry.arc(0.0)
        assertEquals(-1.5707963267948966, arc.start, 1e-9)
        assertEquals(0.001, arc.sweep, 1e-9)
    }

    @Test
    fun arcMidwayThroughTheHeadSweep() {
        val arc = AzmnSpinnerGeometry.arc(0.33325)
        assertEquals(-0.23576083482722676, arc.start, 1e-9)
        assertEquals(3.6547465761166724, arc.sweep, 1e-9)
    }

    @Test
    fun arcIsLongestWhenTheHeadMeetsTheEndOfItsSweep() {
        val arc = AzmnSpinnerGeometry.arc(0.6665)
        assertEquals(1.099274657140443, arc.start, 1e-9)
        assertEquals(4.71238898038469, arc.sweep, 1e-9)
        assertEquals(AzmnSpinnerGeometry.MAX_SWEEP, arc.sweep, 1e-9)
    }

    @Test
    fun arcShrinksBackToOnePathLater() {
        val arc = AzmnSpinnerGeometry.arc(1.333)
        assertEquals(0.001, arc.sweep, 1e-9)
    }

    @Test
    fun arcAfterOneFullTurnOfTheRing() {
        val arc = AzmnSpinnerGeometry.arc(2.222)
        assertEquals(1.6377237127924413, arc.start, 1e-9)
        assertEquals(2.5514592892749683, arc.sweep, 1e-9)
    }

    @Test
    fun arcFiveSecondsIn() {
        val arc = AzmnSpinnerGeometry.arc(5.0)
        assertEquals(4.84682783357767, arc.start, 1e-9)
        assertEquals(1.0465452397869361, arc.sweep, 1e-9)
    }

    @Test
    fun sweepStaysInsideFluttersBounds() {
        for (step in 0..400) {
            val sweep = AzmnSpinnerGeometry.arc(step * 0.013).sweep
            assertTrue(sweep >= AzmnSpinnerGeometry.MIN_SWEEP)
            assertTrue(sweep <= AzmnSpinnerGeometry.MAX_SWEEP + 1e-12)
        }
    }
}
