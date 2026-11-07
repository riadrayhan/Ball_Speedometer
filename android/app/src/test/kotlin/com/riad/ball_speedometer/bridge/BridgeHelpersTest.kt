package com.riad.ball_speedometer.bridge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BridgeHelpersTest {
    private fun assertRejected(block: () -> Unit) {
        try {
            block()
            throw AssertionError("expected IllegalArgumentException")
        } catch (expected: IllegalArgumentException) {
            // ok
        }
    }

    @Test
    fun argsReadStandardCodecTypes() {
        val args = Args.of(
            mapOf(
                "i" to 3, "l" to 4L, "d" to 0.5, "whole" to 7.0, "s" to "cricket_bowling", "b" to true,
                "dFromInt" to 2,
            ),
        )
        assertEquals(3, args.int("i"))
        assertEquals(4, args.int("l"))
        assertEquals(7, args.int("whole"))
        assertEquals(0.5, args.double("d"), 0.0)
        assertEquals(2.0, args.double("dFromInt"), 0.0)
        assertEquals("cricket_bowling", args.string("s"))
        assertTrue(args.bool("b"))
        assertNull(args.optDouble("missing"))
        assertNull(args.optInt("missing"))
        assertFalse(args.has("missing"))
        assertTrue(args.has("i"))
    }

    @Test
    fun argsRejectMissingOrMistypedValues() {
        val args = Args.of(mapOf("d" to 1.5, "s" to "x", "big" to Long.MAX_VALUE, "nan" to Double.NaN))
        assertRejected { args.double("missing") }
        assertRejected { args.int("d") }
        assertRejected { args.int("big") }
        assertRejected { args.double("s") }
        assertRejected { args.string("d") }
        assertRejected { args.bool("s") }
        assertRejected { args.double("nan") }
        assertRejected { Args.of("not a map") }
        assertFalse(Args.of(null).has("anything"))
    }

    @Test
    fun permissionStatusRules() {
        assertEquals("granted", PermissionLogic.status(granted = true, askedBefore = true, showRationale = false))
        assertEquals("denied", PermissionLogic.status(granted = false, askedBefore = false, showRationale = false))
        assertEquals("denied", PermissionLogic.status(granted = false, askedBefore = true, showRationale = true))
        assertEquals(
            "permanentlyDenied",
            PermissionLogic.status(granted = false, askedBefore = true, showRationale = false),
        )
    }

    @Test
    fun dismissedFirstRequestIsRecognized() {
        assertTrue(PermissionLogic.looksDismissed(false, askedBefore = false, rationaleBefore = false, rationaleAfter = false))
        // Explicit first denial: the system now offers a rationale.
        assertFalse(PermissionLogic.looksDismissed(false, askedBefore = false, rationaleBefore = false, rationaleAfter = true))
        // Second denial on Android 11+ (permanent): asked before.
        assertFalse(PermissionLogic.looksDismissed(false, askedBefore = true, rationaleBefore = true, rationaleAfter = false))
        assertFalse(PermissionLogic.looksDismissed(true, askedBefore = false, rationaleBefore = false, rationaleAfter = false))
    }

    @Test
    fun rateLimiterLetsOneEventThroughPerInterval() {
        val limiter = RateLimiter(500L)
        assertTrue(limiter.tryAcquire(1_000L))
        assertFalse(limiter.tryAcquire(1_200L))
        assertFalse(limiter.tryAcquire(1_499L))
        assertTrue(limiter.tryAcquire(1_500L))
        assertFalse(limiter.tryAcquire(1_600L))
        limiter.reset()
        assertTrue(limiter.tryAcquire(1_601L))
        // The first event is never throttled, whatever the clock value.
        assertTrue(RateLimiter(500L).tryAcquire(0L))
        assertTrue(RateLimiter(500L).tryAcquire(Long.MIN_VALUE + 1))
    }
}
