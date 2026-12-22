package org.sammy.radiance

import kotlin.math.abs

/**
 * Pure hold-movement tolerance check (improve-settings-gesture design decision 4).
 *
 * The chart-proof hold cancels only when the held finger moves beyond the
 * tolerance from the press point, evaluated per axis — the same per-axis shape
 * as the touch-slop check it replaces, widened so slight finger drift over the
 * radiance charts (which turn a press into a drag) no longer cancels the hold.
 * Pure like [UrlValidation] and [RetryBackoff], so it is unit-tested directly
 * (T-RADIANCE-DISPLAY-019).
 */
object HoldTolerance {

    /** Movement tolerance in dp: generous over real-finger drift, far below a deliberate drag. */
    const val MOVE_TOLERANCE_DP = 48f

    /** Converts the dp tolerance to px for the given display density. */
    fun tolerancePx(density: Float): Float = MOVE_TOLERANCE_DP * density

    /** True when neither axis of the drift exceeds the tolerance (per axis, not radial). */
    fun withinTolerance(dxPx: Float, dyPx: Float, tolerancePx: Float): Boolean =
        abs(dxPx) <= tolerancePx && abs(dyPx) <= tolerancePx
}
