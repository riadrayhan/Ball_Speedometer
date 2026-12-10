package com.riad.ball_speedometer.engine

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/** One detection associated with a track, in buffer coords plus its world mapping. */
internal class TrackPoint(
    val u: Double,
    val v: Double,
    /** Row-corrected mid-exposure time of this detection. */
    val timeNs: Long,
    val s: Double,
    val h: Double,
    val mpp: Double,
    val areaPx: Double,
    val exposureNs: Long,
    val frameIndex: Long,
    val frameTimestampNs: Long,
)

/** A candidate ball trajectory. Times inside are seconds relative to the first point ([originNs]). */
internal class Track(val id: Long, first: TrackPoint, var muted: Boolean) {
    val points = ArrayList<TrackPoint>(32)
    val originNs: Long = first.timeNs
    var confirmed = false
    var missCount = 0
    var minS = first.s
        private set
    var maxS = first.s
        private set

    // Running sums for whole-track linear fits of s(t) and h(t).
    private var n = 0
    private var sumT = 0.0
    private var sumTT = 0.0
    private var sumS = 0.0
    private var sumSS = 0.0
    private var sumTS = 0.0
    private var sumH = 0.0
    private var sumTH = 0.0
    // y = h + g·t²/2 is linear in t for a ball in free flight.
    private var sumY = 0.0
    private var sumYY = 0.0
    private var sumTY = 0.0
    private var sumMpp = 0.0

    init {
        add(first)
    }

    val size: Int get() = points.size
    val last: TrackPoint get() = points[points.size - 1]

    fun tSec(timeNs: Long): Double = (timeNs - originNs) * 1e-9

    fun add(p: TrackPoint) {
        points.add(p)
        val t = tSec(p.timeNs)
        n++
        sumT += t; sumTT += t * t
        sumS += p.s; sumSS += p.s * p.s; sumTS += t * p.s
        sumH += p.h; sumTH += t * p.h
        val y = p.h + 0.5 * BallTracker.GRAVITY * t * t
        sumY += y; sumYY += y * y; sumTY += t * y
        sumMpp += p.mpp
        minS = min(minS, p.s)
        maxS = max(maxS, p.s)
    }

    private val stt: Double get() = sumTT - sumT * sumT / n

    /** Whole-track least-squares velocity along the path (m/s); 0 with fewer than 2 points. */
    val lineVs: Double get() = if (n < 2 || stt <= 0.0) 0.0 else (sumTS - sumT * sumS / n) / stt

    /** Whole-track least-squares vertical velocity (m/s), no gravity term. */
    val lineVh: Double get() = if (n < 2 || stt <= 0.0) 0.0 else (sumTH - sumT * sumH / n) / stt

    val lineSpeed: Double get() = hypot(lineVs, lineVh)

    /**
     * RMS pixel residual of the track against constant-velocity flight under gravity (straight
     * lines through s(t) and h(t) + g·t²/2): small for a ball between bounces, large for clutter.
     */
    val ballisticRmsPx: Double
        get() {
            if (n < 3 || stt <= 0.0) return 0.0
            val sts = sumTS - sumT * sumS / n
            val sty = sumTY - sumT * sumY / n
            val rssS = max(0.0, (sumSS - sumS * sumS / n) - sts * sts / stt)
            val rssY = max(0.0, (sumYY - sumY * sumY / n) - sty * sty / stt)
            return sqrt((rssS + rssY) / (2.0 * n)) / (sumMpp / n)
        }
}

/**
 * Multi-track association and ball confirmation (docs/ARCHITECTURE.md §1 step 3, §4).
 * Works in world coordinates (s, h) from the calibration, with gates expressed in pixels.
 */
