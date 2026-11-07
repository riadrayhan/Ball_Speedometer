package com.riad.ball_speedometer.camera

import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureRequest
import android.os.Build
import android.os.Handler
import android.os.SystemClock
import android.util.Log
import androidx.annotation.MainThread
import androidx.annotation.OptIn
import androidx.annotation.RequiresApi
import androidx.camera.camera2.interop.Camera2CameraControl
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.CaptureRequestOptions
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.Camera
import androidx.camera.core.CameraControl
import androidx.camera.core.CameraInfo
import androidx.core.os.HandlerCompat
import com.google.common.util.concurrent.ListenableFuture
import java.util.concurrent.CancellationException
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executor

/** What the camera's HAL offers for exposure control (read once per bind). */
data class ExposureCapabilities(
    val manualSensor: Boolean,
    /** API 36 CONTROL_AE_PRIORITY_MODE_SENSOR_EXPOSURE_TIME_PRIORITY is listed. */
    val exposurePriority: Boolean,
    val exposureRangeNs: LongRange?,
    val isoRange: IntRange?,
    val antibandingAuto: Boolean,
) {
    companion object {
        val NONE = ExposureCapabilities(false, false, null, null, false)

        @OptIn(ExperimentalCamera2Interop::class)
        fun read(cameraInfo: CameraInfo): ExposureCapabilities {
            val c2 = try {
                Camera2CameraInfo.from(cameraInfo)
            } catch (e: IllegalArgumentException) {
                return NONE
            }

            fun <T> get(key: CameraCharacteristics.Key<T>): T? = try {
                c2.getCameraCharacteristic(key)
            } catch (e: RuntimeException) {
                null
            }

            val capabilities = get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES) ?: IntArray(0)
            val exposureRange = get(CameraCharacteristics.SENSOR_INFO_EXPOSURE_TIME_RANGE)?.let { it.lower..it.upper }
            val isoRange = get(CameraCharacteristics.SENSOR_INFO_SENSITIVITY_RANGE)?.let { it.lower..it.upper }
            val manual = CameraMetadata.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR in capabilities &&
                exposureRange != null && isoRange != null
            val priority = Build.VERSION.SDK_INT >= 36 && Api36.hasExposureTimePriority(c2)
            val antibanding = get(CameraCharacteristics.CONTROL_AE_AVAILABLE_ANTIBANDING_MODES)
                ?.contains(CameraMetadata.CONTROL_AE_ANTIBANDING_MODE_AUTO) == true
            return ExposureCapabilities(manual, priority, exposureRange, isoRange, antibanding)
        }
    }
}

/**
 * Motion-freeze shutter and lighting modes (docs/ARCHITECTURE.md §5). All methods except
 * [stats] and [onBrightness] must be called on the main thread; Camera2 option futures complete
 * on the main executor. A HAL that rejects or silently ignores options never crashes the app: the
 * controller falls back to the next path and reports what is in effect through [stats].
 *
 * Paths, in order: (1) MANUAL_SENSOR → AE off with a short SENSOR_EXPOSURE_TIME, ISO scaled from
 * the settled AE result and SENSOR_FRAME_DURATION pinned; (2) API 36 exposure-time priority;
 * (3) AE with the lowest exposure compensation (motionFreeze = false). Indoor lighting keeps AE
 * on with antibanding AUTO and never shortens the shutter.
 */
