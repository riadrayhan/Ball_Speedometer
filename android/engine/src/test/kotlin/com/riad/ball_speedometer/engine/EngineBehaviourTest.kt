package com.riad.ball_speedometer.engine

import com.riad.ball_speedometer.engine.sim.BallFlight
import com.riad.ball_speedometer.engine.sim.FlightKind
import com.riad.ball_speedometer.engine.sim.FollowUp
import com.riad.ball_speedometer.engine.sim.Scenario
import com.riad.ball_speedometer.engine.sim.SceneSimulator
import com.riad.ball_speedometer.engine.sim.V3
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Locale
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.roundToLong
import kotlin.math.sin

class EngineBehaviourTest {

    // ------------------------------------------------------------------ scene-level behaviour

    @Test
    fun distractorOnlyScenesProduceNoMeasurement() {
        for (fps in listOf(60.0, 120.0, 240.0)) {
            val scenario = Scenario(
                name = "bowler only", sport = Sport.CRICKET_BOWLING, flight = FlightKind.NONE, fps = fps,
                bowlerDistractor = true, falsePerFrame = 0.3, idleDurationS = 2.0,
            )
            for (seed in 1..40) {
                val run = SceneSimulator.run(scenario, seed)
                assertTrue("fps $fps seed $seed: ${run.measurements}", run.measurements.isEmpty())
            }
        }
    }

    @Test
    fun noiseOnlyScenesProduceNoMeasurement() {
        for (sport in Sport.entries) {
            for (fps in listOf(30.0, 60.0, 120.0, 240.0)) {
                val scenario = Scenario(
                    name = "noise ${sport.key}", sport = sport, flight = FlightKind.NONE, fps = fps,
                    falsePerFrame = 2.0, globalMotionProbability = 0.02, idleDurationS = 4.0,
                )
                for (seed in 1..20) {
                    val run = SceneSimulator.run(scenario, seed)
                    assertTrue("${sport.key} fps $fps seed $seed: ${run.measurements}", run.measurements.isEmpty())
                }
            }
        }
    }

    @Test
    fun directionalProfileRejectsReversedMotion() {
        for (fps in listOf(60.0, 120.0)) {
            val scenario = Scenario(
                name = "reversed bowling", sport = Sport.CRICKET_BOWLING, flight = FlightKind.BOWLING, fps = fps,
                reversed = true,
            )
            var wrongDirection = 0
            for (seed in 1..40) {
                val run = SceneSimulator.run(scenario, seed)
                assertTrue("fps $fps seed $seed measured a reversed delivery", run.measurements.isEmpty())
                if (run.rejections.any { it.reason == EngineEvent.REJECT_WRONG_DIRECTION }) wrongDirection++
            }
            assertTrue("only $wrongDirection/40 reported wrongDirection", wrongDirection >= 36)
        }
        // A non-directional profile measures the same reversed motion.
        val throwBack = Scenario(
            name = "reversed throw", sport = Sport.CRICKET_THROW, flight = FlightKind.THROW, fps = 120.0,
            reversed = true, speedKmh = 60.0..120.0, launchDeg = -3.0..12.0, yawDeg = -15.0..15.0,
        )
        val measured = (1..40).count { SceneSimulator.run(throwBack, it).measurements.size == 1 }
        assertTrue("reversed throws measured $measured/40", measured >= 38)
    }

    @Test
    fun cooldownSuppressesARebound() {
        val base = Scenario(
            name = "throw + rebound", sport = Sport.CRICKET_THROW, flight = FlightKind.THROW, fps = 120.0,
            speedKmh = 70.0..110.0, launchDeg = 0.0..6.0, yawDeg = -10.0..10.0, cooldownMs = 3000,
            followUps = listOf(
                FollowUp(startS = 2.7, reversed = true, speedKmh = 50.0..80.0),
                FollowUp(startS = 7.0, reversed = false, speedKmh = 70.0..110.0),
            ),
        )
        for (seed in 1..10) {
            val run = SceneSimulator.run(base, seed)
            val starts = run.measurements.map { run.simTime(it.trackTimesNs.first()) }
            assertEquals("seed $seed starts $starts", 2, starts.size)
            assertTrue("seed $seed first $starts", starts[0] < 0.2)
            assertTrue("seed $seed second $starts", starts[1] in 7.0..7.3)
            // Without the cooldown the rebound is measured too.
            val noCooldown = SceneSimulator.run(base.copy(cooldownMs = 0), seed)
            val starts0 = noCooldown.measurements.map { noCooldown.simTime(it.trackTimesNs.first()) }
            assertTrue("seed $seed without cooldown $starts0", starts0.any { it in 2.7..3.0 })
        }
    }

