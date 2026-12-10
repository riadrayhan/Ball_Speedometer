package com.riad.ball_speedometer.vision

import android.graphics.Rect
import com.riad.ball_speedometer.engine.Detection
import org.opencv.core.Core
import org.opencv.core.CvType
import org.opencv.core.Mat
import org.opencv.core.Size
import org.opencv.imgproc.Imgproc
import java.nio.Buffer
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.IntBuffer
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * OpenCV three-frame-difference blob detector on the luma plane (docs/ARCHITECTURE.md §5).
 * Single-threaded: call only from the analysis thread.
 *
 * Per frame: the ROI of the luma plane is copied into an owned Mat; with the two previous ROI
 * frames, `d1 = |I_t − g1·I_{t−1}|` and `d2 = |I_t − g2·I_{t−2}|`, where each gain g scales the
 * older frame to the current mean brightness (removes mains flicker / small exposure steps).
 * A pixel moves when both d1 and d2 exceed the adaptive threshold, i.e. when min(d1, d2) does;
 * that minimum is also the weight image for the sub-pixel centroids. Blobs come from one 3×3
 * dilation + 8-connected components and are filtered by area and elongation.
 */
class MotionDetector {
    data class Config(
        val sensitivity: Double,
        val minAreaPx: Double,
        val maxAreaPx: Double,
        val maxCandidates: Int = 16,
        /**
         * Longest blob shape accepted (sqrt of the major/minor moment ratio ≈ length / width). Null =
         * the sensitivity-based default, fine for a short shutter. With a long (low-light) shutter a
         * fast ball is a streak many diameters long, so the caller passes a limit from the blur length.
         */
        val maxElongation: Double? = null,
        /**
         * Gaussian pre-smoothing kernel (0 = off, else odd >= 3) applied to every frame before
         * differencing: a filter about the ball's size averages sensor noise away (≈ 2–3× lower σ at
         * high ISO) while barely lowering the contrast of a ball a few pixels wide.
         */
        val smoothingKernel: Int = 0,
    )

    data class Result(
        val detections: List<Detection>,
        val meanBrightness: Double,
        val changedFraction: Double,
        val globalMotion: Boolean,
        val processingMs: Double,
        /** Difference threshold used for this frame (0 while the history fills). */
        val threshold: Double = 0.0,
    )

    private var config = Config(sensitivity = 0.5, minAreaPx = 2.0, maxAreaPx = 4000.0)
    private var requestedRoi: Rect? = null

    private var workspace: Workspace? = null
    private var frameWidth = -1
    private var frameHeight = -1
    private var roiX = 0
    private var roiY = 0

    /** Ring slot that receives the next frame; the two before it hold I_{t−1} and I_{t−2}. */
    private var head = 0
    /** Number of valid previous frames in the ring (0..2). */
    private var history = 0

    private var statsScratch = IntArray(0)
    private var rowScratch = ByteArray(0)
    private val candidates = ArrayList<Candidate>()

    fun configure(config: Config) {
        require(config.maxCandidates >= 0) { "maxCandidates must be >= 0" }
        require(config.smoothingKernel == 0 || (config.smoothingKernel >= 3 && config.smoothingKernel % 2 == 1)) {
            "smoothingKernel must be 0 or an odd number >= 3"
        }
        // Frames in the history must all be filtered the same way, or the difference lights up everywhere.
        if (config.smoothingKernel != this.config.smoothingKernel) history = 0
        this.config = config.copy(sensitivity = config.sensitivity.coerceIn(0.0, 1.0))
    }

    /** Buffer coords; null = whole buffer. Changing it resets the frame history. */
    fun setRoi(roi: Rect?) {
        val copy = roi?.let { Rect(it) }
        if (copy != requestedRoi) {
            requestedRoi = copy
            history = 0
        }
    }