@OptIn(ExperimentalCamera2Interop::class)
class ExposureController(
    private val camera: Camera,
    private val metadata: FrameMetadataStore,
    frameRate: Int,
    private val motionFreezeRequested: Boolean,
    private val lighting: Lighting,
    private val mainExecutor: Executor,
    private val mainHandler: Handler,
) {
    enum class Mode(val key: String) {
        /** Plain auto exposure (motion freeze not requested). */
        AUTO("auto"),
        INDOOR("indoor"),

        /** AE is running so the manual shutter can be derived from its result. */
        METERING("metering"),
        MANUAL("manual"),
        PRIORITY("priority"),
        COMPENSATION("compensation"),

        /**
         * Motion freeze was requested but even 1/500 s at the dim-light ISO cap is more than two stops
         * too dark: a fast ball cannot be frozen, so the camera runs normal auto exposure with
         * antibanding (clean, flicker-free picture) and reports "tooDark". It returns to motion freeze
         * by itself once there is enough light.
         */
        TOO_DARK("tooDark"),
    }

    private enum class Outcome { APPLIED, FAILED, SUPERSEDED }

    val capabilities: ExposureCapabilities = ExposureCapabilities.read(camera.cameraInfo)

    private val control: Camera2CameraControl? = try {
        Camera2CameraControl.from(camera.cameraControl)
    } catch (e: IllegalArgumentException) {
        null
    }

    /** A short-shutter path exists on this camera (manual sensor or API 36 exposure priority). */
    val manualExposureSupported: Boolean
        get() = control != null && (capabilities.manualSensor || capabilities.exposurePriority)

    private val frameDurationNs = ExposureMath.frameDurationNs(frameRate)
    private val callbackToken = Any()

    @Volatile
    var mode: Mode = Mode.AUTO
        private set

    /** True only after the short shutter was applied and read back from capture results. */
    @Volatile
    var motionFreezeActive: Boolean = false
        private set

    /** Why the current mode differs from the requested one, or a low-light hint; null when as requested. */
    @Volatile
    var note: String? = null
        private set

    // Main-thread state.
    private var generation = 0
    private var released = false
    private var manualRejected = false
    private var priorityRejected = false
    private var manualSettings: ShutterSettings? = null
    private var priorityExposureNs = 0L
    private var referenceBrightness = 0.0
    private var referenceAfterMs = 0L
    private var lastNudgeMs = 0L

    /**
     * Applies the mode for the requested lighting / motion freeze once the camera streams (CameraX
     * cancels control requests made while the camera is still opening). Safe to call again: this
     * is also the re-meter and the resume path.
     */
    @MainThread
    fun start() {
        if (released) return
        generation++
        mode = Mode.METERING
        motionFreezeActive = false
        manualSettings = null
        note = null
        clearBrightnessReference()
        whenStreaming(generation, metadata.recordedCount, attempt = 0) { applyRequestedMode() }
    }

    private fun applyRequestedMode() {
        when {
            lighting == Lighting.INDOOR -> applyIndoor()
            !motionFreezeRequested -> applyAuto()
            capabilities.manualSensor && !manualRejected && control != null -> beginManualMetering()
            capabilities.exposurePriority && !priorityRejected && control != null -> applyPriority()
            else -> applyCompensation()
        }
    }

    private fun whenStreaming(gen: Int, countAtStart: Long, attempt: Int, block: () -> Unit) {
        if (metadata.recordedCount - countAtStart >= MIN_FRAMES_STREAMING) {
            block()
            return
        }
        if (attempt >= MAX_STREAM_WAIT_ATTEMPTS) {
            // No frames (camera busy or app in background): the next re-meter / resume retries.
            Log.w(TAG, "Camera is not streaming; exposure mode not applied yet")
            return
        }
        postDelayed(gen, STREAM_POLL_MS) { whenStreaming(gen, countAtStart, attempt + 1, block) }
    }

    /** Re-runs auto exposure, then re-applies the active mode from the new reading. */
    @MainThread
    fun remeter() = start()

    /** Brightness (0..255) from the pipeline stats; any thread, ~2 Hz. */
    fun onBrightness(brightness: Double, tracking: Boolean) {
        if (tracking || !brightness.isFinite() || brightness <= 0.0) return
        HandlerCompat.postDelayed(mainHandler, { handleBrightness(brightness) }, callbackToken, 0L)
    }

    /** The ROI (and so the brightness baseline) changed: take a new reference. Any thread. */
    fun resetBrightnessReference() {
        HandlerCompat.postDelayed(mainHandler, { clearBrightnessReference() }, callbackToken, 0L)
    }

    /** Snapshot for the stats event; any thread. */
    fun stats(): ExposureStats {
        val latest = metadata.latest
        return ExposureStats(
            exposureUs = latest?.exposureNs?.takeIf { it > 0L }?.let { it / 1000.0 },
            iso = latest?.iso?.takeIf { it > 0 },
            motionFreeze = motionFreezeActive,
            mode = mode.key,
            note = note,
        )
    }

    /** Cancels pending work and drops this controller's Camera2 options. Call before unbinding. */
    @MainThread
    fun release() {
        if (released) return
        released = true
        generation++
        motionFreezeActive = false
        mainHandler.removeCallbacksAndMessages(callbackToken)
        try {
            control?.clearCaptureRequestOptions()
        } catch (e: RuntimeException) {
            Log.w(TAG, "clearCaptureRequestOptions failed", e)
        }
    }

    // ---- paths -------------------------------------------------------------------------------

    private fun applyAuto() {
        mode = Mode.AUTO
        note = null
        clearOptions()
        setCompensation(0)
    }

    private fun applyIndoor() {
        mode = Mode.INDOOR
        note = if (motionFreezeRequested) "indoorNoShortShutter" else null
        applyAutoExposureWithAntibanding()
    }

    /** Scene too dark for motion freeze: clean auto exposure until there is enough light again. */
    private fun applyTooDark() {
        mode = Mode.TOO_DARK
        motionFreezeActive = false
        manualSettings = null
        note = "tooDark"
        lastNudgeMs = SystemClock.elapsedRealtime()
        Log.i(TAG, "Too dark for motion freeze (1/500 s at ISO ${ExposureMath.DIM_ISO_CAP}); using auto exposure")
        applyAutoExposureWithAntibanding()
    }

    /** AE on with antibanding AUTO (mains flicker at 100/120 Hz) and no exposure bias. */
    private fun applyAutoExposureWithAntibanding() {
        val c = control
        if (c == null) {
            setCompensation(0)
            return
        }
        val builder = CaptureRequestOptions.Builder()
            .setCaptureRequestOption(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_ON)
        if (capabilities.antibandingAuto) {
            builder.setCaptureRequestOption(
                CaptureRequest.CONTROL_AE_ANTIBANDING_MODE,
                CaptureRequest.CONTROL_AE_ANTIBANDING_MODE_AUTO,
            )
        }
        val options = builder.build()
        submit(generation, { c.setCaptureRequestOptions(options) }) { outcome ->
            if (outcome == Outcome.FAILED) {
                if (mode == Mode.INDOOR) note = "antibandingRejected"
                clearOptions()
            }
        }
        setCompensation(0)
    }

    private fun applyCompensation() {
        mode = Mode.COMPENSATION
        motionFreezeActive = false
        if (note == null) note = "noManualExposure"
        clearOptions()
        val state = camera.cameraInfo.exposureState
        if (state.isExposureCompensationSupported) setCompensation(state.exposureCompensationRange.lower)
    }

    private fun beginManualMetering() {
        mode = Mode.METERING
        val gen = generation
        // Our own AE-off options from a previous metering would freeze the AE result: drop them.
        clearOptions()
        setCompensation(0)
        scheduleMeter(gen, metadata.recordedCount, attempt = 0, delayMs = AE_SETTLE_MS)
    }

    private fun scheduleMeter(gen: Int, countAtStart: Long, attempt: Int, delayMs: Long) {
        postDelayed(gen, delayMs) {
            val latest = metadata.latest
            val newFrames = metadata.recordedCount - countAtStart
            if (latest == null || newFrames < MIN_FRAMES_FOR_METERING) {
                // Camera not streaming yet (opening, or the app went to background): keep waiting a
                // while; a later re-meter (resume / user request) retries from scratch.
                if (attempt < MAX_METER_ATTEMPTS) scheduleMeter(gen, countAtStart, attempt + 1, RETRY_MS)
                return@postDelayed
            }
            if (latest.exposureNs <= 0L || latest.iso <= 0) {
                // A HAL that advertises MANUAL_SENSOR but does not report exposure/ISO cannot be metered.
                manualRejected = true
                fallBackFromManual("noExposureReadback")
                return@postDelayed
            }
            val settings = ExposureMath.motionFreeze(
                latest.exposureNs, latest.iso, capabilities.exposureRangeNs, capabilities.isoRange,
            )
            if (settings.tooDark) {
                // More than two stops short even at 1/500 s and the dim-light ISO cap.
                applyTooDark()
                return@postDelayed
            }
            applyManual(gen, settings, verify = true)
        }
    }

    private fun applyManual(gen: Int, settings: ShutterSettings, verify: Boolean) {
        val c = control ?: return fallBackFromManual("noCamera2Control")
        val options = CaptureRequestOptions.Builder()
            .setCaptureRequestOption(CaptureRequest.CONTROL_MODE, CaptureRequest.CONTROL_MODE_AUTO)
            .setCaptureRequestOption(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_OFF)
            .setCaptureRequestOption(CaptureRequest.SENSOR_EXPOSURE_TIME, settings.exposureNs)
            .setCaptureRequestOption(CaptureRequest.SENSOR_SENSITIVITY, settings.iso)
            // With AE off the fps range no longer applies, so the frame time is pinned here.
            .setCaptureRequestOption(CaptureRequest.SENSOR_FRAME_DURATION, frameDurationNs)
            .build()
        val countAtApply = metadata.recordedCount
        submit(gen, { c.setCaptureRequestOptions(options) }) { outcome ->
            when (outcome) {
                Outcome.FAILED -> {
                    if (verify) {
                        manualRejected = true
                        fallBackFromManual("manualRejected")
                    } else {
                        Log.w(TAG, "Exposure nudge rejected; keeping ${manualSettings}")
                    }
                }
                Outcome.SUPERSEDED -> Unit
                Outcome.APPLIED -> {
                    manualSettings = settings
                    if (!verify) return@submit
                    scheduleVerify(gen, settings.exposureNs, countAtApply, attempt = 0, onVerified = {
                        mode = Mode.MANUAL
                        motionFreezeActive = true
                        note = if (settings.underexposed) "lowLight" else null
                        clearBrightnessReference()
                    }, onIgnored = {
                        manualRejected = true
                        fallBackFromManual("manualIgnored")
                    })
                }
            }
        }
    }

    private fun fallBackFromManual(reason: String) {
        motionFreezeActive = false
        manualSettings = null
        note = reason
        Log.i(TAG, "Manual exposure unavailable ($reason), falling back")
        if (capabilities.exposurePriority && !priorityRejected && control != null) applyPriority() else applyCompensation()
    }

    private fun applyPriority(exposureNs: Long = ExposureMath.TARGET_EXPOSURE_NS) {
        val c = control
        if (Build.VERSION.SDK_INT < 36 || c == null) {
            priorityRejected = true
            applyCompensation()
            return
        }
        val target = capabilities.exposureRangeNs?.let { exposureNs.coerceIn(it.first, it.last) } ?: exposureNs
        val options = Api36.exposureTimePriority(target)
        val gen = generation
        val wasActive = mode == Mode.PRIORITY && motionFreezeActive
        if (!wasActive) mode = Mode.METERING
        setCompensation(0)
        val countAtApply = metadata.recordedCount
        submit(gen, { c.setCaptureRequestOptions(options) }) { outcome ->
            when (outcome) {
                Outcome.FAILED -> {
                    priorityRejected = true
                    note = "priorityRejected"
                    applyCompensation()
                }
                Outcome.SUPERSEDED -> Unit
                Outcome.APPLIED -> {
                    priorityExposureNs = target
                    if (wasActive) return@submit
                    scheduleVerify(gen, target, countAtApply, attempt = 0, onVerified = {
                        mode = Mode.PRIORITY
                        motionFreezeActive = true
                    }, onIgnored = {
                        priorityRejected = true
                        note = "priorityIgnored"
                        applyCompensation()
                    })
                }
            }
        }
    }

    /** Waits for fresh capture results, then checks the HAL really uses the requested exposure. */
    private fun scheduleVerify(
        gen: Int,
        requestedNs: Long,
        countAtApply: Long,
        attempt: Int,
        onVerified: () -> Unit,
        onIgnored: () -> Unit,
    ) {
        postDelayed(gen, VERIFY_DELAY_MS) {
            val latest = metadata.latest
            if (latest == null || metadata.recordedCount - countAtApply < MIN_FRAMES_FOR_VERIFY) {
                if (attempt < MAX_VERIFY_ATTEMPTS) {
                    scheduleVerify(gen, requestedNs, countAtApply, attempt + 1, onVerified, onIgnored)
                }
                return@postDelayed
            }
            // The sensor may shorten to the nearest possible value; a much longer one means "ignored".
            if (latest.exposureNs <= 0L || latest.exposureNs <= requestedNs * 2 + EXPOSURE_TOLERANCE_NS) {
                onVerified()
            } else {
                Log.w(TAG, "Requested ${requestedNs}ns exposure, HAL reports ${latest.exposureNs}ns")
                onIgnored()
            }
        }
    }

    private fun handleBrightness(brightness: Double) {
        if (released) return
        val now = SystemClock.elapsedRealtime()
        if (mode == Mode.TOO_DARK) {
            // AE is running, so its result tells us when there is light enough to freeze motion again.
            if (now - lastNudgeMs < RECOVERY_CHECK_MS) return
            lastNudgeMs = now
            val latest = metadata.latest ?: return
            if (ExposureMath.canRecoverFromLowLight(
                    latest.exposureNs, latest.iso, capabilities.exposureRangeNs, capabilities.isoRange,
                )
            ) {
                Log.i(TAG, "Enough light again; re-metering for motion freeze")
                start()
            }
            return
        }
        if (!motionFreezeActive) return
        if (referenceBrightness <= 0.0) {
            if (now >= referenceAfterMs) referenceBrightness = brightness
            return
        }
        if (now - lastNudgeMs < NUDGE_INTERVAL_MS) return
        when (mode) {
            Mode.MANUAL -> {
                val current = manualSettings ?: return
                val next = ExposureMath.nudge(
                    current, referenceBrightness, brightness, capabilities.exposureRangeNs, capabilities.isoRange,
                ) ?: return
                lastNudgeMs = now
                if (next.tooDark) {
                    // The light dropped below what a short shutter can render at all.
                    applyTooDark()
                    return
                }
                applyManual(generation, next, verify = false)
            }
            Mode.PRIORITY -> {
                // AE keeps the exposure time and only moves ISO: in low light allow the 1/500 s floor,
                // and return to 1/1000 s once there is light to spare.
                val iso = metadata.latest?.iso ?: return
                val isoMax = (capabilities.isoRange?.last ?: return).coerceAtMost(ExposureMath.NOISE_ISO_CAP)
                val next = when {
                    iso >= isoMax * 0.95 && priorityExposureNs < ExposureMath.FLOOR_EXPOSURE_NS ->
                        ExposureMath.FLOOR_EXPOSURE_NS
                    iso <= isoMax * 0.4 && priorityExposureNs > ExposureMath.TARGET_EXPOSURE_NS ->
                        ExposureMath.TARGET_EXPOSURE_NS
                    else -> return
                }
                lastNudgeMs = now
                note = if (next == ExposureMath.FLOOR_EXPOSURE_NS) "lowLight" else null
                applyPriority(next)
            }
            else -> Unit
        }
    }

    private fun clearBrightnessReference() {
        referenceBrightness = 0.0
        referenceAfterMs = SystemClock.elapsedRealtime() + REFERENCE_DELAY_MS
    }

    // ---- Camera2 plumbing --------------------------------------------------------------------

    private fun clearOptions() {
        val c = control ?: return
        submit(generation, { c.clearCaptureRequestOptions() }) { outcome ->
            if (outcome == Outcome.FAILED) Log.w(TAG, "clearCaptureRequestOptions failed")
        }
    }

    private fun setCompensation(index: Int) {
        val state = camera.cameraInfo.exposureState
        if (!state.isExposureCompensationSupported) return
        val range = state.exposureCompensationRange
        val target = index.coerceIn(range.lower, range.upper)
        if (state.exposureCompensationIndex == target) return
        submit(generation, { camera.cameraControl.setExposureCompensationIndex(target) }) { outcome ->
            if (outcome == Outcome.FAILED) Log.w(TAG, "Exposure compensation $target rejected")
        }
    }

    private fun <T> submit(gen: Int, request: () -> ListenableFuture<T>, then: (Outcome) -> Unit) {
        val future = try {
            request()
        } catch (e: RuntimeException) {
            Log.w(TAG, "Camera option request threw", e)
            then(Outcome.FAILED)
            return
        }
        future.addListener({
            if (released || gen != generation) return@addListener
            val outcome = try {
                future.get()
                Outcome.APPLIED
            } catch (e: ExecutionException) {
                if (e.cause is CameraControl.OperationCanceledException) {
                    Outcome.SUPERSEDED
                } else {
                    Log.w(TAG, "Camera option request failed", e.cause ?: e)
                    Outcome.FAILED
                }
            } catch (e: CancellationException) {
                Outcome.SUPERSEDED
            } catch (e: InterruptedException) {
                Thread.currentThread().interrupt()
                Outcome.SUPERSEDED
            }
            then(outcome)
        }, mainExecutor)
    }

    private fun postDelayed(gen: Int, delayMs: Long, block: () -> Unit) {
        HandlerCompat.postDelayed(mainHandler, {
            if (!released && gen == generation) block()
        }, callbackToken, delayMs)
    }

    private companion object {
        const val TAG = "ExposureController"

        const val MIN_FRAMES_STREAMING = 3L
        const val STREAM_POLL_MS = 100L
        const val MAX_STREAM_WAIT_ATTEMPTS = 100

        /** Time for AE to converge after binding / clearing our options before reading its result. */
        const val AE_SETTLE_MS = 1500L
        const val RETRY_MS = 250L
        const val MAX_METER_ATTEMPTS = 20
        const val MIN_FRAMES_FOR_METERING = 15L
        const val VERIFY_DELAY_MS = 700L
        const val MAX_VERIFY_ATTEMPTS = 6
        const val MIN_FRAMES_FOR_VERIFY = 8L
        const val EXPOSURE_TOLERANCE_NS = 100_000L

        /** Let the image settle after a change before taking the brightness reference. */
        const val REFERENCE_DELAY_MS = 1000L
        const val NUDGE_INTERVAL_MS = 2000L

        /** How often low-light mode checks whether motion freeze is possible again. */
        const val RECOVERY_CHECK_MS = 4000L
    }
}

/** API 36 Camera2 keys; only touched behind an SDK_INT check (the fields do not exist below 36). */
@RequiresApi(36)
private object Api36 {
    @OptIn(ExperimentalCamera2Interop::class)
    fun hasExposureTimePriority(c2: Camera2CameraInfo): Boolean = try {
        c2.getCameraCharacteristic(CameraCharacteristics.CONTROL_AE_AVAILABLE_PRIORITY_MODES)
            ?.contains(CameraMetadata.CONTROL_AE_PRIORITY_MODE_SENSOR_EXPOSURE_TIME_PRIORITY) == true
    } catch (e: RuntimeException) {
        false
    }

    @OptIn(ExperimentalCamera2Interop::class)
    fun exposureTimePriority(exposureNs: Long): CaptureRequestOptions = CaptureRequestOptions.Builder()
        .setCaptureRequestOption(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_ON)
        .setCaptureRequestOption(
            CaptureRequest.CONTROL_AE_PRIORITY_MODE,
            CaptureRequest.CONTROL_AE_PRIORITY_MODE_SENSOR_EXPOSURE_TIME_PRIORITY,
        )
        .setCaptureRequestOption(CaptureRequest.SENSOR_EXPOSURE_TIME, exposureNs)
        .build()
}
