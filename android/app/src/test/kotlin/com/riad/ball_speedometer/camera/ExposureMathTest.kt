package com.riad.ball_speedometer.camera

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ExposureMathTest {
    private val expRange = 10_000L..500_000_000L
    private val isoRange = 50..3200

    @Test
    fun daylightKeepsBrightnessAtOneMillisecond() {
        val s = ExposureMath.motionFreeze(4_000_000L, 100, expRange, isoRange)
        assertEquals(1_000_000L, s.exposureNs)
        assertEquals(400, s.iso)
        assertFalse(s.underexposed)
    }

    @Test
    fun brightLightShortensTheShutterOnceIsoBottomsOut() {
        val s = ExposureMath.motionFreeze(200_000L, 50, expRange, isoRange)
        assertEquals(200_000L, s.exposureNs)
        assertEquals(50, s.iso)
        assertFalse(s.underexposed)
    }

    @Test
    fun dimLightLengthensToOneFiveHundredthThenRaisesIso() {
        // 10 ms at ISO 400 = 4e6 ns·ISO: ISO 1600 would need 2.5 ms > 1/500 s, so 1/500 s at ISO 2000.
        val s = ExposureMath.motionFreeze(10_000_000L, 400, expRange, isoRange)
        assertEquals(ExposureMath.FLOOR_EXPOSURE_NS, s.exposureNs)
        assertEquals(2000, s.iso)
        assertFalse(s.underexposed)
        assertFalse(s.tooDark)
    }

    @Test
    fun mediumLightStaysCleanByLengtheningTheShutterFirst() {
        // 3 ms at ISO 800 = 2.4e6: 1/1000 s would need ISO 2400, so 1.5 ms at the clean ISO 1600.
        val s = ExposureMath.motionFreeze(3_000_000L, 800, expRange, isoRange)
        assertEquals(1_500_000L, s.exposureNs)
        assertEquals(ExposureMath.NOISE_ISO_CAP, s.iso)
        assertFalse(s.underexposed)
    }

    @Test
    fun lowLightStopsAtTheFloorAndReportsUnderexposure() {
        // 30 ms at ISO 800: 1/500 s at ISO 3200 is 27 % of that — darker, but within two stops.
        val s = ExposureMath.motionFreeze(30_000_000L, 800, expRange, isoRange)
        assertEquals(ExposureMath.FLOOR_EXPOSURE_NS, s.exposureNs)
        assertEquals(ExposureMath.DIM_ISO_CAP, s.iso)
        assertTrue(s.underexposed)
        assertFalse(s.tooDark)
    }

    @Test
    fun shutterNeverExceedsOneFiveHundredthEvenOnASensorWithHugeIso() {
        // NEXG N74 (Unisoc) in a dim room: AE chose 40 ms at ISO 532; sensor range is 50..9000.
        // A long shutter would smear the ball invisible, so: 1/500 s at the dim-light cap, not ISO 9000.
        val s = ExposureMath.motionFreeze(40_000_000L, 532, 100_000L..200_000_000L, 50..9000)
        assertEquals(ExposureMath.FLOOR_EXPOSURE_NS, s.exposureNs)
        assertEquals(ExposureMath.DIM_ISO_CAP, s.iso)
        assertTrue(s.underexposed)
        assertFalse(s.tooDark)
    }

    @Test
    fun moreThanTwoStopsShortIsTooDark() {
        val s = ExposureMath.motionFreeze(66_000_000L, 1600, 100_000L..200_000_000L, 50..9000)
        assertTrue(s.underexposed)
        assertTrue(s.tooDark)
    }

    @Test
    fun recoveryFromTooDarkNeedsHeadroom() {
        val sensorExp = 100_000L..200_000_000L
        val sensorIso = 50..9000
        // Very dark (66 ms @ ISO 1600): stay on clean auto exposure.
        assertFalse(ExposureMath.canRecoverFromLowLight(66_000_000L, 1600, sensorExp, sensorIso))
        // Just inside the too-dark limit (30 ms @ ISO 800): not enough headroom yet, so no flapping.
        assertFalse(ExposureMath.canRecoverFromLowLight(30_000_000L, 800, sensorExp, sensorIso))
        // Dim but workable (10 ms @ ISO 400) and daylight: go back to the short shutter.
        assertTrue(ExposureMath.canRecoverFromLowLight(10_000_000L, 400, sensorExp, sensorIso))
        assertTrue(ExposureMath.canRecoverFromLowLight(2_000_000L, 100, sensorExp, sensorIso))
        // Unknown readback never triggers a switch.
        assertFalse(ExposureMath.canRecoverFromLowLight(0L, 100, sensorExp, sensorIso))
    }

    @Test
    fun sensorLimitsAreRespected() {
        val s = ExposureMath.motionFreeze(4_000_000L, 100, 3_000_000L..100_000_000L, 100..800)
        assertEquals(3_000_000L, s.exposureNs)
        assertTrue(s.iso in 100..800)
    }

    @Test
    fun missingRangesUseTypicalDefaults() {
        val s = ExposureMath.motionFreeze(8_000_000L, 100, null, null)
        assertEquals(1_000_000L, s.exposureNs)
        assertEquals(800, s.iso)
    }

    @Test
    fun invalidAeReadingFallsBackToTheTarget() {
        val s = ExposureMath.forBrightness(Double.NaN, expRange, isoRange)
        assertEquals(ExposureMath.TARGET_EXPOSURE_NS, s.exposureNs)
        assertEquals(50, s.iso)
    }

    @Test
    fun smallDriftIsIgnored() {
        val current = ShutterSettings(1_000_000L, 400, false)
        assertNull(ExposureMath.nudge(current, 100.0, 110.0, expRange, isoRange))
        assertNull(ExposureMath.nudge(current, 100.0, 80.0, expRange, isoRange))
    }

    @Test
    fun darkerSceneRaisesIso() {
        val current = ShutterSettings(1_000_000L, 400, false)
        val next = ExposureMath.nudge(current, 100.0, 50.0, expRange, isoRange)
        assertNotNull(next)
        assertEquals(1_000_000L, next!!.exposureNs)
        assertEquals(800, next.iso)
    }

    @Test
    fun correctionIsLimitedPerStep() {
        val current = ShutterSettings(1_000_000L, 400, false)
        assertEquals(800, ExposureMath.nudge(current, 100.0, 10.0, expRange, isoRange)!!.iso)
        assertEquals(200, ExposureMath.nudge(current, 100.0, 1000.0, expRange, isoRange)!!.iso)
    }

    @Test
    fun noChangeAtTheIsoLimitOrWithoutReference() {
        val atMax = ShutterSettings(ExposureMath.FLOOR_EXPOSURE_NS, ExposureMath.DIM_ISO_CAP, true)
        assertNull(ExposureMath.nudge(atMax, 100.0, 40.0, expRange, isoRange))
        val current = ShutterSettings(1_000_000L, 400, false)
        assertNull(ExposureMath.nudge(current, 0.0, 40.0, expRange, isoRange))
        assertNull(ExposureMath.nudge(current, 100.0, Double.NaN, expRange, isoRange))
    }

    @Test
    fun frameDurationMatchesTheRate() {
        assertEquals(16_666_666L, ExposureMath.frameDurationNs(60))
        assertEquals(33_333_333L, ExposureMath.frameDurationNs(30))
        assertEquals(1_000_000_000L, ExposureMath.frameDurationNs(0))
    }
}
