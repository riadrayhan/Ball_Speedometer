package com.riad.ball_speedometer.vision

import android.graphics.Rect
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.riad.ball_speedometer.engine.Detection
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.opencv.android.OpenCVLoader
import java.nio.ByteBuffer
import java.util.Random
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * MotionDetector on synthetic luma frames built in-test (real OpenCV): a moving anti-aliased disc
 * on sensor noise must be found with sub-pixel accuracy; static noise, brightness flicker and an
 * exposure step must produce nothing; camera shake must be flagged as global motion.
 * Expected values were cross-checked with tools/synth/detector_proto.py (same algorithm).
 */
@RunWith(AndroidJUnit4::class)
class MotionDetectorTest {
    private lateinit var detector: MotionDetector

    @Before
    fun setUp() {
        assertTrue("OpenCV native library must load", OpenCVLoader.initLocal())
        detector = MotionDetector()
        detector.configure(MotionDetector.Config(sensitivity = 0.5, minAreaPx = 2.0, maxAreaPx = 200.0))
    }

    @After
    fun tearDown() {
        detector.release()
    }

    @Test
    fun movingDiscCentroidIsSubPixelAccurate() {
        val scene = Scene(seed = 1)
        val background = scene.flat(110.0)
        val errors = ArrayList<Double>()
        for (k in 0 until 14) {
            val cx = 30.3 + 9.37 * k
            val cy = 60.6 + 4.21 * k
            val result = scene.process(detector, scene.frame(background, listOf(Disc(cx, cy, 3.0, 60.0))))
            if (k < 2) {
                assertTrue("no detections before the three-frame history is full", result.detections.isEmpty())
                continue
            }
            assertFalse(result.globalMotion)
            errors += nearestError(result.detections, cx, cy)
        }
        assertTrue("centroid errors $errors", errors.max() < 0.5)
    }

    @Test
    fun darkDiscOnTexturedBackgroundIsSubPixelAccurate() {
        val scene = Scene(seed = 2)
        val background = scene.textured()
        val errors = ArrayList<Double>()
        for (k in 0 until 14) {
            val cx = 30.3 + 9.37 * k
            val cy = 60.6 + 4.21 * k
            val result = scene.process(detector, scene.frame(background, listOf(Disc(cx, cy, 3.0, -60.0))))
            if (k >= 2) errors += nearestError(result.detections, cx, cy)
        }
        assertTrue("centroid errors $errors", errors.max() < 0.5)
    }

    @Test
    fun staticNoiseProducesNoDetections() {
        val scene = Scene(seed = 3)
        val background = scene.textured()
        var detections = 0
        repeat(40) {
            val result = scene.process(detector, scene.frame(background, noiseSigma = 3.0))
            assertFalse(result.globalMotion)
            detections += result.detections.size
        }
        assertEquals(0, detections)
    }

    @Test
    fun brightnessFlickerAndExposureStepAreCompensated() {
        val scene = Scene(seed = 4)
        val background = scene.textured()
        var detections = 0
        for (k in 0 until 30) {
            // ±6 % mains-like flicker for 20 frames, then a +30 % exposure step.
            val gain = if (k < 20) (if (k % 2 == 0) 0.94 else 1.06) else 1.3
            val result = scene.process(detector, scene.frame(background, gain = gain))
            assertFalse("frame $k flagged as global motion (changed ${result.changedFraction})", result.globalMotion)
            detections += result.detections.size
        }
        assertEquals(0, detections)
    }

    @Test
    fun cameraShakeIsReportedAsGlobalMotion() {
        val scene = Scene(seed = 5)
        val background = scene.blocks(6)
        for (k in 0 until 6) {
            val result = scene.process(detector, scene.frame(background, shiftX = 3 * k))
            if (k < 2) continue
            assertTrue("frame $k changed ${result.changedFraction}", result.globalMotion)
            assertTrue(result.changedFraction > 0.08)
            assertTrue(result.detections.isEmpty())
        }
    }

    @Test
    fun roiLimitsTheSearchAndKeepsBufferCoordinates() {
        val scene = Scene(seed = 6)
        val background = scene.flat(110.0)
        detector.setRoi(Rect(100, 50, 300, 200))
        for (k in 0 until 8) {
            val cx = 120.0 + 9.0 * k
            val inside = Disc(cx, 120.4, 3.0, 60.0)
            val outside = Disc(cx, 20.0, 3.0, 60.0)
            val result = scene.process(detector, scene.frame(background, listOf(inside, outside)))
            if (k < 2) continue
            assertTrue(result.detections.all { it.u in 100.0..300.0 && it.v in 50.0..200.0 })
            assertTrue(nearestError(result.detections, cx, 120.4) < 0.5)
        }
    }

    @Test
    fun changingTheRoiResetsTheHistory() {
        val scene = Scene(seed = 7)
        val background = scene.flat(110.0)
        repeat(4) { k -> scene.process(detector, scene.frame(background, listOf(Disc(40.0 + 9 * k, 100.0, 3.0, 60.0)))) }
        detector.setRoi(Rect(0, 0, 200, 200))
        for (k in 4 until 6) {
            val result = scene.process(detector, scene.frame(background, listOf(Disc(40.0 + 9 * k, 100.0, 3.0, 60.0))))
            assertTrue("frame $k after an ROI change must only refill history", result.detections.isEmpty())
        }
        val result = scene.process(detector, scene.frame(background, listOf(Disc(40.0 + 9 * 6, 100.0, 3.0, 60.0))))
        assertTrue(nearestError(result.detections, 40.0 + 9 * 6, 100.0) < 0.5)
    }

