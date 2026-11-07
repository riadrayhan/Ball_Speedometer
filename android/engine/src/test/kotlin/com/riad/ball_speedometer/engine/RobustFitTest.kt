package com.riad.ball_speedometer.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.random.Random

class RobustFitTest {
    @Test
    fun medianMatchesSortingForOddEvenAndDuplicateInputs() {
        val rng = Random(11)
        for (n in 1..60) {
            repeat(20) {
                val a = DoubleArray(n) { if (rng.nextInt(4) == 0) rng.nextInt(3).toDouble() else rng.nextDouble(-5.0, 5.0) }
                val original = a.copyOf()
                val sorted = a.sortedArray()
                val expected = if (n % 2 == 1) sorted[n / 2] else 0.5 * (sorted[n / 2 - 1] + sorted[n / 2])
                assertEquals(expected, RobustStats.median(a), 0.0)
                assertTrue("input must not be modified", a.contentEquals(original))
            }
        }
        assertTrue(RobustStats.median(DoubleArray(0)).isNaN())
        assertEquals(2.0, RobustStats.median(doubleArrayOf(9.0, 2.0, 1.0, 7.0), count = 3), 0.0)
    }

    @Test
    fun quantileInterpolates() {
        val a = doubleArrayOf(4.0, 1.0, 3.0, 2.0, 5.0)
        assertEquals(1.0, RobustStats.quantile(a, 0.0), 0.0)
        assertEquals(5.0, RobustStats.quantile(a, 1.0), 0.0)
        assertEquals(1.4, RobustStats.quantile(a, 0.1), 1e-12)
    }

    @Test
    fun linearAlgebra() {
        val a = doubleArrayOf(4.0, 1.0, 2.0, 1.0, 3.0, 0.5, 2.0, 0.5, 5.0)
        val x = LinAlg.solve(3, a, doubleArrayOf(1.0, 2.0, 3.0))!!
        for (r in 0 until 3) assertEquals(doubleArrayOf(1.0, 2.0, 3.0)[r], (0 until 3).sumOf { a[r * 3 + it] * x[it] }, 1e-12)
        val inv = LinAlg.invert(3, a)!!
        for (r in 0 until 3) for (c in 0 until 3) {
            assertEquals(if (r == c) 1.0 else 0.0, (0 until 3).sumOf { a[r * 3 + it] * inv[it * 3 + c] }, 1e-12)
        }
        assertNull(LinAlg.solve(2, doubleArrayOf(1.0, 2.0, 2.0, 4.0), doubleArrayOf(1.0, 1.0)))
        assertEquals(1.0, LinAlg.symmetricConditionNumber(2, doubleArrayOf(3.0, 0.0, 0.0, 3.0)), 1e-12)
        assertEquals(4.0, LinAlg.symmetricConditionNumber(2, doubleArrayOf(2.5, 1.5, 1.5, 2.5)), 1e-9)
        assertTrue(LinAlg.symmetricConditionNumber(2, doubleArrayOf(1.0, 1.0, 1.0, 1.0)).isInfinite())
    }

    @Test
    fun weightedLinearFitIgnoresZeroWeightsAndHonoursTheOffset() {
        val t = DoubleArray(10) { it * 0.1 }
        val y = DoubleArray(10) { 2.0 + 3.0 * t[it] - 4.9 * t[it] * t[it] }
        y[4] = 100.0
        val w = DoubleArray(10) { if (it == 4) 0.0 else 1.0 }
        val offset = DoubleArray(10) { -4.9 * t[it] * t[it] }
        val fit = weightedLinearFit(arrayOf(DoubleArray(10) { 1.0 }, t), y, w, offset)!!
        assertEquals(2.0, fit.coef[0], 1e-12)
        assertEquals(3.0, fit.coef[1], 1e-12)
    }
}
