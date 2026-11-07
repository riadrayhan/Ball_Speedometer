package com.riad.ball_speedometer.camera

import android.content.Context
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraMetadata
import android.hardware.camera2.CaptureRequest
import android.hardware.display.DisplayManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.util.Range
import android.util.Size
import android.view.Surface
import android.view.View
import androidx.annotation.MainThread
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.Camera2Interop
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.Camera
import androidx.camera.core.CameraInfoUnavailableException
import androidx.camera.core.CameraSelector
import androidx.camera.core.CameraState
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.SessionConfig
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.Observer
import com.riad.ball_speedometer.engine.FrameInfo
import com.riad.ball_speedometer.vision.FrameTransform
import java.nio.ByteBuffer
import java.util.concurrent.Executor
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs

/** Receives every analysis frame on the analysis thread; [y] is only valid during the call. */
fun interface FrameProcessor {
    fun process(y: ByteBuffer, rowStride: Int, transform: FrameTransform, frame: FrameInfo)
}

/** A camera start failure with a channel error code (noPreview, noCamera, bindFailed, ...). */
class CameraStartException(val code: String, message: String, cause: Throwable? = null) : Exception(message, cause)

/**
 * CameraX binding for live measurement (docs/ARCHITECTURE.md §5): Preview + YUV ImageAnalysis
 * bound as one SessionConfig with the PreviewView's ViewPort and a frame-rate range picked from
 * the ranges supported for exactly that session; per-frame capture metadata via a Camera2 session
 * callback; stabilization off; exposure handled by [ExposureController].
 *
 * Threading: every public method is main-thread only, except the read-only [lastTransform],
 * [fpsMeter], [metadata], [exposure] and [sensorOrientation], which the analysis thread reads.
 * Frames are delivered on [analysisExecutor] (single thread).
 */
