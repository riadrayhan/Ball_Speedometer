package com.riad.ball_speedometer.vision

import android.graphics.Rect
import android.util.Log
import com.riad.ball_speedometer.engine.CalPoint
import com.riad.ball_speedometer.engine.CalibrationResult
import com.riad.ball_speedometer.engine.EngineConfig
import com.riad.ball_speedometer.engine.EngineEvent
import com.riad.ball_speedometer.engine.FrameInfo
import com.riad.ball_speedometer.engine.Measurement
import com.riad.ball_speedometer.engine.PathCalibration
import com.riad.ball_speedometer.engine.RectD
import com.riad.ball_speedometer.engine.Sport
import com.riad.ball_speedometer.engine.SpeedEngine
import com.riad.ball_speedometer.engine.SportProfile
import com.riad.ball_speedometer.engine.Vec2
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.max

interface PipelineListener {
    /** View-normalized [nx, ny] points; empty list clears the overlay. */
    fun onTrack(pointsView: List<DoubleArray>, confirmed: Boolean)
    fun onMeasurement(m: Measurement, trackView: List<DoubleArray>)
    fun onRejected(reason: String, detail: String)
    /** Called for every processed frame; the caller throttles what it forwards. */
    fun onStats(stats: PipelineStats)
}

data class PipelineStats(
    val fps: Double,
    val processingMs: Double,
    val brightness: Double,
    val globalMotion: Boolean,
    val tracking: Boolean,
)

data class CalibrationOutcome(
    val ok: Boolean,
    /**
     * Error code when !ok: noFrame, invalidPoints (an entry is not three finite numbers),
     * tooFewPoints, pointsTooClose, duplicateDistance, nonMonotonic, axisTooVertical, invalidDown.
     */
    val error: String?,
    /** ROI band polygon, view-normalized, clipped to the visible frame. */
    val roiView: List<DoubleArray>,
    /** Smallest ball diameter in pixels along the ROI. */
    val ballSizePx: Double,
    /** Scale at the middle of the calibrated span. */
    val pixelsPerMeter: Double,
    val axisAngleDeg: Double,
    /** ballTooSmall, steepAxis, shortBaseline */
    val warnings: List<String>,
)

/**
 * MotionDetector + SpeedEngine glue shared by live camera and video analysis
 * (docs/ARCHITECTURE.md §5). [process] runs on the analysis thread; configuration calls may come
 * from any thread and are applied at the start of the next frame.
 *
 * Threading: [configure], [setCalibration], [clearCalibration] and [setEnabled] never block on
 * frame processing — they publish an immutable [Desired] snapshot that [process] picks up.
 * [process], [flush], [reset] and [release] are serialized with each other; listener callbacks
 * run on the thread that called them.
 */
