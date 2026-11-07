package com.riad.ball_speedometer.camera

import com.riad.ball_speedometer.vision.FrameTransform

/** Pure helpers that turn ImageProxy geometry into a [FrameTransform] (JVM-tested). */
object FrameGeometry {
    /**
     * Transform for a [width]×[height] analysis buffer whose visible part is the crop rect
     * [cropLeft, cropTop, cropRight, cropBottom) (ImageProxy.cropRect, matched to the PreviewView by
     * the ViewPort). The crop is clipped to the buffer; an empty crop falls back to the full frame.
     */
    fun transform(
        width: Int,
        height: Int,
        cropLeft: Int,
        cropTop: Int,
        cropRight: Int,
        cropBottom: Int,
        rotationDegrees: Int,
    ): FrameTransform {
        require(width > 0 && height > 0) { "empty buffer ${width}x$height" }
        val left = cropLeft.coerceIn(0, width)
        val top = cropTop.coerceIn(0, height)
        val right = cropRight.coerceIn(0, width)
        val bottom = cropBottom.coerceIn(0, height)
        return if (right > left && bottom > top) {
            FrameTransform(width, height, left, top, right - left, bottom - top, rotationDegrees)
        } else {
            FrameTransform.fullFrame(width, height, rotationDegrees)
        }
    }

    /** "1280x720". */
    fun sizeLabel(width: Int, height: Int): String = "${width}x$height"
}
