package org.sammy.radiance

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** T-RADIANCE-DISPLAY-019: the tolerance is per-axis and the dp value converts by density. */
class HoldToleranceTest {

    @Test
    fun holdToleranceIsPerAxisAndDensityConverted() {
        // 48 dp converts by the display density: 2.0 -> 96 px, 1.5 -> 72 px...
        assertEquals(96f, HoldTolerance.tolerancePx(2.0f), 0f)
        assertEquals(72f, HoldTolerance.tolerancePx(1.5f), 0f)

        // ...and drift is within tolerance when neither axis exceeds it...
        val tol = HoldTolerance.tolerancePx(2.0f)
        assertTrue(HoldTolerance.withinTolerance(40f, 0f, tol))
        assertTrue(HoldTolerance.withinTolerance(0f, -40f, tol))
        // ...exactly at the tolerance counts as within...
        assertTrue(HoldTolerance.withinTolerance(96f, 0f, tol))
        // ...including diagonal drift with both axes inside (per axis, not radial)...
        assertTrue(HoldTolerance.withinTolerance(70f, 70f, tol))
        // ...beyond tolerance on either axis alone is not a hold...
        assertFalse(HoldTolerance.withinTolerance(200f, 0f, tol))
        assertFalse(HoldTolerance.withinTolerance(0f, -200f, tol))
        // ...and neither is drift beyond tolerance on both axes.
        assertFalse(HoldTolerance.withinTolerance(200f, 200f, tol))
    }
}