    @Test
    fun maxCandidatesKeepsTheStrongestBlobs() {
        detector.configure(MotionDetector.Config(sensitivity = 0.5, minAreaPx = 2.0, maxAreaPx = 200.0, maxCandidates = 3))
        val scene = Scene(seed = 8)
        val background = scene.flat(110.0)
        for (k in 0 until 8) {
            val discs = (0 until 5).map { j -> Disc(20.0 + 8 * k, 30.0 + 40 * j, 2.5 + 0.3 * j, 70.0) }
            val result = scene.process(detector, scene.frame(background, discs))
            if (k < 2) continue
            assertEquals(3, result.detections.size)
            // The three largest discs (j = 2, 3, 4) have the highest contrast·area.
            val rows = result.detections.map { ((it.v - 30.0) / 40.0).roundToInt() }.toSet()
            assertEquals(setOf(2, 3, 4), rows)
        }
    }

    @Test
    fun areaFilterRejectsBlobsBelowMinArea() {
        detector.configure(MotionDetector.Config(sensitivity = 0.5, minAreaPx = 60.0, maxAreaPx = 400.0))
        val scene = Scene(seed = 9)
        val background = scene.flat(110.0)
        var detections = 0
        for (k in 0 until 8) {
            detections += scene.process(detector, scene.frame(background, listOf(Disc(30.0 + 9 * k, 100.0, 3.0, 60.0))))
                .detections.size
        }
        assertEquals(0, detections)
    }

    @Test
    fun heapBufferGivesTheSameResultAsADirectBuffer() {
        val heapDetector = MotionDetector()
        heapDetector.configure(MotionDetector.Config(sensitivity = 0.5, minAreaPx = 2.0, maxAreaPx = 200.0))
        try {
            val scene = Scene(seed = 10)
            val background = scene.textured()
            for (k in 0 until 6) {
                val direct = scene.frame(background, listOf(Disc(40.0 + 9.5 * k, 90.0 + 2 * k, 3.0, 50.0)))
                val heap = ByteBuffer.allocate(direct.capacity())
                for (i in 0 until direct.capacity()) heap.put(i, direct.get(i))
                val a = scene.process(detector, direct)
                val b = scene.process(heapDetector, heap)
                assertEquals(a.detections, b.detections)
                assertEquals(a.meanBrightness, b.meanBrightness, 1e-9)
            }
        } finally {
            heapDetector.release()
        }
    }

    @Test
    fun reportsBrightnessAndTiming() {
        val scene = Scene(seed = 11)
        val result = scene.process(detector, scene.frame(scene.flat(110.0)))
        assertEquals(110.0, result.meanBrightness, 1.0)
        assertTrue(result.processingMs >= 0.0)
    }

    // ---------------------------------------------------------------------------------------------

    private class Disc(val cx: Double, val cy: Double, val radius: Double, val contrast: Double)

    /** Synthetic luma frames with a padded row stride (like camera planes). Pixel centres at i + 0.5. */
    private class Scene(seed: Long, val width: Int = 320, val height: Int = 240) {
        val rowStride = width + 32
        private val random = Random(seed)

        fun flat(level: Double) = DoubleArray(width * height) { level }

        fun textured() = DoubleArray(width * height) { i ->
            val x = i % width
            val y = i / width
            90.0 + 40.0 * x / width + 18.0 * sin(x * 0.21) * cos(y * 0.17) + 10.0 * sin((x + 2.0 * y) * 0.05)
        }

        fun blocks(size: Int): DoubleArray {
            val cols = width / size + 1
            val levels = IntArray(cols * (height / size + 1)) { 40 + random.nextInt(160) }
            return DoubleArray(width * height) { i -> levels[(i / width / size) * cols + (i % width) / size].toDouble() }
        }

        fun frame(
            background: DoubleArray,
            discs: List<Disc> = emptyList(),
            gain: Double = 1.0,
            shiftX: Int = 0,
            noiseSigma: Double = 2.0,
        ): ByteBuffer {
            val buffer = ByteBuffer.allocateDirect(rowStride * height)
            for (y in 0 until height) {
                for (x in 0 until width) {
                    var value = background[y * width + Math.floorMod(x - shiftX, width)]
                    for (d in discs) {
                        val coverage = (d.radius - hypot(x + 0.5 - d.cx, y + 0.5 - d.cy) + 0.5).coerceIn(0.0, 1.0)
                        value += d.contrast * coverage
                    }
                    value = value * gain + random.nextGaussian() * noiseSigma
                    buffer.put(y * rowStride + x, value.roundToInt().coerceIn(0, 255).toByte())
                }
            }
            return buffer
        }

        fun process(detector: MotionDetector, frame: ByteBuffer) = detector.process(frame, rowStride, width, height)
    }

    private fun nearestError(detections: List<Detection>, cx: Double, cy: Double): Double =
        detections.minOfOrNull { hypot(it.u - cx, it.v - cy) } ?: Double.POSITIVE_INFINITY
}
