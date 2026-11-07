package com.riad.ball_speedometer.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random

class GeometryTest {
    private val g = 9.81

    private fun assertVec(expected: Vec2, actual: Vec2?, eps: Double = 1e-9, label: String = "") {
        assertNotNull(label, actual)
        assertEquals("$label x", expected.x, actual!!.x, eps)
        assertEquals("$label y", expected.y, actual.y, eps)
    }

    @Test
    fun defaultDownVectorForEveryRotation() {
        assertVec(Vec2(0.0, 1.0), defaultDownVector(0))
        assertVec(Vec2(1.0, 0.0), defaultDownVector(90))
        assertVec(Vec2(0.0, -1.0), defaultDownVector(180))
        assertVec(Vec2(-1.0, 0.0), defaultDownVector(270))
        assertVec(Vec2(-1.0, 0.0), defaultDownVector(-90))
        assertVec(Vec2(1.0, 0.0), defaultDownVector(450))
    }

    @Test(expected = IllegalArgumentException::class)
    fun rotationMustBeAMultipleOf90() {
        normalizeRotation(45)
    }

    /** docs/ARCHITECTURE.md §3: portrait upright, sensorOrientation 90 → downNatural (0,1) → buffer (1,0). */
    @Test
    fun portraitUprightWithSensor90PointsAlongBufferX() {
        assertVec(Vec2(1.0, 0.0), downVectorInBuffer(0.0, g, 90))
        // That is exactly what the rotation-only default says for rotationDegrees = 90.
        assertVec(defaultDownVector(90), downVectorInBuffer(0.0, g, 90))
    }

    /** Landscape with the top of the phone to the left (Surface.ROTATION_90): the buffer is upright. */
    @Test
    fun landscapeLeftWithSensor90IsUpright() {
        assertVec(Vec2(0.0, 1.0), downVectorInBuffer(g, 0.0, 90))
    }

    /** Landscape with the top to the right (ROTATION_270): the buffer is upside down. */
    @Test
    fun landscapeRightWithSensor90IsUpsideDown() {
        assertVec(Vec2(0.0, -1.0), downVectorInBuffer(-g, 0.0, 90))
    }

    /**
     * For every sensor orientation and device rotation, the gravity-derived vector equals the
     * rotation-only default for ImageProxy rotationDegrees = (sensorOrientation − displayRotation)
     * (back camera).
     */
    @Test
    fun gravityAgreesWithDefaultForAllSensorOrientationsAndDeviceRotations() {
        for (sensor in listOf(0, 90, 180, 270)) {
            for (device in listOf(0, 90, 180, 270)) {
                val (gx, gy) = when (device) {
                    0 -> 0.0 to g
                    90 -> g to 0.0
                    180 -> 0.0 to -g
                    else -> -g to 0.0
                }
                val rotation = ((sensor - device) % 360 + 360) % 360
                assertVec(defaultDownVector(rotation), downVectorInBuffer(gx, gy, sensor), 1e-9, "sensor $sensor device $device")
            }
        }
    }

    @Test
    fun tiltedPhoneRotatesTheDownVector() {
        for (sensor in listOf(0, 90, 180, 270)) {
            for (deg in listOf(-20.0, -3.0, 0.0, 7.5, 30.0)) {
                val a = Math.toRadians(deg)
                val d = downVectorInBuffer(g * sin(a), g * cos(a), sensor)!!
                assertEquals(1.0, d.norm(), 1e-12)
                // In natural coords the tilt turns "down" by −a; the sensor rotation is applied after.
                var expected = Vec2(-sin(a), cos(a))
                repeat(sensor / 90) { expected = Vec2(expected.y, -expected.x) }
                assertVec(expected, d, 1e-12, "sensor $sensor tilt $deg")
            }
        }
    }

