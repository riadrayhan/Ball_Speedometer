package com.riad.ball_speedometer.bridge

import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Wraps a MethodChannel reply so it is delivered exactly once and always on the main thread,
 * whichever thread finishes the work. Later replies are dropped with a warning.
 */
class MainThreadResult(
    private val delegate: MethodChannel.Result,
    private val mainHandler: Handler,
    private val method: String,
) : MethodChannel.Result {
    private val replied = AtomicBoolean(false)

    val isReplied: Boolean get() = replied.get()

    override fun success(result: Any?) = reply { delegate.success(result) }

    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) =
        reply { delegate.error(errorCode, errorMessage, errorDetails) }

    override fun notImplemented() = reply { delegate.notImplemented() }

    private fun reply(block: () -> Unit) {
        if (!replied.compareAndSet(false, true)) {
            Log.w(TAG, "Dropping a second reply to '$method'")
            return
        }
        if (Looper.myLooper() == mainHandler.looper) {
            deliver(block)
        } else {
            mainHandler.post { deliver(block) }
        }
    }

    private fun deliver(block: () -> Unit) {
        try {
            block()
        } catch (e: RuntimeException) {
            // The engine may already be detached (activity finishing); nothing is listening then.
            Log.w(TAG, "Reply to '$method' could not be delivered", e)
        }
    }

    private companion object {
        const val TAG = "SpeedPlugin"
    }
}
