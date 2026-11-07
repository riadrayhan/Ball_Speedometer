package com.riad.ball_speedometer.vision

import com.riad.ball_speedometer.engine.Vec2
import com.riad.ball_speedometer.engine.ViewMapping
import com.riad.ball_speedometer.engine.defaultDownVector
import com.riad.ball_speedometer.engine.normalizeRotation

/**
 * Buffer ↔ view-normalized mapping for one stream (docs/ARCHITECTURE.md §3).
 * [cropLeft]..[cropHeight] is the part of the buffer the user sees (ImageProxy.cropRect, or the
 * full frame for video); [rotationDegrees] is the clockwise rotation that makes it upright.
 */
data class FrameTransform(
    val bufferWidth: Int,
    val bufferHeight: Int,
    val cropLeft: Int,
    val cropTop: Int,
    val cropWidth: Int,
    val cropHeight: Int,
    val rotationDegrees: Int,
) {
    init {
        require(cropWidth > 0 && cropHeight > 0) { "empty crop" }
        normalizeRotation(rotationDegrees)
    }

    fun bufferToView(u: Double, v: Double): DoubleArray {
        val p = ViewMapping.bufferToView(
            u, v, cropLeft.toDouble(), cropTop.toDouble(), cropWidth.toDouble(), cropHeight.toDouble(), rotationDegrees,
        )
        return doubleArrayOf(p.x, p.y)
    }

    fun viewToBuffer(nx: Double, ny: Double): DoubleArray {
        val p = ViewMapping.viewToBuffer(
            nx, ny, cropLeft.toDouble(), cropTop.toDouble(), cropWidth.toDouble(), cropHeight.toDouble(), rotationDegrees,
        )
        return doubleArrayOf(p.x, p.y)
    }

    fun bufferToView(p: Vec2): DoubleArray = bufferToView(p.x, p.y)

    /** Upright width / height of what the user sees. */
    val viewAspect: Double
        get() = ViewMapping.viewAspect(cropWidth.toDouble(), cropHeight.toDouble(), rotationDegrees)

    /** Gravity direction in buffer coords assuming a level phone. */
    val defaultDown: Vec2 get() = defaultDownVector(rotationDegrees)

    companion object {
        fun fullFrame(width: Int, height: Int, rotationDegrees: Int) =
            FrameTransform(width, height, 0, 0, width, height, rotationDegrees)
    }
}
