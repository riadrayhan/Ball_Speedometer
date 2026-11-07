package com.riad.ball_speedometer.bridge

import android.os.Handler
import android.os.SystemClock
import android.util.Log
import io.flutter.plugin.common.EventChannel
import java.util.concurrent.atomic.AtomicReference

/**
 * The `speed_events` EventChannel. [emit] may be called from any thread; every EventSink call is
 * posted to the main thread in call order, and events are dropped while Dart is not listening.
 * Track updates are coalesced to at most [TRACK_INTERVAL_MS]; an empty track (overlay clear) is
 * never coalesced away.
 */
class EventEmitter(private val mainHandler: Handler) : EventChannel.StreamHandler {
    private var sink: EventChannel.EventSink? = null

    @Volatile
    private var listening = false

    @Volatile
    private var disposed = false

    private val pendingTrack = AtomicReference<Map<String, Any>?>(null)
    private var flushScheduled = false
    private var lastTrackMs = 0L
    private val flushTrack = Runnable {
        flushScheduled = false
        val event = pendingTrack.getAndSet(null) ?: return@Runnable
        lastTrackMs = SystemClock.uptimeMillis()
        deliver(event)
    }
    private val requestFlush = Runnable {
        if (flushScheduled || pendingTrack.get() == null) return@Runnable
        flushScheduled = true
        val wait = lastTrackMs + TRACK_INTERVAL_MS - SystemClock.uptimeMillis()
        if (wait <= 0L) flushTrack.run() else mainHandler.postDelayed(flushTrack, wait)
    }

    /** True while Dart listens; lets producers skip building events nobody will receive. */
    val isListening: Boolean get() = listening && !disposed

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        sink = events
        listening = true
    }

    override fun onCancel(arguments: Any?) {
        listening = false
        sink = null
        pendingTrack.set(null)
    }

    fun emit(event: Map<String, Any?>) {
        if (!isListening) return
        mainHandler.post { deliver(event) }
    }

    /** `track` event; any thread. */
    fun track(pointsView: List<DoubleArray>, confirmed: Boolean) {
        if (!isListening) return
        val event = ChannelMaps.track(pointsView, confirmed)
        if (pointsView.isEmpty()) {
            // Drop a not-yet-flushed update of the finished track; the clear itself always goes out.
            pendingTrack.set(null)
            mainHandler.post { deliver(event) }
            return
        }
        pendingTrack.set(event)
        mainHandler.post(requestFlush)
    }

    fun dispose() {
        disposed = true
        listening = false
        pendingTrack.set(null)
        mainHandler.removeCallbacks(flushTrack)
        mainHandler.removeCallbacks(requestFlush)
        sink = null
    }

    private fun deliver(event: Map<String, Any?>) {
        if (disposed) return
        val s = sink ?: return
        try {
            s.success(event)
        } catch (e: RuntimeException) {
            Log.w(TAG, "Event could not be delivered", e)
        }
    }

    private companion object {
        const val TAG = "SpeedPlugin"

        /** ≤ 30 Hz overlay updates. */
        const val TRACK_INTERVAL_MS = 33L
    }
}
