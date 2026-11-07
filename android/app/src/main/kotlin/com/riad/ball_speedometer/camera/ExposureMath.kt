package com.riad.ball_speedometer.camera

import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.roundToLong

/** Manual exposure settings for the motion-freeze shutter. */
data class ShutterSettings(
    val exposureNs: Long,
    val iso: Int,
    /** True when the scene is darker than the shutter/ISO limits can render (image darker than AE). */
    val underexposed: Boolean,
    /**
     * True when even 1/500 s at [ExposureMath.DIM_ISO_CAP] is more than two stops darker than the
     * scene needs: a fast ball cannot be frozen here, so the controller falls back to clean auto
     * exposure and warns that fast balls cannot be measured in this light.
     */
    val tooDark: Boolean = false,
)

/**
 * Pure exposure arithmetic (JVM-tested); the Camera2 calls live in [ExposureController].
 *
 * Why the shutter never goes longer than 1/500 s: a ball is easiest to see when the shutter is
 * about the time it takes to cross its own diameter (cricket 7.2 cm at 130 km/h ≈ 2 ms). Shorter
 * only costs light; longer smears it — at 1/30 s each pixel sees the ball for ~6 % of the exposure
 * and its contrast falls below the sensor noise (verified with a synthetic dim clip: no detection).
 * So in dim light the app accepts grain (higher ISO) rather than a long shutter.
 */
object ExposureMath {
    /** 1/1000 s: blur of a 140 km/h ball ≈ 4 cm. */
    const val TARGET_EXPOSURE_NS = 1_000_000L

    /** 1/500 s: the longest motion-freeze shutter (≈ one cricket-ball diameter of travel at 130 km/h). */
    const val FLOOR_EXPOSURE_NS = 2_000_000L

    /** ISO up to which the picture stays clean; above it the shutter lengthens first (up to 1/500 s). */
    const val NOISE_ISO_CAP = 1600

    /** Highest ISO in dim light: grainier, but the ball stays visible (the detector smooths noise). */
    const val DIM_ISO_CAP = 3200

    /** Darker than this fraction of the AE brightness (more than two stops) counts as too dark. */
    const val TOO_DARK_FRACTION = 0.25

    /**
     * Hysteresis for leaving the too-dark fallback: motion freeze is retried only when the
     * auto-exposure product has this much headroom below the too-dark limit.
     */
    const val RECOVERY_HEADROOM = 0.7

    /** A nudge needs the measured brightness to drift by more than this fraction. */
    const val BRIGHTNESS_DRIFT = 0.25

    private const val DEFAULT_ISO_MIN = 50
    private const val DEFAULT_ISO_MAX = 3200
    private const val DEFAULT_EXPOSURE_MIN_NS = 10_000L
    private const val DEFAULT_EXPOSURE_MAX_NS = 100_000_000L

    /**
     * Converts the auto-exposure result into a short shutter with the same image brightness
     * (brightness ∝ exposure · ISO; [aeExposureNs] · [aeIso] is the product to keep):
     * 1/1000 s while ISO ≤ [NOISE_ISO_CAP]; dimmer → lengthen up to 1/500 s at that ISO; dimmer
     * still → stay at 1/500 s and raise ISO up to [DIM_ISO_CAP] (underexposed beyond that, tooDark
     * beyond two stops); brighter → shorten below 1/1000 s once ISO is at its minimum. Ranges come
     * from SENSOR_INFO_EXPOSURE_TIME_RANGE / SENSOR_INFO_SENSITIVITY_RANGE (null = typical defaults).
     */
    fun motionFreeze(
        aeExposureNs: Long,
        aeIso: Int,
        exposureRangeNs: LongRange?,
        isoRange: IntRange?,
    ): ShutterSettings = forBrightness(aeExposureNs.toDouble() * aeIso, exposureRangeNs, isoRange)