    /** [y] is the luma plane (pixelStride 1). Must not retain [y] after returning. */
    fun process(y: ByteBuffer, rowStride: Int, width: Int, height: Int): Result {
        val start = System.nanoTime()
        require(width > 0 && height > 0) { "empty frame ${width}x$height" }
        require(rowStride >= width) { "rowStride $rowStride < width $width" }
        val required = rowStride.toLong() * (height - 1) + width
        require(y.capacity() >= required) { "luma buffer holds ${y.capacity()} bytes, frame needs $required" }
        check(OpenCvRuntime.ensureLoaded()) { "OpenCV is not available" }

        val ws = prepareWorkspace(width, height)
            ?: return Result(emptyList(), LumaStats.subsampledMean(y, rowStride, width, height), 0.0, false, elapsedMs(start))

        val slot = head
        val current = ws.frames[slot]
        copyRoi(y, rowStride, width, height, ws, current)
        val k = config.smoothingKernel
        if (k >= 3) Imgproc.GaussianBlur(current, current, Size(k.toDouble(), k.toDouble()), 0.0)
        val mean = Core.mean(current).`val`[0]
        ws.means[slot] = mean
        head = (slot + 1) % RING
        if (history < 2) {
            history++
            return Result(emptyList(), mean, 0.0, false, elapsedMs(start))
        }

        val prev1 = (slot + RING - 1) % RING
        val prev2 = (slot + RING - 2) % RING
        compensatedAbsDiff(current, mean, ws.frames[prev1], ws.means[prev1], ws.d1, ws.diff16)
        compensatedAbsDiff(current, mean, ws.frames[prev2], ws.means[prev2], ws.d2, ws.diff16)
        val threshold = adaptiveThreshold(Core.mean(ws.d1).`val`[0], config.sensitivity)

        // (d1 > T) AND (d2 > T)  ==  min(d1, d2) > T.
        Core.min(ws.d1, ws.d2, ws.minDiff)
        Imgproc.threshold(ws.minDiff, ws.mask, threshold, 255.0, Imgproc.THRESH_BINARY)
        val changedFraction = Core.countNonZero(ws.mask).toDouble() / (ws.width.toDouble() * ws.height)
        if (changedFraction > GLOBAL_MOTION_FRACTION) {
            return Result(emptyList(), mean, changedFraction, true, elapsedMs(start), threshold)
        }

        Imgproc.dilate(ws.mask, ws.dilated, ws.kernel)
        val count = Imgproc.connectedComponentsWithStats(ws.dilated, ws.labels, ws.stats, ws.centroids, 8, CvType.CV_32S)
        check(ws.minDiff.dataAddr() == ws.minDiffAddress && ws.labels.dataAddr() == ws.labelsAddress) {
            "OpenCV reallocated a buffer-backed Mat"
        }
        val detections = extractBlobs(ws, count, threshold)
        return Result(detections, mean, changedFraction, false, elapsedMs(start), threshold)
    }

    fun reset() {
        history = 0
        head = 0
    }

    fun release() {
        workspace?.release()
        workspace = null
        frameWidth = -1
        frameHeight = -1
        reset()
    }

    // ---------------------------------------------------------------------------------------------

    /** Clips the requested ROI to the frame and (re)allocates buffers when the geometry changes. */
    private fun prepareWorkspace(width: Int, height: Int): Workspace? {
        val roi = requestedRoi
        val left = (roi?.left ?: 0).coerceIn(0, width)
        val top = (roi?.top ?: 0).coerceIn(0, height)
        val right = (roi?.right ?: width).coerceIn(left, width)
        val bottom = (roi?.bottom ?: height).coerceIn(top, height)
        val w = right - left
        val h = bottom - top
        if (w < MIN_ROI_SIDE || h < MIN_ROI_SIDE) {
            release()
            return null
        }
        var ws = workspace
        if (ws == null || ws.width != w || ws.height != h) {
            ws?.release()
            ws = Workspace(w, h)
            workspace = ws
            reset()
        }
        if (frameWidth != width || frameHeight != height || roiX != left || roiY != top) {
            frameWidth = width
            frameHeight = height
            roiX = left
            roiY = top
            reset()
        }
        return ws
    }

    private fun copyRoi(y: ByteBuffer, rowStride: Int, width: Int, height: Int, ws: Workspace, dst: Mat) {
        if (y.isDirect) {
            // Zero-copy header over the plane; OpenCV uses the buffer's base address (position ignored).
            val frame = Mat(height, width, CvType.CV_8UC1, y, rowStride.toLong())
            try {
                if (roiX == 0 && roiY == 0 && ws.width == width && ws.height == height) {
                    frame.copyTo(dst)
                } else {
                    val sub = frame.submat(roiY, roiY + ws.height, roiX, roiX + ws.width)
                    try {
                        sub.copyTo(dst)
                    } finally {
                        sub.release()
                    }
                }
            } finally {
                frame.release()
            }
        } else {
            // Heap buffers never come from the camera or codec; copy row by row.
            if (rowScratch.size < ws.width) rowScratch = ByteArray(ws.width)
            val src = y.duplicate()
            for (r in 0 until ws.height) {
                (src as Buffer).position((roiY + r) * rowStride + roiX)
                src.get(rowScratch, 0, ws.width)
                dst.put(r, 0, rowScratch, 0, ws.width)
            }
        }
    }

