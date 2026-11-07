package com.riad.ball_speedometer.bridge

import android.content.Context
import android.util.Log
import com.riad.ball_speedometer.engine.Sport
import com.riad.ball_speedometer.engine.SportProfile
import com.riad.ball_speedometer.video.VideoAnalyzer
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.CopyOnWriteArraySet
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.atomic.AtomicBoolean

/**
 * The `video*` channel methods. Every call runs on one background thread against ONE
 * [VideoAnalyzer] (it is not thread-safe and blocks), so calls execute in arrival order.
 * `videoCancel` is answered immediately and flips the cancel flag the running analysis polls.
 */
class VideoBridge(context: Context, private val events: EventEmitter) {
    private val appContext = context.applicationContext
    private val executor: ExecutorService = Executors.newSingleThreadExecutor { r ->
        Thread(r, "speed-video").apply { isDaemon = true }
    }

    /** Created and used only on [executor]. */
    private var analyzer: VideoAnalyzer? = null
    private val cancelFlags = CopyOnWriteArraySet<AtomicBoolean>()

    @Volatile
    private var disposed = false

    fun open(args: Args, result: MethodChannel.Result) {
        val path = args.string("path")
        require(path.isNotBlank()) { "'path' must not be empty" }
        run(result) { ChannelMaps.videoInfo(analyzer().open(path)) }
    }

    fun frame(args: Args, result: MethodChannel.Result) {
        val index = args.int("index")
        val maxWidth = args.int("maxWidth")
        require(index >= 0) { "'index' must be >= 0" }
        require(maxWidth > 0) { "'maxWidth' must be positive" }
        run(result) {
            analyzer().frameJpeg(index, maxWidth)
                ?: throw VideoCallException("frameUnavailable", "Frame $index could not be extracted")
        }
    }

    fun analyze(args: Args, result: MethodChannel.Result) {
        val points = ChannelMaps.parsePoints(args.raw("points"), dims = 3)
        val profile = SportProfile.forSport(Sport.fromKey(args.string("sport")), args.optDouble("ballDiameterM"))
        val sensitivity = args.double("sensitivity").coerceIn(0.0, 1.0)
        val captureFps = args.double("captureFps")
        require(captureFps > 0.0) { "'captureFps' must be positive" }
        val startIndex = args.int("startIndex")
        val endIndex = args.int("endIndex")
        require(startIndex >= 0 && endIndex >= startIndex) { "invalid frame range $startIndex..$endIndex" }

        val cancelled = AtomicBoolean(false)
        cancelFlags += cancelled
        val progressLimiter = RateLimiter(PROGRESS_INTERVAL_NS)
        run(result, onFinish = { cancelFlags -= cancelled }) {
            val outcome = analyzer().analyze(
                pointsView = points,
                profile = profile,
                sensitivity = sensitivity,
                captureFps = captureFps,
                startIndex = startIndex,
                endIndex = endIndex,
                progress = { p ->
                    if (p >= 1.0 || progressLimiter.tryAcquire(System.nanoTime())) events.emit(ChannelMaps.videoProgress(p))
                },
                cancelled = { cancelled.get() || disposed },
            )
            ChannelMaps.videoOutcome(outcome)
        }
    }

    fun cancel(result: MethodChannel.Result) {
        cancelAll()
        result.success(null)
    }

    fun close(result: MethodChannel.Result) {
        cancelAll()
        run(result) {
            analyzer?.close()
            null
        }
    }

    /** Cancels running work, closes the video and stops the thread (queued calls still finish). */
    fun dispose() {
        if (disposed) return
        disposed = true
        cancelAll()
        try {
            executor.execute {
                try {
                    analyzer?.close()
                } catch (t: Throwable) {
                    if (t is VirtualMachineError) throw t
                    Log.w(TAG, "VideoAnalyzer.close failed", t)
                }
                analyzer = null
            }
        } catch (e: RejectedExecutionException) {
            Log.w(TAG, "Video executor already stopped", e)
        }
        executor.shutdown()
    }

    private fun cancelAll() {
        cancelFlags.forEach { it.set(true) }
    }

    private fun analyzer(): VideoAnalyzer = analyzer ?: VideoAnalyzer(appContext).also { analyzer = it }

    private fun run(result: MethodChannel.Result, onFinish: () -> Unit = {}, block: () -> Any?) {
        if (disposed) {
            onFinish()
            result.error("disposed", "The plugin was disposed", null)
            return
        }
        try {
            executor.execute {
                try {
                    result.success(block())
                } catch (e: VideoCallException) {
                    result.error(e.code, e.message, null)
                } catch (t: Throwable) {
                    if (t is VirtualMachineError) throw t
                    Log.e(TAG, "Video call failed", t)
                    result.error("videoError", t.message ?: t.javaClass.simpleName, null)
                } finally {
                    onFinish()
                }
            }
        } catch (e: RejectedExecutionException) {
            onFinish()
            result.error("disposed", "The plugin was disposed", null)
        }
    }

    private class VideoCallException(val code: String, message: String) : Exception(message)

    private companion object {
        const val TAG = "VideoBridge"

        /** ≈10 Hz progress events. */
        const val PROGRESS_INTERVAL_NS = 100_000_000L
    }
}
