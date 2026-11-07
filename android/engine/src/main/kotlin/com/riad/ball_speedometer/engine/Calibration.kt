package com.riad.ball_speedometer.engine

import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

sealed class CalibrationResult {
    data class Ok(val calibration: PathCalibration) : CalibrationResult()

    /** [code]: tooFewPoints, pointsTooClose, duplicateDistance, nonMonotonic, axisTooVertical, invalidDown */
    data class Error(val code: String) : CalibrationResult()

    companion object {
        const val TOO_FEW_POINTS = "tooFewPoints"
        const val POINTS_TOO_CLOSE = "pointsTooClose"
        const val DUPLICATE_DISTANCE = "duplicateDistance"
        const val NON_MONOTONIC = "nonMonotonic"
        const val AXIS_TOO_VERTICAL = "axisTooVertical"
        const val INVALID_DOWN = "invalidDown"
    }
}

/**
 * Maps ball image positions to distance along the ball's path (s) and height above it (h).
 *
 * Inputs: ≥ 2 ground-level markers on the path in buffer coords with known distances, and the
 * image "down" direction. A ball point is projected onto the path line along [down] (so its
 * height does not distort s for a level camera); the position along the line is converted to
 * metres with a 1-D projective map fitted to the markers (affine for 2 markers, projective for
 * ≥ 3), which handles perspective along an oblique path. See docs/ARCHITECTURE.md §1, §3, §4.
 *
 * Immutable and safe to share between threads.
 */
