package eg.edmn.azmn.core.design

import org.junit.Assert.assertEquals
import org.junit.Test

/**
 * Flutter parity: the app clamps the reader's text scale to 0.85-1.35
 * (`apps/customer_mobile/lib/src/app.dart:28`), so a system setting outside that range must not reach the layout.
 */
class AzmnTextScaleTest {
    @Test
    fun theRangeIsFluttersRange() {
        assertEquals(0.85f, AzmnTextScale.Min, 0f)
        assertEquals(1.35f, AzmnTextScale.Max, 0f)
    }

    @Test
    fun aScaleInsideTheRangeIsKept() {
        assertEquals(1.0f, AzmnTextScale.clamp(1.0f), 0f)
        assertEquals(1.2f, AzmnTextScale.clamp(1.2f), 0f)
    }

    @Test
    fun aSmallScaleIsRaisedToTheFloor() {
        assertEquals(0.85f, AzmnTextScale.clamp(0.5f), 0f)
        assertEquals(0.85f, AzmnTextScale.clamp(0.84f), 0f)
    }

    @Test
    fun aLargeScaleIsHeldAtTheCeiling() {
        assertEquals(1.35f, AzmnTextScale.clamp(2.0f), 0f)
        assertEquals(1.35f, AzmnTextScale.clamp(1.36f), 0f)
    }
}
