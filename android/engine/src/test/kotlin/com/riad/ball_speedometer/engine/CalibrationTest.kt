package com.riad.ball_speedometer.engine

import com.riad.ball_speedometer.engine.sim.SimCamera
import com.riad.ball_speedometer.engine.sim.V3
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

class CalibrationTest {
    private val bowling = SportProfile.forSport(Sport.CRICKET_BOWLING)

    private fun camera(yawDeg: Double, rollDeg: Double = 0.0, pitchDeg: Double = 0.0, rotation: Int = 0, side: Int = 1) =
        SimCamera.create(1920, 1080, 70.0, V3(10.06, 0.0, 0.0), 22.0, 1.3, yawDeg, pitchDeg, rollDeg, side, rotation)

    private fun markers(cam: SimCamera, meters: List<Double>) = meters.map {
        val p = cam.project(V3(it, 0.0, 0.0))!!
        CalPoint(p.x, p.y, it)
    }

    private fun create(cam: SimCamera, meters: List<Double>): PathCalibration {
        val r = PathCalibration.create(markers(cam, meters), cam.downBuffer, cam.bufferWidth, cam.bufferHeight)
        return (r as CalibrationResult.Ok).calibration
    }

    private fun errorOf(points: List<CalPoint>, down: Vec2 = Vec2(0.0, 1.0)): String? =
        (PathCalibration.create(points, down, 1280, 720) as? CalibrationResult.Error)?.code

    @Test
    fun twoMarkersRecoverDistancesExactlyForAPerpendicularCamera() {
        for (rotation in listOf(0, 90)) {
            val cam = camera(yawDeg = 0.0, rollDeg = 2.0, rotation = rotation)
            val cal = create(cam, listOf(0.0, 20.12))
            assertFalse(cal.isProjective)
            for (s in listOf(-3.0, 0.0, 1.22, 7.5, 10.06, 15.0, 20.12, 23.0)) {
                val p = cam.project(V3(s, 0.0, 0.0))!!
                val w = cal.project(p.x, p.y)!!
                assertEquals("rotation $rotation s $s", s, w.s, 1e-6)
                assertEquals(0.0, w.h, 1e-6)
            }
        }
    }

    @Test
    fun fourMarkersRecoverDistancesExactlyForAnObliqueCamera() {
        for (yaw in listOf(-30.0, -12.0, 18.0, 30.0)) {
            for (rotation in listOf(0, 90)) {
                val cam = camera(yawDeg = yaw, rollDeg = -1.5, rotation = rotation, side = if (yaw > 0) 1 else -1)
                val cal = create(cam, listOf(0.0, 1.22, 18.90, 20.12))
                assertTrue("yaw $yaw should need the projective map", cal.isProjective)
                for (s in listOf(-4.5, -1.0, 0.0, 3.3, 10.06, 16.0, 20.12, 24.5)) {
                    val p = cam.project(V3(s, 0.0, 0.0))!!
                    val w = cal.project(p.x, p.y) ?: error("no projection for s $s")
                    assertEquals("yaw $yaw rotation $rotation s $s", s, w.s, 1e-6)
                }
                // The local scale is the derivative of the distance map.
                val s = 6.0
                val a = cam.project(V3(s - 0.01, 0.0, 0.0))!!
                val b = cam.project(V3(s + 0.01, 0.0, 0.0))!!
                assertEquals(0.02 / (a - b).norm(), cal.metersPerPixelAt(s), 1e-6)
                assertEquals(0.072 / cal.metersPerPixelAt(s), cal.ballSizePxAt(s, 0.072), 1e-9)
            }
        }
    }

