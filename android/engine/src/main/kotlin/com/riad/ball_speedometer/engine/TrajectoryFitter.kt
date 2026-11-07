package com.riad.ball_speedometer.engine

import java.util.Locale
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.ln1p
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sign
import kotlin.math.sqrt

internal sealed class FitOutcome {
    class Success(val measurement: Measurement) : FitOutcome()
    class Failure(val reason: String, val detail: String) : FitOutcome()
}

/**
 * Turns a confirmed track into a [Measurement] (docs/ARCHITECTURE.md §1 steps 5–6).
 *
 * 1. Release segment: from the release to the first bounce, found in h (local minimum near the
 *    ground, descending before / ascending after) or as an abrupt loss of along-path speed
 *    (two-segment change-point regression); a much slower leading blob (hand, body) is cut off.
 * 2. Segment fit. Stage 1 is the 1-D quadratic-drag model s(t) = s0 + ln(1 + k·v0·t)/k by
 *    Gauss–Newton with Huber IRLS and 3σ (MAD) rejection, and h(t) = h0 + vh·t − g·t²/2 by linear
 *    least squares. Stage 2 refines both with the full 3-D drag deceleration k·|v|·v (|v| from
 *    the previous stage), which keeps s and h linear in (s0, v0) and (h0, vh0):
 *    s = s0 + v0·φ(t), h = h0 + vh0·φ(t) − g·Ψ(t). For a flat flight it is exactly stage 1; for
 *    lofted kicks it removes the bias of ignoring the vertical speed in the drag. A ball rolling
 *    on the ground gets a straight h(t) and a free rolling-resistance term instead.
 * 3. Release speed √(vs² + vh²) at the first point, from the window starting at the release
 *    with the smallest expected error (drag-constant bias vs. noise and calibration chord).
 * 4. Average / end / post-bounce speeds, ≈95 % margin, confidence, warnings, rejections.
 *
 * Times are seconds from the first point of a segment.
 */
