package com.riad.ball_speedometer.engine.sim

import com.riad.ball_speedometer.engine.CalPoint
import com.riad.ball_speedometer.engine.CalibrationResult
import com.riad.ball_speedometer.engine.Detection
import com.riad.ball_speedometer.engine.EngineConfig
import com.riad.ball_speedometer.engine.EngineEvent
import com.riad.ball_speedometer.engine.FrameInfo
import com.riad.ball_speedometer.engine.Measurement
import com.riad.ball_speedometer.engine.PathCalibration
import com.riad.ball_speedometer.engine.SpeedEngine
import com.riad.ball_speedometer.engine.Sport
import com.riad.ball_speedometer.engine.SportProfile
import com.riad.ball_speedometer.engine.Vec2
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToLong
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.random.Random

/** What kind of ball flight a scenario throws. */
enum class FlightKind { BOWLING, THROW, KICK, NONE }

/**
 * One family of randomized test scenes. Every range is sampled uniformly per seed; see
 * docs/ARCHITECTURE.md §4 "Accuracy test matrix".
 */
data class Scenario(
    val name: String,
    val sport: Sport,
    val flight: FlightKind,
    val fps: Double,
    val markers: List<Double> = listOf(0.0, 1.22, 18.90, 20.12),
    val yawDeg: ClosedFloatingPointRange<Double> = -30.0..30.0,
    val distanceM: ClosedFloatingPointRange<Double> = 18.0..30.0,
    val heightM: ClosedFloatingPointRange<Double> = 1.0..1.6,
    val pitchDeg: ClosedFloatingPointRange<Double> = -4.0..4.0,
    val rollDeg: ClosedFloatingPointRange<Double> = -3.0..3.0,
    val hfovDeg: ClosedFloatingPointRange<Double> = 65.0..75.0,
    val resolutions: List<Pair<Int, Int>> = listOf(1280 to 720, 1920 to 1080),
    val rotations: List<Int> = listOf(0, 90),
    /** Absolute sideways offset of the ball's line from the calibrated line (sign random). */
    val lineOffsetM: ClosedFloatingPointRange<Double> = 0.0..0.0,
    val speedKmh: ClosedFloatingPointRange<Double> = 60.0..160.0,
    val launchDeg: ClosedFloatingPointRange<Double> = 0.0..25.0,
    /** Bowling: bounce this far before the far marker. */
    val bounceBeforeEndM: ClosedFloatingPointRange<Double> = 4.0..10.0,
    val centroidSigmaPx: ClosedFloatingPointRange<Double> = 0.5..1.0,
    val missProbability: Double = 0.10,
    /** Expected false detections per frame inside the ROI. */
    val falsePerFrame: Double = 0.05,
    val bowlerDistractor: Boolean = false,
    val tapErrorPx: Double = 1.5,
    val timestampJitterNs: Long = 300_000,
    val skewMs: ClosedFloatingPointRange<Double> = 10.0..20.0,
    /** Mismatch between the real drag constant and the profile's (relative, uniform ±). */
    val dragMismatch: Double = 0.10,
    val globalMotionProbability: Double = 0.0,
    /** Reverse the direction of travel (from the last marker toward the first). */
    val reversed: Boolean = false,
    val sensitivity: Double = 0.5,
    val cooldownMs: Long = 1200,
    /** Further balls of the same kind in the same scene (rebounds, the next delivery). */
    val followUps: List<FollowUp> = emptyList(),
    /** Scene length after t = 0 when there is no ball (distractor- and noise-only scenes). */
    val idleDurationS: Double = 1.5,
)

/** Another ball released at sim time [startS], optionally in the opposite direction. */
data class FollowUp(val startS: Double, val reversed: Boolean, val speedKmh: ClosedFloatingPointRange<Double>)

/** Outcome of one simulated scene. */
class SceneRun(
    val seed: Int,
    val events: List<EngineEvent>,
    /** The scenario's main ball (released at t = 0). */
    val flight: BallFlight?,
    /** Every ball in the scene with its release time (s), main ball first. */
    val balls: List<Pair<Double, BallFlight>>,
    val camera: SimCamera,
    val calibration: PathCalibration,
    /** Engine time (ns) of the simulation's t = 0 (release). */
    val epochNs: Long,
    val distanceM: Double,
    val lineOffsetM: Double,
    val yawDeg: Double,
    val frameTimesNs: List<Long>,
    /** Wall-clock duration of every processFrame call, ns. */
    val processNanos: LongArray,
    /** Events returned by each processFrame call (flush excluded). */
    val eventsPerFrame: List<List<EngineEvent>>,
) {
    val measurements: List<Measurement> get() = events.filterIsInstance<EngineEvent.MeasurementReady>().map { it.measurement }
    val rejections: List<EngineEvent.Rejected> get() = events.filterIsInstance<EngineEvent.Rejected>()

    /** Sim time (s) of an engine timestamp. */
    fun simTime(ns: Long): Double = (ns - epochNs) * 1e-9

    /** True 3-D speed (km/h) at the measurement's first tracked point. */
    fun truthAtFirstPointKmh(m: Measurement): Double {
        val f = flight ?: return Double.NaN
        return f.speed(simTime(m.trackTimesNs.first()).coerceIn(0.0, f.duration)) * 3.6
    }

    fun truthReleaseKmh(): Double = (flight?.speed(0.0) ?: Double.NaN) * 3.6
}

