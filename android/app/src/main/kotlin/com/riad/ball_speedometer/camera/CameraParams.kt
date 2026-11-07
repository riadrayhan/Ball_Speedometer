package com.riad.ball_speedometer.camera

/** Analysis/preview stream size requested from CameraX (landscape, sensor orientation). */
enum class StreamResolution(val key: String, val width: Int, val height: Int) {
    HD_720("720p", 1280, 720),
    FHD_1080("1080p", 1920, 1080);

    companion object {
        fun fromKey(key: String): StreamResolution =
            entries.firstOrNull { it.key == key }
                ?: throw IllegalArgumentException("resolution must be one of ${entries.map { it.key }}, was '$key'")
    }
}

enum class Lighting(val key: String) {
    /** Daylight: the motion-freeze short shutter is allowed. */
    OUTDOOR("outdoor"),

    /** Mains-powered light flickers at 100/120 Hz: keep AE on with antibanding, never a short shutter. */
    INDOOR("indoor");

    companion object {
        fun fromKey(key: String): Lighting =
            entries.firstOrNull { it.key == key }
                ?: throw IllegalArgumentException("lighting must be one of ${entries.map { it.key }}, was '$key'")
    }
}

/** Arguments of the `startCamera` channel method (docs/ARCHITECTURE.md §6). */
data class CameraParams(
    /** 0 = automatic (highest available); otherwise an upper bound in fps. */
    val targetFps: Int,
    val resolution: StreamResolution,
    val motionFreeze: Boolean,
    val lighting: Lighting,
) {
    companion object {
        const val MAX_TARGET_FPS = 240

        val DEFAULT = CameraParams(
            targetFps = 0,
            resolution = StreamResolution.HD_720,
            motionFreeze = true,
            lighting = Lighting.OUTDOOR,
        )

        /**
         * Parses the channel argument map. Missing keys take [DEFAULT] values; keys that are present
         * with the wrong type or an unknown value throw [IllegalArgumentException].
         */
        fun fromArgs(args: Map<*, *>?): CameraParams {
            if (args == null) return DEFAULT
            val fps = when (val v = args["targetFps"]) {
                null -> DEFAULT.targetFps
                is Number -> {
                    val d = v.toDouble()
                    require(d.isFinite() && d >= 0) { "targetFps must be >= 0, was $v" }
                    d.toInt().coerceAtMost(MAX_TARGET_FPS)
                }
                else -> throw IllegalArgumentException("targetFps must be a number")
            }
            val resolution = when (val v = args["resolution"]) {
                null -> DEFAULT.resolution
                is String -> StreamResolution.fromKey(v)
                else -> throw IllegalArgumentException("resolution must be a string")
            }
            val motionFreeze = when (val v = args["motionFreeze"]) {
                null -> DEFAULT.motionFreeze
                is Boolean -> v
                else -> throw IllegalArgumentException("motionFreeze must be a bool")
            }
            val lighting = when (val v = args["lighting"]) {
                null -> DEFAULT.lighting
                is String -> Lighting.fromKey(v)
                else -> throw IllegalArgumentException("lighting must be a string")
            }
            return CameraParams(fps, resolution, motionFreeze, lighting)
        }
    }
}
