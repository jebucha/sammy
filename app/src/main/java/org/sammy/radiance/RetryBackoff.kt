package org.sammy.radiance

/**
 * Pure retry-delay calculator for the self-healing load path (design decision 6).
 *
 * Delay before retry number [attempt] (1-based): 2 s, 4 s, 8 s, 16 s, then capped
 * at 30 s for every subsequent attempt. A successful load resets the caller's
 * attempt count, so the next failure starts again at [INITIAL_DELAY_MS].
 */
object RetryBackoff {
    const val INITIAL_DELAY_MS = 2_000L
    const val MAX_DELAY_MS = 30_000L

    fun delayMsForAttempt(attempt: Int): Long {
        require(attempt >= 1) { "attempt must be >= 1, got $attempt" }
        var delay = INITIAL_DELAY_MS
        for (i in 1 until attempt) {
            // Cap AFTER doubling: 16 s * 2 = 32 s must clamp to the 30 s ceiling.
            delay = (delay * 2).coerceAtMost(MAX_DELAY_MS)
        }
        return delay
    }
}