    /**
     * Why oblique set-ups need ≥ 3 markers: two markers can only give an affine map, whose scale
     * near the release end is off by roughly 0.5 % per degree of yaw at 20 m.
     */
    @Test
    fun twoMarkersCannotSeePerspective() {
        val cam = camera(yawDeg = 5.0)
        val cal = create(cam, listOf(0.0, 20.12))
        val a = cam.project(V3(1.0, 0.0, 0.0))!!
        val b = cam.project(V3(13.0, 0.0, 0.0))!!
        val chord = cal.project(b.x, b.y)!!.s - cal.project(a.x, a.y)!!.s
        val error = abs(chord / 12.0 - 1.0)
        assertTrue("affine chord error %.4f".format(error), error > 0.015 && error < 0.04)
        // The same view with the popping creases as well is exact.
        val cal4 = create(cam, listOf(0.0, 1.22, 18.90, 20.12))
        assertEquals(12.0, cal4.project(b.x, b.y)!!.s - cal4.project(a.x, a.y)!!.s, 1e-6)
    }

    @Test
    fun threeMarkersAlsoUseThePerspectiveMap() {
        val cam = camera(yawDeg = 25.0)
        val cal = create(cam, listOf(0.0, 9.0, 20.12))
        assertTrue(cal.isProjective)
        val p = cam.project(V3(14.0, 0.0, 0.0))!!
        assertEquals(14.0, cal.project(p.x, p.y)!!.s, 1e-6)
    }

    /** A level camera keeps vertical lines vertical: a ball above the path maps to the s below it. */
    @Test
    fun elevatedPointsUnderALevelCameraKeepTheirDistance() {
        for (roll in listOf(0.0, -3.0, 3.0)) {
            for (rotation in listOf(0, 90)) {
                val cam = camera(yawDeg = 0.0, rollDeg = roll, rotation = rotation)
                val cal = create(cam, listOf(0.0, 20.12))
                for (s in listOf(1.0, 8.0, 19.0)) {
                    for (h in listOf(0.5, 1.5, 2.8)) {
                        val p = cam.project(V3(s, 0.0, h))!!
                        val w = cal.project(p.x, p.y)!!
                        assertEquals("roll $roll s $s h $h", s, w.s, 1e-6)
                        // Side-on, the vertical scale equals the path scale, so h is exact too.
                        assertEquals("roll $roll s $s h $h", h, w.h, 1e-6)
                    }
                }
                // Yawed (oblique) path with the perspective map: s stays exact, h is positive above the line.
                val oblique = camera(yawDeg = 20.0, rollDeg = roll, rotation = rotation)
                val calO = create(oblique, listOf(0.0, 1.22, 18.90, 20.12))
                for (s in listOf(2.0, 12.0)) {
                    val p = oblique.project(V3(s, 0.0, 1.8))!!
                    val w = calO.project(p.x, p.y)!!
                    assertEquals(s, w.s, 1e-6)
                    assertTrue(w.h > 1.5 && w.h < 2.3)
                }
            }
        }
    }

    @Test
    fun axisAngleMeasuresTiltAgainstTheHorizontalOfDown() {
        val flat = (PathCalibration.create(listOf(CalPoint(100.0, 500.0, 0.0), CalPoint(1100.0, 500.0, 20.12)), Vec2(0.0, 1.0), 1280, 720) as CalibrationResult.Ok).calibration
        assertEquals(0.0, flat.axisAngleDeg, 1e-9)
        val dx = 800.0 * cos(Math.toRadians(25.0))
        val dy = 800.0 * sin(Math.toRadians(25.0))
        val tilted = (PathCalibration.create(listOf(CalPoint(200.0, 100.0, 0.0), CalPoint(200 + dx, 100 + dy, 20.12)), Vec2(0.0, 1.0), 1280, 720) as CalibrationResult.Ok).calibration
        assertEquals(25.0, tilted.axisAngleDeg, 1e-9)
        // The same tilted line with a phone rolled by the same angle is level: the angle follows
        // the down vector, not the buffer axes.
        val rolledDown = Vec2(-sin(Math.toRadians(25.0)), cos(Math.toRadians(25.0)))
        val level = (PathCalibration.create(listOf(CalPoint(200.0, 100.0, 0.0), CalPoint(200 + dx, 100 + dy, 20.12)), rolledDown, 1280, 720) as CalibrationResult.Ok).calibration
        assertEquals(0.0, level.axisAngleDeg, 1e-6)
    }

