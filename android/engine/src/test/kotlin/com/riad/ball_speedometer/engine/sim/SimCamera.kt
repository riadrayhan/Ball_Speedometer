package com.riad.ball_speedometer.engine.sim

import com.riad.ball_speedometer.engine.Vec2
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tan

/** World vector: X along the ball's path (s), Y sideways, Z up. */
data class V3(val x: Double, val y: Double, val z: Double) {
    operator fun plus(o: V3) = V3(x + o.x, y + o.y, z + o.z)
    operator fun minus(o: V3) = V3(x - o.x, y - o.y, z - o.z)
    operator fun times(k: Double) = V3(x * k, y * k, z * k)
    infix fun dot(o: V3) = x * o.x + y * o.y + z * o.z
    infix fun cross(o: V3) = V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x)
    fun norm() = sqrt(this dot this)

    companion object {
        val Z = V3(0.0, 0.0, 1.0)
    }
}

/**
 * Ideal pinhole camera (square pixels, principal point at the image centre, no distortion).
 * The "upright" image is what the user sees (landscape here); the buffer is the sensor readout,
 * equal to the upright image for rotation 0 and its transpose-like layout for rotation 90
 * (docs/ARCHITECTURE.md §3: view = (1 − cv, cu)).
 */
class SimCamera private constructor(
    val widthUp: Int,
    val heightUp: Int,
    val focalPx: Double,
    val position: V3,
    private val forward: V3,
    private val right: V3,
    private val downAxis: V3,
    val bufferRotation: Int,
) {
    private val cx = widthUp / 2.0
    private val cy = heightUp / 2.0

    val bufferWidth: Int = if (bufferRotation == 0) widthUp else heightUp
    val bufferHeight: Int = if (bufferRotation == 0) heightUp else widthUp

    /** Gravity direction in buffer coords at the principal point (what TYPE_GRAVITY provides). */
    val downBuffer: Vec2 = run {
        val g = V3(0.0, 0.0, -1.0)
        val up = Vec2(g dot right, g dot downAxis)
        val n = up.normalized()
        uprightVectorToBuffer(n)
    }

    fun depth(p: V3): Double = (p - position) dot forward

    fun projectUpright(p: V3): Vec2? {
        val d = p - position
        val z = d dot forward
        if (z < 0.5) return null
        return Vec2(cx + focalPx * (d dot right) / z, cy + focalPx * (d dot downAxis) / z)
    }

    fun project(p: V3): Vec2? = projectUpright(p)?.let { uprightToBuffer(it) }

    fun uprightToBuffer(p: Vec2): Vec2 = if (bufferRotation == 0) p else Vec2(p.y, widthUp - p.x)

    fun uprightVectorToBuffer(d: Vec2): Vec2 = if (bufferRotation == 0) d else Vec2(d.y, -d.x)

    fun inBuffer(b: Vec2, marginPx: Double = 0.0): Boolean =
        b.x >= marginPx && b.x <= bufferWidth - marginPx && b.y >= marginPx && b.y <= bufferHeight - marginPx

    /** Diameter in pixels of a sphere of [diameterM] at world point [p]. */
    fun sizePx(p: V3, diameterM: Double): Double = focalPx * diameterM / depth(p)

    companion object {
        /**
         * Camera at [heightM] whose horizontal optical axis passes [distanceM] in front of the
         * ground point [aim], rotated by [yawDeg] about the vertical, tilted by [pitchDeg]
         * (positive = up) and rolled by [rollDeg]. [side] = +1 places it on the −Y side so that
         * +X runs left-to-right in the image; −1 mirrors that.
         */
        fun create(
            widthUp: Int,
            heightUp: Int,
            hfovDeg: Double,
            aim: V3,
            distanceM: Double,
            heightM: Double,
            yawDeg: Double,
            pitchDeg: Double,
            rollDeg: Double,
            side: Int,
            bufferRotation: Int,
        ): SimCamera {
            require(bufferRotation == 0 || bufferRotation == 90)
            val yaw = Math.toRadians(yawDeg)
            val pitch = Math.toRadians(pitchDeg)
            val roll = Math.toRadians(rollDeg)
            val fh = V3(-side * sin(yaw), side * cos(yaw), 0.0)
            val position = V3(aim.x, aim.y, 0.0) - fh * distanceM + V3(0.0, 0.0, heightM)
            val forward = fh * cos(pitch) + V3.Z * sin(pitch)
            val down0 = V3.Z * (-cos(pitch)) + fh * sin(pitch)
            val right0 = down0 cross forward
            val right = right0 * cos(roll) + down0 * sin(roll)
            val down = right0 * (-sin(roll)) + down0 * cos(roll)
            val f = widthUp / 2.0 / tan(Math.toRadians(hfovDeg) / 2.0)
            return SimCamera(widthUp, heightUp, f, position, forward, right, down, bufferRotation)
        }
    }
}
