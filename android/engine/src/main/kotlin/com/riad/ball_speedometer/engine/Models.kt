package com.riad.ball_speedometer.engine

import kotlin.math.PI

enum class Sport(val key: String) {
    CRICKET_BOWLING("cricket_bowling"),
    CRICKET_THROW("cricket_throw"),
    FOOTBALL_KICK("football_kick"),
    CUSTOM("custom");

    companion object {
        fun fromKey(k: String): Sport =
            entries.firstOrNull { it.key == k } ?: throw IllegalArgumentException("unknown sport '$k'")
    }
}

/** Physical + plausibility parameters for one kind of measurement. */
data class SportProfile(
    val sport: Sport,
    val ballDiameterM: Double,
    val ballMassKg: Double,
    /** Drag coefficient; 0 disables the drag model (custom balls). */
    val dragCd: Double,
    val minSpeedKmh: Double,
    val maxSpeedKmh: Double,
    /** A bounce is expected before the end of the measured flight (cricket bowling). */
    val expectBounce: Boolean,
    /** Only motion from the first calibration marker toward the last counts. */
    val directional: Boolean,
    /** Height of the region of interest above the calibrated path, metres. */
    val roiHeightM: Double,
) {
    /** Quadratic-drag constant k = ρ·Cd·A / (2m) in 1/m, so that dv/dt = −k·v². */
    val dragK: Double
        get() = AIR_DENSITY * dragCd * (PI * ballDiameterM * ballDiameterM / 4.0) / (2.0 * ballMassKg)

    companion object {
        const val AIR_DENSITY = 1.20

        fun forSport(s: Sport, customDiameterM: Double? = null): SportProfile = when (s) {
            Sport.CRICKET_BOWLING -> SportProfile(
                s, ballDiameterM = 0.072, ballMassKg = 0.160, dragCd = 0.45,
                minSpeedKmh = 30.0, maxSpeedKmh = 175.0,
                expectBounce = true, directional = true, roiHeightM = 3.2,
            )
            Sport.CRICKET_THROW -> SportProfile(
                s, ballDiameterM = 0.072, ballMassKg = 0.160, dragCd = 0.45,
                minSpeedKmh = 25.0, maxSpeedKmh = 180.0,
                expectBounce = false, directional = false, roiHeightM = 4.0,
            )
            Sport.FOOTBALL_KICK -> SportProfile(
                s, ballDiameterM = 0.22, ballMassKg = 0.43, dragCd = 0.25,
                minSpeedKmh = 15.0, maxSpeedKmh = 220.0,
                expectBounce = false, directional = false, roiHeightM = 5.0,
            )
            Sport.CUSTOM -> SportProfile(
                s, ballDiameterM = (customDiameterM ?: 0.07).coerceIn(0.02, 0.40), ballMassKg = 0.16,
                dragCd = 0.0, minSpeedKmh = 10.0, maxSpeedKmh = 250.0,
                expectBounce = false, directional = false, roiHeightM = 4.0,
            )
        }
    }
}

/** One calibration marker: buffer pixel position of a ground point and its distance along the path. */
data class CalPoint(val u: Double, val v: Double, val meters: Double)

/** A ball position mapped to the world. */
data class WorldPoint(
    /** Distance along the calibrated path, metres (marker[0] = its `meters` value). */
    val s: Double,
    /** Height above the path line, metres (positive = up). */
    val h: Double,
    /** Local scale at this position along the path. */
    val metersPerPixel: Double,
)

/** Moving blob found by the vision layer, in buffer pixel coordinates. */
data class Detection(
    val u: Double,
    val v: Double,
    val areaPx: Double,
    val widthPx: Double,
    val heightPx: Double,
    /** Mean |frame difference| inside the blob, 0..255. */
    val contrast: Double,
)

data class FrameInfo(
    /** Sensor timestamp (start of exposure of the first row), or real elapsed time for video frames. */
    val timestampNs: Long,
    /** 0 if unknown. */
    val exposureNs: Long,
    /** Readout time across the buffer's rows (already scaled to the stream's crop); 0 if unknown. */
    val rollingShutterSkewNs: Long,
    val bufferWidth: Int,
    val bufferHeight: Int,
) {
    /** Time at which buffer row [v] was mid-exposure. */
    fun timeAtRowNs(v: Double): Long =
        timestampNs + exposureNs / 2 +
            (if (bufferHeight > 0) (v / bufferHeight * rollingShutterSkewNs).toLong() else 0L)
}

data class EngineConfig(
    val profile: SportProfile,
    /** 0..1, higher accepts weaker / shorter tracks. */
    val sensitivity: Double = 0.5,
    /** After a measurement, new tracks are ignored for this long (rebounds, keeper returns). */
    val cooldownMs: Long = 1200,
)

data class Measurement(
    /** Headline speed (= releaseSpeedKmh). */
    val speedKmh: Double,
    /** 3-D speed at the first tracked point, from the drag-model fit. */
    val releaseSpeedKmh: Double,
    /** Path distance / time over the measured pre-bounce segment. */
    val averageSpeedKmh: Double,
    /** Speed at the last pre-bounce point. */
    val endSpeedKmh: Double?,
    val postBounceSpeedKmh: Double?,
    /** 0..1 */
    val confidence: Double,
    /** ≈95 % half-width of the speed estimate, km/h. */
    val errorMarginKmh: Double,
    val pointsUsed: Int,
    /** Frame rate measured from the track's own timestamps. */
    val fps: Double,
    val flightTimeMs: Double,
    val distanceM: Double,
    /** Index into [track] of the bounce, if one was detected. */
    val bounceIndex: Int?,
    val releaseHeightM: Double?,
    /** Buffer coordinates, chronological. */
    val track: List<Vec2>,
    val trackTimesNs: List<Long>,
    /** lowFps, fewPoints, shortSpan, steepAxis, fitDisagreement, ... */
    val warnings: List<String>,
)

sealed class EngineEvent {
    /** Live preview of the most ball-like active track (buffer coords). Empty list clears it. */
    data class TrackUpdate(val points: List<Vec2>, val confirmed: Boolean) : EngineEvent()
    data class MeasurementReady(val measurement: Measurement) : EngineEvent()
    /** A ball-like track was seen but failed the quality gates. */
    data class Rejected(val reason: String, val detail: String) : EngineEvent()

    companion object {
        const val REJECT_TOO_FEW_POINTS = "tooFewPoints"
        const val REJECT_TOO_SLOW = "tooSlow"
        const val REJECT_TOO_FAST = "tooFast"
        const val REJECT_POOR_FIT = "poorFit"
        const val REJECT_SHORT_SPAN = "shortSpan"
        const val REJECT_WRONG_DIRECTION = "wrongDirection"
    }
}
