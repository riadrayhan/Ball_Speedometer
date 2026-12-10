package com.riad.ball_speedometer.bridge

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.WindowManager
import androidx.annotation.MainThread
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.lifecycle.awaitInstance
import androidx.camera.view.PreviewView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.LifecycleOwner
import com.riad.ball_speedometer.camera.CameraController
import com.riad.ball_speedometer.camera.CameraParams
import com.riad.ball_speedometer.camera.CameraStartException
import com.riad.ball_speedometer.camera.FrameGeometry
import com.riad.ball_speedometer.camera.FrameProcessor
import com.riad.ball_speedometer.camera.GravitySensor
import com.riad.ball_speedometer.engine.Measurement
import com.riad.ball_speedometer.engine.Sport
import com.riad.ball_speedometer.engine.SportProfile
import com.riad.ball_speedometer.vision.FramePipeline
import com.riad.ball_speedometer.vision.PipelineListener
import com.riad.ball_speedometer.vision.PipelineStats
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import org.opencv.android.OpenCVLoader
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException

/**
 * Native side of the platform channel contract (docs/ARCHITECTURE.md §6): MethodChannel
 * [METHOD_CHANNEL], EventChannel [EVENT_CHANNEL] and the camera preview platform view
 * [PREVIEW_VIEW_TYPE]. Create with [register] from `configureFlutterEngine`; call [dispose] when
 * the engine is cleaned up.
 *
 * Threads: channel calls, replies, events, view access and camera binding on the main thread;
 * frames on one analysis thread ([analysisExecutor]); capture metadata on the camera thread;
 * video work on [VideoBridge]'s thread.
 */
