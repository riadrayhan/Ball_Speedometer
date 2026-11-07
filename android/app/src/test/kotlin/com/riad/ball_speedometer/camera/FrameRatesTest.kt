package com.riad.ball_speedometer.camera

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FrameRatesTest {
    private fun r(min: Int, max: Int) = FpsRange(min, max)

    @Test
    fun autoPrefersFixed120() {
        val supported = listOf(r(15, 30), r(30, 30), r(60, 60), r(120, 120), r(15, 60))
        assertEquals(r(120, 120), FrameRates.select(supported, targetFps = 0))
    }

    @Test
    fun autoPrefersFixed60WithoutFixed120() {
        val supported = listOf(r(15, 30), r(30, 30), r(60, 60), r(15, 60), r(30, 120))
        assertEquals(r(60, 60), FrameRates.select(supported, targetFps = 0))
    }

    @Test
    fun autoFallsBackToHighestFixed() {
        val supported = listOf(r(7, 30), r(15, 30), r(24, 24), r(30, 30), r(15, 60))
        assertEquals(r(30, 30), FrameRates.select(supported, targetFps = 0))
    }

    @Test
    fun withoutFixedRangesPicksHighestMaxThenHighestMin() {
        val supported = listOf(r(15, 30), r(7, 60), r(30, 60))
        assertEquals(r(30, 60), FrameRates.select(supported, targetFps = 0))
    }

    @Test
    fun targetCapsTheChoice() {
        val supported = listOf(r(30, 30), r(60, 60), r(120, 120))
        assertEquals(r(30, 30), FrameRates.select(supported, targetFps = 30))
        assertEquals(r(60, 60), FrameRates.select(supported, targetFps = 60))
        assertEquals(r(120, 120), FrameRates.select(supported, targetFps = 120))
    }

    @Test
    fun targetWithoutMatchingFixedRangeUsesHighestFixedBelowIt() {
        val supported = listOf(r(30, 30), r(15, 60), r(120, 120))
        assertEquals(r(30, 30), FrameRates.select(supported, targetFps = 60))
    }

    @Test
    fun nothingUnderTargetPicksLowestMaxPreferringFixed() {
        val supported = listOf(r(48, 60), r(60, 60), r(120, 120))
        assertEquals(r(60, 60), FrameRates.select(supported, targetFps = 30))
    }

    @Test
    fun emptyMeansNoRange() {
        assertNull(FrameRates.select(emptyList(), targetFps = 0))
    }

    @Test
    fun reportOrderIsStableAndDistinct() {
        val sorted = FrameRates.sortedForReport(listOf(r(60, 60), r(15, 30), r(30, 30), r(15, 30), r(7, 60)))
        assertEquals(listOf(r(15, 30), r(30, 30), r(7, 60), r(60, 60)), sorted)
        assertEquals(listOf(listOf(7, 60)), listOf(sorted[2].toList()))
    }

    @Test(expected = IllegalArgumentException::class)
    fun invalidRangeIsRejected() {
        FpsRange(60, 30)
    }

    @Test
    fun meterMeasuresSteadyRate() {
        val meter = FpsMeter()
        var t = 1_000_000_000L
        repeat(120) {
            meter.onFrame(t)
            t += 16_666_667L
        }
        assertEquals(60.0, meter.fps, 0.01)
        assertEquals(119, meter.samples)
    }

    @Test
    fun meterAveragesJitter() {
        val meter = FpsMeter()
        var t = 0L
        repeat(400) { i ->
            meter.onFrame(t)
            t += if (i % 2 == 0) 31_000_000L else 35_666_667L // mean 33.33 ms
        }
        assertEquals(30.0, meter.fps, 0.6)
    }

    @Test
    fun meterRestartsAfterAGapAndIgnoresNonMonotonicTimestamps() {
        val meter = FpsMeter()
        var t = 0L
        repeat(30) {
            meter.onFrame(t)
            t += 33_333_333L
        }
        meter.onFrame(t + 2_000_000_000L) // pause
        assertEquals(0, meter.samples)
        assertEquals(0.0, meter.fps, 0.0)
        var u = t + 2_000_000_000L
        repeat(10) {
            u += 8_333_333L
            meter.onFrame(u)
        }
        assertEquals(120.0, meter.fps, 0.1)
        val before = meter.samples
        meter.onFrame(u - 1_000_000L) // out of order: ignored as an interval
        assertEquals(before, meter.samples)
    }

    @Test
    fun meterResets() {
        val meter = FpsMeter()
        meter.onFrame(0L)
        meter.onFrame(16_666_667L)
        assertTrue(meter.fps > 0.0)
        meter.reset()
        assertEquals(0.0, meter.fps, 0.0)
        assertEquals(0, meter.samples)
    }
}