    @Test
    fun bounceIsFoundForBowlingDeliveries() {
        for (fps in listOf(60.0, 120.0)) {
            val scenario = Scenario(
                name = "bounce", sport = Sport.CRICKET_BOWLING, flight = FlightKind.BOWLING, fps = fps, bowlerDistractor = true,
            )
            var found = 0
            var total = 0
            for (seed in 1..40) {
                val run = SceneSimulator.run(scenario, seed)
                val m = run.measurements.singleOrNull() ?: continue
                total++
                val index = m.bounceIndex ?: continue
                val trueBounce = run.flight!!.bounceTimes.first()
                val atIndex = run.simTime(m.trackTimesNs[index])
                assertTrue(
                    "fps $fps seed $seed bounce at %.4f s, true %.4f s".format(Locale.ROOT, atIndex, trueBounce),
                    abs(atIndex - trueBounce) <= 2.5 / fps,
                )
                found++
            }
            assertTrue("bounce found in $found/$total deliveries at $fps fps", found >= total * 0.9)
            assertTrue(total >= 38)
        }
    }

    @Test
    fun globalMotionFramesCountAsMisses() {
        val scenario = Scenario(
            name = "shaky", sport = Sport.CRICKET_BOWLING, flight = FlightKind.BOWLING, fps = 120.0,
            bowlerDistractor = true, globalMotionProbability = 0.08,
        )
        var measured = 0
        for (seed in 1..40) {
            val run = SceneSimulator.run(scenario, seed)
            val m = run.measurements.singleOrNull() ?: continue
            val truth = run.truthAtFirstPointKmh(m)
            assertTrue("seed $seed error", abs(m.releaseSpeedKmh - truth) / truth < 0.02)
            measured++
        }
        assertTrue("measured $measured/40 with shaky frames", measured >= 38)

        // Perfect detections flagged as global motion are never used.
        val feed = Feed(Sport.CRICKET_BOWLING)
        val events = feed.runFlight(feed.delivery(130.0), fps = 120.0, globalMotion = true) + feed.engine.flush()
        assertTrue(events.toString(), events.isEmpty())
    }

    @Test
    fun trackUpdatesAreAtMostOnePerFrameAndClearWhenTheTrackEnds() {
        val scenario = Scenario(
            name = "updates", sport = Sport.CRICKET_BOWLING, flight = FlightKind.BOWLING, fps = 60.0, bowlerDistractor = true,
        )
        for (seed in 1..10) {
            val run = SceneSimulator.run(scenario, seed)
            for ((i, out) in run.eventsPerFrame.withIndex()) {
                val updates = out.count { it is EngineEvent.TrackUpdate }
                assertTrue("seed $seed frame $i: $updates updates", updates <= 1)
                if (updates == 1) assertTrue("TrackUpdate must come last", out.last() is EngineEvent.TrackUpdate)
            }
            val updates = run.events.filterIsInstance<EngineEvent.TrackUpdate>()
            assertTrue(updates.isNotEmpty())
            assertTrue("seed $seed: overlay never cleared", updates.last().points.isEmpty())
            assertTrue("a confirmed track was shown", updates.any { it.confirmed && it.points.isNotEmpty() })
            // The measured track is cleared right away: the clearing update is in the measurement's frame.
            val frame = run.eventsPerFrame.first { out -> out.any { it is EngineEvent.MeasurementReady } }
            val last = frame.last()
            assertTrue(last is EngineEvent.TrackUpdate && last.points.isEmpty())
        }
    }

