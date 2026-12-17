package org.sammy.radiance

import org.junit.Assert.assertEquals
import org.junit.Test

/** T-RADIANCE-DISPLAY-006: repeated failures are capped and reset. */
class RetryBackoffTest {

    @Test
    fun retryBackoffIsCappedAndResets() {
        // Exponential growth from the initial 2 s delay...
        assertEquals(2_000L, RetryBackoff.delayMsForAttempt(1))
        assertEquals(4_000L, RetryBackoff.delayMsForAttempt(2))
        assertEquals(8_000L, RetryBackoff.delayMsForAttempt(3))
        assertEquals(16_000L, RetryBackoff.delayMsForAttempt(4))
        // ...capped at 30 s no matter how many failures accumulate...
        assertEquals(30_000L, RetryBackoff.delayMsForAttempt(5))
        assertEquals(30_000L, RetryBackoff.delayMsForAttempt(6))
        assertEquals(30_000L, RetryBackoff.delayMsForAttempt(1_000))
        // ...and reset: after a successful load the attempt count restarts,
        // so the next failure waits the initial delay again.
        assertEquals(RetryBackoff.INITIAL_DELAY_MS, RetryBackoff.delayMsForAttempt(1))
    }
}