/** Renders scenes through a [SimCamera] into engine frames and runs a [SpeedEngine] over them. */
object SceneSimulator {
    /** Engine clock offset of the simulation epoch, like a phone's monotonic clock after ~1.5 h. */
    private const val EPOCH_NS = 5_400_000_000_000L
    private const val PRE_ROLL_S = 0.6
    private const val SETUP_ATTEMPTS = 25

    fun run(scenario: Scenario, seed: Int, engineConfig: EngineConfig? = null): SceneRun {
        val rng = Random(seed * 7919 + scenario.name.hashCode())
        val profile = SportProfile.forSport(scenario.sport)
        val offset = rng.range(scenario.lineOffsetM) * (if (rng.nextBoolean()) 1 else -1)
        val pathMid = 0.5 * (scenario.markers.first() + scenario.markers.last())

        // Draw a camera set-up; if the engine rejects its calibration (e.g. the popping-crease
        // markers end up < 40 px apart at 720p from 30 m) the "user" sets up again, as the app asks.
        var camera: SimCamera? = null
        var calibration: PathCalibration? = null
        var distance = 0.0
        var yaw = 0.0
        var lastError: CalibrationResult? = null
        for (attempt in 0 until SETUP_ATTEMPTS) {
            val (w, h) = scenario.resolutions[rng.nextInt(scenario.resolutions.size)]
            val rotation = scenario.rotations[rng.nextInt(scenario.rotations.size)]
            val hfov = rng.range(scenario.hfovDeg)
            yaw = rng.range(scenario.yawDeg)
            val pitch = rng.range(scenario.pitchDeg)
            val roll = rng.range(scenario.rollDeg)
            val camHeight = rng.range(scenario.heightM)
            val side = if (rng.nextBoolean()) 1 else -1
            distance = rng.range(scenario.distanceM)
            // Move back until the whole calibrated path (± 1 m) and 3 m of height are in frame.
            var cam: SimCamera
            while (true) {
                cam = SimCamera.create(w, h, hfov, V3(pathMid, 0.0, 0.0), distance, camHeight, yaw, pitch, roll, side, rotation)
                if (framesPath(cam, scenario.markers.first() - 1.0, scenario.markers.last() + 1.0) || distance > 60.0) break
                distance += 0.5
            }
            // Calibration from noisy taps on the ground markers.
            val markers = scenario.markers.map { m ->
                val p = cam.project(V3(m, 0.0, 0.0)) ?: error("marker $m behind the camera")
                val r = scenario.tapErrorPx * sqrt(rng.nextDouble())
                val a = rng.nextDouble() * 2 * PI
                CalPoint(p.x + r * cos(a), p.y + r * sin(a), m)
            }
            val result = PathCalibration.create(markers, cam.downBuffer, cam.bufferWidth, cam.bufferHeight)
            if (result is CalibrationResult.Ok) {
                camera = cam
                calibration = result.calibration
                break
            }
            lastError = result
        }
        if (camera == null || calibration == null) error("no valid set-up for ${scenario.name} seed $seed: $lastError")

        val physics = BallFlight.Physics(
            dragK = profile.dragK * (1.0 + scenario.dragMismatch * (2 * rng.nextDouble() - 1)),
            radiusM = profile.ballDiameterM / 2,
            horizontalRetention = rng.range(0.85..0.90),
        )
        val heading = if (scenario.reversed) -1 else 1
        val sStart = if (heading > 0) scenario.markers.first() else scenario.markers.last()
        val flight = makeFlight(scenario, scenario.flight, heading, scenario.speedKmh, offset, physics, profile, rng)
        val balls = ArrayList<Pair<Double, BallFlight>>()
        if (flight != null) balls += 0.0 to flight
        for (f in scenario.followUps) {
            val h = if (f.reversed) -heading else heading
            makeFlight(scenario, scenario.flight, h, f.speedKmh, offset, physics, profile, rng)?.let { balls += f.startS to it }
        }
        val bowler = if (scenario.bowlerDistractor && flight != null) {
            val p0 = flight.position(0.0)
            Bowler(p0.x - heading * rng.range(0.2..0.6), p0.y, rng.range(1.0..1.4), heading * rng.range(5.0..7.0), rng.range(3.5..6.0))
        } else if (scenario.bowlerDistractor) {
            Bowler(sStart + heading * 1.0, offset, rng.range(1.0..1.4), heading * rng.range(5.0..7.0), rng.range(3.5..6.0))
        } else {
            null
        }

        val engine = SpeedEngine(
            engineConfig ?: EngineConfig(profile, sensitivity = scenario.sensitivity, cooldownMs = scenario.cooldownMs),
            calibration,
        )
        val renderer = Renderer(scenario, camera, calibration, profile, rng)
        val fpsTrue = scenario.fps * (1.0 + 0.002 * (2 * rng.nextDouble() - 1))
        val frameDt = 1.0 / fpsTrue
        val exposure = min(rng.range(0.5e-3..4e-3), 0.9 * frameDt)
        val skew = min(rng.range(scenario.skewMs) * 1e-3, 0.9 * frameDt)
        val end = (balls.maxOfOrNull { it.first + it.second.duration } ?: scenario.idleDurationS) + 0.3
        val events = ArrayList<EngineEvent>()
        val frameTimes = ArrayList<Long>()
        val nanos = ArrayList<Long>()
        val perFrame = ArrayList<List<EngineEvent>>()
        var t = -PRE_ROLL_S + rng.nextDouble() * frameDt
        while (t < end) {
            val dets = ArrayList<Detection>()
            for ((start, ball) in balls) {
                if (t + exposure + skew < start || t > start + ball.duration) continue
                if (rng.nextDouble() < scenario.missProbability) continue
                renderer.observe(t - start, exposure, skew, scenario.centroidSigmaPx, profile.ballDiameterM, 1.0) { tau ->
                    if (tau < 0.0 || tau > ball.duration) null else ball.position(tau)
                }?.let { dets += it }
            }
            if (bowler != null && rng.nextDouble() < 0.9) {
                renderer.observe(t, exposure, skew, 1.5..1.5, profile.ballDiameterM, bowler.areaFactor) { tau ->
                    if (tau < -0.4 || tau >= 0.0) null else bowler.position(tau)
                }?.let { dets += it }
            }
            var falseCount = poisson(rng, scenario.falsePerFrame)
            while (falseCount-- > 0) renderer.falseDetection()?.let { dets += it }
            dets.shuffle(rng)
            val jitter = ((2 * rng.nextDouble() - 1) * scenario.timestampJitterNs).roundToLong()
            val ts = EPOCH_NS + (t * 1e9).roundToLong() + jitter
            frameTimes += ts
            val frame = FrameInfo(ts, (exposure * 1e9).roundToLong(), (skew * 1e9).roundToLong(), camera.bufferWidth, camera.bufferHeight)
            val global = scenario.globalMotionProbability > 0 && rng.nextDouble() < scenario.globalMotionProbability
            val t0 = System.nanoTime()
            val out = engine.processFrame(frame, if (global) emptyList() else dets, global)
            nanos += System.nanoTime() - t0
            perFrame += out
            events += out
            t += frameDt
        }
        events += engine.flush()
        return SceneRun(
            seed, events, flight, balls, camera, calibration, EPOCH_NS, distance, offset, yaw, frameTimes,
            nanos.toLongArray(), perFrame,
        )
    }