    @Test
    fun sameInputsGiveIdenticalOutputs() {
        for (scenario in listOf(
            Scenario(name = "det bowl", sport = Sport.CRICKET_BOWLING, flight = FlightKind.BOWLING, fps = 120.0, bowlerDistractor = true, falsePerFrame = 0.5),
            Scenario(name = "det kick", sport = Sport.FOOTBALL_KICK, flight = FlightKind.KICK, fps = 60.0, yawDeg = -10.0..10.0, speedKmh = 30.0..130.0),
        )) {
            for (seed in 1..5) {
                val a = SceneSimulator.run(scenario, seed).events
                val b = SceneSimulator.run(scenario, seed).events
                assertEquals(a, b)
                assertTrue(a.any { it is EngineEvent.MeasurementReady })
            }
        }
        // And the same engine after reset() replays identically.
        val feed = Feed(Sport.CRICKET_BOWLING)
        val first = feed.runFlight(feed.delivery(120.0), fps = 120.0, startAtS = 0.0) + feed.engine.flush()
        feed.engine.reset()
        val second = feed.runFlight(feed.delivery(120.0), fps = 120.0, startAtS = 0.0) + feed.engine.flush()
        assertEquals(first, second)
        assertEquals(1, first.count { it is EngineEvent.MeasurementReady })
    }

    @Test
    fun perFrameProcessingStaysWithinBudget() {
        val busy = Scenario(
            name = "busy", sport = Sport.CRICKET_BOWLING, flight = FlightKind.BOWLING, fps = 240.0,
            bowlerDistractor = true, falsePerFrame = 13.0,
        )
        // Warm the JIT, then keep the best of several measurements (shared CI machines are noisy).
        repeat(3) { SceneSimulator.run(busy, 100 + it) }
        var bestMean = Double.MAX_VALUE
        var bestP99 = Double.MAX_VALUE
        var worst = 0L
        var frames = 0
        repeat(3) { rep ->
            val all = ArrayList<Long>()
            for (seed in 1..4) {
                val run = SceneSimulator.run(busy, rep * 10 + seed)
                all += run.processNanos.toList()
            }
            all.sort()
            frames = all.size
            bestMean = minOf(bestMean, all.average() / 1e6)
            bestP99 = minOf(bestP99, all[(all.size * 0.99).toInt()] / 1e6)
            worst = maxOf(worst, all.last())
        }
        println(
            "processFrame @240 fps with ~15 detections/frame: mean %.4f ms, p99 %.4f ms, worst %.3f ms over %d frames"
                .format(Locale.ROOT, bestMean, bestP99, worst / 1e6, frames),
        )
        assertTrue("mean %.4f ms".format(Locale.ROOT, bestMean), bestMean < 0.25)
        assertTrue("p99 %.4f ms".format(Locale.ROOT, bestP99), bestP99 < 1.0)

        // The heaviest single frame is the one that closes and fits a long track: a slow 240 fps
        // kick along the ground, tracked across the whole ROI (several hundred points).
        val kick = Scenario(
            name = "long kick", sport = Sport.FOOTBALL_KICK, flight = FlightKind.KICK, fps = 240.0,
            yawDeg = -10.0..10.0, speedKmh = 30.0..45.0, launchDeg = 0.0..3.0,
        )
        repeat(2) { SceneSimulator.run(kick, 200 + it) }
        var fitFrameNs = Long.MAX_VALUE
        var longest = 0
        for (seed in 1..4) {
            val run = SceneSimulator.run(kick, seed)
            val closing = run.eventsPerFrame.indexOfFirst { out -> out.any { it is EngineEvent.MeasurementReady } }
            if (closing < 0) continue
            val size = run.measurements.first().track.size
            if (size > longest) {
                longest = size
                fitFrameNs = run.processNanos[closing]
            }
        }
        println("frame that closes and fits a %d-point track: %.3f ms".format(Locale.ROOT, longest, fitFrameNs / 1e6))
        assertTrue(longest > 200)
        assertTrue("fit frame %.3f ms".format(Locale.ROOT, fitFrameNs / 1e6), fitFrameNs < 25_000_000L)
    }

