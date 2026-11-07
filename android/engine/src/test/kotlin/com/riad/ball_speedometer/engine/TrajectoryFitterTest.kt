package com.riad.ball_speedometer.engine

import com.riad.ball_speedometer.engine.sim.BallFlight
import com.riad.ball_speedometer.engine.sim.V3
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.roundToLong
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * The fitter on exact trajectories: a side-on view with a uniform 2 cm/px scale, so that the
 * flight's x and z are the track's s and h and only the fitting itself is under test.
 */
class TrajectoryFitterTest {
    private val mpp = 0.02
    private val originU = 100.0
    private val groundV = 650.0
    private val calibration = (
        PathCalibration.create(
            listOf(CalPoint(originU, groundV, 0.0), CalPoint(originU + 20.12 / mpp, groundV, 20.12)),
            Vec2(0.0, 1.0), 1280, 720,
        ) as CalibrationResult.Ok
        ).calibration

    private fun fitter(sport: Sport) = TrajectoryFitter(SportProfile.forSport(sport), calibration, 0.5)

    private fun physics(sport: Sport) = SportProfile.forSport(sport).let {
        BallFlight.Physics(dragK = it.dragK, radiusM = it.ballDiameterM / 2, horizontalRetention = 0.87)
    }

    private fun point(x: Double, z: Double, t: Double, frame: Long, area: Double = 20.0): TrackPoint {
        val u = originU + x / mpp
        val v = groundV - z / mpp
        val w = calibration.project(u, v)!!
        val ns = 1_000_000_000_000L + (t * 1e9).roundToLong()
        return TrackPoint(u, v, ns, w.s, w.h, w.metersPerPixel, area, 1_000_000L, frame, ns)
    }

    private fun sample(flight: BallFlight, fps: Double, from: Double = 0.0, to: Double = flight.duration): List<TrackPoint> {
        val out = ArrayList<TrackPoint>()
        var k = 0L
        while (true) {
            val t = from + k / fps
            if (t > to) break
            val p = flight.position(t)
            out += point(p.x, p.z, t, k)
            k++
        }
        return out
    }

    private fun measurement(outcome: FitOutcome): Measurement = when (outcome) {
        is FitOutcome.Success -> outcome.measurement
        is FitOutcome.Failure -> {
            fail("expected a measurement, got ${outcome.reason}: ${outcome.detail}")
            error("unreachable")
        }
    }

    private fun reason(outcome: FitOutcome): String = when (outcome) {
        is FitOutcome.Failure -> outcome.reason
        is FitOutcome.Success -> {
            fail("expected a rejection, got ${outcome.measurement.releaseSpeedKmh} km/h")
            error("unreachable")
        }
    }

    private fun delivery(kmh: Double, elevationDeg: Double, z0: Double = 2.2): BallFlight {
        val v = kmh / 3.6
        val e = Math.toRadians(elevationDeg)
        return BallFlight.simulate(V3(1.0, 0.0, z0), V3(v * cos(e), 0.0, v * sin(e)), physics(Sport.CRICKET_BOWLING), 2.0, xMax = 24.0)
    }

    @Test
    fun releaseSpeedIsExactOnACleanDelivery() {
        for (fps in listOf(30.0, 60.0, 240.0)) {
            for (kmh in listOf(70.0, 120.0, 155.0)) {
                val flight = delivery(kmh, -4.0)
                val firstBounce = flight.bounceTimes.first()
                val m = measurement(fitter(Sport.CRICKET_BOWLING).fit(sample(flight, fps, to = firstBounce - 1e-3)))
                assertEquals("fps $fps kmh $kmh", kmh, m.releaseSpeedKmh, kmh * 0.0005)
                assertEquals(2.2, m.releaseHeightM!!, 0.01)
                // Clean data: confident, with a margin dominated by the unknown sideways offset (1.5 %).
                assertTrue("confidence ${m.confidence}", m.confidence > (if (m.pointsUsed >= 12) 0.6 else 0.35))
                assertTrue("margin ${m.errorMarginKmh}", m.errorMarginKmh > 0.015 * kmh && m.errorMarginKmh < 0.03 * kmh)
            }
        }
    }

    @Test
    fun bounceIsSplitAndTheOtherSpeedsFollowTheFlight() {
        val fps = 120.0
        val flight = delivery(130.0, -5.0)
        val tb = flight.bounceTimes.first()
        val points = sample(flight, fps, to = 0.6)
        val m = measurement(fitter(Sport.CRICKET_BOWLING).fit(points))
        assertEquals(130.0, m.releaseSpeedKmh, 0.1)
        assertNotNull(m.bounceIndex)
        val bounce = m.bounceIndex!!
        assertTrue("bounce index $bounce vs true ${tb * fps}", abs(bounce - tb * fps) <= 1.0)
        // Pre-bounce: end speed, flight time, distance, average speed.
        val lastPre = (0 until points.size).last { it / fps <= tb }
        val tLast = lastPre / fps
        assertEquals(flight.speed(tLast) * 3.6, m.endSpeedKmh!!, 0.5)
        assertEquals(tLast * 1000, m.flightTimeMs, 1.0)
        var arc = 0.0
        var prev = flight.position(0.0)
        var t = 0.0
        while (t < tLast) {
            t = minOf(tLast, t + 1e-4)
            val p = flight.position(t)
            arc += sqrt((p.x - prev.x) * (p.x - prev.x) + (p.z - prev.z) * (p.z - prev.z))
            prev = p
        }
        assertEquals(arc, m.distanceM, 0.02)
        assertEquals(arc / tLast * 3.6, m.averageSpeedKmh, 0.3)
        // Post-bounce: horizontal retention 0.87, vertical restitution 0.5.
        val firstPost = lastPre + 1
        assertEquals(flight.speed(firstPost / fps) * 3.6, m.postBounceSpeedKmh!!, 1.5)
        assertTrue(m.releaseSpeedKmh > m.endSpeedKmh!! && m.endSpeedKmh!! > m.postBounceSpeedKmh!!)
    }