@OptIn(ExperimentalCamera2Interop::class)
class CameraController(
    private val context: Context,
    private val lifecycleOwner: LifecycleOwner,
    private val analysisExecutor: Executor,
    private val listener: Listener,
) {
    interface Listener {
        /** Main thread. [state]: "starting" | "running" | "error" (runtime changes after [bind]). */
        fun onCameraStateChanged(state: String, message: String?)
    }

    /** What [bind] configured. */
    data class BindResult(
        /** Ranges guaranteed for this session, sorted (empty if the HAL reported none). */
        val supportedRanges: List<FpsRange>,
        /** Range actually bound, null = CameraX default. */
        val selectedRange: FpsRange?,
        /** Analysis stream size (sensor orientation), null if CameraX did not report it. */
        val analysisSize: Size?,
        val manualExposureSupported: Boolean,
        val sensorOrientation: Int,
    ) {
        /** Frame rate to assume until timestamps say otherwise. */
        val nominalFps: Int get() = selectedRange?.max ?: DEFAULT_FPS
    }

    val metadata = FrameMetadataStore()
    val fpsMeter = FpsMeter()

    private val metadataCallback = FrameMetadataCaptureCallback(metadata)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val mainExecutor: Executor = ContextCompat.getMainExecutor(context)
    private val displayManager = context.getSystemService(Context.DISPLAY_SERVICE) as? DisplayManager

    /** Transform of the most recent analysis frame. */
    @Volatile
    var lastTransform: FrameTransform? = null
        private set

    @Volatile
    var exposure: ExposureController? = null
        private set

    /** SENSOR_ORIENTATION of the bound camera, null when unbound. */
    @Volatile
    var sensorOrientation: Int? = null
        private set

    @Volatile
    private var activeArrayWidth = 0

    @Volatile
    private var activeArrayHeight = 0

    @Volatile
    private var lastFrameErrorLogMs = 0L

    private var provider: ProcessCameraProvider? = null
    private var params: CameraParams? = null
    private var processor: FrameProcessor? = null
    private var camera: Camera? = null
    private var preview: Preview? = null
    private var analysis: ImageAnalysis? = null
    private var session: FrameSession? = null
    private var boundAspect = 0.0
    private var lastStateError: Int? = null
    private var rebindPending = false

    /** The PreviewView the camera renders into, null when unbound. */
    var boundPreview: PreviewView? = null
        private set

    var bindResult: BindResult? = null
        private set

    val isBound: Boolean get() = camera != null

    /**
     * Binds the back camera to [previewView], which must be attached and laid out (non-null
     * viewPort). Replaces any previous binding. Throws [CameraStartException] on failure (nothing
     * stays bound then).
     */
    @MainThread
    fun bind(
        provider: ProcessCameraProvider,
        previewView: PreviewView,
        params: CameraParams,
        processor: FrameProcessor,
    ): BindResult {
        unbind()
        this.provider = provider
        this.params = params
        this.processor = processor
        this.boundPreview = previewView
        return try {
            bindInternal(provider, previewView, params, processor)
        } catch (e: Exception) {
            unbind()
            throw e as? CameraStartException ?: CameraStartException("bindFailed", e.message ?: e.javaClass.simpleName, e)
        }
    }

    /** Stops frame delivery and releases the camera. Idempotent. */
    @MainThread
    fun unbind() {
        rebindPending = false
        teardown()
        provider = null
        params = null
        processor = null
        boundPreview = null
        bindResult = null
        sensorOrientation = null
    }

    /** Linear zoom 0..1; [done] receives the resulting zoom ratio on the main thread. False if unbound. */
    @MainThread
    fun setZoom(linear: Double, done: (Double) -> Unit): Boolean {
        val cam = camera ?: return false
        val value = linear.coerceIn(0.0, 1.0).toFloat()
        val future = try {
            cam.cameraControl.setLinearZoom(value)
        } catch (e: RuntimeException) {
            Log.w(TAG, "setLinearZoom failed", e)
            done(currentZoomRatio(cam, value))
            return true
        }
        future.addListener({ done(currentZoomRatio(cam, value)) }, mainExecutor)
        return true
    }

    /** Locks focus (and AE metering, when AE runs) at a view-normalized point. False if unbound. */
    @MainThread
    fun focusAt(nx: Double, ny: Double): Boolean {
        val cam = camera ?: return false
        val view = boundPreview ?: return false
        if (view.width <= 0 || view.height <= 0) return false
        val point = view.meteringPointFactory.createPoint(
            (nx.coerceIn(0.0, 1.0) * view.width).toFloat(),
            (ny.coerceIn(0.0, 1.0) * view.height).toFloat(),
        )
        // No auto-cancel: focus must not hunt (and breathe the scale) during a session.
        val action = FocusMeteringAction.Builder(point, FocusMeteringAction.FLAG_AF or FocusMeteringAction.FLAG_AE)
            .disableAutoCancel()
            .build()
        if (!cam.cameraInfo.isFocusMeteringSupported(action)) return true
        try {
            val future = cam.cameraControl.startFocusAndMetering(action)
            future.addListener({
                try {
                    future.get()
                } catch (e: Exception) {
                    Log.d(TAG, "Focus/metering did not complete: ${e.cause ?: e}")
                }
            }, mainExecutor)
        } catch (e: RuntimeException) {
            Log.w(TAG, "startFocusAndMetering failed", e)
        }
        return true
    }

    /** The bound back camera has a flash unit usable as a torch. */
    val torchAvailable: Boolean
        get() = try {
            camera?.cameraInfo?.hasFlashUnit() == true
        } catch (e: RuntimeException) {
            false
        }

    /**
     * Switches the torch (continuous flash). [done] receives the resulting state on the main thread.
     * False if unbound or the camera has no flash. The torch goes off by itself when the camera is
     * unbound (stop, background). Extra light lets motion freeze use a cleaner ISO for close balls,
     * but a phone torch only reaches a few metres.
     */
    @MainThread
    fun setTorch(on: Boolean, done: (Boolean) -> Unit): Boolean {
        val cam = camera ?: return false
        if (!torchAvailable) return false
        val future = try {
            cam.cameraControl.enableTorch(on)
        } catch (e: RuntimeException) {
            Log.w(TAG, "enableTorch failed", e)
            done(false)
            return true
        }
        future.addListener({
            val state = try {
                cam.cameraInfo.torchState.value == androidx.camera.core.TorchState.ON
            } catch (e: RuntimeException) {
                false
            }
            done(state)
            // Light level changed a lot: re-derive the motion-freeze shutter from fresh AE.
            exposure?.remeter()
        }, mainExecutor)
        return true
    }

    /** Re-runs auto exposure and re-applies the exposure mode. False if unbound. */
    @MainThread
    fun remeter(): Boolean {
        val controller = exposure ?: return false
        controller.remeter()
        return true
    }

    // ---- binding -----------------------------------------------------------------------------

    private fun bindInternal(
        provider: ProcessCameraProvider,
        previewView: PreviewView,
        params: CameraParams,
        processor: FrameProcessor,
    ): BindResult {
        val selector = CameraSelector.DEFAULT_BACK_CAMERA
        val hasCamera = try {
            provider.hasCamera(selector)
        } catch (e: CameraInfoUnavailableException) {
            false
        }
        if (!hasCamera) throw CameraStartException("noCamera", "This device has no back camera")
        val viewPort = previewView.viewPort
            ?: throw CameraStartException("noPreview", "The camera preview is not laid out")

        val cameraInfo = provider.getCameraInfo(selector)
        val c2Info = try {
            Camera2CameraInfo.from(cameraInfo)
        } catch (e: IllegalArgumentException) {
            null
        }
        val activeArray = c2Info?.characteristic(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE)
        activeArrayWidth = activeArray?.width() ?: 0
        activeArrayHeight = activeArray?.height() ?: 0
        val oisModes = c2Info?.characteristic(CameraCharacteristics.LENS_INFO_AVAILABLE_OPTICAL_STABILIZATION)
        val videoStabilizationModes =
            c2Info?.characteristic(CameraCharacteristics.CONTROL_AVAILABLE_VIDEO_STABILIZATION_MODES)

        metadata.clear()
        fpsMeter.reset()
        lastTransform = null

        val rotation = previewView.display?.rotation ?: Surface.ROTATION_0
        val resolutionSelector = ResolutionSelector.Builder()
            .setAspectRatioStrategy(AspectRatioStrategy.RATIO_16_9_FALLBACK_AUTO_STRATEGY)
            .setResolutionStrategy(
                ResolutionStrategy(
                    Size(params.resolution.width, params.resolution.height),
                    ResolutionStrategy.FALLBACK_RULE_CLOSEST_LOWER_THEN_HIGHER,
                ),
            )
            .build()

        // Never Preview.Builder.setTargetFrameRate: SessionConfig.setFrameRateRange owns the rate.
        val newPreview = Preview.Builder()
            .setResolutionSelector(resolutionSelector)
            .setTargetRotation(rotation)
            .build()

        val analysisBuilder = ImageAnalysis.Builder()
            .setResolutionSelector(resolutionSelector)
            .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_YUV_420_888)
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            // Buffer rows must stay in sensor readout order for rolling-shutter timing.
            .setOutputImageRotationEnabled(false)
            .setTargetRotation(rotation)
        Camera2Interop.Extender(analysisBuilder).apply {
            setSessionCaptureCallback(metadataCallback)
            // Stabilization warps geometry and drifts on a tripod. (Never CONTROL_AE_TARGET_FPS_RANGE here.)
            if (videoStabilizationModes == null ||
                CameraMetadata.CONTROL_VIDEO_STABILIZATION_MODE_OFF in videoStabilizationModes
            ) {
                setCaptureRequestOption(
                    CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE,
                    CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE_OFF,
                )
            }
            if (oisModes != null && CameraMetadata.LENS_OPTICAL_STABILIZATION_MODE_OFF in oisModes) {
                setCaptureRequestOption(
                    CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE,
                    CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE_OFF,
                )
            }
        }
        val newAnalysis = analysisBuilder.build()
        val newSession = FrameSession(processor)
        newAnalysis.setAnalyzer(analysisExecutor, newSession)
        // PreviewView's implementationMode (COMPATIBLE) is set before this, by the view factory.
        newPreview.setSurfaceProvider(previewView.surfaceProvider)

        val baseConfig = SessionConfig.Builder(newPreview, newAnalysis).setViewPort(viewPort).build()
        val supported = try {
            cameraInfo.getSupportedFrameRateRanges(baseConfig)
                .mapNotNull { r -> if (r.lower in 1..r.upper) FpsRange(r.lower, r.upper) else null }
        } catch (e: RuntimeException) {
            Log.w(TAG, "getSupportedFrameRateRanges failed", e)
            emptyList()
        }
        var selected = FrameRates.select(supported, params.targetFps)

        val boundCamera = try {
            val config = selected?.let {
                SessionConfig.Builder(newPreview, newAnalysis)
                    .setViewPort(viewPort)
                    .setFrameRateRange(Range(it.min, it.max))
                    .build()
            } ?: baseConfig
            provider.bindToLifecycle(lifecycleOwner, selector, config)
        } catch (e: IllegalArgumentException) {
            if (selected == null) throw e
            Log.w(TAG, "Binding at $selected fps failed, retrying with the default range", e)
            provider.unbindAll()
            selected = null
            provider.bindToLifecycle(lifecycleOwner, selector, baseConfig)
        }

        camera = boundCamera
        preview = newPreview
        analysis = newAnalysis
        session = newSession
        lastStateError = null
        val orientation = boundCamera.cameraInfo.sensorRotationDegrees
        sensorOrientation = orientation
        boundCamera.cameraInfo.cameraState.observe(lifecycleOwner, cameraStateObserver)

        val controller = ExposureController(
            camera = boundCamera,
            metadata = metadata,
            frameRate = selected?.max ?: DEFAULT_FPS,
            motionFreezeRequested = params.motionFreeze,
            lighting = params.lighting,
            mainExecutor = mainExecutor,
            mainHandler = mainHandler,
        )
        exposure = controller
        controller.start()

        displayManager?.registerDisplayListener(displayListener, mainHandler)
        previewView.addOnLayoutChangeListener(layoutListener)
        boundAspect = aspectOf(previewView)

        val result = BindResult(
            supportedRanges = FrameRates.sortedForReport(supported),
            selectedRange = selected,
            analysisSize = newAnalysis.resolutionInfo?.resolution,
            manualExposureSupported = controller.manualExposureSupported,
            sensorOrientation = orientation,
        )
        bindResult = result
        Log.i(TAG, "Bound: ranges=$supported selected=$selected size=${result.analysisSize} " +
            "exposure=${controller.capabilities} sensorOrientation=$orientation")
        return result
    }

    /** Detaches everything bound by [bindInternal]; keeps the target (provider, view, params). */
    private fun teardown() {
        session?.active?.set(false)
        session = null
        analysis?.clearAnalyzer()
        exposure?.release()
        exposure = null
        camera?.cameraInfo?.cameraState?.removeObserver(cameraStateObserver)
        displayManager?.unregisterDisplayListener(displayListener)
        boundPreview?.removeOnLayoutChangeListener(layoutListener)
        // Also after a failed bind attempt, which may leave use cases attached.
        try {
            provider?.unbindAll()
        } catch (e: RuntimeException) {
            Log.w(TAG, "unbindAll failed", e)
        }
        camera = null
        preview = null
        analysis = null
        lastStateError = null
        lastTransform = null
        boundAspect = 0.0
    }

    /** The view changed shape (e.g. the orientation lock arrived after binding): the crop is stale. */
    private fun rebind() {
        val provider = provider ?: return
        val view = boundPreview ?: return
        val params = params ?: return
        val processor = processor ?: return
        if (camera == null || view.viewPort == null) return
        listener.onCameraStateChanged("starting", "viewportChanged")
        teardown()
        try {
            bindResult = bindInternal(provider, view, params, processor)
            listener.onCameraStateChanged("running", null)
        } catch (e: Exception) {
            Log.e(TAG, "Rebind after a viewport change failed", e)
            unbind()
            listener.onCameraStateChanged("error", (e as? CameraStartException)?.code ?: "bindFailed")
        }
    }

    // ---- frames ------------------------------------------------------------------------------

    private inner class FrameSession(val processor: FrameProcessor) : ImageAnalysis.Analyzer {
        /** Cleared on unbind; frames already queued for this session are then only closed. */
        val active = AtomicBoolean(true)

        override fun analyze(image: ImageProxy) = analyzeFrame(image, this)
    }

    private fun analyzeFrame(image: ImageProxy, session: FrameSession) {
        try {
            if (!session.active.get()) return
            val info = image.imageInfo
            val timestamp = info.timestamp
            fpsMeter.onFrame(timestamp)
            val width = image.width
            val height = image.height
            val crop = image.cropRect
            val transform = FrameGeometry.transform(
                width, height, crop.left, crop.top, crop.right, crop.bottom, info.rotationDegrees,
            )
            lastTransform = transform
            val meta = metadata.lookup(timestamp)
            val skew = SensorMath.effectiveRollingShutterSkewNs(
                meta?.rollingShutterSkewNs ?: 0L, activeArrayWidth, activeArrayHeight, width, height,
            )
            val frame = FrameInfo(
                timestampNs = timestamp,
                exposureNs = meta?.exposureNs ?: 0L,
                rollingShutterSkewNs = skew,
                bufferWidth = width,
                bufferHeight = height,
            )
            val luma = image.planes[0]
            session.processor.process(luma.buffer, luma.rowStride, transform, frame)
        } catch (t: Throwable) {
            if (t is VirtualMachineError) throw t
            logFrameError(t)
        } finally {
            image.close()
        }
    }

    private fun logFrameError(t: Throwable) {
        val now = SystemClock.elapsedRealtime()
        if (now - lastFrameErrorLogMs < FRAME_ERROR_LOG_INTERVAL_MS) return
        lastFrameErrorLogMs = now
        Log.e(TAG, "Frame processing failed", t)
    }

    // ---- observers ---------------------------------------------------------------------------

    private val cameraStateObserver = Observer<CameraState> { state ->
        val error = state.error
        if (error != null) {
            if (lastStateError != error.code) {
                lastStateError = error.code
                listener.onCameraStateChanged("error", describeCameraError(error.code))
            }
        } else if (state.type == CameraState.Type.OPEN && lastStateError != null) {
            lastStateError = null
            // Exposure requests made while the camera was unavailable were cancelled: redo them.
            exposure?.remeter()
            listener.onCameraStateChanged("running", null)
        }
    }

    private val layoutListener = View.OnLayoutChangeListener { v, _, _, _, _, _, _, _, _ ->
        if (camera == null || rebindPending || boundAspect <= 0.0) return@OnLayoutChangeListener
        val aspect = aspectOf(v)
        if (aspect > 0.0 && abs(aspect / boundAspect - 1.0) > VIEWPORT_ASPECT_TOLERANCE) {
            rebindPending = true
            mainHandler.post {
                if (rebindPending) {
                    rebindPending = false
                    rebind()
                }
            }
        }
    }

    /** 180° flips keep the view size, so only the use cases' target rotation must follow. */
    private val displayListener = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(displayId: Int) = Unit
        override fun onDisplayRemoved(displayId: Int) = Unit
        override fun onDisplayChanged(displayId: Int) {
            val display = boundPreview?.display ?: return
            if (display.displayId != displayId) return
            val rotation = display.rotation
            preview?.setTargetRotation(rotation)
            analysis?.setTargetRotation(rotation)
        }
    }

    private fun currentZoomRatio(cam: Camera, requestedLinear: Float): Double {
        val state = cam.cameraInfo.zoomState.value ?: return 1.0
        if (abs(state.linearZoom - requestedLinear) <= 0.01f) return state.zoomRatio.toDouble()
        return ZoomMath.linearToRatio(requestedLinear.toDouble(), state.minZoomRatio.toDouble(), state.maxZoomRatio.toDouble())
    }

    private fun <T> Camera2CameraInfo.characteristic(key: CameraCharacteristics.Key<T>): T? = try {
        getCameraCharacteristic(key)
    } catch (e: RuntimeException) {
        null
    }

    private fun aspectOf(v: View): Double =
        if (v.width > 0 && v.height > 0) v.width.toDouble() / v.height else 0.0

    companion object {
        private const val TAG = "CameraController"
        const val DEFAULT_FPS = 30
        private const val VIEWPORT_ASPECT_TOLERANCE = 0.02
        private const val FRAME_ERROR_LOG_INTERVAL_MS = 5000L

        fun describeCameraError(code: Int): String = when (code) {
            CameraState.ERROR_CAMERA_IN_USE -> "cameraInUse"
            CameraState.ERROR_MAX_CAMERAS_IN_USE -> "maxCamerasInUse"
            CameraState.ERROR_OTHER_RECOVERABLE_ERROR -> "cameraRecoverableError"
            CameraState.ERROR_STREAM_CONFIG -> "streamConfig"
            CameraState.ERROR_CAMERA_DISABLED -> "cameraDisabled"
            CameraState.ERROR_CAMERA_FATAL_ERROR -> "cameraFatalError"
            CameraState.ERROR_DO_NOT_DISTURB_MODE_ENABLED -> "doNotDisturb"
            CameraState.ERROR_CAMERA_REMOVED -> "cameraRemoved"
            else -> "cameraError:$code"
        }
    }
}

/** CameraX's linear-zoom mapping (linear in the crop width), for reporting the resulting ratio. */
object ZoomMath {
    fun linearToRatio(linear: Double, minRatio: Double, maxRatio: Double): Double {
        if (!(minRatio > 0.0) || !(maxRatio >= minRatio)) return 1.0
        val l = linear.coerceIn(0.0, 1.0)
        if (l >= 1.0) return maxRatio
        if (l <= 0.0) return minRatio
        val cropAtMin = 1.0 / minRatio
        val cropAtMax = 1.0 / maxRatio
        val crop = cropAtMin + (cropAtMax - cropAtMin) * l
        return (1.0 / crop).coerceIn(minRatio, maxRatio)
    }
}