internal class TrajectoryFitter(
    private val profile: SportProfile,
    private val calibration: PathCalibration,
    sensitivity: Double,
) {
    private val k = profile.dragK
    private val minSpeed = profile.minSpeedKmh / 3.6
    private val maxSpeed = profile.maxSpeedKmh / 3.6
    private val poorFitScale = 1.25 - 0.5 * sensitivity.coerceIn(0.0, 1.0)

    fun fit(trackPoints: List<TrackPoint>): FitOutcome = fit(trackPoints, allowTrim = true)

    private fun fit(trackPoints: List<TrackPoint>, allowTrim: Boolean): FitOutcome {
        if (trackPoints.size < MIN_FIT_POINTS) return tooFew(trackPoints.size)
        val split = splitTrack(trackPoints)
        // Leading points that moved slower belong to whatever carried the ball before release.
        val points = if (split.start > 0) trackPoints.subList(split.start, trackPoints.size) else trackPoints
        val n = points.size
        val originNs = points[0].timeNs
        val t = DoubleArray(n) { (points[it].timeNs - originNs) * 1e-9 }
        val s = DoubleArray(n) { points[it].s }
        val h = DoubleArray(n) { points[it].h }
        val mpp = DoubleArray(n) { points[it].mpp }
        val preEnd = split.preEnd - split.start
        val bounceIndex = split.bounceIndex?.let { it - split.start }
        if (preEnd < MIN_FIT_POINTS) return tooFew(preEnd)
        val pre = fitSegment(t, s, h, mpp, 0, preEnd)
            ?: return FitOutcome.Failure(EngineEvent.REJECT_POOR_FIT, "pre-bounce fit did not converge")
        if (allowTrim && !pre.inlier[0]) {
            // The track was seeded by a stray blob next to the ball: start at the first real point.
            val firstInlier = pre.inlier.indexOfFirst { it }
            if (firstInlier > 0) return fit(points.subList(firstInlier, n), allowTrim = false)
        }

        if (profile.directional && pre.v0 < 0.0) {
            return FitOutcome.Failure(
                EngineEvent.REJECT_WRONG_DIRECTION,
                "moving from the last marker toward the first (%.1f km/h)".fmt(abs(pre.v0) * 3.6),
            )
        }
        if (pre.nInliers < MIN_FIT_POINTS) return tooFew(pre.nInliers)
        if (pre.spanM < MIN_SPAN_M) {
            return FitOutcome.Failure(EngineEvent.REJECT_SHORT_SPAN, "covered %.2f m, need %.1f m".fmt(pre.spanM, MIN_SPAN_M))
        }
        val ballPx = medianBallPx(s, 0, preEnd)
        // Allowed residual grows with the track's length in pixels: grainy low-light frames jitter
        // centroids by a few px, which is noise on a 20 m track but junk on a 2 m one. Bad tracks
        // fail far beyond this (they are not ballistic), and the margin/confidence gates still apply.
        // Only densely observed tracks earn it: sparse clutter chained across the pitch must not.
        val spanAllowancePx = if (pre.nInliers >= POOR_FIT_SPAN_MIN_POINTS) {
            POOR_FIT_SPAN_FRACTION * pre.spanM / RobustStats.median(DoubleArray(preEnd) { mpp[it] })
        } else {
            0.0
        }
        val rmsLimit = maxOf(POOR_FIT_MIN_RMS_PX, POOR_FIT_BALL_FACTOR * ballPx, spanAllowancePx) * poorFitScale
        if (pre.outlierFraction > MAX_OUTLIER_FRACTION) {
            return FitOutcome.Failure(
                EngineEvent.REJECT_POOR_FIT,
                "%.0f %% of the points are outliers".fmt(pre.outlierFraction * 100),
            )
        }
        if (pre.rmsPx > rmsLimit) {
            return FitOutcome.Failure(
                EngineEvent.REJECT_POOR_FIT,
                "residual %.2f px > %.2f px (%d of %d points, %.1f m, ball %.1f px)".fmt(
                    pre.rmsPx, rmsLimit, pre.nInliers, preEnd, pre.spanM, ballPx,
                ),
            )
        }

        val head = releaseFit(t, s, h, mpp, preEnd, pre, rmsLimit)
        val release = head.speedAt(0.0)
        if (release < minSpeed) {
            return FitOutcome.Failure(
                EngineEvent.REJECT_TOO_SLOW,
                "%.1f km/h is below the %.0f km/h minimum".fmt(release * 3.6, profile.minSpeedKmh),
            )
        }
        if (release > maxSpeed) {
            return FitOutcome.Failure(
                EngineEvent.REJECT_TOO_FAST,
                "%.1f km/h is above the %.0f km/h maximum".fmt(release * 3.6, profile.maxSpeedKmh),
            )
        }

        // Post-bounce speed from its own fit, up to a second bounce or speed break.
        var postSpeed: Double? = null
        if (bounceIndex != null && n - preEnd >= MIN_POST_BOUNCE_POINTS) {
            val second = findBounce(t, h, mpp, preEnd, n)
            val bounceEnd = second?.let { splitIndex(t, it.splitTime, preEnd, n) } ?: n
            val postWindow = releaseWindow(t, s, mpp, preEnd, bounceEnd)
            val postEnd = postWindow.last + 1
            if (postWindow.first == preEnd && postEnd - preEnd >= MIN_POST_BOUNCE_POINTS) {
                val post = fitSegment(t, s, h, mpp, preEnd, postEnd)
                if (post != null && post.nInliers >= MIN_POST_BOUNCE_POINTS && post.rmsPx <= rmsLimit) {
                    postSpeed = post.speedAt(0.0)
                }
            }
        }

        val warnings = ArrayList<String>(4)
        val disagreement = quadraticDisagreement(t, s, mpp, head)
        if (disagreement != null && disagreement > MAX_FIT_DISAGREEMENT) warnings += WARN_FIT_DISAGREEMENT

        val fps = measuredFps(points)
        if (fps < LOW_FPS) warnings += WARN_LOW_FPS
        if (head.nInliers < FEW_POINTS) warnings += WARN_FEW_POINTS
        if (pre.spanM < SHORT_SPAN_WARNING_M) warnings += WARN_SHORT_SPAN
        if (calibration.axisAngleDeg > STEEP_AXIS_DEG) warnings += WARN_STEEP_AXIS

        val pathLength = pre.pathLength()
        val relMargin = sqrt(expectedErrorSq(head) + SIDEWAYS_OFFSET_TERM * SIDEWAYS_OFFSET_TERM)
        if (relMargin > MAX_RELATIVE_MARGIN) {
            // A handful of points that a fit can pass through but cannot pin down.
            return FitOutcome.Failure(
                EngineEvent.REJECT_POOR_FIT,
                "uncertainty ±%.0f %% is too large".fmt(relMargin * 100),
            )
        }
        val confidence = confidence(head, ballPx, fps, relMargin, disagreement, bounceIndex != null)

        val releaseKmh = release * 3.6
        val measurement = Measurement(
            speedKmh = releaseKmh,
            releaseSpeedKmh = releaseKmh,
            averageSpeedKmh = (if (pre.duration > 0.0) pathLength / pre.duration else release) * 3.6,
            endSpeedKmh = pre.speedAt(pre.duration) * 3.6,
            postBounceSpeedKmh = postSpeed?.let { it * 3.6 },
            confidence = confidence,
            errorMarginKmh = releaseKmh * relMargin,
            pointsUsed = head.nInliers,
            fps = fps,
            flightTimeMs = pre.duration * 1000.0,
            distanceM = pathLength,
            bounceIndex = bounceIndex,
            releaseHeightM = head.h0,
            track = points.map { Vec2(it.u, it.v) },
            trackTimesNs = points.map { it.timeNs },
            warnings = warnings,
        )
        return FitOutcome.Success(measurement)
    }

    /** Track indices: release window [start, preEnd) and the bounce point, if any. */
    private class TrackSplit(val start: Int, val preEnd: Int, val bounceIndex: Int?)

    /**
     * Release segment: from the release (after any slower leading blob) up to the first bounce
     * seen in h, or the first abrupt loss of speed along the path (a skimming ground contact or a
     * deflection without a clear vertical signature).
     */
    private fun splitTrack(points: List<TrackPoint>): TrackSplit {
        val n = points.size
        val originNs = points[0].timeNs
        val t = DoubleArray(n) { (points[it].timeNs - originNs) * 1e-9 }
        val s = DoubleArray(n) { points[it].s }
        val h = DoubleArray(n) { points[it].h }
        val mpp = DoubleArray(n) { points[it].mpp }
        val bounce = findBounce(t, h, mpp, 0, n)
        val bounceEnd = bounce?.let { splitIndex(t, it.splitTime, 0, n) } ?: n
        val window = releaseWindow(t, s, mpp, 0, bounceEnd)
        val preEnd = window.last + 1
        val bounceIndex = when {
            preEnd >= bounceEnd -> bounce?.index
            h[preEnd - 1] < BREAK_GROUND_HEIGHT_M || h[preEnd] < BREAK_GROUND_HEIGHT_M ->
                if (h[preEnd] < h[preEnd - 1]) preEnd else preEnd - 1
            else -> null
        }
        return TrackSplit(window.first, preEnd, bounceIndex)
    }

    private fun tooFew(count: Int) = FitOutcome.Failure(
        EngineEvent.REJECT_TOO_FEW_POINTS,
        "%d usable points, need %d".fmt(count, MIN_FIT_POINTS),
    )

    private fun medianBallPx(s: DoubleArray, from: Int, to: Int): Double {
        val v = DoubleArray(to - from) { calibration.ballSizePxAt(s[from + it], profile.ballDiameterM) }
        return RobustStats.median(v)
    }

    /** Frame rate from the engine's frame counter and the frames' own timestamps. */
    private fun measuredFps(points: List<TrackPoint>): Double {
        val a = points.first()
        val b = points.last()
        val frames = b.frameIndex - a.frameIndex
        val dt = (b.frameTimestampNs - a.frameTimestampNs) * 1e-9
        return if (frames > 0 && dt > 0.0) frames / dt else 0.0
    }

    /**
     * The fit that gives the release speed. Extrapolating to the first point leans on the drag
     * constant k, whose real value is uncertain (seam, wear, Reynolds number): an error δk biases
     * the release speed by ≈ δk·L/2 over a fitted length L. Shorter windows from the release
     * reduce that bias but have more noise and a shorter calibration chord, so the window with
     * the smallest expected (≈95 %) error is used.
     */
    private fun releaseFit(
        t: DoubleArray, s: DoubleArray, h: DoubleArray, mpp: DoubleArray,
        preEnd: Int, full: SegmentFit, rmsLimit: Double,
    ): SegmentFit {
        var best = full
        var bestCost = expectedErrorSq(full)
        val total = abs(s[preEnd - 1] - s[0])
        for (fraction in RELEASE_WINDOW_FRACTIONS) {
            val reach = fraction * total
            if (reach < RELEASE_WINDOW_MIN_M) break
            var end = 1
            while (end < preEnd && abs(s[end] - s[0]) <= reach) end++
            if (end >= preEnd) continue
            if (end < RELEASE_WINDOW_MIN_POINTS) break
            val fit = fitSegment(t, s, h, mpp, 0, end) ?: continue
            if (fit.nInliers < RELEASE_WINDOW_MIN_POINTS || fit.outlierFraction > MAX_OUTLIER_FRACTION || fit.rmsPx > rmsLimit) continue
            val cost = expectedErrorSq(fit)
            if (cost < bestCost) {
                best = fit
                bestCost = cost
            }
        }
        return best
    }

    /**
     * Squared ≈95 % relative error of a release-speed fit from the terms that depend on the
     * window: fit covariance (2σ), calibration chord (marker taps), drag constant.
     */
    private fun expectedErrorSq(fit: SegmentFit): Double {
        val speed = fit.speedAt(0.0)
        // σ(speed) = √((v0·σv0)² + (vh0·σvh0)²) / speed; relative: divide by speed again.
        val fitTerm = 2.0 * sqrt((fit.v0 * fit.sigmaV0).pow(2) + (fit.vh0 * fit.sigmaVh0).pow(2)) / (speed * speed)
        val calTerm = calibration.chordScaleUncertainty(fit.sMin, fit.sMax, TAP_ERROR_PX)
        // A rolling fit has a free deceleration term, which already absorbs an error in k.
        val dragTerm = if (fit.rolling) 0.0 else DRAG_RELATIVE_UNCERTAINTY * k * fit.pathLength() / 2.0
        return fitTerm * fitTerm + calTerm * calTerm + dragTerm * dragTerm
    }

    /** Product of factors in (0, 1]: points, residual vs. ball size, span, frame rate, margin, agreement, bounce. */
    private fun confidence(
        fit: SegmentFit,
        ballPx: Double,
        fps: Double,
        relMargin: Double,
        disagreement: Double?,
        bounceFound: Boolean,
    ): Double {
        val fPoints = sqrt(min(1.0, fit.nInliers / CONF_FULL_POINTS))
        val rmsRatio = fit.rmsPx / (CONF_RMS_BASE_PX + CONF_RMS_BALL_FACTOR * ballPx)
        val fRms = exp(-0.5 * rmsRatio * rmsRatio)
        val fSpan = sqrt(min(1.0, fit.spanM / CONF_FULL_SPAN_M))
        val fFps = min(1.0, fps / CONF_FULL_FPS).coerceAtLeast(0.0).pow(0.25)
        val fMargin = 1.0 / (1.0 + (relMargin / CONF_MARGIN_SCALE).pow(2))
        val fAgree = when {
            disagreement == null -> 0.95
            disagreement > MAX_FIT_DISAGREEMENT -> max(0.3, 1.0 - 5.0 * disagreement)
            else -> 1.0 - 2.0 * disagreement
        }
        val fBounce = if (profile.expectBounce && !bounceFound) 0.9 else 1.0
        return (fPoints * fRms * fSpan * fFps * fMargin * fAgree * fBounce).coerceIn(0.0, 1.0)
    }

    /** |b − v0| / |v0| for a free quadratic s = a + b·t + c·t² on the inliers (≥ 8 points), else null. */
    private fun quadraticDisagreement(t: DoubleArray, s: DoubleArray, mpp: DoubleArray, seg: SegmentFit): Double? {
        if (seg.nInliers < MIN_QUADRATIC_POINTS) return null
        val m = seg.to - seg.from
        val tt = DoubleArray(m) { t[seg.from + it] - t[seg.from] }
        val basis = arrayOf(DoubleArray(m) { 1.0 }, tt, DoubleArray(m) { tt[it] * tt[it] })
        val y = DoubleArray(m) { s[seg.from + it] }
        val w = DoubleArray(m) { if (seg.inlier[it]) 1.0 / (mpp[seg.from + it] * mpp[seg.from + it]) else 0.0 }
        val fit = weightedLinearFit(basis, y, w) ?: return null
        val v0 = seg.v0
        if (abs(v0) < 1e-9) return null
        return abs(fit.coef[1] - v0) / abs(v0)
    }

    // ---------------------------------------------------------------- bounce

    private class Bounce(val index: Int, val splitTime: Double)

    /**
     * First interior point with locally minimal h near the ground, descending before and ascending
     * after (line fits on each side). The split time is where the two side lines meet.
     */
    private fun findBounce(t: DoubleArray, h: DoubleArray, mpp: DoubleArray, from: Int, to: Int): Bounce? {
        for (i in from + BOUNCE_MIN_SIDE_POINTS..to - 1 - BOUNCE_MIN_SIDE_POINTS) {
            if (h[i] >= max(BOUNCE_MAX_HEIGHT_M, BOUNCE_MAX_HEIGHT_PX * mpp[i])) continue
            var isMin = true
            for (j in max(from, i - 2)..min(to - 1, i + 2)) if (j != i && h[j] < h[i]) isMin = false
            if (!isMin) continue
            // Side windows: a few points, but at high frame rates enough of them to span time,
            // so that centroid noise cannot fake a descent or an ascent.
            var lo = i - 1
            while (lo - 1 >= from && i - (lo - 1) <= BOUNCE_SIDE_MAX_POINTS &&
                (i - lo < BOUNCE_MIN_SIDE_POINTS || t[i] - t[lo] < BOUNCE_SIDE_SPAN_S) && t[i] - t[lo - 1] <= BOUNCE_SIDE_WINDOW_S
            ) lo--
            var hi = i + 1
            while (hi + 1 < to && (hi + 1) - i <= BOUNCE_SIDE_MAX_POINTS &&
                (hi - i < BOUNCE_MIN_SIDE_POINTS || t[hi] - t[i] < BOUNCE_SIDE_SPAN_S) && t[hi + 1] - t[i] <= BOUNCE_SIDE_WINDOW_S
            ) hi++
            if (i - lo < BOUNCE_MIN_SIDE_POINTS || hi - i < BOUNCE_MIN_SIDE_POINTS) continue
            val before = lineFit(t, h, lo, i - 1) ?: continue
            val after = lineFit(t, h, i + 1, hi) ?: continue
            val noise = BOUNCE_NOISE_PX * mpp[i]
            val descentLimit = -max(-BOUNCE_MIN_DESCENT, BOUNCE_SLOPE_SIGMAS * noise / sqrt(before.stt))
            val ascentLimit = max(BOUNCE_MIN_ASCENT, BOUNCE_SLOPE_SIGMAS * noise / sqrt(after.stt))
            if (before.slope >= descentLimit || after.slope <= ascentLimit) continue
            val meet = (after.intercept - before.intercept) / (before.slope - after.slope)
            return Bounce(i, meet.coerceIn(t[i - 1], t[i + 1]))
        }
        return null
    }

    private class Line(val intercept: Double, val slope: Double, val stt: Double)

    /** Unweighted least-squares line y = a + b·t over [lo, hi]. */
    private fun lineFit(t: DoubleArray, y: DoubleArray, lo: Int, hi: Int): Line? {
        val n = hi - lo + 1
        if (n < 2) return null
        var mt = 0.0
        var my = 0.0
        for (i in lo..hi) { mt += t[i]; my += y[i] }
        mt /= n; my /= n
        var stt = 0.0
        var sty = 0.0
        for (i in lo..hi) {
            stt += (t[i] - mt) * (t[i] - mt)
            sty += (t[i] - mt) * (y[i] - my)
        }
        if (stt <= 0.0) return null
        val b = sty / stt
        return Line(my - b * mt, b, stt)
    }

    /**
     * Narrows [from, to) to the first stretch of constant-drag flight: repeatedly finds the most
     * significant change of the along-path speed (two-segment regression s ≈ a + b·φ(t) per side,
     * φ = drag displacement for the initial speed). A slow-down (bounce, skimming ground contact,
     * deflection) ends the window there; a speed-up (the ball leaving a slower hand or body blob)
     * starts it there. Returns [start, end).
     */
    private fun releaseWindow(t: DoubleArray, s: DoubleArray, mpp: DoubleArray, from: Int, to: Int): IntRange {
        val stray = strayPoints(t, s, mpp, from, to)
        var start = from
        var end = to
        while (end - start >= 2 * MIN_FIT_POINTS) {
            val split = bestSpeedSplit(t, s, mpp, stray, from, start, end) ?: break
            if (split.speedUp) start = split.index else end = split.index
        }
        return start until end
    }

    /**
     * Points far from the straight line through their nearest neighbours (stray blobs picked up
     * by the tracker). They are left out of the change-point search so that one stray point
     * cannot pose as a change of speed; the robust fits deal with them separately.
     */
    private fun strayPoints(t: DoubleArray, s: DoubleArray, mpp: DoubleArray, from: Int, to: Int): BooleanArray {
        val m = to - from
        val stray = BooleanArray(m)
        if (m < STRAY_NEIGHBOURS + 1) return stray
        val ballPx = medianBallPx(s, from, to)
        val limit = STRAY_MIN_PX + STRAY_BALL_FACTOR * ballPx
        val idx = IntArray(STRAY_NEIGHBOURS)
        for (i in 0 until m) {
            // Nearest neighbours by index, shifted inward at the ends.
            val lo = (i - STRAY_NEIGHBOURS / 2).coerceIn(0, m - STRAY_NEIGHBOURS - 1)
            var c = 0
            for (j in lo..lo + STRAY_NEIGHBOURS) if (j != i && c < STRAY_NEIGHBOURS) idx[c++] = j
            var mt = 0.0
            var ms = 0.0
            for (j in idx) { mt += t[from + j]; ms += s[from + j] }
            mt /= c; ms /= c
            var stt = 0.0
            var sts = 0.0
            for (j in idx) {
                val dt = t[from + j] - mt
                stt += dt * dt
                sts += dt * (s[from + j] - ms)
            }
            if (stt <= 0.0) continue
            val predicted = ms + sts / stt * (t[from + i] - mt)
            stray[i] = abs(s[from + i] - predicted) / mpp[from + i] > limit
        }
        return stray
    }

    /** First index after the break, and whether the later part is faster. */
    private class SpeedSplit(val index: Int, val speedUp: Boolean)

    private fun bestSpeedSplit(
        t: DoubleArray, s: DoubleArray, mpp: DoubleArray,
        stray: BooleanArray, strayBase: Int, from: Int, to: Int,
    ): SpeedSplit? {
        val m = to - from
        val t0 = t[from]
        val head = min(m, max(2 * MIN_FIT_POINTS, m / 3))
        val vHat = abs(theilSenSlope(DoubleArray(head) { t[from + it] - t0 }, DoubleArray(head) { s[from + it] }))
        val kv = k * vHat
        val duration = t[to - 1] - t0
        val x = DoubleArray(m) {
            val tau = t[from + it] - t0
            if (kv * duration < LINEAR_LIMIT) tau else ln1p(kv * tau) / kv
        }
        val use = BooleanArray(m) { !stray[from + it - strayBase] }
        // Prefix sums of count, w, w·x, w·y, w·x², w·x·y, w·y² (w = 1/mpp², residuals in px).
        val pc = IntArray(m + 1)
        val pw = DoubleArray(m + 1); val px = DoubleArray(m + 1); val py = DoubleArray(m + 1)
        val pxx = DoubleArray(m + 1); val pxy = DoubleArray(m + 1); val pyy = DoubleArray(m + 1)
        for (i in 0 until m) {
            val w = if (use[i]) 1.0 / (mpp[from + i] * mpp[from + i]) else 0.0
            val xi = x[i]
            val yi = s[from + i]
            pc[i + 1] = pc[i] + if (use[i]) 1 else 0
            pw[i + 1] = pw[i] + w
            px[i + 1] = px[i] + w * xi
            py[i + 1] = py[i] + w * yi
            pxx[i + 1] = pxx[i] + w * xi * xi
            pxy[i + 1] = pxy[i] + w * xi * yi
            pyy[i + 1] = pyy[i] + w * yi * yi
        }
        // Weighted line over [a, b): (intercept, slope, residual sum of squares in px²).
        fun line(a: Int, b: Int): DoubleArray? {
            if (pc[b] - pc[a] < BREAK_MIN_SIDE_POINTS) return null
            val sw = pw[b] - pw[a]
            val sx = px[b] - px[a]
            val sy = py[b] - py[a]
            val sxx = (pxx[b] - pxx[a]) - sx * sx / sw
            val sxy = (pxy[b] - pxy[a]) - sx * sy / sw
            val syy = (pyy[b] - pyy[a]) - sy * sy / sw
            if (sxx <= 1e-15) return null
            val slope = sxy / sxx
            val intercept = (sy - slope * sx) / sw
            return doubleArrayOf(intercept, slope, max(0.0, syy - slope * sxy))
        }
        val single = line(0, m) ?: return null
        var bestJ = -1
        var bestRss = Double.POSITIVE_INFINITY
        for (j in MIN_FIT_POINTS..m - MIN_FIT_POINTS) {
            val left = line(0, j) ?: continue
            val right = line(j, m) ?: continue
            val rss = left[2] + right[2]
            if (rss < bestRss) {
                bestRss = rss
                bestJ = j
            }
        }
        if (bestJ < 0) return null
        val left = line(0, bestJ) ?: return null
        val right = line(bestJ, m) ?: return null
        val speedUp = abs(right[1]) > abs(left[1])
        val relChange = abs(right[1] - left[1]) / max(abs(left[1]), 1e-9)
        // A drag constant that is off by ~10 % already bends a long, fast football track by a few
        // per cent, so only a large jump counts as "ball left a slower blob".
        if (relChange < if (speedUp) BREAK_MIN_SPEEDUP else BREAK_MIN_RELATIVE_CHANGE) return null
        val res = DoubleArray(pc[m])
        var c = 0
        for (i in 0 until m) {
            if (!use[i]) continue
            val coef = if (i < bestJ) left else right
            res[c++] = abs(s[from + i] - (coef[0] + coef[1] * x[i])) / mpp[from + i]
        }
        val sigma = max(RobustStats.MAD_TO_SIGMA * RobustStats.median(res), SIGMA_FLOOR_PX)
        val significance = (single[2] - bestRss) / (sigma * sigma)
        if (significance <= BREAK_SIGNIFICANCE) return null
        return SpeedSplit(from + bestJ, speedUp)
    }

    private fun splitIndex(t: DoubleArray, splitTime: Double, from: Int, to: Int): Int {
        var i = from
        while (i < to && t[i] <= splitTime) i++
        return i
    }

    // ---------------------------------------------------------------- segment fit

    /** Fit of one ballistic segment; t is seconds from its first point. */
    private class SegmentFit(
        val from: Int,
        val to: Int,
        val duration: Double,
        val grid: DragGrid,
        val s0: Double,
        val v0: Double,
        val h0: Double,
        val vh0: Double,
        val rolling: Boolean,
        /** Coefficient of t² in s(t) for a rolling ball (half its rolling-resistance acceleration); 0 in flight. */
        val sQuad: Double,
        val sigmaV0: Double,
        val sigmaVh0: Double,
        val inlier: BooleanArray,
        val nInliers: Int,
        val rmsPx: Double,
        val sMin: Double,
        val sMax: Double,
    ) {
        val spanM: Double get() = sMax - sMin
        val outlierFraction: Double get() = 1.0 - nInliers.toDouble() / (to - from)

        fun vs(t: Double) = v0 * grid.e(t) + 2.0 * sQuad * t
        fun vh(t: Double) = if (rolling) vh0 else grid.e(t) * (vh0 - GRAVITY * grid.g(t))
        fun speedAt(t: Double) = hypot(vs(t), vh(t))

        /** Arc length of the fitted (s, h) path over the segment. */
        fun pathLength(): Double {
            val steps = PATH_STEPS
            val dt = duration / steps
            var sum = 0.0
            var prev = speedAt(0.0)
            for (j in 1..steps) {
                val cur = speedAt(j * dt)
                sum += 0.5 * (prev + cur) * dt
                prev = cur
            }
            return sum
        }
    }

    private fun fitSegment(t: DoubleArray, s: DoubleArray, h: DoubleArray, mpp: DoubleArray, from: Int, to: Int): SegmentFit? {
        val m = to - from
        if (m < MIN_FIT_POINTS) return null
        val tt = DoubleArray(m) { t[from + it] - t[from] }
        val ss = DoubleArray(m) { s[from + it] }
        val hh = DoubleArray(m) { h[from + it] }
        val pp = DoubleArray(m) { mpp[from + it] }
        val duration = tt[m - 1]
        if (duration <= 0.0) return null

        val inlier = BooleanArray(m) { true }
        val wS = DoubleArray(m)
        val wH = DoubleArray(m)
        val resS = DoubleArray(m)
        val resH = DoubleArray(m)

        // ---- Stage 1: Gauss–Newton on the 1-D drag model, robustly weighted.
        var v0 = theilSenSlope(tt, ss)
        var s0 = RobustStats.median(DoubleArray(m) { ss[it] - v0 * tt[it] })
        val jac = DoubleArray(m)
        val ones = DoubleArray(m) { 1.0 }
        var sigmaS = SIGMA_FLOOR_PX
        for (round in 0 until STAGE1_ROUNDS) {
            for (i in 0 until m) {
                resS[i] = ss[i] - (s0 + dragDisplacement(tt[i], v0, duration))
                jac[i] = dragDerivative(tt[i], v0, duration)
            }
            sigmaS = robustScale(resS, pp)
            for (i in 0 until m) {
                val r = resS[i] / pp[i] / sigmaS
                inlier[i] = abs(r) <= REJECT_SIGMAS
                wS[i] = if (inlier[i]) RobustStats.huberWeight(r) / (pp[i] * pp[i]) else 0.0
            }
            val step = weightedLinearFit(arrayOf(ones, jac), resS, wS) ?: return null
            s0 += step.coef[0]
            v0 += step.coef[1]
            if (abs(step.coef[1]) < 1e-9 * (1.0 + abs(v0)) && abs(step.coef[0]) < 1e-9) break
        }

        // ---- Stage 1 height: h = h0 + vh·t − g·t²/2.
        val gravityOffset = DoubleArray(m) { -0.5 * GRAVITY * tt[it] * tt[it] }
        var hFit = robustLinear(arrayOf(ones, tt), hh, gravityOffset, pp, inlier, wH, resH) ?: return null
        var h0 = hFit.coef[0]
        var vh0 = hFit.coef[1]

        // ---- Stage 2: full 3-D drag, κ(t) = k·|v(t)| from the previous estimate.
        var grid = DragGrid.build(duration, k) { tau ->
            val vs = v0 / (1.0 + k * abs(v0) * tau)
            hypot(vs, vh0 - GRAVITY * tau)
        }
        // On the ground, rolling resistance adds an unknown, roughly constant deceleration.
        val tt2 = DoubleArray(m) { tt[it] * tt[it] }
        fun sBasis(phi: DoubleArray, rolling: Boolean) = if (rolling) arrayOf(ones, phi, tt2) else arrayOf(ones, phi)
        fun sModel(c: DoubleArray, phi: DoubleArray, i: Int) = c[0] + c[1] * phi[i] + (if (c.size > 2) c[2] * tt2[i] else 0.0)
        var rolling = false
        var sFit: LinearFit? = null
        var sigmaH = SIGMA_FLOOR_PX
        repeat(STAGE2_REFINEMENTS) {
            val phi = DoubleArray(m) { grid.phi(tt[it]) }
            val psiOffset = DoubleArray(m) { -GRAVITY * grid.psi(tt[it]) }
            for (round in 0 until STAGE2_ROUNDS) {
                sFit = weightedLinearFit(sBasis(phi, rolling), ss, wS) ?: return null
                val sCoef = sFit!!.coef
                val gravity = weightedLinearFit(arrayOf(ones, phi), hh, wH, psiOffset) ?: return null
                val linear = weightedLinearFit(arrayOf(ones, tt), hh, wH) ?: return null
                rolling = isRolling(hh, inlier, gravity, linear, phi, psiOffset, tt, pp)
                hFit = if (rolling) linear else gravity
                for (i in 0 until m) {
                    resS[i] = ss[i] - sModel(sCoef, phi, i)
                    resH[i] = hh[i] - if (rolling) {
                        hFit.coef[0] + hFit.coef[1] * tt[i]
                    } else {
                        hFit.coef[0] + hFit.coef[1] * phi[i] + psiOffset[i]
                    }
                }
                sigmaS = robustScale(resS, pp)
                sigmaH = robustScale(resH, pp)
                for (i in 0 until m) {
                    val rs = resS[i] / pp[i] / sigmaS
                    val rh = resH[i] / pp[i] / sigmaH
                    inlier[i] = abs(rs) <= REJECT_SIGMAS && abs(rh) <= REJECT_SIGMAS
                    val base = 1.0 / (pp[i] * pp[i])
                    wS[i] = if (inlier[i]) RobustStats.huberWeight(rs) * base else 0.0
                    wH[i] = if (inlier[i]) RobustStats.huberWeight(rh) * base else 0.0
                }
            }
            s0 = sFit!!.coef[0]
            v0 = sFit!!.coef[1]
            val quad = if (sFit!!.coef.size > 2) sFit!!.coef[2] else 0.0
            h0 = hFit.coef[0]
            vh0 = hFit.coef[1]
            val prev = grid
            val wasRolling = rolling
            grid = DragGrid.build(duration, k) { tau ->
                val e = prev.e(tau)
                val vh = if (wasRolling) vh0 else e * (vh0 - GRAVITY * prev.g(tau))
                hypot(v0 * e + 2.0 * quad * tau, vh)
            }
        }
        // Final coefficients on the converged grid.
        val phi = DoubleArray(m) { grid.phi(tt[it]) }
        val psiOffset = DoubleArray(m) { -GRAVITY * grid.psi(tt[it]) }
        val finalS = weightedLinearFit(sBasis(phi, rolling), ss, wS) ?: return null
        val finalH = if (rolling) {
            weightedLinearFit(arrayOf(ones, tt), hh, wH)
        } else {
            weightedLinearFit(arrayOf(ones, phi), hh, wH, psiOffset)
        } ?: return null
        s0 = finalS.coef[0]
        v0 = finalS.coef[1]
        val sQuad = if (finalS.coef.size > 2) finalS.coef[2] else 0.0
        h0 = finalH.coef[0]
        vh0 = finalH.coef[1]

        var nIn = 0
        var sumSq = 0.0
        var sumWs = 0.0
        var sumWh = 0.0
        var sMin = Double.POSITIVE_INFINITY
        var sMax = Double.NEGATIVE_INFINITY
        for (i in 0 until m) {
            if (!inlier[i]) continue
            nIn++
            val rs = (ss[i] - sModel(finalS.coef, phi, i)) / pp[i]
            val modelH = if (rolling) h0 + vh0 * tt[i] else h0 + vh0 * phi[i] + psiOffset[i]
            val rh = (hh[i] - modelH) / pp[i]
            sumSq += rs * rs + rh * rh
            sumWs += wS[i] * pp[i] * pp[i] * rs * rs
            sumWh += wH[i] * pp[i] * pp[i] * rh * rh
            sMin = min(sMin, ss[i])
            sMax = max(sMax, ss[i])
        }
        if (nIn < 3) return null
        val varS = max(sumWs / max(1, nIn - finalS.coef.size), SIGMA_FLOOR_PX * SIGMA_FLOOR_PX)
        val varH = max(sumWh / max(1, nIn - 2), SIGMA_FLOOR_PX * SIGMA_FLOOR_PX)
        val pS = finalS.coef.size
        return SegmentFit(
            from = from, to = to, duration = duration, grid = grid,
            s0 = s0, v0 = v0, h0 = h0, vh0 = vh0, rolling = rolling, sQuad = sQuad,
            sigmaV0 = sqrt(varS * max(0.0, finalS.covUnscaled[pS + 1])),
            sigmaVh0 = sqrt(varH * max(0.0, finalH.covUnscaled[3])),
            inlier = inlier, nInliers = nIn, rmsPx = sqrt(sumSq / (2.0 * nIn)),
            sMin = sMin, sMax = sMax,
        )
    }

    /**
     * A ball rolling on (or skimming) the ground does not follow a gravity parabola: prefer a
     * straight h(t) when the points stay near the ground and the line fits clearly better.
     */
    private fun isRolling(
        hh: DoubleArray, inlier: BooleanArray, gravity: LinearFit, linear: LinearFit,
        phi: DoubleArray, psiOffset: DoubleArray, tt: DoubleArray, pp: DoubleArray,
    ): Boolean {
        var maxH = 0.0
        var rssGravity = 0.0
        var rssLinear = 0.0
        for (i in hh.indices) {
            if (!inlier[i]) continue
            maxH = max(maxH, abs(hh[i]))
            val rg = (hh[i] - (gravity.coef[0] + gravity.coef[1] * phi[i] + psiOffset[i])) / pp[i]
            val rl = (hh[i] - (linear.coef[0] + linear.coef[1] * tt[i])) / pp[i]
            rssGravity += rg * rg
            rssLinear += rl * rl
        }
        return maxH < ROLLING_MAX_HEIGHT_M && rssLinear < ROLLING_RSS_RATIO * rssGravity
    }

    /** IRLS for a linear model with a fixed offset term, on the given inlier set (h only). */
    private fun robustLinear(
        basis: Array<DoubleArray>, y: DoubleArray, offset: DoubleArray, pp: DoubleArray,
        inlier: BooleanArray, w: DoubleArray, res: DoubleArray,
    ): LinearFit? {
        val m = y.size
        for (i in 0 until m) w[i] = if (inlier[i]) 1.0 / (pp[i] * pp[i]) else 0.0
        var fit: LinearFit? = null
        repeat(STAGE1_ROUNDS / 3) {
            val f = weightedLinearFit(basis, y, w, offset) ?: return null
            fit = f
            for (i in 0 until m) {
                var model = offset[i]
                for (j in basis.indices) model += f.coef[j] * basis[j][i]
                res[i] = y[i] - model
            }
            val sigma = robustScale(res, pp)
            for (i in 0 until m) {
                val r = res[i] / pp[i] / sigma
                if (abs(r) > REJECT_SIGMAS) inlier[i] = false
                w[i] = if (inlier[i]) RobustStats.huberWeight(r) / (pp[i] * pp[i]) else 0.0
            }
        }
        return fit
    }

    /** 1.4826·MAD of pixel residuals (around zero) over all points, floored. */
    private fun robustScale(res: DoubleArray, pp: DoubleArray): Double {
        val a = DoubleArray(res.size) { abs(res[it] / pp[it]) }
        val sigma = RobustStats.MAD_TO_SIGMA * RobustStats.median(a)
        return if (sigma.isFinite()) max(sigma, SIGMA_FLOOR_PX) else SIGMA_FLOOR_PX
    }

    /** Median of slopes between points half the segment apart (robust start for Gauss–Newton). */
    private fun theilSenSlope(t: DoubleArray, y: DoubleArray): Double {
        val m = t.size
        val half = m / 2
        val slopes = DoubleArray(m - half)
        var c = 0
        for (i in 0 until m - half) {
            val dt = t[i + half] - t[i]
            if (dt > 0.0) slopes[c++] = (y[i + half] - y[i]) / dt
        }
        return if (c > 0) RobustStats.median(slopes, c) else 0.0
    }

    private fun dragDisplacement(t: Double, v0: Double, duration: Double): Double {
        val kv = k * abs(v0)
        return if (kv * duration < LINEAR_LIMIT) v0 * t else sign(v0) * ln1p(kv * t) / k
    }

    private fun dragDerivative(t: Double, v0: Double, duration: Double): Double {
        val kv = k * abs(v0)
        return if (kv * duration < LINEAR_LIMIT) t else t / (1.0 + kv * t)
    }

    private fun String.fmt(vararg args: Any): String = String.format(Locale.ROOT, this, *args)

    companion object {
        const val GRAVITY = 9.81
        const val MIN_FIT_POINTS = 4
        const val MIN_POST_BOUNCE_POINTS = 4
        const val MIN_SPAN_M = 2.0
        const val TAP_ERROR_PX = 1.5
        /** Unknown sideways offset of the ball from the calibrated line (±0.3 m at ~20 m). */
        const val SIDEWAYS_OFFSET_TERM = 0.015
        /** ≈95 % uncertainty of the drag constant (seam, wear, Cd vs. Reynolds number). */
        const val DRAG_RELATIVE_UNCERTAINTY = 0.15

        const val WARN_LOW_FPS = "lowFps"
        const val WARN_FEW_POINTS = "fewPoints"
        const val WARN_SHORT_SPAN = "shortSpan"
        const val WARN_STEEP_AXIS = "steepAxis"
        const val WARN_FIT_DISAGREEMENT = "fitDisagreement"

        private val RELEASE_WINDOW_FRACTIONS = doubleArrayOf(0.75, 0.55, 0.4)
        private const val RELEASE_WINDOW_MIN_M = 3.0
        private const val RELEASE_WINDOW_MIN_POINTS = 6

        private const val LOW_FPS = 50.0
        private const val FEW_POINTS = 8
        private const val SHORT_SPAN_WARNING_M = 4.0
        private const val STEEP_AXIS_DEG = 35.0
        private const val MAX_FIT_DISAGREEMENT = 0.06
        private const val MIN_QUADRATIC_POINTS = 8

        private const val MAX_OUTLIER_FRACTION = 0.4
        /** Results less certain than this (≈95 % half-width / speed) are not reported. */
        private const val MAX_RELATIVE_MARGIN = 0.12
        /** Residual limits: real blurred-streak centroids scatter by up to ~1.5 px per axis. */
        private const val POOR_FIT_MIN_RMS_PX = 3.0
        private const val POOR_FIT_BALL_FACTOR = 0.6
        /** Residual allowance per pixel of track length (0.6 %: 6 px on a 1000 px pitch). */
        private const val POOR_FIT_SPAN_FRACTION = 0.006
        private const val POOR_FIT_SPAN_MIN_POINTS = 6

        private const val BOUNCE_MAX_HEIGHT_M = 0.25
        private const val BOUNCE_MAX_HEIGHT_PX = 3.0
        private const val BOUNCE_MIN_SIDE_POINTS = 2
        private const val BOUNCE_SIDE_MAX_POINTS = 24
        /** Each side line should span at least this long (more points at high frame rates). */
        private const val BOUNCE_SIDE_SPAN_S = 0.05
        private const val BOUNCE_SIDE_WINDOW_S = 0.25
        /** Assumed centroid noise for the slope significance test, px. */
        private const val BOUNCE_NOISE_PX = 1.5
        private const val BOUNCE_SLOPE_SIGMAS = 2.5
        private const val BOUNCE_MIN_DESCENT = -1.0
        private const val BOUNCE_MIN_ASCENT = 0.3

        /** A speed break counts as a ground contact (reported as the bounce) below this height. */
        private const val BREAK_GROUND_HEIGHT_M = 0.5
        /** Smallest along-path slow-down treated as a break (bounces lose 10–15 %). */
        private const val BREAK_MIN_RELATIVE_CHANGE = 0.05
        /** Smallest speed-up treated as the ball leaving a slower blob (hand, body). */
        private const val BREAK_MIN_SPEEDUP = 0.5
        /** Residual-sum reduction, in units of σ², a split must achieve (χ² with 2 dof, p ≪ 1e-6). */
        private const val BREAK_SIGNIFICANCE = 40.0
        private const val BREAK_MIN_SIDE_POINTS = 3
        /** Stray-point test: neighbours used and the residual limit (px + fraction of the ball). */
        private const val STRAY_NEIGHBOURS = 4
        private const val STRAY_MIN_PX = 6.0
        private const val STRAY_BALL_FACTOR = 0.5

        private const val ROLLING_MAX_HEIGHT_M = 0.6
        private const val ROLLING_RSS_RATIO = 0.6

        private const val SIGMA_FLOOR_PX = 0.35
        private const val REJECT_SIGMAS = 3.0
        private const val STAGE1_ROUNDS = 15
        private const val STAGE2_REFINEMENTS = 2
        private const val STAGE2_ROUNDS = 3
        private const val LINEAR_LIMIT = 1e-6
        private const val PATH_STEPS = 64

        private const val CONF_FULL_POINTS = 12.0
        private const val CONF_RMS_BASE_PX = 1.5
        private const val CONF_RMS_BALL_FACTOR = 0.25
        private const val CONF_FULL_SPAN_M = 6.0
        private const val CONF_FULL_FPS = 60.0
        private const val CONF_MARGIN_SCALE = 0.06
    }
}