    @Test
    fun loftedKickUsesTheFull3dDrag() {
        val p = physics(Sport.FOOTBALL_KICK)
        for (deg in listOf(5.0, 15.0, 25.0)) {
            val v = 100.0 / 3.6
            val e = Math.toRadians(deg)
            val flight = BallFlight.simulate(V3(1.0, 0.0, 0.11), V3(v * cos(e), 0.0, v * sin(e)), p, 1.0)
            val end = minOf(0.6, (flight.bounceTimes.firstOrNull() ?: 1.0) - 1e-3)
            val m = measurement(fitter(Sport.FOOTBALL_KICK).fit(sample(flight, 120.0, to = end)))
            assertEquals("launch $deg", 100.0, m.releaseSpeedKmh, 0.1)
        }
    }

    @Test
    fun groundRollingBallIsNotForcedOntoAParabola() {
        val p = physics(Sport.FOOTBALL_KICK)
        val flight = BallFlight.simulate(V3(1.0, 0.0, 0.11), V3(12.0, 0.0, 0.0), p, 2.0)
        val m = measurement(fitter(Sport.FOOTBALL_KICK).fit(sample(flight, 60.0, to = 1.5)))
        assertEquals(12.0 * 3.6, m.releaseSpeedKmh, 12.0 * 3.6 * 0.01)
    }

    @Test
    fun grossOutliersDoNotMoveTheResult() {
        val flight = delivery(120.0, -4.0)
        val clean = sample(flight, 120.0, to = flight.bounceTimes.first() - 1e-3)
        val dirty = clean.toMutableList()
        for (i in listOf(7, 19, 30)) {
            val q = dirty[i]
            dirty[i] = point(q.s + 0.4, q.h - 0.3, (q.timeNs - 1_000_000_000_000L) * 1e-9, q.frameIndex)
        }
        val a = measurement(fitter(Sport.CRICKET_BOWLING).fit(clean)).releaseSpeedKmh
        val b = measurement(fitter(Sport.CRICKET_BOWLING).fit(dirty)).releaseSpeedKmh
        assertEquals(a, b, a * 0.001)
    }

    @Test
    fun aSlowerBlobBeforeReleaseIsTrimmed() {
        val fps = 120.0
        val flight = delivery(110.0, -3.0)
        val start = flight.position(0.0)
        val points = ArrayList<TrackPoint>()
        // 0.25 s of a hand/arm blob moving at 6 m/s that ends where the ball is released.
        val n = (0.25 * fps).toInt()
        for (k in 0 until n) {
            val t = (k - n) / fps
            points += point(start.x + 6.0 * t, start.z, t, k.toLong(), area = 60.0)
        }
        var k = 0
        while (k / fps < flight.bounceTimes.first() - 1e-3) {
            val t = k / fps
            val p = flight.position(t)
            points += point(p.x, p.z, t, (n + k).toLong())
            k++
        }
        val m = measurement(fitter(Sport.CRICKET_BOWLING).fit(points))
        assertEquals(110.0, m.releaseSpeedKmh, 0.3)
        assertTrue("track should start at the release, has ${m.track.size} points", m.track.size <= k + 1)
    }

    @Test
    fun aStrayFirstPointIsDropped() {
        val flight = delivery(125.0, -4.0)
        val ball = sample(flight, 60.0, from = 1.0 / 60, to = flight.bounceTimes.first() - 1e-3)
        val stray = point(flight.position(0.0).x - 1.1, 1.0, 0.0, 0)
        val m = measurement(fitter(Sport.CRICKET_BOWLING).fit(listOf(stray) + ball))
        assertEquals(flight.speed(1.0 / 60) * 3.6, m.releaseSpeedKmh, 0.2)
        assertEquals(ball.size, m.track.size)
    }

    @Test
    fun rejections() {
        val bowling = fitter(Sport.CRICKET_BOWLING)
        // Too slow / too fast for bowling (30–175 km/h).
        assertEquals("tooSlow", reason(bowling.fit(sample(delivery(22.0, 2.0), 60.0, to = 0.4))))
        assertEquals("tooFast", reason(bowling.fit(sample(delivery(195.0, -3.0), 120.0, to = 0.2))))
        // Directional: from the last marker toward the first.
        val back = BallFlight.simulate(V3(19.0, 0.0, 2.2), V3(-33.0, 0.0, -2.0), physics(Sport.CRICKET_BOWLING), 0.3, xMin = -5.0)
        assertEquals("wrongDirection", reason(bowling.fit(sample(back, 60.0, to = 0.25))))
        // The same reversed flight is fine for a non-directional profile.
        assertNull((fitter(Sport.CRICKET_THROW).fit(sample(back, 60.0, to = 0.25)) as? FitOutcome.Failure)?.reason)
        // Covers only 1.5 m.
        assertEquals("shortSpan", reason(bowling.fit(sample(delivery(90.0, 0.0), 120.0, to = 1.5 / 25.0))))
        // Three points.
        assertEquals("tooFewPoints", reason(bowling.fit(sample(delivery(90.0, 0.0), 30.0, to = 0.07))))
        // Scatter that no ballistic path explains.
        val rng = kotlin.random.Random(3)
        val scatter = (0 until 24).map { i ->
            point(1.0 + 0.5 * i + rng.nextDouble(-0.3, 0.3), 1.5 + rng.nextDouble(-0.4, 0.4), i / 60.0, i.toLong())
        }
        assertEquals("poorFit", reason(bowling.fit(scatter)))
    }
}
