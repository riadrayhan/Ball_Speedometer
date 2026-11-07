package com.riad.ball_speedometer.bridge

import com.riad.ball_speedometer.camera.ExposureStats
import com.riad.ball_speedometer.camera.FpsRange
import com.riad.ball_speedometer.engine.Measurement
import com.riad.ball_speedometer.video.VideoAnalyzer
import com.riad.ball_speedometer.vision.CalibrationOutcome
import com.riad.ball_speedometer.vision.PipelineStats

/**
 * Native → Dart value conversion for the platform channel (docs/ARCHITECTURE.md §6). Pure, so it
 * is JVM-tested. Only StandardMessageCodec types are produced (Map, List, String, Double, Int,
 * Boolean, null). Optional values marked `?` in §6 are omitted when absent; numbers that are not
 * finite never cross the channel.
 */
object ChannelMaps {
    const val EVENT_CAMERA_STATE = "cameraState"
    const val EVENT_STATS = "stats"
    const val EVENT_TRACK = "track"
    const val EVENT_MEASUREMENT = "measurement"
    const val EVENT_REJECTED = "rejected"
    const val EVENT_VIDEO_PROGRESS = "videoProgress"

    const val STATE_STARTING = "starting"
    const val STATE_RUNNING = "running"
    const val STATE_STOPPED = "stopped"
    const val STATE_ERROR = "error"

    // ---- arguments ---------------------------------------------------------------------------

    /**
     * Parses `[[nx, ny, meters], ...]` (or `[[nx, ny], ...]` with [dims] = 2). Each entry must be
     * a list of at least [dims] finite numbers; extra elements are ignored.
     */
    fun parsePoints(raw: Any?, dims: Int, key: String = "points"): List<DoubleArray> {
        require(dims >= 1) { "dims must be positive" }
        val list = raw as? List<*> ?: throw IllegalArgumentException("'$key' must be a list of points")
        return list.mapIndexed { i, entry ->
            val p = entry as? List<*> ?: throw IllegalArgumentException("$key[$i] must be a list")
            require(p.size >= dims) { "$key[$i] needs $dims numbers, has ${p.size}" }
            DoubleArray(dims) { k ->
                val n = p[k] as? Number ?: throw IllegalArgumentException("$key[$i][$k] must be a number")
                n.toDouble().also { require(it.isFinite()) { "$key[$i][$k] must be finite" } }
            }
        }
    }

    // ---- values ------------------------------------------------------------------------------

    /** View-normalized points as `[[nx, ny], ...]`; malformed / non-finite points are dropped. */
    fun points(pointsView: List<DoubleArray>): List<List<Double>> =
        pointsView.mapNotNull { p ->
            if (p.size >= 2 && p[0].isFinite() && p[1].isFinite()) listOf(p[0], p[1]) else null
        }

    /** MeasurementMap of §6; [trackView] replaces the engine's buffer-space track. */
    fun measurement(m: Measurement, trackView: List<DoubleArray>): Map<String, Any> {
        val map = LinkedHashMap<String, Any>()
        map["speedKmh"] = finite(m.speedKmh)
        map["releaseSpeedKmh"] = finite(m.releaseSpeedKmh)
        map["averageSpeedKmh"] = finite(m.averageSpeedKmh)
        map.putFinite("endSpeedKmh", m.endSpeedKmh)
        map.putFinite("postBounceSpeedKmh", m.postBounceSpeedKmh)
        map["confidence"] = finite(m.confidence).coerceIn(0.0, 1.0)
        map["errorMarginKmh"] = finite(m.errorMarginKmh)
        map["pointsUsed"] = m.pointsUsed
        map["fps"] = finite(m.fps)
        map["flightTimeMs"] = finite(m.flightTimeMs)
        map["distanceM"] = finite(m.distanceM)
        m.bounceIndex?.let { map["bounceIndex"] = it }
        map.putFinite("releaseHeightM", m.releaseHeightM)
        map["track"] = points(trackView)
        map["warnings"] = m.warnings.toList()
        return map
    }

    fun calibration(o: CalibrationOutcome): Map<String, Any> {
        if (!o.ok) return calibrationError(o.error ?: "unknown")
        return linkedMapOf(
            "ok" to true,
            "roi" to points(o.roiView),
            "ballSizePx" to finite(o.ballSizePx),
            "pixelsPerMeter" to finite(o.pixelsPerMeter),
            "axisAngleDeg" to finite(o.axisAngleDeg),
            "warnings" to o.warnings.toList(),
        )
    }

    fun calibrationError(code: String): Map<String, Any> = linkedMapOf("ok" to false, "error" to code)

