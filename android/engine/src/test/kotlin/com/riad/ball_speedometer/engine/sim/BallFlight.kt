package com.riad.ball_speedometer.engine.sim

import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Ball flight with quadratic drag dv/dt = −k·|v|·v − g·ẑ, ground bounces (vertical restitution,
 * horizontal retention) and rolling once the bounces die out. Sampled at a fine fixed step and
 * linearly interpolated.
 */
class BallFlight private constructor(
    private val step: Double,
    private val px: DoubleArray, private val py: DoubleArray, private val pz: DoubleArray,
    private val vx: DoubleArray, private val vy: DoubleArray, private val vz: DoubleArray,
    /** Times of ground contacts that reversed the vertical motion. */
    val bounceTimes: List<Double>,
) {
    val duration: Double get() = (px.size - 1) * step

    fun position(t: Double): V3 = interp(t) { i, f -> V3(lerp(px, i, f), lerp(py, i, f), lerp(pz, i, f)) }
    fun velocity(t: Double): V3 = interp(t) { i, f -> V3(lerp(vx, i, f), lerp(vy, i, f), lerp(vz, i, f)) }
    fun speed(t: Double): Double = velocity(t).norm()

    private inline fun <T> interp(t: Double, block: (Int, Double) -> T): T {
        val x = (t / step).coerceIn(0.0, (px.size - 1).toDouble())
        val i = min(x.toInt(), px.size - 2)
        return block(i, x - i)
    }

    private fun lerp(a: DoubleArray, i: Int, f: Double) = a[i] * (1 - f) + a[i + 1] * f

    data class Physics(
        val dragK: Double,
        val radiusM: Double,
        val restitution: Double = 0.5,
        val horizontalRetention: Double = 0.87,
        /** Below this vertical rebound speed the ball rolls. */
        val rollThreshold: Double = 0.5,
        /** Rolling-resistance deceleration, m/s². */
        val rollingDecel: Double = 0.5,
    )

    companion object {
        const val G = 9.81

        /**
         * Integrates (RK4) from [p0] with velocity [v0] until [maxTime] or until the ball leaves
         * x ∈ [xMin, xMax].
         */
        fun simulate(
            p0: V3, v0: V3, physics: Physics, maxTime: Double,
            xMin: Double = -6.0, xMax: Double = 28.0, step: Double = 1e-4,
        ): BallFlight {
            val cap = (maxTime / step).toInt() + 2
            val px = DoubleArray(cap); val py = DoubleArray(cap); val pz = DoubleArray(cap)
            val vx = DoubleArray(cap); val vy = DoubleArray(cap); val vz = DoubleArray(cap)
            val bounces = ArrayList<Double>()
            var x = p0.x; var y = p0.y; var z = p0.z
            var ux = v0.x; var uy = v0.y; var uz = v0.z
            var rolling = z <= physics.radiusM + 1e-9 && abs(uz) < physics.rollThreshold
            if (rolling) { z = physics.radiusM; uz = 0.0 }
            var n = 0
            fun store() {
                px[n] = x; py[n] = y; pz[n] = z; vx[n] = ux; vy[n] = uy; vz[n] = uz; n++
            }
            store()
            val k = physics.dragK
            while (n < cap) {
                if (rolling) {
                    // Horizontal only: air drag plus rolling resistance.
                    val (nx, ny, nux, nuy) = rk4Rolling(x, y, ux, uy, k, physics.rollingDecel, step)
                    x = nx; y = ny; ux = nux; uy = nuy
                } else {
                    val s = rk4(doubleArrayOf(x, y, z, ux, uy, uz), k, step)
                    x = s[0]; y = s[1]; z = s[2]; ux = s[3]; uy = s[4]; uz = s[5]
                    if (z < physics.radiusM && uz < 0.0) {
                        z = physics.radiusM + (physics.radiusM - z) * physics.restitution
                        uz = -uz * physics.restitution
                        ux *= physics.horizontalRetention
                        uy *= physics.horizontalRetention
                        bounces += n * step
                        if (uz < physics.rollThreshold) {
                            rolling = true
                            z = physics.radiusM
                            uz = 0.0
                        }
                    }
                }
                store()
                if (x < xMin || x > xMax) break
                if (rolling && sqrt(ux * ux + uy * uy) < 0.05) break
            }
            return BallFlight(step, px.copyOf(n), py.copyOf(n), pz.copyOf(n), vx.copyOf(n), vy.copyOf(n), vz.copyOf(n), bounces)
        }

        private fun deriv(s: DoubleArray, k: Double): DoubleArray {
            val sp = sqrt(s[3] * s[3] + s[4] * s[4] + s[5] * s[5])
            return doubleArrayOf(s[3], s[4], s[5], -k * sp * s[3], -k * sp * s[4], -k * sp * s[5] - G)
        }

        private fun rk4(s: DoubleArray, k: Double, h: Double): DoubleArray {
            val k1 = deriv(s, k)
            val k2 = deriv(DoubleArray(6) { s[it] + 0.5 * h * k1[it] }, k)
            val k3 = deriv(DoubleArray(6) { s[it] + 0.5 * h * k2[it] }, k)
            val k4 = deriv(DoubleArray(6) { s[it] + h * k3[it] }, k)
            return DoubleArray(6) { s[it] + h / 6.0 * (k1[it] + 2 * k2[it] + 2 * k3[it] + k4[it]) }
        }

        private data class Planar(val x: Double, val y: Double, val ux: Double, val uy: Double)

        private fun rk4Rolling(x: Double, y: Double, ux: Double, uy: Double, k: Double, roll: Double, h: Double): Planar {
            fun acc(ax: Double, ay: Double): Pair<Double, Double> {
                val sp = sqrt(ax * ax + ay * ay)
                if (sp < 1e-9) return 0.0 to 0.0
                return (-k * sp * ax - roll * ax / sp) to (-k * sp * ay - roll * ay / sp)
            }
            val a1 = acc(ux, uy)
            val a2 = acc(ux + 0.5 * h * a1.first, uy + 0.5 * h * a1.second)
            val a3 = acc(ux + 0.5 * h * a2.first, uy + 0.5 * h * a2.second)
            val a4 = acc(ux + h * a3.first, uy + h * a3.second)
            val nux = ux + h / 6 * (a1.first + 2 * a2.first + 2 * a3.first + a4.first)
            val nuy = uy + h / 6 * (a1.second + 2 * a2.second + 2 * a3.second + a4.second)
            val nx = x + h / 6 * (ux + 2 * (ux + 0.5 * h * a1.first) + 2 * (ux + 0.5 * h * a2.first) + (ux + h * a3.first))
            val ny = y + h / 6 * (uy + 2 * (uy + 0.5 * h * a1.second) + 2 * (uy + 0.5 * h * a2.second) + (uy + h * a3.second))
            return Planar(nx, ny, nux, nuy)
        }

        /**
         * Launch elevation (radians) for which a ball released at [p0] with [speed] heading
         * [headingSign]·X first lands at x = [landX]. Bisection on a coarse integration.
         */
        fun elevationToLand(p0: V3, speed: Double, headingSign: Int, landX: Double, physics: Physics): Double {
            var lo = Math.toRadians(-30.0)
            var hi = Math.toRadians(20.0)
            repeat(40) {
                val mid = 0.5 * (lo + hi)
                val x = firstLandingX(p0, speed, headingSign, mid, physics)
                if ((x - landX) * headingSign < 0) lo = mid else hi = mid
            }
            return 0.5 * (lo + hi)
        }

        private fun firstLandingX(p0: V3, speed: Double, headingSign: Int, elevation: Double, physics: Physics): Double {
            var s = doubleArrayOf(p0.x, p0.y, p0.z, headingSign * speed * cos(elevation), 0.0, speed * sin(elevation))
            val h = 5e-4
            var t = 0.0
            while (t < 5.0) {
                val next = rk4(s, physics.dragK, h)
                if (next[2] < physics.radiusM) {
                    val f = (s[2] - physics.radiusM) / (s[2] - next[2])
                    return s[0] + f * (next[0] - s[0])
                }
                s = next
                t += h
            }
            return s[0]
        }
    }
}