    /** [motionFreeze] for an exposure·ISO product (ns·ISO). */
    fun forBrightness(product: Double, exposureRangeNs: LongRange?, isoRange: IntRange?): ShutterSettings {
        val isoMin = (isoRange?.first ?: DEFAULT_ISO_MIN).coerceAtLeast(1)
        val isoSensorMax = (isoRange?.last ?: DEFAULT_ISO_MAX).coerceAtLeast(isoMin)
        val cleanIso = isoSensorMax.coerceAtMost(NOISE_ISO_CAP)
        val dimIso = isoSensorMax.coerceAtMost(DIM_ISO_CAP)
        val expMin = (exposureRangeNs?.first ?: DEFAULT_EXPOSURE_MIN_NS).coerceAtLeast(1L)
        val expMax = (exposureRangeNs?.last ?: DEFAULT_EXPOSURE_MAX_NS).coerceAtLeast(expMin)
        val target = TARGET_EXPOSURE_NS.coerceIn(expMin, expMax)
        val floor = FLOOR_EXPOSURE_NS.coerceIn(target, expMax)
        if (!product.isFinite() || product <= 0.0) {
            return ShutterSettings(target, isoMin, underexposed = false)
        }

        var exposure = target.toDouble()
        var iso = product / exposure
        if (iso > cleanIso) {
            // Dimmer: lengthen the shutter at a clean ISO, but never beyond 1/500 s.
            exposure = (product / cleanIso).coerceIn(target.toDouble(), floor.toDouble())
            iso = product / exposure
            // Dimmer still: keep 1/500 s and accept grain up to DIM_ISO_CAP.
            if (iso > cleanIso) iso = iso.coerceAtMost(dimIso.toDouble())
        } else if (iso < isoMin) {
            // Bright light: ISO bottoms out, so shorten the shutter further instead of overexposing.
            exposure = (product / isoMin).coerceIn(expMin.toDouble(), target.toDouble())
            iso = product / exposure
        }
        val exposureNs = exposure.roundToLong().coerceIn(expMin, expMax)
        val isoOut = iso.roundToInt().coerceIn(isoMin, dimIso)
        val achieved = exposureNs.toDouble() * isoOut
        return ShutterSettings(
            exposureNs,
            isoOut,
            underexposed = achieved < product * 0.95,
            tooDark = achieved < product * TOO_DARK_FRACTION,
        )
    }

    /**
     * True when an auto-exposure result ([aeExposureNs] at [aeIso]) is bright enough to switch
     * (back) to motion freeze with [RECOVERY_HEADROOM] to spare, so the controller does not flap
     * between the too-dark fallback and the short shutter at the threshold.
     */
    fun canRecoverFromLowLight(aeExposureNs: Long, aeIso: Int, exposureRangeNs: LongRange?, isoRange: IntRange?): Boolean {
        if (aeExposureNs <= 0L || aeIso <= 0) return false
        val product = aeExposureNs.toDouble() * aeIso
        return !forBrightness(product / RECOVERY_HEADROOM, exposureRangeNs, isoRange).tooDark
    }

    /**
     * While not tracking, keeps manual exposure at the brightness measured right after metering:
     * returns new settings when [brightness] drifted more than [BRIGHTNESS_DRIFT] from
     * [referenceBrightness] (correction limited to ×0.5..×2 per step so it converges without
     * overshoot through the camera's tone curve), or null when no change is needed.
     */
    fun nudge(
        current: ShutterSettings,
        referenceBrightness: Double,
        brightness: Double,
        exposureRangeNs: LongRange?,
        isoRange: IntRange?,
    ): ShutterSettings? {
        if (!(referenceBrightness > 0.0) || !(brightness > 0.0)) return null
        if (abs(brightness / referenceBrightness - 1.0) <= BRIGHTNESS_DRIFT) return null
        val factor = (referenceBrightness / brightness).coerceIn(0.5, 2.0)
        val next = forBrightness(current.exposureNs.toDouble() * current.iso * factor, exposureRangeNs, isoRange)
        val isoChange = abs(next.iso - current.iso).toDouble() / current.iso.coerceAtLeast(1)
        val expChange = abs(next.exposureNs - current.exposureNs).toDouble() / current.exposureNs.coerceAtLeast(1L)
        return if (isoChange < 0.05 && expChange < 0.05) null else next
    }

    /** `SENSOR_FRAME_DURATION` for a frame rate; AE-off requests must pin it themselves. */
    fun frameDurationNs(fps: Int): Long = 1_000_000_000L / fps.coerceAtLeast(1)
}

/** Exposure values for the stats event (read back from capture results). */
data class ExposureStats(
    /** Actual SENSOR_EXPOSURE_TIME in µs, null when the HAL does not report it. */
    val exposureUs: Double?,
    /** Actual SENSOR_SENSITIVITY, null when not reported. */
    val iso: Int?,
    /** The motion-freeze short shutter is applied and confirmed. */
    val motionFreeze: Boolean,
    /** auto | indoor | metering | manual | priority | compensation */
    val mode: String,
    /** Fallback reason or low-light hint, null when everything is as requested. */
    val note: String?,
)