    /** Reply of `startCamera`. */
    fun startResult(
        fps: Int,
        resolution: String,
        manualExposureSupported: Boolean,
        fpsRanges: List<FpsRange>,
        viewAspect: Double,
        torchAvailable: Boolean = false,
    ): Map<String, Any> = linkedMapOf(
        "fps" to fps,
        "resolution" to resolution,
        "manualExposureSupported" to manualExposureSupported,
        "fpsRanges" to fpsRanges.map { it.toList() },
        "viewAspect" to finite(viewAspect, fallback = DEFAULT_VIEW_ASPECT),
        "torchAvailable" to torchAvailable,
    )

    fun torchResult(on: Boolean, available: Boolean): Map<String, Any> = mapOf("on" to on, "available" to available)

    fun zoomResult(zoomRatio: Double): Map<String, Any> = mapOf("zoomRatio" to finite(zoomRatio, fallback = 1.0))

    // ---- events ------------------------------------------------------------------------------

    fun cameraState(
        state: String,
        message: String? = null,
        fps: Int? = null,
        resolution: String? = null,
        manualExposure: Boolean? = null,
    ): Map<String, Any> {
        val map = linkedMapOf<String, Any>("type" to EVENT_CAMERA_STATE, "state" to state)
        message?.let { map["message"] = it }
        fps?.let { map["fps"] = it }
        resolution?.let { map["resolution"] = it }
        manualExposure?.let { map["manualExposure"] = it }
        return map
    }

    /**
     * `stats` event: pipeline stats merged with exposure read-back and device tilt. [cameraFps]
     * (timestamp-measured by the camera layer) is used until the pipeline reports its own.
     * `exposureMode` / `exposureNote` are diagnostics beyond §6.
     */
    fun stats(
        s: PipelineStats,
        cameraFps: Double,
        exposure: ExposureStats?,
        rollDeg: Double?,
        pitchDeg: Double?,
    ): Map<String, Any> {
        val fps = if (s.fps.isFinite() && s.fps > 0.0) s.fps else finite(cameraFps)
        val map = linkedMapOf<String, Any>(
            "type" to EVENT_STATS,
            "fps" to fps,
            "processingMs" to finite(s.processingMs),
            "brightness" to finite(s.brightness),
            "motionFreeze" to (exposure?.motionFreeze ?: false),
            "shake" to s.globalMotion,
            "tracking" to s.tracking,
        )
        map.putFinite("exposureUs", exposure?.exposureUs)
        exposure?.iso?.let { map["iso"] = it }
        map.putFinite("rollDeg", rollDeg)
        map.putFinite("pitchDeg", pitchDeg)
        exposure?.let { map["exposureMode"] = it.mode }
        exposure?.note?.let { map["exposureNote"] = it }
        return map
    }

    fun track(pointsView: List<DoubleArray>, confirmed: Boolean): Map<String, Any> =
        linkedMapOf("type" to EVENT_TRACK, "points" to points(pointsView), "confirmed" to confirmed)

    fun measurementEvent(m: Measurement, trackView: List<DoubleArray>): Map<String, Any> =
        linkedMapOf("type" to EVENT_MEASUREMENT, "data" to measurement(m, trackView))

    fun rejected(reason: String, detail: String): Map<String, Any> =
        linkedMapOf("type" to EVENT_REJECTED, "reason" to reason, "detail" to detail)

    fun videoProgress(progress: Double): Map<String, Any> =
        linkedMapOf("type" to EVENT_VIDEO_PROGRESS, "progress" to finite(progress).coerceIn(0.0, 1.0))

    // ---- video -------------------------------------------------------------------------------

    /** Reply of `videoOpen`; nullable fields are present with a null value, as in §6. */
    fun videoInfo(info: VideoAnalyzer.Info): Map<String, Any?> = linkedMapOf(
        "frameCount" to info.frameCount,
        "durationMs" to finite(info.durationMs),
        "width" to info.width,
        "height" to info.height,
        "rotation" to info.rotation,
        "captureFps" to info.captureFps?.takeIf { it.isFinite() && it > 0.0 },
        "captureFpsSource" to info.captureFpsSource,
        "fileFps" to finite(info.fileFps),
        "timeStretched" to info.timeStretched,
        "supported" to info.supported,
    )

    /** Reply of `videoAnalyze`. */
    fun videoOutcome(o: VideoAnalyzer.Outcome): Map<String, Any> {
        val m = o.measurement
        if (o.ok && m != null) {
            return linkedMapOf(
                "ok" to true,
                "measurement" to measurement(m, o.trackView),
                "firstFrame" to o.firstFrame,
                "lastFrame" to o.lastFrame,
            )
        }
        val map = linkedMapOf<String, Any>("ok" to false, "error" to (o.error ?: "noBallFound"))
        o.detail?.let { map["detail"] = it }
        return map
    }

    private const val DEFAULT_VIEW_ASPECT = 16.0 / 9.0

    private fun finite(v: Double, fallback: Double = 0.0): Double = if (v.isFinite()) v else fallback

    private fun MutableMap<String, Any>.putFinite(key: String, v: Double?) {
        if (v != null && v.isFinite()) this[key] = v
    }
}