    // ------------------------------------------------------------------ hand-fed behaviour

    @Test
    fun isTrackingFollowsTheBallAndFlushFinalizes() {
        val feed = Feed(Sport.CRICKET_BOWLING)
        val flight = feed.delivery(125.0)
        assertFalse(feed.engine.isTracking)
        // Stop feeding shortly after the bounce, while the ball is still in the ROI.
        val bounce = flight.bounceTimes.first()
        val events = feed.runFlight(flight, fps = 120.0, until = bounce + 0.08, tail = 0.0)
        assertTrue(feed.engine.isTracking)
        assertTrue(events.none { it is EngineEvent.MeasurementReady })
        val flushed = feed.engine.flush()
        assertFalse(feed.engine.isTracking)
        val m = flushed.filterIsInstance<EngineEvent.MeasurementReady>().single().measurement
        assertEquals(125.0, m.releaseSpeedKmh, 0.4)
        assertTrue(flushed.last() is EngineEvent.TrackUpdate && (flushed.last() as EngineEvent.TrackUpdate).points.isEmpty())
        assertTrue(feed.engine.flush().isEmpty())
    }

    @Test
    fun cooldownIsMeasuredInFrameTimeAndResetClearsIt() {
        val feed = Feed(Sport.CRICKET_THROW, cooldownMs = 2000)
        val first = feed.runFlight(feed.delivery(100.0), fps = 120.0)
        assertEquals(1, first.count { it is EngineEvent.MeasurementReady })
        // Another ball 0.3 s later (frame time) is inside the cooldown.
        val second = feed.runFlight(feed.delivery(90.0), fps = 120.0, gap = 0.3)
        assertEquals(0, second.count { it is EngineEvent.MeasurementReady })
        assertTrue(second.none { it is EngineEvent.Rejected })
        // reset() clears the cooldown: the next ball is measured at once.
        feed.engine.reset()
        val third = feed.runFlight(feed.delivery(80.0), fps = 120.0, gap = 0.3)
        assertEquals(80.0, third.filterIsInstance<EngineEvent.MeasurementReady>().single().measurement.releaseSpeedKmh, 0.3)
        // And after the cooldown has passed in frame time, balls are measured again.
        val fourth = feed.runFlight(feed.delivery(95.0), fps = 120.0, gap = 2.5)
        assertEquals(1, fourth.count { it is EngineEvent.MeasurementReady })
    }

    @Test
    fun repeatedAndBackwardTimestamps() {
        val feed = Feed(Sport.CRICKET_BOWLING)
        val flight = feed.delivery(120.0)
        feed.runFlight(flight, fps = 120.0, until = 0.15, tail = 0.0)
        assertTrue(feed.engine.isTracking)
        // A repeated timestamp is ignored.
        assertTrue(feed.repeatLastFrame().isEmpty())
        assertTrue(feed.engine.isTracking)
        // Time going backwards (a new clip without reset) drops the half-seen track silently.
        val restart = feed.runFlight(flight, fps = 120.0, startAtS = -50.0)
        assertEquals(1, restart.count { it is EngineEvent.MeasurementReady })
        assertTrue(restart.none { it is EngineEvent.Rejected })
    }

    @Test
    fun aGentleThrowBelowTheRangeIsReportedAsTooSlow() {
        // A 20 km/h lob, like a test throw indoors, is under bowling's 30 km/h minimum: say so instead of staying silent.
        val lob = BallFlight.simulate(V3(1.0, 0.0, 1.0), V3(20 / 3.6, 0.0, 2.0), Feed.physics(Sport.CRICKET_BOWLING), 0.6)
        for (fps in listOf(30.0, 60.0)) {
            val feed = Feed(Sport.CRICKET_BOWLING)
            val events = feed.runFlight(lob, fps = fps) + feed.engine.flush()
            assertTrue("fps $fps: $events", events.none { it is EngineEvent.MeasurementReady })
            assertEquals(
                "fps $fps: $events",
                listOf(EngineEvent.REJECT_TOO_SLOW),
                events.filterIsInstance<EngineEvent.Rejected>().map { it.reason },
            )
        }
    }