class SpeedPlugin private constructor(
    private val activity: Activity,
    private val lifecycleOwner: LifecycleOwner,
    flutterEngine: FlutterEngine,
) : MethodChannel.MethodCallHandler, CameraPreviewFactory.Host {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val scope = MainScope()
    private val events = EventEmitter(mainHandler)
    private val permission = CameraPermission(activity)
    private val analysisExecutor: ExecutorService = Executors.newSingleThreadExecutor { r ->
        Thread(r, "speed-analysis").apply { isDaemon = true }
    }
    private val camera = CameraController(activity, lifecycleOwner, analysisExecutor, CameraStateForwarder())
    private val gravity = GravitySensor(activity)
    private val video = VideoBridge(activity, events)
    private val messenger = flutterEngine.dartExecutor.binaryMessenger
    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL)
    private val previewFactory = CameraPreviewFactory(this)

    private var currentPreview: PreviewView? = null
    private var pipeline: FramePipeline? = null
    private var engineProfile: SportProfile = SportProfile.forSport(Sport.CRICKET_BOWLING)
    private var engineSensitivity = DEFAULT_SENSITIVITY
    private var detectionEnabled: Boolean? = null
    private var startJob: Job? = null
    private var pendingStart: MethodChannel.Result? = null
    private var openCvReady = false
    private var cameraRunning = false
    private var pausedByLifecycle = false
    private var disposed = false

    private val lifecycleObserver = LifecycleEventObserver { _, event ->
        when (event) {
            Lifecycle.Event.ON_STOP -> if (cameraRunning) {
                // CameraX closes the camera with the activity; the sensors need not keep running.
                gravity.stop()
                pausedByLifecycle = true
            }
            Lifecycle.Event.ON_START -> if (pausedByLifecycle) {
                pausedByLifecycle = false
                if (cameraRunning) {
                    gravity.start()
                    // The scene may have changed while away: meter again once frames flow.
                    camera.remeter()
                }
            }
            Lifecycle.Event.ON_DESTROY -> dispose()
            else -> Unit
        }
    }

    private fun attach(flutterEngine: FlutterEngine) {
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(events)
        val registered = flutterEngine.platformViewsController.registry
            .registerViewFactory(PREVIEW_VIEW_TYPE, previewFactory)
        if (!registered) Log.w(TAG, "Platform view '$PREVIEW_VIEW_TYPE' was already registered on this engine")
        lifecycleOwner.lifecycle.addObserver(lifecycleObserver)
    }

    /** Forwarded from the activity. */
    fun onRequestPermissionsResult(requestCode: Int) {
        if (!disposed) permission.onRequestPermissionsResult(requestCode)
    }

    /** Stops the camera and every background thread. Idempotent; main thread. */
    @MainThread
    fun dispose() {
        if (disposed) return
        disposed = true
        lifecycleOwner.lifecycle.removeObserver(lifecycleObserver)
        methodChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        cancelPendingStart()
        teardownCamera()
        releasePipeline()
        events.dispose()
        permission.dispose()
        video.dispose()
        // Queued work (the pipeline release above) still runs; nothing new is accepted.
        analysisExecutor.shutdown()
        scope.cancel()
    }

    // ---- MethodChannel -----------------------------------------------------------------------

    override fun onMethodCall(call: MethodCall, rawResult: MethodChannel.Result) {
        val result = MainThreadResult(rawResult, mainHandler, call.method)
        if (disposed) {
            result.error("disposed", "The plugin was disposed", null)
            return
        }
        try {
            val args = Args.of(call.arguments)
            when (call.method) {
                "cameraPermissionStatus" -> result.success(permission.status())
                "requestCameraPermission" -> permission.request { status -> result.success(status) }
                "openAppSettings" -> {
                    openAppSettings()
                    result.success(null)
                }
                "startCamera" -> startCamera(CameraParams.fromArgs(call.arguments as? Map<*, *>), result)
                "stopCamera" -> {
                    stopCamera()
                    result.success(null)
                }
                "configureEngine" -> configureEngine(args, result)
                "setCalibration" -> setCalibration(args, result)
                "clearCalibration" -> {
                    pipeline?.clearCalibration()
                    camera.exposure?.resetBrightnessReference()
                    result.success(null)
                }
                "setDetectionEnabled" -> {
                    val enabled = args.bool("enabled")
                    detectionEnabled = enabled
                    pipeline?.setEnabled(enabled)
                    // The pipeline's brightness switches between ROI and full frame with detection.
                    camera.exposure?.resetBrightnessReference()
                    result.success(null)
                }
                "setZoom" -> setZoom(args, result)
                "setTorch" -> setTorch(args, result)
                "focusAt" -> {
                    camera.focusAt(args.double("x"), args.double("y"))
                    result.success(null)
                }
                "remeter" -> {
                    camera.remeter()
                    result.success(null)
                }
                "videoOpen" -> video.open(args, result)
                "videoFrame" -> video.frame(args, result)
                "videoAnalyze" -> video.analyze(args, result)
                "videoCancel" -> video.cancel(result)
                "videoClose" -> video.close(result)
                else -> result.notImplemented()
            }
        } catch (e: IllegalArgumentException) {
            result.error("invalidArgs", e.message, null)
        } catch (t: Throwable) {
            if (t is VirtualMachineError) throw t
            Log.e(TAG, "${call.method} failed", t)
            result.error("internal", t.message ?: t.javaClass.simpleName, null)
        }
    }

    private fun openAppSettings() {
        val details = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null))
        try {
            activity.startActivity(details)
        } catch (e: ActivityNotFoundException) {
            activity.startActivity(Intent(Settings.ACTION_SETTINGS))
        }
    }

    private fun configureEngine(args: Args, result: MethodChannel.Result) {
        val sport = Sport.fromKey(args.string("sport"))
        val sensitivity = args.double("sensitivity")
        require(sensitivity in 0.0..1.0) { "'sensitivity' must be within 0..1, was $sensitivity" }
        val diameter = args.optDouble("ballDiameterM")
        require(diameter == null || diameter > 0.0) { "'ballDiameterM' must be positive" }
        val profile = SportProfile.forSport(sport, diameter)
        engineProfile = profile
        engineSensitivity = sensitivity
        pipeline?.configure(profile, sensitivity)
        result.success(null)
    }

    private fun setCalibration(args: Args, result: MethodChannel.Result) {
        val points = ChannelMaps.parsePoints(args.raw("points"), dims = 3)
        val p = pipeline
        if (p == null) {
            result.success(ChannelMaps.calibrationError("noFrame"))
            return
        }
        val down = camera.sensorOrientation?.let { gravity.downVectorInBuffer(it) }
        val outcome = p.setCalibration(points, down)
        if (outcome.ok) camera.exposure?.resetBrightnessReference()
        result.success(ChannelMaps.calibration(outcome))
    }

    private fun setZoom(args: Args, result: MethodChannel.Result) {
        val linear = args.double("linear")
        val started = camera.setZoom(linear) { ratio -> result.success(ChannelMaps.zoomResult(ratio)) }
        if (!started) result.error("cameraNotRunning", "The camera is not running", null)
    }

    private fun setTorch(args: Args, result: MethodChannel.Result) {
        val on = args.bool("on")
        val started = camera.setTorch(on) { state -> result.success(ChannelMaps.torchResult(state, camera.torchAvailable)) }
        if (!started) {
            if (!camera.isBound) {
                result.error("cameraNotRunning", "The camera is not running", null)
            } else {
                result.success(ChannelMaps.torchResult(on = false, available = false))
            }
        }
    }

    // ---- camera start / stop -----------------------------------------------------------------

    private fun startCamera(params: CameraParams, result: MethodChannel.Result) {
        if (!permission.isGranted()) {
            result.error("permissionDenied", "Camera permission is not granted", null)
            return
        }
        // A new start replaces a pending one and restarts a running camera with the new settings.
        cancelPendingStart()
        if (camera.isBound) teardownCamera()
        pendingStart = result
        events.emit(ChannelMaps.cameraState(ChannelMaps.STATE_STARTING))
        startJob = scope.launch {
            try {
                val reply = runStart(params)
                if (pendingStart === result) pendingStart = null
                result.success(reply)
            } catch (e: CancellationException) {
                // Cancelled by stopCamera / a newer start: the canceller already replied.
                if (!isActive) throw e
                // A cancelled CameraX future inside an active start is a plain failure.
                failStart(result, "cameraUnavailable", e.message ?: "CameraX request was cancelled", e)
            } catch (e: CameraStartException) {
                failStart(result, e.code, e.message ?: e.code, e)
            } catch (t: Throwable) {
                if (t is VirtualMachineError) throw t
                failStart(result, "startFailed", t.message ?: t.javaClass.simpleName, t)
            }
        }
    }

    private suspend fun runStart(params: CameraParams): Map<String, Any> {
        awaitPreview() ?: throw CameraStartException("noPreview", "The camera preview is not on screen")
        if (!openCvReady) {
            openCvReady = withContext(Dispatchers.Default) { loadOpenCv() }
            if (!openCvReady) throw CameraStartException("opencvUnavailable", "OpenCV could not be loaded")
        }
        val provider = try {
            ProcessCameraProvider.awaitInstance(activity.applicationContext)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            throw CameraStartException("cameraUnavailable", e.message ?: "CameraX failed to initialize", e)
        }
        // The view may have been replaced while CameraX initialized.
        val view = awaitPreview() ?: throw CameraStartException("noPreview", "The camera preview is not on screen")
        val processor = ensurePipeline()
        val bound = camera.bind(provider, view, params, processor)
        cameraRunning = true
        gravity.start()
        setKeepScreenOn(true)

        // Report the frame rate the timestamps show, not the configured one.
        withTimeoutOrNull(FPS_PROBE_TIMEOUT_MS) {
            while (camera.fpsMeter.samples < FPS_PROBE_SAMPLES) delay(POLL_MS)
        }
        val measured = camera.fpsMeter.fps
        val fps = if (measured > 0.0) Math.round(measured).toInt() else bound.nominalFps
        val transform = camera.lastTransform
        val resolution = when {
            transform != null -> FrameGeometry.sizeLabel(transform.bufferWidth, transform.bufferHeight)
            bound.analysisSize != null -> FrameGeometry.sizeLabel(bound.analysisSize.width, bound.analysisSize.height)
            else -> FrameGeometry.sizeLabel(params.resolution.width, params.resolution.height)
        }
        val viewAspect = transform?.viewAspect
            ?: if (view.height > 0) view.width.toDouble() / view.height else 0.0
        events.emit(
            ChannelMaps.cameraState(
                ChannelMaps.STATE_RUNNING,
                fps = fps,
                resolution = resolution,
                manualExposure = bound.manualExposureSupported,
            ),
        )
        return ChannelMaps.startResult(
            fps, resolution, bound.manualExposureSupported, bound.supportedRanges, viewAspect, camera.torchAvailable,
        )
    }

    /** Waits up to [PREVIEW_WAIT_MS] for a registered preview that is attached and laid out. */
    private suspend fun awaitPreview(): PreviewView? = withTimeoutOrNull(PREVIEW_WAIT_MS) {
        var ready: PreviewView? = null
        while (ready == null) {
            val v = currentPreview
            if (v != null && v.isAttachedToWindow && v.width > 0 && v.height > 0 && v.viewPort != null) {
                ready = v
            } else {
                delay(POLL_MS)
            }
        }
        ready
    }

    private fun loadOpenCv(): Boolean = try {
        OpenCVLoader.initLocal()
    } catch (e: UnsatisfiedLinkError) {
        Log.e(TAG, "OpenCV native library missing", e)
        false
    }

    private fun failStart(result: MethodChannel.Result, code: String, message: String, cause: Throwable) {
        Log.e(TAG, "startCamera failed: $code", cause)
        if (pendingStart === result) pendingStart = null
        startJob = null
        teardownCamera()
        releasePipeline()
        events.emit(ChannelMaps.cameraState(ChannelMaps.STATE_ERROR, message = code))
        result.error(code, message, null)
    }

    private fun cancelPendingStart() {
        val job = startJob
        startJob = null
        val pending = pendingStart
        pendingStart = null
        job?.cancel()
        pending?.error("cancelled", "startCamera was superseded or the camera was stopped", null)
    }

    private fun stopCamera() {
        cancelPendingStart()
        teardownCamera()
        releasePipeline()
        events.emit(ChannelMaps.cameraState(ChannelMaps.STATE_STOPPED))
    }

    private fun teardownCamera() {
        camera.unbind()
        gravity.stop()
        setKeepScreenOn(false)
        cameraRunning = false
        pausedByLifecycle = false
    }

    private fun ensurePipeline(): FrameProcessor {
        val debuggable = (activity.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        val p = pipeline ?: FramePipeline(LivePipelineListener(), diagnostics = debuggable).also { created ->
            try {
                created.configure(engineProfile, engineSensitivity)
                detectionEnabled?.let { created.setEnabled(it) }
            } catch (t: Throwable) {
                if (t is VirtualMachineError) throw t
                created.release()
                throw CameraStartException("pipelineError", t.message ?: t.javaClass.simpleName, t)
            }
            pipeline = created
        }
        return FrameProcessor { y, rowStride, transform, frame -> p.process(y, rowStride, transform, frame) }
    }

    /**
     * Releases the live pipeline on the analysis thread, after any frame it is still processing
     * (the camera is already unbound, so no new frames reach it).
     */
    private fun releasePipeline() {
        val p = pipeline ?: return
        pipeline = null
        val release = Runnable {
            try {
                p.release()
            } catch (t: Throwable) {
                if (t is VirtualMachineError) throw t
                Log.w(TAG, "FramePipeline.release failed", t)
            }
        }
        try {
            analysisExecutor.execute(release)
        } catch (e: RejectedExecutionException) {
            release.run()
        }
    }

    private fun setKeepScreenOn(on: Boolean) {
        val window = activity.window ?: return
        if (on) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    // ---- preview views -----------------------------------------------------------------------

    override fun onPreviewCreated(view: PreviewView) {
        if (disposed) return
        currentPreview = view
    }

    override fun onPreviewDisposed(view: PreviewView) {
        if (currentPreview === view) currentPreview = null
        if (disposed) return
        if (camera.boundPreview === view) stopCamera()
    }

    // ---- listeners ---------------------------------------------------------------------------

    private inner class CameraStateForwarder : CameraController.Listener {
        override fun onCameraStateChanged(state: String, message: String?) {
            if (disposed) return
            if (state == ChannelMaps.STATE_ERROR && !camera.isBound) {
                // The controller gave up (rebind failed): finish the stop on our side too.
                teardownCamera()
                releasePipeline()
            }
            val running = state == ChannelMaps.STATE_RUNNING
            val bound = camera.bindResult
            events.emit(
                ChannelMaps.cameraState(
                    state,
                    message = message,
                    fps = if (running) currentFps(bound?.nominalFps) else null,
                    resolution = if (running) camera.lastTransform?.let {
                        FrameGeometry.sizeLabel(it.bufferWidth, it.bufferHeight)
                    } else null,
                    manualExposure = if (running) bound?.manualExposureSupported else null,
                ),
            )
        }

        private fun currentFps(nominal: Int?): Int? {
            val measured = camera.fpsMeter.fps
            return if (measured > 0.0) Math.round(measured).toInt() else nominal
        }
    }

    /** Live pipeline → events. Called on the analysis thread. */
    private inner class LivePipelineListener : PipelineListener {
        private val statsLimiter = RateLimiter(STATS_INTERVAL_NS)

        override fun onTrack(pointsView: List<DoubleArray>, confirmed: Boolean) = events.track(pointsView, confirmed)

        override fun onMeasurement(m: Measurement, trackView: List<DoubleArray>) =
            events.emit(ChannelMaps.measurementEvent(m, trackView))

        override fun onRejected(reason: String, detail: String) = events.emit(ChannelMaps.rejected(reason, detail))

        override fun onStats(stats: PipelineStats) {
            if (!statsLimiter.tryAcquire(System.nanoTime())) return
            val exposure = camera.exposure
            exposure?.onBrightness(stats.brightness, stats.tracking)
            if (!events.isListening) return
            val orientation = camera.sensorOrientation
            val rotation = camera.lastTransform?.rotationDegrees
            val roll = if (orientation != null && rotation != null) gravity.rollDegrees(orientation, rotation) else null
            events.emit(ChannelMaps.stats(stats, camera.fpsMeter.fps, exposure?.stats(), roll, gravity.pitchDegrees()))
        }
    }

    companion object {
        const val METHOD_CHANNEL = "com.riad.ball_speedometer/speed"
        const val EVENT_CHANNEL = "com.riad.ball_speedometer/speed_events"
        const val PREVIEW_VIEW_TYPE = "com.riad.ball_speedometer/camera_preview"

        private const val TAG = "SpeedPlugin"
        private const val DEFAULT_SENSITIVITY = 0.5
        private const val PREVIEW_WAIT_MS = 3000L
        private const val POLL_MS = 30L
        private const val FPS_PROBE_TIMEOUT_MS = 2000L
        private const val FPS_PROBE_SAMPLES = 10
        private const val STATS_INTERVAL_NS = 500_000_000L

        /** Creates the plugin and registers its channels and platform view on [flutterEngine]. */
        fun <A> register(activity: A, flutterEngine: FlutterEngine): SpeedPlugin
            where A : Activity, A : LifecycleOwner =
            SpeedPlugin(activity, activity, flutterEngine).also { it.attach(flutterEngine) }
    }
}