    @Test
    fun errorCodes() {
        val good = listOf(CalPoint(100.0, 500.0, 0.0), CalPoint(1100.0, 520.0, 20.12))
        assertNull(errorOf(good))
        assertEquals("tooFewPoints", errorOf(emptyList()))
        assertEquals("tooFewPoints", errorOf(good.take(1)))
        assertEquals("tooFewPoints", errorOf(listOf(good[0], CalPoint(Double.NaN, 500.0, 20.12))))
        assertEquals("pointsTooClose", errorOf(listOf(CalPoint(100.0, 500.0, 0.0), CalPoint(125.0, 520.0, 20.12))))
        assertEquals(
            "pointsTooClose",
            errorOf(listOf(CalPoint(100.0, 500.0, 0.0), CalPoint(600.0, 500.0, 10.0), CalPoint(630.0, 505.0, 11.0), CalPoint(1100.0, 500.0, 20.12))),
        )
        // 45 px apart, but mostly across the path: too close along it.
        assertEquals(
            "pointsTooClose",
            errorOf(listOf(CalPoint(100.0, 500.0, 0.0), CalPoint(600.0, 500.0, 10.0), CalPoint(610.0, 456.0, 11.0), CalPoint(1100.0, 500.0, 20.12))),
        )
        assertEquals("duplicateDistance", errorOf(listOf(CalPoint(100.0, 500.0, 5.0), CalPoint(1100.0, 520.0, 5.0))))
        assertEquals(
            "nonMonotonic",
            errorOf(listOf(CalPoint(100.0, 500.0, 0.0), CalPoint(1100.0, 500.0, 10.0), CalPoint(600.0, 500.0, 20.12))),
        )
        assertEquals("axisTooVertical", errorOf(listOf(CalPoint(600.0, 50.0, 0.0), CalPoint(640.0, 650.0, 20.12))))
        // 20° from vertical is still allowed (|cross| = sin 20° ≈ 0.342 ≥ 0.34) …
        val ok20 = listOf(CalPoint(600.0, 50.0, 0.0), CalPoint(600.0 + 600 * sin(Math.toRadians(20.5)), 50.0 + 600 * cos(Math.toRadians(20.5)), 20.12))
        assertNull(errorOf(ok20))
        // … and the check follows the down vector, not the buffer axes.
        assertEquals("axisTooVertical", errorOf(good, down = Vec2(1.0, 0.02)))
        assertEquals("invalidDown", errorOf(good, down = Vec2(0.0, 0.0)))
        assertEquals("invalidDown", errorOf(good, down = Vec2(Double.NaN, 1.0)))
        assertEquals("invalidDown", errorOf(good, down = Vec2(0.0, Double.POSITIVE_INFINITY)))
    }

    @Test
    fun markerOrderDoesNotMatterAndPointsAreKeptAsGiven() {
        val pts = listOf(CalPoint(1100.0, 520.0, 20.12), CalPoint(100.0, 500.0, 0.0))
        val cal = (PathCalibration.create(pts, Vec2(0.0, 2.0), 1280, 720) as CalibrationResult.Ok).calibration
        assertEquals(pts, cal.points)
        assertEquals(1.0, cal.down.norm(), 1e-12)
        assertEquals(0.0, cal.project(100.0, 500.0)!!.s, 1e-9)
        assertEquals(20.12, cal.project(1100.0, 520.0)!!.s, 1e-9)
    }

    @Test
    fun projectionIsLimitedToTheMappedRange() {
        val cal = create(camera(yawDeg = 0.0), listOf(0.0, 20.12))
        val mpp = cal.metersPerPixelAt(10.0)
        val p0 = camera(yawDeg = 0.0).project(V3(0.0, 0.0, 0.0))!!
        val axis = (camera(yawDeg = 0.0).project(V3(20.12, 0.0, 0.0))!! - p0).normalized()
        val inside = p0 - axis * (4.5 / mpp)
        val outside = p0 - axis * (5.5 / mpp)
        assertNotNull(cal.project(inside.x, inside.y))
        assertNull(cal.project(outside.x, outside.y))
        assertNull(cal.project(Double.NaN, 10.0))
    }

