package com.riad.ball_speedometer.camera

import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.CaptureResult
import android.hardware.camera2.TotalCaptureResult

/**
 * Per-frame capture-result metadata keyed by SENSOR_TIMESTAMP (== ImageProxy.imageInfo.timestamp).
 * Written on the camera thread, read on the analysis thread; every access is synchronized and
 * O(1). Capture results may arrive after their image, so [lookup] falls back to the newest entry
 * (exposure / skew are constant under manual exposure and change slowly under AE).
 */
class FrameMetadataStore(private val capacity: Int = DEFAULT_CAPACITY) {
    init {
        require(capacity > 0) { "capacity must be positive" }
    }

    /** One capture result. Optional Camera2 keys that the HAL did not report are 0 (= unknown). */
    data class Meta(
        val timestampNs: Long,
        val exposureNs: Long,
        val frameDurationNs: Long,
        val rollingShutterSkewNs: Long,
        val iso: Int,
    )

    private val lock = Any()
    private val entries = object : LinkedHashMap<Long, Meta>(capacity * 2, 0.75f, false) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Long, Meta>): Boolean = size > capacity
    }
    private var newest: Meta? = null
    private var recorded = 0L

    fun record(meta: Meta) {
        synchronized(lock) {
            entries[meta.timestampNs] = meta
            val n = newest
            if (n == null || meta.timestampNs >= n.timestampNs) newest = meta
            recorded++
        }
    }

    /** The result for exactly [timestampNs], or null if it has not arrived (or was evicted). */
    fun exact(timestampNs: Long): Meta? = synchronized(lock) { entries[timestampNs] }

    /** The result for [timestampNs] if known, otherwise the newest result, or null if none yet. */
    fun lookup(timestampNs: Long): Meta? = synchronized(lock) { entries[timestampNs] ?: newest }

    /** Newest capture result by sensor timestamp. */
    val latest: Meta? get() = synchronized(lock) { newest }

    /** Total results recorded since the last [clear] (monotonic; lets callers wait for N new frames). */
    val recordedCount: Long get() = synchronized(lock) { recorded }

    val size: Int get() = synchronized(lock) { entries.size }

    fun clear() {
        synchronized(lock) {
            entries.clear()
            newest = null
            recorded = 0L
        }
    }

    companion object {
        const val DEFAULT_CAPACITY = 128
    }
}

/**
 * Session capture callback registered through Camera2Interop. It runs on the camera thread with a
 * direct executor, so it only copies five optional keys into the store.
 */
class FrameMetadataCaptureCallback(private val store: FrameMetadataStore) : CameraCaptureSession.CaptureCallback() {
    override fun onCaptureCompleted(
        session: CameraCaptureSession,
        request: CaptureRequest,
        result: TotalCaptureResult,
    ) {
        val timestamp = result.get(CaptureResult.SENSOR_TIMESTAMP) ?: return
        store.record(
            FrameMetadataStore.Meta(
                timestampNs = timestamp,
                exposureNs = result.get(CaptureResult.SENSOR_EXPOSURE_TIME) ?: 0L,
                frameDurationNs = result.get(CaptureResult.SENSOR_FRAME_DURATION) ?: 0L,
                rollingShutterSkewNs = result.get(CaptureResult.SENSOR_ROLLING_SHUTTER_SKEW) ?: 0L,
                iso = result.get(CaptureResult.SENSOR_SENSITIVITY) ?: 0,
            ),
        )
    }
}