    @Test
    fun highSensitivityConfirmsShorterTracks() {
        // 150 km/h seen for only 4 frames at 30 fps (4.2 m of flight).
        val flight = BallFlight.simulate(V3(3.0, 0.0, 2.0), V3(150 / 3.6, 0.0, -2.0), Feed.physics(Sport.CRICKET_BOWLING), 0.11)
        val normal = Feed(Sport.CRICKET_BOWLING, sensitivity = 0.5)
        val a = normal.runFlight(flight, fps = 30.0) + normal.engine.flush()
        assertTrue(a.none { it is EngineEvent.MeasurementReady })
        assertTrue(a.toString(), a.any { it is EngineEvent.Rejected && it.reason == EngineEvent.REJECT_TOO_FEW_POINTS })
        val sensitive = Feed(Sport.CRICKET_BOWLING, sensitivity = 0.9)
        val b = sensitive.runFlight(flight, fps = 30.0) + sensitive.engine.flush()
        assertEquals(150.0, b.filterIsInstance<EngineEvent.MeasurementReady>().single().measurement.releaseSpeedKmh, 1.5)
    }

    /**
     * Ideal side-on view, 2 cm per pixel, no rolling shutter: detections are exactly the ball's
     * world position, so these tests isolate the engine's state machine.
     */
    private class Feed(sport: Sport, sensitivity: Double = 0.5, cooldownMs: Long = 1200) {
        private val mpp = 0.02
        private val originU = 100.0
        private val groundV = 650.0
        val profile = SportProfile.forSport(sport)
        private val calibration = (
            PathCalibration.create(
                listOf(CalPoint(originU, groundV, 0.0), CalPoint(originU + 20.12 / mpp, groundV, 20.12)),
                Vec2(0.0, 1.0), 1280, 720,
            ) as CalibrationResult.Ok
            ).calibration
        val engine = SpeedEngine(EngineConfig(profile, sensitivity, cooldownMs), calibration)
        private var clockS = 0.0
        private var lastTs = 0L

        fun delivery(kmh: Double): BallFlight {
            val v = kmh / 3.6
            val e = Math.toRadians(-4.0)
            return BallFlight.simulate(V3(1.0, 0.0, 2.1), V3(v * cos(e), 0.0, v * sin(e)), physics(profile.sport), 2.0)
        }

        /**
         * Feeds [flight] from [lead] s before its release to its end (or [until]) plus [tail] s,
         * starting [gap] s after the previous call (or at [startAtS] if given).
         */
        fun runFlight(
            flight: BallFlight, fps: Double, until: Double = flight.duration, tail: Double = 0.3,
            lead: Double = 0.1, gap: Double = 0.0, startAtS: Double? = null, globalMotion: Boolean = false,
        ): List<EngineEvent> {
            val release = (startAtS ?: (clockS + gap)) + lead
            val out = ArrayList<EngineEvent>()
            var t = release - lead
            while (t <= release + until + tail) {
                val tau = t - release
                val dets = if (tau in -1e-9..minOf(until, flight.duration)) {
                    val p = flight.position(tau.coerceAtLeast(0.0))
                    listOf(Detection(originU + p.x / mpp, groundV - p.z / mpp, 20.0, 5.0, 5.0, 40.0))
                } else {
                    emptyList()
                }
                lastTs = EPOCH_NS + (t * 1e9).roundToLong()
                out += engine.processFrame(FrameInfo(lastTs, 0, 0, 1280, 720), dets, globalMotion)
                t += 1.0 / fps
            }
            clockS = t
            return out
        }

        fun repeatLastFrame(): List<EngineEvent> = engine.processFrame(FrameInfo(lastTs, 0, 0, 1280, 720), emptyList(), false)

        companion object {
            const val EPOCH_NS = 100_000_000_000L

            fun physics(sport: Sport) = SportProfile.forSport(sport).let {
                BallFlight.Physics(dragK = it.dragK, radiusM = it.ballDiameterM / 2, horizontalRetention = 0.87)
            }
        }
    }
}
