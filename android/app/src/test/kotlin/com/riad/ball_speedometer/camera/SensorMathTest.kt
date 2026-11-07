package com.riad.ball_speedometer.camera

import com.riad.ball_speedometer.engine.Vec2
import com.riad.ball_speedometer.engine.defaultDownVector
import com.riad.ball_speedometer.engine.downVectorInBuffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import kotlin.math.cos
import kotlin.math.sin

class SensorMathTest {
    @Test
    fun wideStreamOnFourByThreeSensorCoversThreeQuartersOfTheRows() {
        assertEquals(0.75, SensorMath.rowCoverage(4000, 3000, 1280, 720), 1e-9)
        assertEquals(0.75, SensorMath.rowCoverage(4032, 3024, 1920, 1080), 1e-9)
    }

    @Test
    fun matchingOrNarrowerStreamCoversAllRows() {
        assertEquals(1.0, SensorMath.rowCoverage(3840, 2160, 1280, 720), 1e-9)
        assertEquals(1.0, SensorMath.rowCoverage(3840, 2160, 640, 480), 1e-9)
    }

    @Test
    fun portraitShapedArrayUsesItsOwnRows() {
        // Rows run along the array's height: a 9:16 stream from a 3:4 array crops columns only.
        assertEquals(1.0, SensorMath.rowCoverage(3000, 4000, 720, 1280), 1e-9)
        // A square stream is wider than 3:4, so it crops rows.
        assertEquals(0.75, SensorMath.rowCoverage(3000, 4000, 1080, 1080), 1e-9)
    }

    @Test
    fun bufferReportedInTheOtherOrientationIsTransposedFirst() {
        assertEquals(
            SensorMath.rowCoverage(4000, 3000, 1280, 720),
            SensorMath.rowCoverage(4000, 3000, 720, 1280),
            1e-12,
        )
        assertEquals(
            SensorMath.rowCoverage(3000, 4000, 720, 1280),
            SensorMath.rowCoverage(3000, 4000, 1280, 720),
            1e-12,
        )
    }

    @Test
    fun unknownGeometryLeavesSkewUnscaled() {
        assertEquals(1.0, SensorMath.rowCoverage(0, 0, 1280, 720), 0.0)
        assertEquals(20_000_000L, SensorMath.effectiveRollingShutterSkewNs(20_000_000L, 0, 0, 1280, 720))
    }

    @Test
    fun skewIsScaledToTheStreamRows() {
        assertEquals(15_000_000L, SensorMath.effectiveRollingShutterSkewNs(20_000_000L, 4000, 3000, 1280, 720))
        assertEquals(0L, SensorMath.effectiveRollingShutterSkewNs(0L, 4000, 3000, 1280, 720))
        assertEquals(0L, SensorMath.effectiveRollingShutterSkewNs(-5L, 4000, 3000, 1280, 720))
    }

    @Test
    fun levelPhoneHasZeroRollForEveryRotation() {
        for (r in listOf(0, 90, 180, 270)) {
            assertEquals("rotation $r", 0.0, SensorMath.rollDegrees(defaultDownVector(r), r), 1e-9)
        }
    }

    @Test
    fun clockwiseOnScreenIsPositive() {
        val t = Math.toRadians(10.0)
        // Rotation 0: buffer == view. Clockwise (y down) rotation of (0, 1) by t.
        assertEquals(10.0, SensorMath.rollDegrees(Vec2(-sin(t), cos(t)), 0), 1e-9)
        assertEquals(-10.0, SensorMath.rollDegrees(Vec2(sin(t), cos(t)), 0), 1e-9)
        // Rotation 90: level down is (1, 0) in buffer coords.
        assertEquals(10.0, SensorMath.rollDegrees(Vec2(cos(t), sin(t)), 90), 1e-9)
    }

    @Test
    fun gravitySensorReadingsGiveZeroRollWhenTheDeviceIsLevel() {
        // Portrait upright, back camera sensorOrientation 90, ImageProxy rotation 90.
        val portrait = downVectorInBuffer(0.0, 9.81, 90)
        assertNotNull(portrait)
        assertEquals(0.0, SensorMath.rollDegrees(portrait!!, 90), 1e-9)
        // Landscape (top of the phone to the left): +x points up, ImageProxy rotation 0.
        val landscape = downVectorInBuffer(9.81, 0.0, 90)
        assertNotNull(landscape)
        assertEquals(0.0, SensorMath.rollDegrees(landscape!!, 0), 1e-9)
    }

    @Test
    fun pitchIsPositiveWhenTheCameraPointsUp() {
        assertEquals(0.0, SensorMath.pitchDegrees(0.0, 9.81, 0.0)!!, 1e-9)
        assertEquals(90.0, SensorMath.pitchDegrees(0.0, 0.0, -9.81)!!, 1e-9)
        assertEquals(-90.0, SensorMath.pitchDegrees(0.0, 0.0, 9.81)!!, 1e-9)
        val t = Math.toRadians(20.0)
        assertEquals(20.0, SensorMath.pitchDegrees(0.0, 9.81 * cos(t), -9.81 * sin(t))!!, 1e-9)
    }

    @Test
    fun pitchNeedsAGravityReading() {
        assertNull(SensorMath.pitchDegrees(0.0, 0.0, 0.0))
        assertNull(SensorMath.pitchDegrees(Double.NaN, 9.81, 0.0))
    }

    @Test
    fun lowPassConvergesToTheSteadyValue() {
        var g: DoubleArray? = null
        repeat(200) { g = SensorMath.lowPass(g, 0.5, 9.7, 1.2, 0.9) }
        assertEquals(0.5, g!![0], 1e-6)
        assertEquals(9.7, g!![1], 1e-6)
        assertEquals(1.2, g!![2], 1e-6)
        val first = SensorMath.lowPass(null, 1.0, 2.0, 3.0, 0.9)
        assertEquals(listOf(1.0, 2.0, 3.0), first.toList())
    }
}