    private fun makeFlight(
        scenario: Scenario, kind: FlightKind, heading: Int, speedKmh: ClosedFloatingPointRange<Double>,
        offset: Double, physics: BallFlight.Physics, profile: SportProfile, rng: Random,
    ): BallFlight? {
        val sStart = if (heading > 0) scenario.markers.first() else scenario.markers.last()
        val v = rng.range(speedKmh) / 3.6
        return when (kind) {
            FlightKind.NONE -> null
            FlightKind.BOWLING -> {
                val p0 = V3(sStart + heading * rng.range(0.8..1.5), offset, rng.range(2.0..2.3))
                val landX = (if (heading > 0) scenario.markers.last() else scenario.markers.first()) -
                    heading * rng.range(scenario.bounceBeforeEndM)
                val elev = BallFlight.elevationToLand(p0, v, heading, landX, physics)
                BallFlight.simulate(p0, V3(heading * v * cos(elev), 0.0, v * sin(elev)), physics, 2.5)
            }
            FlightKind.THROW -> {
                val p0 = V3(sStart + heading * rng.range(0.5..3.0), offset, rng.range(1.6..2.2))
                val elev = Math.toRadians(rng.range(scenario.launchDeg))
                BallFlight.simulate(p0, V3(heading * v * cos(elev), 0.0, v * sin(elev)), physics, 2.5)
            }
            FlightKind.KICK -> {
                val p0 = V3(sStart + heading * rng.range(0.5..3.0), offset, profile.ballDiameterM / 2)
                val elev = Math.toRadians(rng.range(scenario.launchDeg))
                BallFlight.simulate(p0, V3(heading * v * cos(elev), 0.0, v * sin(elev)), physics, 3.5)
            }
        }
    }

