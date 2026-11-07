package com.riad.ball_speedometer.camera

import com.riad.ball_speedometer.engine.Vec2
import com.riad.ball_speedometer.engine.defaultDownVector
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.roundToLong
import kotlin.math.sqrt

/** Pure camera / sensor geometry used by the live pipeline (JVM-tested). */
object SensorMath {
    /**
     * Fraction of the active array's rows that a stream of [bufferWidth]×[bufferHeight] covers.
     * HALs crop a stream to its aspect ratio from the full active array: a stream wider than the
     * array (16:9 from a 4:3 sensor) loses rows, a narrower one loses columns and keeps every row.
     * A buffer reported in the other orientation than the array is compared after transposing it,
     * so landscape and portrait-shaped arrays are handled the same way. Returns 1 when unknown.
     */
    fun rowCoverage(activeWidth: Int, activeHeight: Int, bufferWidth: Int, bufferHeight: Int): Double {
        if (activeWidth <= 0 || activeHeight <= 0 || bufferWidth <= 0 || bufferHeight <= 0) return 1.0
        val sameOrientation = (activeWidth >= activeHeight) == (bufferWidth >= bufferHeight)
        val bw = if (sameOrientation) bufferWidth else bufferHeight
        val bh = if (sameOrientation) bufferHeight else bufferWidth
        val activeAspect = activeWidth.toDouble() / activeHeight
        val bufferAspect = bw.toDouble() / bh
        return minOf(1.0, activeAspect / bufferAspect)
    }

    /**
     * SENSOR_ROLLING_SHUTTER_SKEW spans the whole active array; the stream's rows see only
     * [rowCoverage] of it: `skewEffective = skew · min(1, (activeW/activeH) / (bufW/bufH))`.
     */
    fun effectiveRollingShutterSkewNs(
        skewNs: Long,
        activeWidth: Int,
        activeHeight: Int,
        bufferWidth: Int,
        bufferHeight: Int,
    ): Long {
        if (skewNs <= 0L) return 0L
        return (skewNs * rowCoverage(activeWidth, activeHeight, bufferWidth, bufferHeight)).roundToLong()
    }

    /**
     * Signed angle in degrees from the level-phone "down" ([defaultDownVector] of
     * [rotationDegrees]) to the measured [down], both in buffer coords (y down). Positive means
     * the measured vertical is rotated clockwise on screen; the buffer→view mapping is a pure
     * rotation for the back camera, so the sign is the same in the displayed image.
     */
    fun rollDegrees(down: Vec2, rotationDegrees: Int): Double {
        val level = defaultDownVector(rotationDegrees)
        val angle = atan2(level cross down, level dot down)
        return Math.toDegrees(angle)
    }

    /**
     * Camera tilt from a gravity reading in device natural coords (TYPE_GRAVITY reports +g on the
     * axis pointing up). The back camera looks along −z, so it points up when +z points down:
     * pitch = −asin(gz / |g|), positive = camera pointing above the horizon. Null without gravity.
     */
    fun pitchDegrees(gx: Double, gy: Double, gz: Double): Double? {
        val norm = sqrt(gx * gx + gy * gy + gz * gz)
        if (!norm.isFinite() || norm < MIN_GRAVITY_NORM) return null
        return Math.toDegrees(-asin((gz / norm).coerceIn(-1.0, 1.0)))
    }

    /** One step of the first-order low-pass that isolates gravity from raw accelerometer data. */
    fun lowPass(previous: DoubleArray?, x: Double, y: Double, z: Double, alpha: Double): DoubleArray {
        if (previous == null) return doubleArrayOf(x, y, z)
        return doubleArrayOf(
            alpha * previous[0] + (1 - alpha) * x,
            alpha * previous[1] + (1 - alpha) * y,
            alpha * previous[2] + (1 - alpha) * z,
        )
    }

    /** Below this |g| (m/s²) a reading is free fall / garbage, not an orientation. */
    const val MIN_GRAVITY_NORM = 1.0
}
