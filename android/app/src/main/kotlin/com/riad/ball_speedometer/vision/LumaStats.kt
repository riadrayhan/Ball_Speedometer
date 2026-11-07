package com.riad.ball_speedometer.vision

import java.nio.ByteBuffer

/** Cheap luma statistics that need no OpenCV (used while detection is idle). */
internal object LumaStats {
    /**
     * Mean of a sparse grid of luma samples (every [step]-th pixel of every [step]-th row).
     * [y] data starts at index 0 (its position is ignored, like OpenCV's buffer wrap); samples
     * beyond the buffer's limit are skipped.
     */
    fun subsampledMean(y: ByteBuffer, rowStride: Int, width: Int, height: Int, step: Int = 8): Double {
        if (width <= 0 || height <= 0 || rowStride <= 0) return 0.0
        val limit = y.limit()
        var sum = 0L
        var count = 0
        var row = step / 2
        while (row < height) {
            val base = row * rowStride
            var col = step / 2
            while (col < width) {
                val index = base + col
                if (index >= limit) break
                sum += y.get(index).toInt() and 0xFF
                count++
                col += step
            }
            row += step
        }
        return if (count == 0) 0.0 else sum.toDouble() / count
    }
}
