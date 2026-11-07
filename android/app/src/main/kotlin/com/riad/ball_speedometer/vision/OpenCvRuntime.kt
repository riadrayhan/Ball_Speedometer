package com.riad.ball_speedometer.vision

import android.util.Log
import org.opencv.android.OpenCVLoader

/**
 * Loads the OpenCV native library exactly once. Every class in this package that creates a Mat
 * calls [ensureLoaded] first, so it does not matter which component (plugin, pipeline, video
 * analyzer, test) touches OpenCV first.
 */
internal object OpenCvRuntime {
    private const val TAG = "OpenCvRuntime"

    private val loaded: Boolean by lazy {
        try {
            OpenCVLoader.initLocal().also { ok -> if (!ok) Log.e(TAG, "OpenCVLoader.initLocal() returned false") }
        } catch (e: UnsatisfiedLinkError) {
            Log.e(TAG, "OpenCV native library could not be loaded", e)
            false
        }
    }

    /** True when OpenCV is usable in this process. */
    fun ensureLoaded(): Boolean = loaded
}
