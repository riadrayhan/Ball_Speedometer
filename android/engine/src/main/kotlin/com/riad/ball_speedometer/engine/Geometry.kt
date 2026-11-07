package com.riad.ball_speedometer.engine

import kotlin.math.abs
import kotlin.math.hypot

/** 2-D vector / point in buffer pixel coordinates (x right, y down). */
data class Vec2(val x: Double, val y: Double) {
    operator fun plus(o: Vec2) = Vec2(x + o.x, y + o.y)
    operator fun minus(o: Vec2) = Vec2(x - o.x, y - o.y)
    operator fun times(k: Double) = Vec2(x * k, y * k)
    operator fun div(k: Double) = Vec2(x / k, y / k)
    operator fun unaryMinus() = Vec2(-x, -y)
    infix fun dot(o: Vec2) = x * o.x + y * o.y
    /** z-component of the 3-D cross product (this × o). */
    infix fun cross(o: Vec2) = x * o.y - y * o.x
    fun norm() = hypot(x, y)
    fun normalized(): Vec2 {
        val n = norm()
        require(n > 0.0) { "cannot normalize a zero vector" }
        return Vec2(x / n, y / n)
    }

    companion object {
        val ZERO = Vec2(0.0, 0.0)
    }
}

data class RectD(val left: Double, val top: Double, val right: Double, val bottom: Double) {
    val width get() = right - left
    val height get() = bottom - top
    fun contains(x: Double, y: Double) = x >= left && x <= right && y >= top && y <= bottom
}

/** Normalizes any multiple of 90 to 0, 90, 180 or 270. */
fun normalizeRotation(rotationDegrees: Int): Int {
    val r = ((rotationDegrees % 360) + 360) % 360
    require(r % 90 == 0) { "rotation must be a multiple of 90, was $rotationDegrees" }
    return r
}

/**
 * Gravity direction in buffer coords assuming the phone is held level, from the clockwise
 * rotation that makes the buffer upright (ImageProxy.imageInfo.rotationDegrees).
 */
fun defaultDownVector(rotationDegrees: Int): Vec2 = when (normalizeRotation(rotationDegrees)) {
    0 -> Vec2(0.0, 1.0)
    90 -> Vec2(1.0, 0.0)
    180 -> Vec2(0.0, -1.0)
    else -> Vec2(-1.0, 0.0)
}

/**
 * Gravity direction in buffer coords from a TYPE_GRAVITY reading (device natural coordinates:
 * x right, y up; reads ≈ (0, +9.81) when held upright in portrait) and the camera's
 * SENSOR_ORIENTATION. Returns null when the phone points (almost) straight up or down, where
 * the in-image vertical is undefined — callers fall back to [defaultDownVector].
 */
fun downVectorInBuffer(gx: Double, gy: Double, sensorOrientation: Int): Vec2? {
    if (hypot(gx, gy) < 2.0) return null
    // Natural screen coords with Y pointing down.
    var d = Vec2(-gx, gy).normalized()
    // Buffer -> natural is a clockwise rotation by sensorOrientation, so natural -> buffer is
    // counter-clockwise. One 90° CCW step of a vector in y-down coords: (X, Y) -> (Y, -X).
    repeat(normalizeRotation(sensorOrientation) / 90) { d = Vec2(d.y, -d.x) }
    return d
}

/**
 * Buffer ↔ view-normalized mapping (see docs/ARCHITECTURE.md §3). Pure math so it is JVM-testable;
 * the app's FrameTransform wraps it.
 */
object ViewMapping {
    fun bufferToView(
        u: Double, v: Double,
        cropLeft: Double, cropTop: Double, cropWidth: Double, cropHeight: Double,
        rotationDegrees: Int,
    ): Vec2 {
        val cu = (u - cropLeft) / cropWidth
        val cv = (v - cropTop) / cropHeight
        return when (normalizeRotation(rotationDegrees)) {
            0 -> Vec2(cu, cv)
            90 -> Vec2(1.0 - cv, cu)
            180 -> Vec2(1.0 - cu, 1.0 - cv)
            else -> Vec2(cv, 1.0 - cu)
        }
    }

    fun viewToBuffer(
        nx: Double, ny: Double,
        cropLeft: Double, cropTop: Double, cropWidth: Double, cropHeight: Double,
        rotationDegrees: Int,
    ): Vec2 {
        val (cu, cv) = when (normalizeRotation(rotationDegrees)) {
            0 -> nx to ny
            90 -> ny to (1.0 - nx)
            180 -> (1.0 - nx) to (1.0 - ny)
            else -> (1.0 - ny) to nx
        }
        return Vec2(cropLeft + cu * cropWidth, cropTop + cv * cropHeight)
    }

    /** Upright width / height of the crop. */
    fun viewAspect(cropWidth: Double, cropHeight: Double, rotationDegrees: Int): Double =
        if (normalizeRotation(rotationDegrees) % 180 == 0) cropWidth / cropHeight else cropHeight / cropWidth
}

internal fun approxEquals(a: Double, b: Double, eps: Double = 1e-9) = abs(a - b) <= eps