class PathCalibration private constructor(
    /** The markers exactly as given to [create]. */
    val points: List<CalPoint>,
    /** Unit gravity direction in buffer coords. */
    val down: Vec2,
    val bufferWidth: Int,
    val bufferHeight: Int,
    /** A point on the axis line; the axis coordinate t is measured from here in pixels. */
    private val origin: Vec2,
    /** Unit direction of the axis line, oriented from the smallest to the largest marker distance. */
    private val axisDir: Vec2,
    internal val map: DistanceMap,
    /** Marker positions along the axis (px), sorted by distance. */
    private val markerT: DoubleArray,
    /** Marker distances (m), sorted ascending. */
    private val markerS: DoubleArray,
) {
    private val axisCrossDown: Double = axisDir cross down

    /** Distance of the first (nearest-to-zero) and last marker, metres. */
    internal val sFirst: Double = markerS.first()
    internal val sLast: Double = markerS.last()

    /** [project] answers only inside this distance range (markers ± [VALID_MARGIN_M]). */
    internal val sValidMin: Double = sFirst - VALID_MARGIN_M
    internal val sValidMax: Double = sLast + VALID_MARGIN_M
    private val tValidMin: Double = map.t(sValidMin)
    private val tValidMax: Double = map.t(sValidMax)

    /** True when the projective (perspective) distance map is in use, false for affine. */
    internal val isProjective: Boolean get() = map.isProjective

    /** Angle of the path versus the image axis perpendicular to [down] (0° = ideal side-on). */
    val axisAngleDeg: Double = run {
        val perpendicular = Vec2(-down.y, down.x)
        Math.toDegrees(acos(abs(axisDir dot perpendicular).coerceIn(0.0, 1.0)))
    }

    @Volatile
    private var roiCache: RoiShape? = null

    /** Distance along the path (m) and height (m) of buffer point (u, v); null outside the valid mapping. */
    fun project(u: Double, v: Double): WorldPoint? {
        if (!u.isFinite() || !v.isFinite()) return null
        val qx = u - origin.x
        val qy = v - origin.y
        // q = t·axisDir − λ·down  ⇒  t = (q × down)/(axis × down), λ = (q × axis)/(axis × down).
        val t = (qx * down.y - qy * down.x) / axisCrossDown
        if (t < tValidMin || t > tValidMax) return null
        val lambda = (qx * axisDir.y - qy * axisDir.x) / axisCrossDown
        val s = map.s(t)
        if (!s.isFinite()) return null
        val mpp = map.mpp(s)
        return WorldPoint(s = s, h = lambda * mpp, metersPerPixel = mpp)
    }

    fun metersPerPixelAt(sMeters: Double): Double = map.mpp(sMeters.coerceIn(sValidMin, sValidMax))

    /** Ball diameter in pixels at distance [sMeters] along the path. */
    fun ballSizePxAt(sMeters: Double, ballDiameterM: Double): Double = ballDiameterM / metersPerPixelAt(sMeters)

    /** ROI band polygon (buffer coords): path ± [marginM] lengthwise, ground .. profile.roiHeightM high. */
    fun roiPolygon(profile: SportProfile, marginM: Double = 2.0): List<Vec2> = roiShape(profile, marginM).polygon

    /** Axis-aligned bounds of [roiPolygon], clipped to the buffer. */
    fun roiBounds(profile: SportProfile, marginM: Double = 2.0): RectD {
        val shape = roiShape(profile, marginM)
        val w = bufferWidth.toDouble()
        val h = bufferHeight.toDouble()
        return RectD(
            shape.minX.coerceIn(0.0, w), shape.minY.coerceIn(0.0, h),
            shape.maxX.coerceIn(0.0, w), shape.maxY.coerceIn(0.0, h),
        )
    }

    /** True if (u, v) lies inside the ROI band. */
    fun contains(u: Double, v: Double, profile: SportProfile, marginM: Double = 2.0): Boolean {
        if (!u.isFinite() || !v.isFinite()) return false
        val shape = roiShape(profile, marginM)
        if (u < shape.minX || u > shape.maxX || v < shape.minY || v > shape.maxY) return false
        // Even-odd ray casting.
        val xs = shape.xs
        val ys = shape.ys
        var inside = false
        var j = xs.size - 1
        for (i in xs.indices) {
            if ((ys[i] > v) != (ys[j] > v)) {
                val xCross = xs[i] + (v - ys[i]) * (xs[j] - xs[i]) / (ys[j] - ys[i])
                if (u < xCross) inside = !inside
            }
            j = i
        }
        return inside
    }

    /**
     * Relative (≈95 %) uncertainty of the mean scale between distances [sA] and [sB] caused by
     * marker tap error: every marker is moved by ±[tapErrorPx] along the axis, the map is refitted
     * with the same model, and the per-marker worst cases are combined in quadrature. For two
     * markers this is √2·tapError / baseline.
     */
    internal fun chordScaleUncertainty(sA: Double, sB: Double, tapErrorPx: Double): Double {
        val lo = min(sA, sB).coerceIn(sValidMin, sValidMax)
        var hi = max(sA, sB).coerceIn(sValidMin, sValidMax)
        if (hi - lo < 0.5) hi = min(sValidMax, lo + 0.5)
        val tLo = map.t(lo)
        val tHi = map.t(hi)
        var sumSq = 0.0
        val perturbed = markerT.copyOf()
        for (i in markerT.indices) {
            var worst = 0.0
            for (sign in SIGNS) {
                perturbed[i] = markerT[i] + sign * tapErrorPx
                val refit = fitDistanceMap(perturbed, markerS, map.isProjective) ?: continue
                val ratio = (refit.s(tHi) - refit.s(tLo)) / (hi - lo) - 1.0
                if (ratio.isFinite()) worst = max(worst, abs(ratio))
            }
            perturbed[i] = markerT[i]
            sumSq += worst * worst
        }
        return sqrt(sumSq)
    }

    private fun roiShape(profile: SportProfile, marginM: Double): RoiShape {
        val margin = (if (marginM.isFinite()) marginM else 0.0).coerceIn(0.0, VALID_MARGIN_M)
        val heightM = profile.roiHeightM
        roiCache?.let { if (it.heightM == heightM && it.marginM == margin) return it }
        val sA = sFirst - margin
        val sB = sLast + margin
        val segments = if (map.isProjective) ROI_SEGMENTS else 1
        val bottom = ArrayList<Vec2>(segments + 1)
        val top = ArrayList<Vec2>(segments + 1)
        for (j in 0..segments) {
            val s = sA + (sB - sA) * j / segments
            val base = origin + axisDir * map.t(s)
            val mpp = map.mpp(s)
            bottom += base + down * (ROI_BELOW_M / mpp)
            top += base - down * (heightM / mpp)
        }
        val polygon = bottom + top.asReversed()
        val shape = RoiShape(heightM, margin, polygon)
        roiCache = shape
        return shape
    }

    private class RoiShape(val heightM: Double, val marginM: Double, val polygon: List<Vec2>) {
        val xs = DoubleArray(polygon.size) { polygon[it].x }
        val ys = DoubleArray(polygon.size) { polygon[it].y }
        val minX = xs.min()
        val maxX = xs.max()
        val minY = ys.min()
        val maxY = ys.max()
    }

    companion object {
        /** Minimum pixel distance between any two markers. */
        const val MIN_MARKER_SEPARATION_PX = 40.0

        /** Minimum separation of consecutive markers measured along the path axis. */
        private const val MIN_AXIS_SEPARATION_PX = 20.0

        /** Distances closer than this are treated as the same distance. */
        private const val DUPLICATE_DISTANCE_M = 1e-3

        /** Smallest |cross(down, axisDir)|: the path must be at least ~20° away from vertical. */
        const val MIN_AXIS_DOWN_CROSS = 0.34

        /** How far beyond the outer markers distances are still mapped (and the ROI may extend). */
        const val VALID_MARGIN_M = 5.0

        /** The ROI band starts this far below the path line (ball centre near the ground, tap error). */
        const val ROI_BELOW_M = 0.3

        /** Polyline resolution of the ROI band when the map is projective. */
        private const val ROI_SEGMENTS = 16

        /** Largest allowed scale ratio over the valid range before the projective map is distrusted. */
        private const val MAX_SCALE_RATIO = 25.0

        private val SIGNS = doubleArrayOf(1.0, -1.0)

        fun create(points: List<CalPoint>, down: Vec2, bufferWidth: Int, bufferHeight: Int): CalibrationResult {
            require(bufferWidth > 0 && bufferHeight > 0) { "buffer size must be positive, was ${bufferWidth}x$bufferHeight" }
            val downNorm = down.norm()
            if (!down.x.isFinite() || !down.y.isFinite() || !downNorm.isFinite() || downNorm < 1e-9) {
                return CalibrationResult.Error(CalibrationResult.INVALID_DOWN)
            }
            val d = down / downNorm
            // A marker with a non-finite coordinate is unusable, so it does not count toward the minimum.
            if (points.size < 2 || points.any { !it.u.isFinite() || !it.v.isFinite() || !it.meters.isFinite() }) {
                return CalibrationResult.Error(CalibrationResult.TOO_FEW_POINTS)
            }
            for (i in points.indices) for (j in i + 1 until points.size) {
                if (hypot(points[i].u - points[j].u, points[i].v - points[j].v) < MIN_MARKER_SEPARATION_PX) {
                    return CalibrationResult.Error(CalibrationResult.POINTS_TOO_CLOSE)
                }
            }
            val sorted = points.sortedBy { it.meters }
            for (i in 1 until sorted.size) {
                if (sorted[i].meters - sorted[i - 1].meters < DUPLICATE_DISTANCE_M) {
                    return CalibrationResult.Error(CalibrationResult.DUPLICATE_DISTANCE)
                }
            }

            val first = Vec2(sorted.first().u, sorted.first().v)
            val last = Vec2(sorted.last().u, sorted.last().v)
            val (origin, rawAxis) = if (sorted.size == 2) {
                (first + last) * 0.5 to (last - first).normalized()
            } else {
                totalLeastSquaresLine(sorted)
            }
            val axis = if ((rawAxis dot (last - first)) < 0.0) -rawAxis else rawAxis
            if ((axis dot (last - first)) <= 0.0) return CalibrationResult.Error(CalibrationResult.NON_MONOTONIC)
            val axisCrossDown = axis cross d
            if (abs(axisCrossDown) < MIN_AXIS_DOWN_CROSS) return CalibrationResult.Error(CalibrationResult.AXIS_TOO_VERTICAL)

            val ts = DoubleArray(sorted.size) {
                val qx = sorted[it].u - origin.x
                val qy = sorted[it].v - origin.y
                (qx * d.y - qy * d.x) / axisCrossDown
            }
            val ss = DoubleArray(sorted.size) { sorted[it].meters }
            for (i in 1 until ts.size) {
                val gap = ts[i] - ts[i - 1]
                if (gap <= 0.0) return CalibrationResult.Error(CalibrationResult.NON_MONOTONIC)
                if (gap < MIN_AXIS_SEPARATION_PX) return CalibrationResult.Error(CalibrationResult.POINTS_TOO_CLOSE)
            }

            val affine = fitDistanceMap(ts, ss, projective = false)
                ?: return CalibrationResult.Error(CalibrationResult.NON_MONOTONIC)
            val map = if (ts.size >= 3) {
                fitDistanceMap(ts, ss, projective = true)
                    ?.takeIf { it.isUsableOver(ss.first() - VALID_MARGIN_M, ss.last() + VALID_MARGIN_M) }
                    ?: affine
            } else {
                affine
            }
            return CalibrationResult.Ok(
                PathCalibration(points.toList(), d, bufferWidth, bufferHeight, origin, axis, map, ts, ss),
            )
        }

        /** Centroid and principal direction of the marker positions. */
        private fun totalLeastSquaresLine(points: List<CalPoint>): Pair<Vec2, Vec2> {
            val n = points.size.toDouble()
            val mx = points.sumOf { it.u } / n
            val my = points.sumOf { it.v } / n
            var sxx = 0.0
            var sxy = 0.0
            var syy = 0.0
            for (p in points) {
                val dx = p.u - mx
                val dy = p.v - my
                sxx += dx * dx
                sxy += dx * dy
                syy += dy * dy
            }
            val theta = 0.5 * atan2(2.0 * sxy, sxx - syy)
            return Vec2(mx, my) to Vec2(cos(theta), sin(theta))
        }

        private fun DistanceMap.isUsableOver(sMin: Double, sMax: Double): Boolean {
            if (!isMonotonicIncreasing()) return false
            val dLo = denominatorAt(sMin)
            val dHi = denominatorAt(sMax)
            if (!(dLo > 0.0 && dHi > 0.0)) return false
            val ratio = (dLo / dHi).let { it * it }
            return ratio in (1.0 / MAX_SCALE_RATIO)..MAX_SCALE_RATIO
        }

        /**
         * Fits the distance map s(t) to markers (t px along the axis, s metres): affine, or the
         * 1-D projective map s = (A·x + B)/(C·x + 1) on normalized coordinates. The projective fit is
         * linear least squares in (A, B, C), reweighted so that residuals approximate pixel errors
         * in t (the taps are what is noisy). Returns null when the system is ill-conditioned.
         */
        internal fun fitDistanceMap(ts: DoubleArray, ss: DoubleArray, projective: Boolean): DistanceMap? {
            val n = ts.size
            if (n < 2 || (projective && n < 3)) return null
            val tc = ts.average()
            val sc = ss.average()
            val tScale = max(sqrt(ts.sumOf { (it - tc) * (it - tc) } / n), 1.0)
            val sScale = max(sqrt(ss.sumOf { (it - sc) * (it - sc) } / n), 1e-3)
            val x = DoubleArray(n) { (ts[it] - tc) / tScale }
            val w = DoubleArray(n) { (ss[it] - sc) / sScale }
            if (!projective) {
                var sxx = 0.0
                var sxw = 0.0
                for (i in 0 until n) {
                    sxx += x[i] * x[i]
                    sxw += x[i] * w[i]
                }
                if (sxx < 1e-12) return null
                // x and w are centred, so the intercept is exactly 0.
                val a = sxw / sxx
                if (!(a > 0.0)) return null
                return DistanceMap(tc, tScale, sc, sScale, a, 0.0, 0.0)
            }
            var a = 0.0
            var b = 0.0
            var c = 0.0
            val weights = DoubleArray(n) { 1.0 }
            val normal = DoubleArray(9)
            val rhs = DoubleArray(3)
            repeat(PROJECTIVE_REWEIGHT_ROUNDS) { round ->
                normal.fill(0.0)
                rhs.fill(0.0)
                for (i in 0 until n) {
                    val r0 = x[i]
                    val r1 = 1.0
                    val r2 = -x[i] * w[i]
                    val wi = weights[i]
                    normal[0] += wi * r0 * r0; normal[1] += wi * r0 * r1; normal[2] += wi * r0 * r2
                    normal[4] += wi * r1 * r1; normal[5] += wi * r1 * r2
                    normal[8] += wi * r2 * r2
                    rhs[0] += wi * r0 * w[i]; rhs[1] += wi * r1 * w[i]; rhs[2] += wi * r2 * w[i]
                }
                normal[3] = normal[1]; normal[6] = normal[2]; normal[7] = normal[5]
                if (LinAlg.symmetricConditionNumber(3, normal) > MAX_CONDITION) return null
                val sol = LinAlg.solve(3, normal, rhs) ?: return null
                a = sol[0]; b = sol[1]; c = sol[2]
                if (round < PROJECTIVE_REWEIGHT_ROUNDS - 1) {
                    for (i in 0 until n) {
                        val q = a - c * w[i]
                        weights[i] = if (abs(q) > 1e-9) 1.0 / (q * q) else 1.0
                    }
                }
            }
            if (!a.isFinite() || !b.isFinite() || !c.isFinite()) return null
            return DistanceMap(tc, tScale, sc, sScale, a, b, c)
        }

        private const val PROJECTIVE_REWEIGHT_ROUNDS = 3
        private const val MAX_CONDITION = 1e12
    }
}

