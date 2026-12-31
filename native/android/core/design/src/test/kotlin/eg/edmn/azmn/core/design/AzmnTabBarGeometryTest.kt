package eg.edmn.azmn.core.design

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The floating bar's circle: five tabs, 72px slots and the 1px border inset the Flutter bar uses, so every number below is
 * `centerOf` from `motion_navigation.dart:107` written out. The bar is 362px wide (360px of slots plus the two 1px borders).
 */
class AzmnTabBarGeometryTest {
    @Test
    fun ltrCircleSitsOnTheFirstSlotFromTheLeft() {
        assertEquals(37f, azmnTabBarCircleCentre(0f, 5, 72f, 1f, false), 0.001f)
    }

    @Test
    fun rtlCircleSitsOnTheFirstSlotFromTheRight() {
        assertEquals(325f, azmnTabBarCircleCentre(0f, 5, 72f, 1f, true), 0.001f)
    }

    @Test
    fun theTwoDirectionsAreMirrorImagesAroundTheMiddle() {
        val ltr = azmnTabBarCircleOffsetFromCentre(0f, 5, 362f, 72f, 1f, false)
        val rtl = azmnTabBarCircleOffsetFromCentre(0f, 5, 362f, 72f, 1f, true)
        assertEquals(-144f, ltr, 0.001f)
        assertEquals(144f, rtl, 0.001f)
        assertEquals(-rtl, ltr, 0.001f)
    }

    @Test
    fun everyTabHasItsOwnPlaceInBothDirections() {
        for (rtl in listOf(false, true)) {
            val centres = (0 until 5).map { azmnTabBarCircleCentre(it.toFloat(), 5, 72f, 1f, rtl) }
            assertEquals(5, centres.toSet().size)
            assertEquals(37f, centres.min(), 0.001f)
            assertEquals(325f, centres.max(), 0.001f)
            assertTrue(centres.all { it in 1f..361f })
        }
    }
}
