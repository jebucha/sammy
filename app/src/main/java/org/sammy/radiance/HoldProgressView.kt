package org.sammy.radiance

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.view.View
import android.view.animation.LinearInterpolator

/**
 * Hold-progress indicator (improve-settings-gesture design decision 2): a small
 * semi-transparent ring that fills over the hold duration, shown at the touch
 * point so the owner can see the hold registering. Subtle by construction:
 * ~44 dp with semi-transparent strokes; gone the instant the finger lifts.
 * The radiance page renders in either theme, so the arc carries a dark halo
 * under a light core: the halo keeps the fill visible on light pages, the core
 * on dark ones. Non-clickable and non-focusable so it never intercepts page
 * touches; carries the named id `hold_progress` (the script's uiautomator
 * target, house pattern) and a contentDescription for dump visibility.
 */
class HoldProgressView(context: Context) : View(context) {

    private val density = context.resources.displayMetrics.density
    private val sizePx = INDICATOR_SIZE_DP * density
    private val strokePx = 3f * density
    private val haloStrokePx = strokePx + 2f * density

    private val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = strokePx
        color = context.getColor(R.color.hold_progress_track)
    }
    private val haloPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = haloStrokePx
        strokeCap = Paint.Cap.ROUND
        color = context.getColor(R.color.hold_progress_halo)
    }
    private val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = strokePx
        strokeCap = Paint.Cap.ROUND
        color = context.getColor(R.color.hold_progress_arc)
    }
    private val oval = RectF()
    private var progress = 0f
    private var animator: ValueAnimator? = null

    init {
        id = R.id.hold_progress
        contentDescription = context.getString(R.string.hold_progress_desc)
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
        isClickable = false
        isFocusable = false
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val size = sizePx.toInt()
        setMeasuredDimension(size, size)
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val pad = haloStrokePx / 2f + 1f
        oval.set(pad, pad, width - pad, height - pad)
        canvas.drawOval(oval, trackPaint)
        if (progress > 0f) {
            // 12 o'clock start, clockwise sweep — halo first, then the core.
            val sweep = 360f * progress
            canvas.drawArc(oval, -90f, sweep, false, haloPaint)
            canvas.drawArc(oval, -90f, sweep, false, arcPaint)
        }
    }

    fun setProgress(f: Float) {
        progress = f.coerceIn(0f, 1f)
        invalidate()
    }

    /** Fills the ring over [durationMs]; [cancelHold] stops and resets it. */
    fun animateHold(durationMs: Long) {
        cancelHold()
        animator = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = durationMs
            interpolator = LinearInterpolator()
            addUpdateListener { setProgress(it.animatedValue as Float) }
            start()
        }
    }

    /** Stops the animator and resets progress — called on every removal path. */
    fun cancelHold() {
        animator?.cancel()
        animator = null
        setProgress(0f)
    }

    override fun onDetachedFromWindow() {
        animator?.cancel()
        animator = null
        super.onDetachedFromWindow()
    }

    companion object {
        /** Indicator diameter in dp ("subtle" = small + semi-transparent, design decision 2). */
        const val INDICATOR_SIZE_DP = 44f

        /** The indicator sits this many dp above the fingertip, so the finger does not cover it. */
        const val FINGER_OFFSET_DP = 80f
    }
}