/**
 * 1-D map between the axis coordinate t (px) and the path distance s (m), on normalized
 * coordinates x = (t − tc)/tScale and w = (s − sc)/sScale: w = (a·x + b)/(c·x + 1).
 * c = 0 is the affine case.
 */
internal class DistanceMap(
    private val tc: Double,
    private val tScale: Double,
    private val sc: Double,
    private val sScale: Double,
    private val a: Double,
    private val b: Double,
    private val c: Double,
) {
    val isProjective: Boolean get() = c != 0.0

    fun s(t: Double): Double {
        val x = (t - tc) / tScale
        return sc + sScale * (a * x + b) / (c * x + 1.0)
    }

    fun t(s: Double): Double {
        val w = (s - sc) / sScale
        return tc + tScale * (w - b) / (a - c * w)
    }

    /** |ds/dt| (metres per pixel along the axis) at distance s. */
    fun mpp(s: Double): Double {
        val q = denominatorAt(s)
        return sScale / tScale * q * q / (a - b * c)
    }

    /** (a − c·w): positive wherever the map is valid; c·x + 1 = (a − bc)/(a − c·w). */
    fun denominatorAt(s: Double): Double = a - c * (s - sc) / sScale

    fun isMonotonicIncreasing(): Boolean = a - b * c > 0.0
}