    /** The body of a bowler running in: a larger, slow blob for the 0.4 s before release. */
    private class Bowler(val endX: Double, val y: Double, val z: Double, val velocity: Double, val areaFactor: Double) {
        fun position(tau: Double) = V3(endX + velocity * tau, y, z)
    }

    private fun framesPath(camera: SimCamera, sFrom: Double, sTo: Double): Boolean {
        var s = sFrom
        while (s <= sTo + 1e-9) {
            for (z in doubleArrayOf(0.0, 3.0)) {
                val b = camera.project(V3(s, 0.0, z)) ?: return false
                if (!camera.inBuffer(b, 0.02 * min(camera.bufferWidth, camera.bufferHeight))) return false
            }
            s += 0.5
        }
        return true
    }

    private class Renderer(
        val scenario: Scenario,
        val camera: SimCamera,
        val calibration: PathCalibration,
        val profile: SportProfile,
        val rng: Random,
    ) {
        private val sigma = rng.range(scenario.centroidSigmaPx)

        /**
         * Detection of an object following [path] (world position at sim time, null = invisible)
         * in the frame whose first row starts exposing at [frameStart]. Rolling shutter: the row
         * that sees the object is exposed later, so solve for the row by fixed-point iteration;
         * the centroid is the mean position over that row's exposure.
         */
        fun observe(
            frameStart: Double, exposure: Double, skew: Double,
            sigmaRange: ClosedFloatingPointRange<Double>, diameterM: Double, areaFactor: Double,
            path: (Double) -> V3?,
        ): Detection? {
            val s = if (sigmaRange.start == sigmaRange.endInclusive) sigmaRange.start else sigma
            var tau = frameStart + exposure / 2 + skew / 2
            var b: Vec2? = null
            repeat(5) {
                val p = path(tau) ?: return null
                b = camera.project(p) ?: return null
                tau = frameStart + exposure / 2 + b!!.y / camera.bufferHeight * skew
            }
            val mid = path(tau) ?: return null
            var sumU = 0.0
            var sumV = 0.0
            val samples = 5
            for (j in 0 until samples) {
                val dt = exposure * (j.toDouble() / (samples - 1) - 0.5)
                val p = path(tau + dt) ?: mid
                val q = camera.project(p) ?: return null
                sumU += q.x; sumV += q.y
            }
            val c = Vec2(sumU / samples, sumV / samples)
            if (!camera.inBuffer(c, 1.0)) return null
            val d = camera.sizePx(mid, diameterM)
            val start = camera.project(path(tau - exposure / 2) ?: mid) ?: return null
            val stop = camera.project(path(tau + exposure / 2) ?: mid) ?: return null
            val blurU = abs(stop.x - start.x)
            val blurV = abs(stop.y - start.y)
            val blur = hypot(blurU, blurV)
            val area = max(2.0, (PI / 4 * (d + 1) * (d + 1) + (d + 1) * blur) * areaFactor * rng.range(0.8..1.2))
            return Detection(
                u = c.x + gaussian(rng) * s,
                v = c.y + gaussian(rng) * s,
                areaPx = area,
                widthPx = blurU + d + 1,
                heightPx = blurV + d + 1,
                contrast = rng.range(20.0..80.0),
            )
        }

        /** A random blob somewhere inside the engine's ROI (flicker, leaves, insects). */
        fun falseDetection(): Detection? {
            val bounds = calibration.roiBounds(profile)
            repeat(30) {
                val u = rng.range(bounds.left..bounds.right)
                val v = rng.range(bounds.top..bounds.bottom)
                if (calibration.contains(u, v, profile)) {
                    val world = calibration.project(u, v) ?: return@repeat
                    val d = profile.ballDiameterM / world.metersPerPixel
                    val area = max(2.0, PI / 4 * (d + 1) * (d + 1) * rng.range(0.5..2.5))
                    return Detection(u, v, area, d + 1, d + 1, rng.range(10.0..60.0))
                }
            }
            return null
        }
    }

    private fun poisson(rng: Random, mean: Double): Int {
        if (mean <= 0.0) return 0
        val limit = kotlin.math.exp(-mean)
        var k = 0
        var p = rng.nextDouble()
        while (p > limit) {
            k++
            p *= rng.nextDouble()
        }
        return k
    }

    fun gaussian(rng: Random): Double {
        val u1 = max(rng.nextDouble(), 1e-300)
        val u2 = rng.nextDouble()
        return sqrt(-2.0 * ln(u1)) * cos(2 * PI * u2)
    }
}

fun Random.range(r: ClosedFloatingPointRange<Double>): Double =
    if (r.endInclusive <= r.start) r.start else r.start + nextDouble() * (r.endInclusive - r.start)