/**
 * Drag integrals on a uniform grid over [0, T] for κ(t) = k·|v(t)|:
 * K = ∫κ, e = exp(−K), φ = ∫e, g = ∫exp(K), ψ = ∫e·g (trapezoid rule, linear interpolation).
 * With k = 0: e = 1, φ = t, g = t, ψ = t²/2.
 */
internal class DragGrid private constructor(
    private val dt: Double,
    private val eArr: DoubleArray,
    private val phiArr: DoubleArray,
    private val gArr: DoubleArray,
    private val psiArr: DoubleArray,
) {
    fun e(t: Double) = interp(eArr, t)
    fun phi(t: Double) = interp(phiArr, t)
    fun g(t: Double) = interp(gArr, t)
    fun psi(t: Double) = interp(psiArr, t)

    private fun interp(a: DoubleArray, t: Double): Double {
        val last = a.size - 1
        val x = (t / dt).coerceIn(0.0, last.toDouble())
        val i = min(x.toInt(), last - 1)
        val f = x - i
        return a[i] * (1.0 - f) + a[i + 1] * f
    }

    companion object {
        private const val STEPS = 128

        fun build(duration: Double, k: Double, speed: (Double) -> Double): DragGrid {
            val dt = duration / STEPS
            val e = DoubleArray(STEPS + 1)
            val phi = DoubleArray(STEPS + 1)
            val g = DoubleArray(STEPS + 1)
            val psi = DoubleArray(STEPS + 1)
            var kappaPrev = k * speed(0.0)
            var bigK = 0.0
            e[0] = 1.0
            var eKPrev = 1.0
            for (j in 1..STEPS) {
                val kappa = k * speed(j * dt)
                bigK += 0.5 * (kappaPrev + kappa) * dt
                e[j] = exp(-bigK)
                val eK = exp(bigK)
                phi[j] = phi[j - 1] + 0.5 * (e[j - 1] + e[j]) * dt
                g[j] = g[j - 1] + 0.5 * (eKPrev + eK) * dt
                psi[j] = psi[j - 1] + 0.5 * (e[j - 1] * g[j - 1] + e[j] * g[j]) * dt
                kappaPrev = kappa
                eKPrev = eK
            }
            return DragGrid(dt, e, phi, g, psi)
        }
    }
}