    private fun compensatedAbsDiff(current: Mat, currentMean: Double, older: Mat, olderMean: Double, out: Mat, scratch: Mat) {
        val gain = if (olderMean > 1.0) (currentMean / olderMean).coerceIn(MIN_GAIN, MAX_GAIN) else 1.0
        Core.addWeighted(current, 1.0, older, -gain, 0.0, scratch, CvType.CV_16S)
        Core.convertScaleAbs(scratch, out)
    }

    private fun extractBlobs(ws: Workspace, count: Int, threshold: Double): List<Detection> {
        if (count <= 1 || config.maxCandidates == 0) return emptyList()
        val values = count * Imgproc.CC_STAT_MAX
        if (statsScratch.size < values) statsScratch = IntArray(values)
        ws.stats.get(0, 0, statsScratch)

        val minArea = config.minAreaPx
        val maxArea = config.maxAreaPx
        // A raw blob of n pixels dilates (3×3) to at least n + 2√n + 4 pixels and at most 9n, so
        // components outside these bounds can be rejected without visiting their pixels.
        val dilatedMin = minArea + 2.0 * sqrt(max(minArea, 0.0)) + 4.0
        val dilatedMax = 9.0 * maxArea
        val thresholdLevel = floor(threshold).toInt()
        val weightFloor = WEIGHT_FLOOR_FRACTION * threshold
        val maxElongation = config.maxElongation ?: defaultMaxElongation(config.sensitivity)

        candidates.clear()
        for (label in 1 until count) {
            val o = label * Imgproc.CC_STAT_MAX
            val area = statsScratch[o + Imgproc.CC_STAT_AREA].toDouble()
            if (area < dilatedMin || area > dilatedMax) continue
            val candidate = measureBlob(
                ws, label,
                statsScratch[o + Imgproc.CC_STAT_LEFT], statsScratch[o + Imgproc.CC_STAT_TOP],
                statsScratch[o + Imgproc.CC_STAT_WIDTH], statsScratch[o + Imgproc.CC_STAT_HEIGHT],
                thresholdLevel, weightFloor,
            ) ?: continue
            if (candidate.area < minArea || candidate.area > maxArea) continue
            if (candidate.elongation > maxElongation) continue
            candidates.add(candidate)
        }
        if (candidates.isEmpty()) return emptyList()
        candidates.sortByDescending { it.contrast * it.area }
        val keep = min(candidates.size, config.maxCandidates)
        return List(keep) { i ->
            val c = candidates[i]
            Detection(
                u = roiX + c.cx, v = roiY + c.cy,
                areaPx = c.area, widthPx = c.width, heightPx = c.height, contrast = c.contrast,
            )
        }
    }

    /**
     * Intensity-weighted moments of one component over its bounding box, weighted by
     * min(d1, d2) minus a small floor (so the dilation ring of near-noise pixels does not pull
     * the centroid toward the box centre). Coordinates use pixel centres at i + 0.5.
     */
    private fun measureBlob(
        ws: Workspace, label: Int, bx: Int, by: Int, bw: Int, bh: Int, thresholdLevel: Int, weightFloor: Double,
    ): Candidate? {
        val labels = ws.labelInts
        val diff = ws.minDiffBuffer
        val stride = ws.width
        var raw = 0
        var rawSum = 0L
        var minX = Int.MAX_VALUE
        var maxX = Int.MIN_VALUE
        var minY = Int.MAX_VALUE
        var maxY = Int.MIN_VALUE
        var m00 = 0.0
        var m10 = 0.0
        var m01 = 0.0
        var m20 = 0.0
        var m02 = 0.0
        var m11 = 0.0
        for (r in by until by + bh) {
            val rowBase = r * stride
            val yy = (r - by).toDouble()
            for (c in bx until bx + bw) {
                val index = rowBase + c
                if (labels.get(index) != label) continue
                val value = diff.get(index).toInt() and 0xFF
                if (value > thresholdLevel) {
                    raw++
                    rawSum += value
                    if (c < minX) minX = c
                    if (c > maxX) maxX = c
                    if (r < minY) minY = r
                    if (r > maxY) maxY = r
                }
                val w = value - weightFloor
                if (w > 0.0) {
                    val xx = (c - bx).toDouble()
                    m00 += w
                    m10 += w * xx
                    m01 += w * yy
                    m20 += w * xx * xx
                    m02 += w * yy * yy
                    m11 += w * xx * yy
                }
            }
        }
        if (raw == 0 || m00 <= 0.0) return null
        val cx = m10 / m00
        val cy = m01 / m00
        val mu20 = max(m20 / m00 - cx * cx, 0.0)
        val mu02 = max(m02 / m00 - cy * cy, 0.0)
        val mu11 = m11 / m00 - cx * cy
        val half = (mu20 + mu02) / 2.0
        val spread = sqrt(((mu20 - mu02) / 2.0) * ((mu20 - mu02) / 2.0) + mu11 * mu11)
        // 1/12 is the variance of a one-pixel-wide line: the smallest meaningful minor axis.
        val minor = max(half - spread, 1.0 / 12.0)
        val major = max(half + spread, minor)
        return Candidate(
            cx = bx + cx + 0.5,
            cy = by + cy + 0.5,
            area = raw.toDouble(),
            width = (maxX - minX + 1).toDouble(),
            height = (maxY - minY + 1).toDouble(),
            contrast = rawSum.toDouble() / raw,
            elongation = sqrt(major / minor),
        )
    }