class FramePipeline(
    private val listener: PipelineListener,
    /** Logs a one-line detector summary about once a second (debuggable builds; `adb logcat -s FramePipeline`). */
    diagnostics: Boolean = false,
) {
    private val diag: PipelineDiagnostics? = if (diagnostics) PipelineDiagnostics() else null

    private class Settings(val profile: SportProfile, val sensitivity: Double)

    /** A calibration plus everything derived from it for one [Settings]; built on the configuring thread. */
    private class Armed(
        val calibration: PathCalibration,
        val settings: Settings,
        val roi: Rect,
        /** Ball diameter (px) at the far / near end of the ROI. */
        val ballMinPx: Double,
        val ballMaxPx: Double,
        /** Finest scale along the ROI (largest blur in pixels). */
        val minMetersPerPixel: Double,
        /** Handed to the analysis thread through [desired]; used only there afterwards. */
        val engine: SpeedEngine,
    )

    private class Desired(
        val settings: Settings,
        val calibration: PathCalibration?,
        val armed: Armed?,
        val enabled: Boolean,
    )

    private val configLock = Any()
    private val desired = AtomicReference(
        Desired(Settings(SportProfile.forSport(Sport.CRICKET_BOWLING), DEFAULT_SENSITIVITY), null, null, true),
    )

    @Volatile private var latestTransform: FrameTransform? = null
    @Volatile private var latestExposureNs: Long = 0L

    // Analysis-thread state, guarded by frameLock.
    private val frameLock = Any()
    private val detector = MotionDetector()
    private var applied: Desired? = null
    private var engine: SpeedEngine? = null
    private var detectorExposureNs = -1L
    private var detectorActive = false
    private var overlayShown = false
    private var released = false
    private var lastTimestampNs = Long.MIN_VALUE
    private var fpsEma = 0.0

    fun configure(profile: SportProfile, sensitivity: Double) {
        synchronized(configLock) {
            val current = desired.get()
            val settings = Settings(profile, sensitivity.coerceIn(0.0, 1.0))
            // The published calibration may be in use on the analysis thread; re-arm a private copy.
            val calibration = current.calibration?.let { copyOf(it) }
            val armed = calibration?.let { arm(it, settings) }
            desired.set(Desired(settings, calibration, armed, current.enabled))
        }
    }

    /** [pointsView]: [nx, ny, meters] per marker. [down]: buffer-space gravity, null = level phone. */
    fun setCalibration(pointsView: List<DoubleArray>, down: Vec2?): CalibrationOutcome {
        val transform = latestTransform ?: return failure("noFrame")
        if (pointsView.any { it.size < 3 || !it[0].isFinite() || !it[1].isFinite() || !it[2].isFinite() }) {
            return failure("invalidPoints")
        }
        if (pointsView.size < 2) return failure("tooFewPoints")
        val downVector = when {
            down == null -> transform.defaultDown
            !down.x.isFinite() || !down.y.isFinite() || down.norm() < 1e-6 -> return failure("invalidDown")
            else -> down.normalized()
        }
        val points = pointsView.map { p ->
            val b = transform.viewToBuffer(p[0], p[1])
            CalPoint(b[0], b[1], p[2])
        }
        val calibration = when (val r = PathCalibration.create(points, downVector, transform.bufferWidth, transform.bufferHeight)) {
            is CalibrationResult.Error -> return failure(r.code)
            is CalibrationResult.Ok -> r.calibration
        }
        synchronized(configLock) {
            val current = desired.get()
            val armed = arm(calibration, current.settings)
            // Computed before publishing: afterwards the calibration belongs to the analysis thread.
            val outcome = outcomeFor(armed, transform, pointsView)
            desired.set(Desired(current.settings, calibration, armed, current.enabled))
            return outcome
        }
    }

    fun clearCalibration() {
        synchronized(configLock) {
            val current = desired.get()
            desired.set(Desired(current.settings, null, null, current.enabled))
        }
    }

    fun setEnabled(enabled: Boolean) {
        synchronized(configLock) {
            val current = desired.get()
            if (current.enabled != enabled) desired.set(Desired(current.settings, current.calibration, current.armed, enabled))
        }
    }

    /** Latest transform seen by [process], or null before the first frame. */
    val lastTransform: FrameTransform? get() = latestTransform

    /**
     * Makes [transform] the latest transform without processing a frame, so a caller that knows
     * the stream geometry up front (video analysis) can calibrate before feeding the first frame.
     */
    internal fun primeTransform(transform: FrameTransform) {
        latestTransform = transform
    }

    fun process(y: ByteBuffer, rowStride: Int, transform: FrameTransform, frame: FrameInfo) {
        synchronized(frameLock) {
            if (released) return
            val start = System.nanoTime()
            latestTransform = transform
            if (frame.exposureNs > 0) latestExposureNs = frame.exposureNs
            updateFps(frame.timestampNs)

            val want = desired.get()
            if (want !== applied) apply(want)
            val armed = want.armed
            val engine = engine
            val usable = want.enabled && armed != null && engine != null &&
                armed.calibration.bufferWidth == transform.bufferWidth &&
                armed.calibration.bufferHeight == transform.bufferHeight &&
                OpenCvRuntime.ensureLoaded()
            if (!usable) {
                goIdle()
                val brightness = LumaStats.subsampledMean(y, rowStride, transform.bufferWidth, transform.bufferHeight)
                listener.onStats(PipelineStats(fpsEma, elapsedMs(start), brightness, globalMotion = false, tracking = false))
                return
            }

            ensureDetectorConfig(armed)
            val result = detector.process(y, rowStride, transform.bufferWidth, transform.bufferHeight)
            detectorActive = true
            val profile = armed.settings.profile
            val inside = result.detections.filter { armed.calibration.contains(it.u, it.v, profile) }
            val events = engine.processFrame(frame, inside, result.globalMotion)
            dispatch(events, transform)
            val processingMs = elapsedMs(start)
            val d = diag
            if (d != null) {
                // Debug logging must never cost a frame.
                runCatching { d.onFrame(frame, armed, result, inside.size, events, engine.isTracking, processingMs, fpsEma) }
                    .onFailure { Log.w(TAG, "diagnostics failed", it) }
            }
            listener.onStats(
                PipelineStats(fpsEma, processingMs, result.meanBrightness, result.globalMotion, engine.isTracking),
            )
        }
    }

    /** Finalize any open track (end of video). */
    fun flush() {
        synchronized(frameLock) {
            if (released) return
            val engine = engine ?: return
            val transform = latestTransform ?: return
            dispatch(engine.flush(), transform)
        }
    }

    fun reset() {
        synchronized(frameLock) {
            if (released) return
            engine?.reset()
            detector.reset()
            detectorActive = false
            lastTimestampNs = Long.MIN_VALUE
            fpsEma = 0.0
            clearOverlay()
        }
    }

    fun release() {
        synchronized(frameLock) {
            if (released) return
            released = true
            detector.release()
            engine = null
            applied = null
        }
    }

    // ---------------------------------------------------------------------------------------------

    private fun apply(want: Desired) {
        val previous = applied
        applied = want
        if (previous?.armed !== want.armed) {
            engine = want.armed?.engine
            want.armed?.let { detector.setRoi(it.roi) }
            detectorExposureNs = -1L
            detector.reset()
            detectorActive = false
            clearOverlay()
        } else if (previous != null && previous.enabled && !want.enabled) {
            goIdle()
        }
    }

    /** Drops detector history and any open track so stale frames never pair with new ones. */
    private fun goIdle() {
        if (detectorActive) {
            detector.reset()
            engine?.reset()
            detectorActive = false
        }
        clearOverlay()
    }

    private fun clearOverlay() {
        if (overlayShown) {
            overlayShown = false
            listener.onTrack(emptyList(), false)
        }
    }

    /** Detector area limits depend on the blur length, so they follow the exposure time. */
    private fun ensureDetectorConfig(armed: Armed) {
        val exposure = blurExposureNs()
        val previous = detectorExposureNs
        val changed = previous < 0L ||
            (exposure <= 0L) != (previous <= 0L) ||
            (exposure > 0L && abs(exposure - previous).toDouble() > EXPOSURE_RECONFIGURE_FRACTION * previous)
        if (!changed) return
        detectorExposureNs = exposure
        detector.configure(detectorConfig(armed, exposure))
    }

    /**
     * Exposure that bounds the motion blur: the reported shutter, or — when unknown (imported video,
     * HALs without exposure readback) — the frame interval, the longest a shutter can be.
     */
    private fun blurExposureNs(): Long {
        if (latestExposureNs > 0L) return latestExposureNs
        val fps = fpsEma
        return if (fps > 1.0) (1e9 / fps).toLong() else 0L
    }

    private fun dispatch(events: List<EngineEvent>, transform: FrameTransform) {
        for (event in events) {
            when (event) {
                is EngineEvent.TrackUpdate -> {
                    overlayShown = event.points.isNotEmpty()
                    listener.onTrack(event.points.map { transform.bufferToView(it) }, event.confirmed)
                }
                is EngineEvent.MeasurementReady -> {
                    val m = event.measurement
                    val minimum = minConfidence(applied?.settings?.sensitivity ?: DEFAULT_SENSITIVITY)
                    if (!m.confidence.isFinite() || m.confidence < minimum) {
                        // Never show a number the fit itself does not trust (seen on device:
                        // 45 km/h at confidence 0.00007 from a filmed screen).
                        listener.onRejected(
                            REJECT_LOW_CONFIDENCE,
                            "%.0f km/h at confidence %.3f < %.2f".format(m.speedKmh, m.confidence, minimum),
                        )
                    } else {
                        listener.onMeasurement(m, m.track.map { transform.bufferToView(it) })
                    }
                }
                is EngineEvent.Rejected -> listener.onRejected(event.reason, event.detail)
            }
        }
    }

    private fun updateFps(timestampNs: Long) {
        val last = lastTimestampNs
        lastTimestampNs = timestampNs
        if (last == Long.MIN_VALUE) return
        val dt = timestampNs - last
        if (dt <= 0L || dt > FPS_RESET_GAP_NS) {
            fpsEma = 0.0
            return
        }
        val instant = 1e9 / dt
        fpsEma = if (fpsEma <= 0.0) instant else fpsEma + FPS_ALPHA * (instant - fpsEma)
    }

    /** Per-second detector summary for field debugging. Analysis thread only. */
    private class PipelineDiagnostics {
        private var windowStartNs = Long.MIN_VALUE
        private var frames = 0
        private var procSum = 0.0
        private var procMax = 0.0
        private var raw = 0
        private var inside = 0
        private var global = 0
        private var thresholdSum = 0.0
        private var changedMax = 0.0
        private var trackingFrames = 0
        private val events = StringBuilder()

        fun onFrame(
            frame: FrameInfo, armed: Armed, r: MotionDetector.Result, insideCount: Int,
            engineEvents: List<EngineEvent>, tracking: Boolean, processingMs: Double, fps: Double,
        ) {
            if (windowStartNs == Long.MIN_VALUE) windowStartNs = frame.timestampNs
            frames++
            procSum += processingMs
            procMax = max(procMax, processingMs)
            raw += r.detections.size
            inside += insideCount
            if (r.globalMotion) global++
            thresholdSum += r.threshold
            changedMax = max(changedMax, r.changedFraction)
            if (tracking) trackingFrames++
            for (e in engineEvents) {
                when (e) {
                    is EngineEvent.MeasurementReady -> events.append(" MEASURED %.1fkmh conf=%.2f pts=%d".format(
                        e.measurement.speedKmh, e.measurement.confidence, e.measurement.pointsUsed,
                    ))
                    is EngineEvent.Rejected -> events.append(" REJECTED ${e.reason} (${e.detail})")
                    is EngineEvent.TrackUpdate -> Unit
                }
            }
            if (frame.timestampNs - windowStartNs < 1_000_000_000L) return
            Log.d(
                TAG,
                LINE.format(
                        fps, procSum / frames, procMax, r.meanBrightness, frame.exposureNs / 1e6, thresholdSum / frames,
                        armed.roi.width(), armed.roi.height(), armed.ballMinPx, armed.ballMaxPx,
                        raw, inside, global, frames, changedMax, trackingFrames, events,
                    ),
            )
            windowStartNs = frame.timestampNs
            frames = 0; procSum = 0.0; procMax = 0.0; raw = 0; inside = 0; global = 0
            thresholdSum = 0.0; changedMax = 0.0; trackingFrames = 0
            events.setLength(0)
        }

        private companion object {
            const val LINE = "fps=%.1f proc=%.1f/%.1fms bright=%.0f exp=%.2fms thr=%.1f roi=%dx%d ball=%.1f-%.1fpx " +
                "blobs=%d inROI=%d global=%d/%d chgMax=%.3f tracking=%d%s"
        }
    }

    private fun outcomeFor(armed: Armed, transform: FrameTransform, pointsView: List<DoubleArray>): CalibrationOutcome {
        val calibration = armed.calibration
        val profile = armed.settings.profile
        val crop = RectD(
            transform.cropLeft.toDouble(), transform.cropTop.toDouble(),
            (transform.cropLeft + transform.cropWidth).toDouble(), (transform.cropTop + transform.cropHeight).toDouble(),
        )
        val roiView = clipToRect(calibration.roiPolygon(profile), crop).map { transform.bufferToView(it) }

        val meters = calibration.points.map { it.meters }
        val midS = (meters.min() + meters.max()) / 2.0
        val midScale = calibration.metersPerPixelAt(midS)
        val pixelsPerMeter = if (midScale.isFinite() && midScale > 0.0) 1.0 / midScale else 0.0

        val warnings = ArrayList<String>(3)
        if (armed.ballMinPx < MIN_BALL_PX) warnings += "ballTooSmall"
        if (abs(calibration.axisAngleDeg) > STEEP_AXIS_DEG) warnings += "steepAxis"
        val sorted = pointsView.sortedBy { it[2] }
        val first = sorted.first()
        val last = sorted.last()
        val baselineOfWidth = hypot(last[0] - first[0], (last[1] - first[1]) / transform.viewAspect)
        if (baselineOfWidth < SHORT_BASELINE_FRACTION) warnings += "shortBaseline"

        return CalibrationOutcome(
            ok = true, error = null, roiView = roiView, ballSizePx = armed.ballMinPx,
            pixelsPerMeter = pixelsPerMeter, axisAngleDeg = calibration.axisAngleDeg, warnings = warnings,
        )
    }

    internal companion object {
        private const val TAG = "FramePipeline"
        private const val DEFAULT_SENSITIVITY = 0.5

        /** Rejection reason for a fitted track whose confidence is below [minConfidence]. */
        const val REJECT_LOW_CONFIDENCE = "lowConfidence"

        /** 0.40 at sensitivity 0, 0.30 at the default 0.5, 0.20 at 1. */
        fun minConfidence(sensitivity: Double): Double = 0.40 - 0.20 * sensitivity.coerceIn(0.0, 1.0)
        /** Matches the PathCalibration ROI default margin. */
        private const val ROI_MARGIN_M = 2.0
        private const val SIZE_SAMPLES = 9
        private const val DEFAULT_EXPOSURE_NS = 2_000_000L // 1/500 s
        private const val EXPOSURE_RECONFIGURE_FRACTION = 0.2
        private const val MIN_BALL_PX = 3.0
        private const val STEEP_AXIS_DEG = 35.0
        private const val SHORT_BASELINE_FRACTION = 0.25
        private const val FPS_ALPHA = 0.1
        private const val FPS_RESET_GAP_NS = 1_000_000_000L

        private fun failure(code: String) = CalibrationOutcome(
            ok = false, error = code, roiView = emptyList(), ballSizePx = 0.0, pixelsPerMeter = 0.0,
            axisAngleDeg = 0.0, warnings = emptyList(),
        )

        private fun elapsedMs(startNs: Long) = (System.nanoTime() - startNs) / 1e6

        /** A fresh instance from the same (immutable) inputs; falls back to [c] if re-creation fails. */
        private fun copyOf(c: PathCalibration): PathCalibration =
            when (val r = PathCalibration.create(c.points, c.down, c.bufferWidth, c.bufferHeight)) {
                is CalibrationResult.Ok -> r.calibration
                is CalibrationResult.Error -> c
            }

        private fun arm(calibration: PathCalibration, settings: Settings): Armed {
            val profile = settings.profile
            val bounds = calibration.roiBounds(profile, ROI_MARGIN_M)
            val w = calibration.bufferWidth
            val h = calibration.bufferHeight
            val left = floor(bounds.left).toInt().coerceIn(0, w)
            val top = floor(bounds.top).toInt().coerceIn(0, h)
            val right = ceil(bounds.right).toInt().coerceIn(left, w)
            val bottom = ceil(bounds.bottom).toInt().coerceIn(top, h)
            // A degenerate band (markers at the very edge) falls back to the whole frame rather than detecting nothing.
            val roi = if (right - left >= 8 && bottom - top >= 8) Rect(left, top, right, bottom) else Rect(0, 0, w, h)

            val meters = calibration.points.map { it.meters }
            val sFrom = meters.min() - ROI_MARGIN_M
            val sTo = meters.max() + ROI_MARGIN_M
            val samples = List(SIZE_SAMPLES) { i -> sFrom + (sTo - sFrom) * i / (SIZE_SAMPLES - 1) }
            val sizes = samples.map { calibration.ballSizePxAt(it, profile.ballDiameterM) }.filter { it.isFinite() && it > 0.0 }
                .ifEmpty { meters.map { calibration.ballSizePxAt(it, profile.ballDiameterM) }.filter { it.isFinite() && it > 0.0 } }
            val scales = samples.map { calibration.metersPerPixelAt(it) }.filter { it.isFinite() && it > 0.0 }
                .ifEmpty { meters.map { calibration.metersPerPixelAt(it) }.filter { it.isFinite() && it > 0.0 } }
            val ballMin = sizes.minOrNull() ?: 0.0
            val ballMax = sizes.maxOrNull() ?: 0.0
            val minScale = scales.minOrNull() ?: (profile.ballDiameterM / max(ballMax, 1.0))

            return Armed(
                calibration = calibration,
                settings = settings,
                roi = roi,
                ballMinPx = ballMin,
                ballMaxPx = ballMax,
                minMetersPerPixel = minScale,
                engine = SpeedEngine(EngineConfig(profile, settings.sensitivity), calibration),
            )
        }

        /**
         * docs §5: minArea = max(2, 0.15·d²), maxArea = 6·d² + 2·d·blurPx + 40. The shape limit
         * follows the blur too: under a long low-light shutter a fast ball is a long thin streak
         * (1/30 s at 130 km/h ≈ 16 ball diameters), which the short-shutter default would reject.
         */
        private fun detectorConfig(armed: Armed, exposureNs: Long): MotionDetector.Config {
            val exposureS = (if (exposureNs > 0L) exposureNs else DEFAULT_EXPOSURE_NS) / 1e9
            val blurPx = armed.settings.profile.maxSpeedKmh / 3.6 * exposureS / armed.minMetersPerPixel
            val dMin = armed.ballMinPx
            val dMax = armed.ballMaxPx
            return MotionDetector.Config(
                sensitivity = armed.settings.sensitivity,
                minAreaPx = max(2.0, 0.15 * dMin * dMin),
                maxAreaPx = 6.0 * dMax * dMax + 2.0 * dMax * blurPx + 40.0,
                maxElongation = MotionDetector.streakMaxElongation(dMin, blurPx, armed.settings.sensitivity),
                smoothingKernel = smoothingKernelFor(dMin),
            )
        }

        /** No smoothing for a ball under 2 px (it would vanish), 3×3 up to 6 px, 5×5 above. */
        internal fun smoothingKernelFor(ballPx: Double): Int = when {
            !(ballPx >= 2.0) -> 0
            ballPx < 6.0 -> 3
            else -> 5
        }

        /** Sutherland–Hodgman clip of a polygon to an axis-aligned rectangle. */
        private fun clipToRect(polygon: List<Vec2>, r: RectD): List<Vec2> {
            var out = polygon
            out = clipHalfPlane(out, { it.x >= r.left }) { a, b -> lerpAtX(a, b, r.left) }
            out = clipHalfPlane(out, { it.x <= r.right }) { a, b -> lerpAtX(a, b, r.right) }
            out = clipHalfPlane(out, { it.y >= r.top }) { a, b -> lerpAtY(a, b, r.top) }
            out = clipHalfPlane(out, { it.y <= r.bottom }) { a, b -> lerpAtY(a, b, r.bottom) }
            return out
        }

        private inline fun clipHalfPlane(polygon: List<Vec2>, inside: (Vec2) -> Boolean, cross: (Vec2, Vec2) -> Vec2): List<Vec2> {
            if (polygon.isEmpty()) return polygon
            val out = ArrayList<Vec2>(polygon.size + 4)
            var previous = polygon.last()
            var previousInside = inside(previous)
            for (point in polygon) {
                val pointInside = inside(point)
                if (pointInside) {
                    if (!previousInside) out += cross(previous, point)
                    out += point
                } else if (previousInside) {
                    out += cross(previous, point)
                }
                previous = point
                previousInside = pointInside
            }
            return out
        }

        private fun lerpAtX(a: Vec2, b: Vec2, x: Double): Vec2 {
            val t = (x - a.x) / (b.x - a.x)
            return Vec2(x, a.y + t * (b.y - a.y))
        }

        private fun lerpAtY(a: Vec2, b: Vec2, y: Double): Vec2 {
            val t = (y - a.y) / (b.y - a.y)
            return Vec2(a.x + t * (b.x - a.x), y)
        }
    }
}
