package com.riad.ball_speedometer.engine

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.sqrt

/** Small dense linear algebra for the 2×2 … 4×4 systems used by calibration and fitting. */
internal object LinAlg {
    /**
     * Solves the n×n system a·x = b (row-major; inputs are not modified) by Gaussian elimination
     * with partial pivoting. Returns null when the matrix is (numerically) singular.
     */
    fun solve(n: Int, a: DoubleArray, b: DoubleArray): DoubleArray? {
        val m = a.copyOf(n * n)
        val r = b.copyOf(n)
        var scale = 0.0
        for (v in m) scale = max(scale, abs(v))
        if (scale == 0.0 || !scale.isFinite()) return null
        val eps = scale * 1e-14
        for (col in 0 until n) {
            var pivot = col
            var best = abs(m[col * n + col])
            for (row in col + 1 until n) {
                val v = abs(m[row * n + col])
                if (v > best) {
                    best = v
                    pivot = row
                }
            }
            if (best <= eps) return null
            if (pivot != col) {
                for (k in 0 until n) {
                    val tmp = m[col * n + k]
                    m[col * n + k] = m[pivot * n + k]
                    m[pivot * n + k] = tmp
                }
                val tmp = r[col]
                r[col] = r[pivot]
                r[pivot] = tmp
            }
            val diag = m[col * n + col]
            for (row in col + 1 until n) {
                val f = m[row * n + col] / diag
                if (f == 0.0) continue
                for (k in col until n) m[row * n + k] -= f * m[col * n + k]
                r[row] -= f * r[col]
            }
        }
        val x = DoubleArray(n)
        for (row in n - 1 downTo 0) {
            var acc = r[row]
            for (k in row + 1 until n) acc -= m[row * n + k] * x[k]
            x[row] = acc / m[row * n + row]
        }
        return if (x.all { it.isFinite() }) x else null
    }

    /** Inverse of an n×n matrix (row-major), or null when singular. */
    fun invert(n: Int, a: DoubleArray): DoubleArray? {
        val inv = DoubleArray(n * n)
        val e = DoubleArray(n)
        for (col in 0 until n) {
            e.fill(0.0)
            e[col] = 1.0
            val x = solve(n, a, e) ?: return null
            for (row in 0 until n) inv[row * n + col] = x[row]
        }
        return inv
    }

    /**
     * Ratio of the largest to the smallest absolute eigenvalue of a symmetric n×n matrix
     * (cyclic Jacobi rotations). Infinite for a singular matrix.
     */
    fun symmetricConditionNumber(n: Int, sym: DoubleArray): Double {
        val m = sym.copyOf(n * n)
        repeat(JACOBI_SWEEPS) {
            var off = 0.0
            for (p in 0 until n) for (q in p + 1 until n) off += m[p * n + q] * m[p * n + q]
            if (off < 1e-30) return@repeat
            for (p in 0 until n) for (q in p + 1 until n) {
                val apq = m[p * n + q]
                if (abs(apq) < 1e-300) continue
                val app = m[p * n + p]
                val aqq = m[q * n + q]
                val theta = (aqq - app) / (2.0 * apq)
                val t = (if (theta >= 0) 1.0 else -1.0) / (abs(theta) + sqrt(theta * theta + 1.0))
                val c = 1.0 / sqrt(t * t + 1.0)
                val s = t * c
                for (k in 0 until n) {
                    val akp = m[k * n + p]
                    val akq = m[k * n + q]
                    m[k * n + p] = c * akp - s * akq
                    m[k * n + q] = s * akp + c * akq
                }
                for (k in 0 until n) {
                    val apk = m[p * n + k]
                    val aqk = m[q * n + k]
                    m[p * n + k] = c * apk - s * aqk
                    m[q * n + k] = s * apk + c * aqk
                }
            }
        }
        var lo = Double.POSITIVE_INFINITY
        var hi = 0.0
        for (i in 0 until n) {
            val ev = abs(m[i * n + i])
            lo = minOf(lo, ev)
            hi = max(hi, ev)
        }
        return if (lo <= 0.0 || !hi.isFinite()) Double.POSITIVE_INFINITY else hi / lo
    }

    private const val JACOBI_SWEEPS = 12
}