    private class Candidate(
        val cx: Double, val cy: Double, val area: Double, val width: Double, val height: Double,
        val contrast: Double, val elongation: Double,
    )

    /** All per-ROI buffers. The min-diff and label images are backed by direct buffers so Kotlin can read pixels without JNI copies. */
    private class Workspace(val width: Int, val height: Int) {
        val frames = Array(RING) { Mat(height, width, CvType.CV_8UC1) }
        val means = DoubleArray(RING)
        val diff16 = Mat(height, width, CvType.CV_16SC1)
        val d1 = Mat(height, width, CvType.CV_8UC1)
        val d2 = Mat(height, width, CvType.CV_8UC1)
        val minDiffBuffer: ByteBuffer = ByteBuffer.allocateDirect(width * height)
        val minDiff = Mat(height, width, CvType.CV_8UC1, minDiffBuffer)
        val mask = Mat(height, width, CvType.CV_8UC1)
        val dilated = Mat(height, width, CvType.CV_8UC1)
        private val labelBuffer: ByteBuffer = ByteBuffer.allocateDirect(width * height * 4).order(ByteOrder.nativeOrder())
        val labelInts: IntBuffer = labelBuffer.asIntBuffer()
        val labels = Mat(height, width, CvType.CV_32SC1, labelBuffer)
        val stats = Mat()
        val centroids = Mat()
        val kernel: Mat = Imgproc.getStructuringElement(Imgproc.MORPH_RECT, Size(3.0, 3.0))
        val minDiffAddress = minDiff.dataAddr()
        val labelsAddress = labels.dataAddr()

        fun release() {
            frames.forEach { it.release() }
            diff16.release()
            d1.release()
            d2.release()
            minDiff.release()
            mask.release()
            dilated.release()
            labels.release()
            stats.release()
            centroids.release()
            kernel.release()
        }
    }

    internal companion object {
        private const val RING = 3
        private const val MIN_ROI_SIDE = 8
        const val GLOBAL_MOTION_FRACTION = 0.08
        private const val MIN_GAIN = 0.67
        private const val MAX_GAIN = 1.5
        private const val WEIGHT_FLOOR_FRACTION = 0.25
        private const val MAX_ELONGATION_BASE = 8.0
        private const val MAX_ELONGATION_SPAN = 4.0

        /** Shape limit for a short shutter: 8 at sensitivity 0, 10 at 0.5, 12 at 1. */
        fun defaultMaxElongation(sensitivity: Double): Double =
            MAX_ELONGATION_BASE + MAX_ELONGATION_SPAN * sensitivity.coerceIn(0.0, 1.0)

        /**
         * Shape limit for a ball of [ballPx] diameter smeared over [blurPx] by the shutter: a streak
         * is about (blur + d) / d long per width; 30 % slack for noise, never below the default.
         */
        fun streakMaxElongation(ballPx: Double, blurPx: Double, sensitivity: Double): Double {
            val default = defaultMaxElongation(sensitivity)
            if (!(ballPx > 0.0) || !(blurPx > 0.0)) return default
            return max(default, 1.3 * (blurPx + ballPx) / ballPx)
        }

        /**
         * Noise-relative threshold: for sensor noise mean|d| ≈ 0.8·σ_d, so `4.4·mean(d1)` ≈ 3.5·σ_d,
         * clamped to [7, 60] (the floor keeps compression ripple in a very clean image out), then
         * scaled by sensitivity: 0.5 → ×1, 1 → ×0.6, 0 → ×1.4. A fixed offset (the original
         * `10 + 3·mean`, floor 12) made a dim-light ball with 8–12 levels of contrast undetectable.
         */
        fun adaptiveThreshold(meanDiff: Double, sensitivity: Double): Double {
            val base = (4.4 * meanDiff).coerceIn(7.0, 60.0)
            return base * (1.4 - 0.8 * sensitivity.coerceIn(0.0, 1.0))
        }

        private fun elapsedMs(startNs: Long) = (System.nanoTime() - startNs) / 1e6
    }
}