    @Test
    fun phoneLyingFlatHasNoDownVector() {
        assertNull(downVectorInBuffer(0.5, -0.8, 90))
        assertNull(downVectorInBuffer(0.0, 0.0, 0))
        assertNotNull(downVectorInBuffer(0.0, 2.5, 0))
    }

    @Test
    fun viewMappingRoundTripsForAllRotationsWithCrops() {
        val rng = Random(42)
        val crops = listOf(
            doubleArrayOf(0.0, 0.0, 1280.0, 720.0),
            doubleArrayOf(37.0, 21.0, 1203.0, 655.0),
            doubleArrayOf(160.0, 0.0, 960.0, 720.0),
            doubleArrayOf(0.0, 135.0, 1920.0, 810.0),
        )
        for (r in listOf(0, 90, 180, 270)) {
            for (c in crops) {
                repeat(200) {
                    val u = c[0] + rng.nextDouble() * c[2]
                    val v = c[1] + rng.nextDouble() * c[3]
                    val view = ViewMapping.bufferToView(u, v, c[0], c[1], c[2], c[3], r)
                    assertTrue(view.x in -1e-12..1.0 + 1e-12 && view.y in -1e-12..1.0 + 1e-12)
                    val back = ViewMapping.viewToBuffer(view.x, view.y, c[0], c[1], c[2], c[3], r)
                    assertVec(Vec2(u, v), back, 1e-9, "r=$r")
                    val nx = rng.nextDouble()
                    val ny = rng.nextDouble()
                    val b = ViewMapping.viewToBuffer(nx, ny, c[0], c[1], c[2], c[3], r)
                    assertVec(Vec2(nx, ny), ViewMapping.bufferToView(b.x, b.y, c[0], c[1], c[2], c[3], r), 1e-12, "r=$r")
                }
            }
        }
    }

    /** Corner table straight from docs/ARCHITECTURE.md §3 for the crop's top-left corner. */
    @Test
    fun cropTopLeftLandsWhereTheRotationPutsIt() {
        val l = 40.0
        val t = 30.0
        val w = 1200.0
        val h = 660.0
        assertVec(Vec2(0.0, 0.0), ViewMapping.bufferToView(l, t, l, t, w, h, 0))
        assertVec(Vec2(1.0, 0.0), ViewMapping.bufferToView(l, t, l, t, w, h, 90))
        assertVec(Vec2(1.0, 1.0), ViewMapping.bufferToView(l, t, l, t, w, h, 180))
        assertVec(Vec2(0.0, 1.0), ViewMapping.bufferToView(l, t, l, t, w, h, 270))
        // And the bottom-right corner goes to the opposite place.
        assertVec(Vec2(0.0, 1.0), ViewMapping.bufferToView(l + w, t + h, l, t, w, h, 90))
    }

    /** The rotation-only down vector must point straight down in the upright view. */
    @Test
    fun defaultDownPointsDownOnScreen() {
        for (r in listOf(0, 90, 180, 270)) {
            val d = defaultDownVector(r)
            val a = ViewMapping.bufferToView(640.0, 360.0, 0.0, 0.0, 1280.0, 720.0, r)
            val b = ViewMapping.bufferToView(640.0 + 10 * d.x, 360.0 + 10 * d.y, 0.0, 0.0, 1280.0, 720.0, r)
            assertEquals("r=$r", 0.0, b.x - a.x, 1e-12)
            assertTrue("r=$r", b.y - a.y > 0.0)
        }
    }

    @Test
    fun viewAspectSwapsForQuarterTurns() {
        assertEquals(16.0 / 9.0, ViewMapping.viewAspect(1280.0, 720.0, 0), 1e-12)
        assertEquals(9.0 / 16.0, ViewMapping.viewAspect(1280.0, 720.0, 90), 1e-12)
        assertEquals(16.0 / 9.0, ViewMapping.viewAspect(1280.0, 720.0, 180), 1e-12)
        assertEquals(9.0 / 16.0, ViewMapping.viewAspect(1280.0, 720.0, 270), 1e-12)
    }
}