/** Robust statistics helpers (allocation per call is small and bounded by the track length). */
internal object RobustStats {
    /** Median of the first [count] values (the input is not modified). NaN when empty. O(n). */
    fun median(values: DoubleArray, count: Int = values.size): Double {
        if (count <= 0) return Double.NaN
        val copy = values.copyOf(count)
        val mid = count / 2
        val upper = select(copy, mid)
        if (count % 2 == 1) return upper
        // After selecting index mid, everything left of it is ≤ copy[mid]: the lower middle is their max.
        var lower = copy[0]
        for (i in 1 until mid) if (copy[i] > lower) lower = copy[i]
        return 0.5 * (lower + upper)
    }

    /** k-th smallest value of [a] (rearranges it), by quickselect with a median-of-three pivot. */
    private fun select(a: DoubleArray, k: Int): Double {
        var lo = 0
        var hi = a.size - 1
        while (lo < hi) {
            val mid = (lo + hi) ushr 1
            if (a[mid] < a[lo]) swap(a, mid, lo)
            if (a[hi] < a[lo]) swap(a, hi, lo)
            if (a[hi] < a[mid]) swap(a, hi, mid)
            val pivot = a[mid]
            var i = lo
            var j = hi
            while (i <= j) {
                while (a[i] < pivot) i++
                while (a[j] > pivot) j--
                if (i <= j) {
                    swap(a, i, j)
                    i++
                    j--
                }
            }
            when {
                k <= j -> hi = j
                k >= i -> lo = i
                else -> return a[k]
            }
        }
        return a[k]
    }

    private fun swap(a: DoubleArray, i: Int, j: Int) {
        val t = a[i]
        a[i] = a[j]
        a[j] = t
    }

    /** Quantile q ∈ [0, 1] of the first [count] values with linear interpolation. */
    fun quantile(values: DoubleArray, q: Double, count: Int = values.size): Double {
        if (count <= 0) return Double.NaN
        val copy = values.copyOf(count)
        copy.sort()
        val pos = q.coerceIn(0.0, 1.0) * (count - 1)
        val lo = pos.toInt()
        val hi = minOf(lo + 1, count - 1)
        val f = pos - lo
        return copy[lo] * (1 - f) + copy[hi] * f
    }

    /** Huber IRLS weight for a residual already divided by the robust scale. */
    fun huberWeight(normalizedResidual: Double): Double {
        val a = abs(normalizedResidual)
        return if (a <= HUBER_K) 1.0 else HUBER_K / a
    }

    /** Consistency factor that turns a median absolute deviation into a Gaussian sigma. */
    const val MAD_TO_SIGMA = 1.4826

    /** Classic Huber tuning constant (95 % efficiency under Gaussian noise). */
    const val HUBER_K = 1.345
}

/**
 * Result of a weighted linear least-squares fit y ≈ Σ coef[j]·basis[j].
 * [covUnscaled] is (XᵀWX)⁻¹, row-major p×p; multiply by σ² to get the covariance.
 */
internal class LinearFit(val coef: DoubleArray, val covUnscaled: DoubleArray)

/**
 * Weighted linear least squares over points with weight > 0. [basis] holds p arrays of length n,
 * [offset] (optional) is subtracted from y first (a fixed, known model term).
 */
internal fun weightedLinearFit(
    basis: Array<DoubleArray>,
    y: DoubleArray,
    weights: DoubleArray,
    offset: DoubleArray? = null,
): LinearFit? {
    val p = basis.size
    val n = y.size
    val normal = DoubleArray(p * p)
    val rhs = DoubleArray(p)
    var used = 0
    for (i in 0 until n) {
        val w = weights[i]
        if (w <= 0.0) continue
        used++
        val yi = if (offset != null) y[i] - offset[i] else y[i]
        for (r in 0 until p) {
            val br = basis[r][i] * w
            rhs[r] += br * yi
            for (c in r until p) normal[r * p + c] += br * basis[c][i]
        }
    }
    if (used < p) return null
    for (r in 0 until p) for (c in 0 until r) normal[r * p + c] = normal[c * p + r]
    val coef = LinAlg.solve(p, normal, rhs) ?: return null
    val cov = LinAlg.invert(p, normal) ?: return null
    return LinearFit(coef, cov)
}