    @Test
    fun roiBandCoversThePathAndClipsToTheBuffer() {
        for (yaw in listOf(0.0, 25.0)) {
            val cam = camera(yawDeg = yaw)
            val meters = if (yaw == 0.0) listOf(0.0, 20.12) else listOf(0.0, 1.22, 18.90, 20.12)
            val cal = create(cam, meters)
            val poly = cal.roiPolygon(bowling)
            assertTrue(poly.size >= 4)
            fun inside(s: Double, h: Double): Boolean {
                val p = cam.project(V3(s, 0.0, h))!!
                return cal.contains(p.x, p.y, bowling)
            }
            assertTrue(inside(10.0, 0.0))
            assertTrue(inside(-1.5, 1.0))
            assertTrue(inside(21.5, 2.0))
            assertTrue(inside(5.0, 2.5))
            assertFalse(inside(-2.6, 1.0))
            assertFalse(inside(22.8, 1.0))
            assertFalse(inside(10.0, 3.9))
            assertFalse(inside(10.0, -0.6))
            // A wider margin widens the band.
            val p = cam.project(V3(-2.6, 0.0, 1.0))!!
            assertTrue(cal.contains(p.x, p.y, bowling, marginM = 3.0))
            val b = cal.roiBounds(bowling)
            assertTrue(b.left >= 0.0 && b.top >= 0.0 && b.right <= cal.bufferWidth && b.bottom <= cal.bufferHeight)
            assertEquals(poly.minOf { it.x }.coerceIn(0.0, cal.bufferWidth.toDouble()), b.left, 1e-9)
            assertEquals(poly.minOf { it.y }.coerceIn(0.0, cal.bufferHeight.toDouble()), b.top, 1e-9)
        }
        // A band that sticks out of the buffer is clipped.
        val cal = (PathCalibration.create(listOf(CalPoint(5.0, 710.0, 0.0), CalPoint(1270.0, 710.0, 20.12)), Vec2(0.0, 1.0), 1280, 720) as CalibrationResult.Ok).calibration
        val b = cal.roiBounds(bowling)
        assertEquals(0.0, b.left, 0.0)
        assertEquals(1280.0, b.right, 0.0)
        assertEquals(720.0, b.bottom, 0.0)
    }

    @Test
    fun tapUncertaintyForTwoMarkersIsRootTwoTimesTapOverBaseline() {
        val cal = (PathCalibration.create(listOf(CalPoint(100.0, 500.0, 0.0), CalPoint(1100.0, 500.0, 20.12)), Vec2(0.0, 1.0), 1280, 720) as CalibrationResult.Ok).calibration
        val u = cal.chordScaleUncertainty(1.0, 13.0, 1.5)
        assertEquals(sqrt(2.0) * 1.5 / 1000.0, u, 2e-5)
    }

    /** Projective taps that would put the vanishing point inside the mapped range fall back to affine. */
    @Test
    fun inconsistentPerspectiveFallsBackToAffine() {
        // Spacing that implies an extreme perspective (the scale changes ~30× across 20 m).
        val pts = listOf(CalPoint(100.0, 500.0, 0.0), CalPoint(900.0, 500.0, 2.0), CalPoint(1000.0, 500.0, 20.12))
        val cal = (PathCalibration.create(pts, Vec2(0.0, 1.0), 1280, 720) as CalibrationResult.Ok).calibration
        assertFalse(cal.isProjective)
        // The fallback still maps the outer markers sensibly (least squares, monotonic).
        val a = cal.project(100.0, 500.0)!!.s
        val b = cal.project(1000.0, 500.0)!!.s
        assertTrue(b > a)
        assertTrue(abs(cal.metersPerPixelAt(5.0) - cal.metersPerPixelAt(15.0)) < 1e-12)
    }
}