internal class BallTracker(
    private val profile: SportProfile,
    private val calibration: PathCalibration,
    sensitivity: Double,
) {
    val minPoints: Int = if (sensitivity >= HIGH_SENSITIVITY) MIN_POINTS_HIGH_SENSITIVITY else MIN_POINTS

    private val minSpeed = profile.minSpeedKmh / 3.6
    private val maxSpeed = profile.maxSpeedKmh / 3.6
    private val roiSMin = calibration.sFirst - ROI_MARGIN_M
    private val roiSMax = calibration.sLast + ROI_MARGIN_M
    private val roiHMax = profile.roiHeightM
    private val roiHMin = -PathCalibration.ROI_BELOW_M

    private val tracks = ArrayList<Track>(MAX_TRACKS)
    private var nextId = 1L
    private var frameIndex = -1L
    private val prediction = Prediction()

    /**
     * Processes one frame; returns the tracks closed during it (in id order). Spawned tracks whose
     * first detection is earlier than [muteBeforeNs] start muted.
     */
    fun step(frame: FrameInfo, detections: List<Detection>, globalMotion: Boolean, muteBeforeNs: Long): List<Track> {
        frameIndex++
        val obs = if (globalMotion) emptyList() else observe(frame, detections)
        val assigned = IntArray(obs.size) { -1 }
        val gotPoint = BooleanArray(tracks.size)
        if (obs.isNotEmpty() && tracks.isNotEmpty()) associate(obs, assigned, gotPoint)

        for (ti in tracks.indices) {
            val track = tracks[ti]
            if (gotPoint[ti]) {
                track.missCount = 0
                if (!track.confirmed) track.confirmed = isConfirmable(track)
            } else {
                track.missCount++
            }
        }

        val closed = ArrayList<Track>(2)
        val frameMidNs = frame.timeAtRowNs(frame.bufferHeight / 2.0)
        val it = tracks.iterator()
        while (it.hasNext()) {
            val track = it.next()
            if (track.missCount == 0) continue
            if (shouldClose(track, frame.timestampNs, frameMidNs)) {
                it.remove()
                closed += track
            }
        }

        if (!globalMotion) spawn(obs, assigned, muteBeforeNs)
        return closed
    }

    /** Removes and returns every open track (end of input). */
    fun closeAll(): List<Track> {
        val all = ArrayList(tracks)
        tracks.clear()
        return all
    }

    fun clear() {
        tracks.clear()
        frameIndex = -1L
    }

    fun muteAll() {
        for (t in tracks) t.muted = true
    }

    /** The most ball-like open track to show live, or null. */
    fun displayTrack(): Track? {
        var best: Track? = null
        for (t in tracks) {
            if (!isDisplayCandidate(t)) continue
            val b = best
            if (b == null ||
                (t.confirmed && !b.confirmed) ||
                (t.confirmed == b.confirmed && t.size > b.size)
            ) {
                best = t
            }
        }
        return best
    }

    /**
     * For an unconfirmed track that nevertheless moved like a ball: the reason it was not measured
     * (tooFewPoints / shortSpan, or tooSlow for a clean ball track below the sport's range, such as
     * a gentle test throw), else null. Clutter and slow blobs that do not look like a ball stay silent.
     */
    fun nearMissReason(track: Track): String? {
        if (track.muted || track.confirmed || track.size < NEAR_MISS_MIN_POINTS) return null
        val vs = track.lineVs
        val speed = track.lineSpeed
        val slow = speed < CONFIRM_MIN_SPEED_FACTOR * minSpeed
        if (slow && speed < SPAWN_MIN_SPEED_FACTOR * minSpeed) return null
        if (!slow && (speed < minSpeed || speed > maxSpeed)) return null
        if (abs(track.lineVh) > MAX_VERTICAL_RATIO * abs(vs)) return null
        if (profile.directional && vs <= 0.0) return null
        val ballPx = profile.ballDiameterM / track.points[track.size / 2].mpp
        if (track.ballisticRmsPx > MAX_BALLISTIC_RMS_PX + 0.3 * ballPx) return null
        if (!hasConsistentDirection(track)) return null
        if (slow) return if (isCleanTrack(track, speed)) EngineEvent.REJECT_TOO_SLOW else null
        return when {
            track.size < minPoints -> EngineEvent.REJECT_TOO_FEW_POINTS
            track.maxS - track.minS < MIN_COVERED_M -> EngineEvent.REJECT_SHORT_SPAN
            else -> null
        }
    }

    private class Observation(val det: Detection, val timeNs: Long, val world: WorldPoint, val frameTimestampNs: Long, val exposureNs: Long)

    private class Prediction {
        var s = 0.0
        var h = 0.0
        var vs = 0.0
        var vh = 0.0
        /** Time spanned by the points the velocity was estimated from, s. */
        var span = 0.0
    }

    private class Candidate(val track: Int, val obs: Int, val cost: Double, val trackId: Long)

    private fun observe(frame: FrameInfo, detections: List<Detection>): List<Observation> {
        val out = ArrayList<Observation>(detections.size)
        for (d in detections) {
            if (!d.u.isFinite() || !d.v.isFinite() || !d.areaPx.isFinite()) continue
            if (!calibration.contains(d.u, d.v, profile)) continue
            val w = calibration.project(d.u, d.v) ?: continue
            out += Observation(d, frame.timeAtRowNs(d.v), w, frame.timestampNs, frame.exposureNs)
        }
        return out
    }

    private fun associate(obs: List<Observation>, assigned: IntArray, gotPoint: BooleanArray) {
        val candidates = ArrayList<Candidate>()
        for (ti in tracks.indices) {
            val track = tracks[ti]
            for (oi in obs.indices) {
                val cost = gateCost(track, obs[oi]) ?: continue
                candidates += Candidate(ti, oi, cost, track.id)
            }
        }
        candidates.sortWith(compareBy<Candidate>({ it.cost }, { it.trackId }, { it.obs }))
        for (c in candidates) {
            if (gotPoint[c.track] || assigned[c.obs] >= 0) continue
            gotPoint[c.track] = true
            assigned[c.obs] = c.track
            tracks[c.track].add(toPoint(obs[c.obs]))
        }
    }

    private fun toPoint(o: Observation) = TrackPoint(
        u = o.det.u, v = o.det.v, timeNs = o.timeNs,
        s = o.world.s, h = o.world.h, mpp = o.world.metersPerPixel,
        areaPx = o.det.areaPx, exposureNs = o.exposureNs,
        frameIndex = frameIndex, frameTimestampNs = o.frameTimestampNs,
    )

    /** Association cost of [o] for [track], or null when it falls outside the gate. */
    private fun gateCost(track: Track, o: Observation): Double? {
        val last = track.last
        val dt = (o.timeNs - last.timeNs) * 1e-9
        // Gaps are bounded by the closing rule (shouldClose), not here.
        if (dt <= 0.0) return null
        val mpp = o.world.metersPerPixel
        val ballPx = profile.ballDiameterM / mpp
        val areaTerm = abs(ln((o.det.areaPx + AREA_SOFTENING_PX) / (referenceArea(track) + AREA_SOFTENING_PX)))
        if (areaTerm > MAX_AREA_LOG_RATIO) return null
        val ds = o.world.s - last.s
        val dh = o.world.h - last.h

        if (track.size == 1) {
            // Second point: the implied motion must be plausible for the sport and mostly along the path.
            val slack = SECOND_POINT_NOISE_PX * mpp
            val dist = hypot(ds, dh)
            if ((dist + slack) / dt < SPAWN_MIN_SPEED_FACTOR * minSpeed) return null
            if (max(0.0, dist - slack) / dt > SPAWN_MAX_SPEED_FACTOR * maxSpeed) return null
            if (abs(dh) > MAX_VERTICAL_RATIO * abs(ds) + slack) return null
            return SECOND_POINT_BASE_COST + abs(dh) / (abs(ds) + slack) + AREA_COST_WEIGHT * areaTerm
        }

        predict(track, track.tSec(o.timeNs), prediction)
        val speedPx = hypot(prediction.vs, prediction.vh) / mpp
        // Extrapolating a velocity measured over a short window amplifies centroid noise; capped
        // so that a young track bridging a long gap cannot sweep up unrelated blobs.
        val velocityNoisePx = min(VELOCITY_NOISE_PX * dt / max(prediction.span, MIN_WINDOW_S), MAX_VELOCITY_NOISE_BALLS * ballPx + GATE_FLOOR_PX)
        val r = GATE_BALL_FACTOR * ballPx + GATE_VELOCITY_FACTOR * speedPx * dt + velocityNoisePx + GATE_FLOOR_PX
        var rh = r
        if (prediction.h < BOUNCE_ZONE_M + abs(prediction.vh) * dt) {
            // A bounce reverses the vertical motion: allow the reflected position.
            rh += (BOUNCE_SLACK_FACTOR * abs(prediction.vh) * dt + BOUNCE_SLACK_M) / mpp
        }
        val es = (o.world.s - prediction.s) / mpp / r
        val eh = (o.world.h - prediction.h) / mpp / rh
        val d2 = es * es + eh * eh
        if (d2 > 1.0) return null
        return sqrt(d2) + AREA_COST_WEIGHT * areaTerm
    }

    /** Median area of the last few points. */
    private fun referenceArea(track: Track): Double {
        val n = track.size
        val k = min(REFERENCE_AREA_POINTS, n)
        val a = DoubleArray(k) { track.points[n - k + it].areaPx }
        return RobustStats.median(a)
    }

    /**
     * Constant-velocity prediction with gravity on the vertical axis (a least-squares line through
     * h + g·t²/2) over the latest points: at least 2–4 points and, at high frame rates, enough
     * points to span [PREDICTION_SPAN_S] so that centroid noise does not dominate the velocity.
     */
    private fun predict(track: Track, tau: Double, out: Prediction) {
        val n = track.size
        val tLast = track.tSec(track.last.timeNs)
        var start = n - 1
        while (start > 0 && n - start < PREDICTION_MAX_POINTS &&
            (n - start < PREDICTION_MIN_POINTS || tLast - track.tSec(track.points[start].timeNs) < PREDICTION_SPAN_S)
        ) {
            start--
        }
        val k = n - start
        out.span = tLast - track.tSec(track.points[start].timeNs)
        var mt = 0.0
        var ms = 0.0
        var my = 0.0
        for (i in start until n) {
            val p = track.points[i]
            val t = track.tSec(p.timeNs)
            mt += t
            ms += p.s
            my += p.h + 0.5 * GRAVITY * t * t
        }
        mt /= k; ms /= k; my /= k
        var stt = 0.0
        var sts = 0.0
        var sty = 0.0
        for (i in start until n) {
            val p = track.points[i]
            val t = track.tSec(p.timeNs)
            val dt = t - mt
            stt += dt * dt
            sts += dt * (p.s - ms)
            sty += dt * (p.h + 0.5 * GRAVITY * t * t - my)
        }
        val vs = if (stt > 0.0) sts / stt else 0.0
        val vy = if (stt > 0.0) sty / stt else 0.0
        out.s = ms + vs * (tau - mt)
        out.h = my + vy * (tau - mt) - 0.5 * GRAVITY * tau * tau
        out.vs = vs
        out.vh = vy - GRAVITY * tau
    }

    private fun shouldClose(track: Track, frameTimestampNs: Long, frameMidNs: Long): Boolean {
        if (track.size == 1) return track.missCount > MAX_MISSED_FRAMES
        val gapNs = frameTimestampNs - track.last.frameTimestampNs
        if (track.missCount > MAX_MISSED_FRAMES && gapNs > MAX_GAP_NS) return true
        // Left the ROI: where the ball should be now is outside the band.
        predict(track, track.tSec(frameMidNs), prediction)
        return prediction.s < roiSMin || prediction.s > roiSMax || prediction.h > roiHMax || prediction.h < roiHMin
    }

    private fun spawn(obs: List<Observation>, assigned: IntArray, muteBeforeNs: Long) {
        val free = ArrayList<Int>()
        for (oi in obs.indices) if (assigned[oi] < 0) free += oi
        if (free.isEmpty()) return
        // Most ball-sized blobs first, so a full tracker keeps the likeliest seeds.
        val order = free.sortedWith(compareBy<Int>({ ballSizeMismatch(obs[it]) }, { it }))
        for (oi in order) {
            if (tracks.size >= MAX_TRACKS) {
                var victim: Track? = null
                for (t in tracks) {
                    if (t.size == 1 && t.last.frameIndex < frameIndex && (victim == null || t.id < victim.id)) victim = t
                }
                if (victim == null) return
                tracks.remove(victim)
            }
            val p = toPoint(obs[oi])
            tracks += Track(nextId++, p, muted = p.timeNs < muteBeforeNs)
        }
    }

    private fun ballSizeMismatch(o: Observation): Double {
        val d = profile.ballDiameterM / o.world.metersPerPixel
        val expected = PI / 4.0 * (d + 2.0) * (d + 2.0)
        return abs(ln((o.det.areaPx + AREA_SOFTENING_PX) / (expected + AREA_SOFTENING_PX)))
    }

    private fun isDisplayCandidate(track: Track): Boolean {
        if (track.muted || track.size < DISPLAY_MIN_POINTS) return false
        val vs = track.lineVs
        if (profile.directional && vs <= 0.0) return false
        if (track.confirmed) return true
        val speed = track.lineSpeed
        return speed >= SPAWN_MIN_SPEED_FACTOR * minSpeed && speed <= SPAWN_MAX_SPEED_FACTOR * maxSpeed &&
            abs(track.lineVh) <= MAX_VERTICAL_RATIO * abs(vs)
    }

    private fun isConfirmable(track: Track): Boolean {
        if (track.size < minPoints) return false
        if (track.maxS - track.minS < MIN_COVERED_M) return false
        val vs = track.lineVs
        val speed = track.lineSpeed
        if (speed < CONFIRM_MIN_SPEED_FACTOR * minSpeed || speed > CONFIRM_MAX_SPEED_FACTOR * maxSpeed) return false
        if (abs(track.lineVh) > MAX_VERTICAL_RATIO * abs(vs)) return false
        if (!hasConsistentDirection(track)) return false
        return isCleanTrack(track, speed)
    }

    /** Long enough, seen in most frames, and made of compact ball-sized blobs (speed aside). */
    private fun isCleanTrack(track: Track, speed: Double): Boolean {
        if (track.size < minPoints) return false
        if (track.maxS - track.minS < MIN_COVERED_M) return false
        // A ball is seen in most frames; clutter that lines up does so across long gaps.
        val framesSpanned = track.last.frameIndex - track.points[0].frameIndex + 1
        if (track.size < MIN_DETECTION_DENSITY * framesSpanned) return false
        return hasCompactBlobs(track, speed)
    }

    /**
     * Successive displacements (between key points at least a few pixels apart, so pixel noise
     * cannot flip them) keep their direction: cos > 0.7 and no reversal along the path. One
     * exception is allowed for a bounce plus a few for stray blobs picked up during misses
     * (each stray point bends two steps).
     */
    private fun hasConsistentDirection(track: Track): Boolean {
        val pts = track.points
        val ballPx = profile.ballDiameterM / pts[pts.size / 2].mpp
        val minStep = max(KEYPOINT_MIN_STEP_PX, KEYPOINT_BALL_FACTOR * ballPx)
        var keyU = pts[0].u
        var keyV = pts[0].v
        var keyS = pts[0].s
        var prevDu = 0.0
        var prevDv = 0.0
        var steps = 0
        var bends = 0
        var forward = 0
        var backward = 0
        for (i in 1 until pts.size) {
            val p = pts[i]
            val du = p.u - keyU
            val dv = p.v - keyV
            val len = hypot(du, dv)
            if (len < minStep) continue
            if (p.s > keyS) forward++ else backward++
            if (steps > 0) {
                val cos = (du * prevDu + dv * prevDv) / (len * hypot(prevDu, prevDv))
                if (cos <= MIN_DIRECTION_COS) bends++
            }
            steps++
            prevDu = du; prevDv = dv
            keyU = p.u; keyV = p.v; keyS = p.s
        }
        if (steps < 2) return false
        val stray = (STRAY_STEP_FRACTION * steps).toInt()
        return bends <= 1 + 2 * stray && min(forward, backward) <= stray
    }

    /** Blob areas look like one small ball: not huge versus the expected footprint and not wildly varying. */
    private fun hasCompactBlobs(track: Track, speed: Double): Boolean {
        val pts = track.points
        val ratios = DoubleArray(pts.size) {
            val p = pts[it]
            val d = profile.ballDiameterM / p.mpp + 2.0
            val blur = speed * p.exposureNs * 1e-9 / p.mpp
            p.areaPx / (PI / 4.0 * d * d + d * blur)
        }
        val median = RobustStats.median(ratios)
        if (median > MAX_MEDIAN_AREA_RATIO) return false
        val p10 = RobustStats.quantile(ratios, 0.1)
        val p90 = RobustStats.quantile(ratios, 0.9)
        return p10 > 0.0 && p90 / p10 <= MAX_AREA_SPREAD
    }

    companion object {
        const val GRAVITY = 9.81
        const val MAX_TRACKS = 8
        const val MIN_POINTS = 5
        const val MIN_POINTS_HIGH_SENSITIVITY = 4
        private const val HIGH_SENSITIVITY = 0.7
        const val MAX_MISSED_FRAMES = 3
        const val MAX_GAP_NS = 70_000_000L
        const val MIN_COVERED_M = 2.0
        /** Default ROI margin (m) used for detections, matching PathCalibration.contains. */
        const val ROI_MARGIN_M = 2.0

        private const val PREDICTION_MIN_POINTS = 4
        private const val PREDICTION_MAX_POINTS = 10
        private const val PREDICTION_SPAN_S = 0.04
        /** ≈3σ of a 1 px centroid error turned into velocity error: 3·√2 px per window length. */
        private const val VELOCITY_NOISE_PX = 4.2
        private const val MIN_WINDOW_S = 0.004
        private const val MAX_VELOCITY_NOISE_BALLS = 2.0
        private const val GATE_BALL_FACTOR = 2.5
        private const val GATE_VELOCITY_FACTOR = 0.35
        private const val GATE_FLOOR_PX = 2.0
        private const val BOUNCE_ZONE_M = 0.4
        private const val BOUNCE_SLACK_FACTOR = 1.6
        private const val BOUNCE_SLACK_M = 0.08

        private const val SPAWN_MIN_SPEED_FACTOR = 0.5
        private const val SPAWN_MAX_SPEED_FACTOR = 1.2
        private const val CONFIRM_MIN_SPEED_FACTOR = 0.85
        private const val CONFIRM_MAX_SPEED_FACTOR = 1.15
        /** |vertical| ≤ 1.2·|along-path| motion, i.e. within ~50° of the path. */
        private const val MAX_VERTICAL_RATIO = 1.2
        private const val SECOND_POINT_NOISE_PX = 3.5
        private const val SECOND_POINT_BASE_COST = 2.0

        private const val AREA_SOFTENING_PX = 8.0
        private val MAX_AREA_LOG_RATIO = ln(3.5)
        private const val AREA_COST_WEIGHT = 0.3
        private const val REFERENCE_AREA_POINTS = 5
        private const val MAX_MEDIAN_AREA_RATIO = 6.0
        private const val MAX_AREA_SPREAD = 20.0

        private const val KEYPOINT_MIN_STEP_PX = 6.0
        private const val KEYPOINT_BALL_FACTOR = 1.5
        private const val MIN_DIRECTION_COS = 0.7
        /** Share of key-point steps that may be disturbed by stray blobs. */
        private const val STRAY_STEP_FRACTION = 0.1

        private const val DISPLAY_MIN_POINTS = 3
        private const val NEAR_MISS_MIN_POINTS = 4
        private const val MAX_BALLISTIC_RMS_PX = 2.0
        /** Detections per frame spanned that a confirmed track needs. */
        private const val MIN_DETECTION_DENSITY = 0.5
    }
}
