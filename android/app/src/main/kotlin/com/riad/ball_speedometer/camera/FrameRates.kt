package com.riad.ball_speedometer.camera

/** An AE target frame-rate range, inclusive (`android.util.Range<Int>` without the Android type). */
data class FpsRange(val min: Int, val max: Int) {
    init {
        require(min in 1..max) { "invalid fps range [$min, $max]" }
    }

    val isFixed: Boolean get() = min == max

    fun toList(): List<Int> = listOf(min, max)
}

object FrameRates {
    /**
     * Picks the frame-rate range to bind (docs/ARCHITECTURE.md §5): prefer fixed [120,120], then
     * [60,60], then the highest fixed range, then the highest max — all among ranges whose max does
     * not exceed [targetFps] (0 = no limit). If nothing fits under the target, the range with the
     * lowest max wins (fixed preferred). Returns null for an empty list (bind with no range).
     */
    fun select(supported: Collection<FpsRange>, targetFps: Int): FpsRange? {
        if (supported.isEmpty()) return null
        val cap = if (targetFps > 0) targetFps else Int.MAX_VALUE
        val pool = supported.filter { it.max <= cap }
        if (pool.isEmpty()) {
            return supported.minWithOrNull(
                compareBy<FpsRange> { it.max }.thenBy { if (it.isFixed) 0 else 1 }.thenByDescending { it.min },
            )
        }
        val fixed = pool.filter { it.isFixed }
        return fixed.firstOrNull { it.max == 120 }
            ?: fixed.firstOrNull { it.max == 60 }
            ?: fixed.maxByOrNull { it.max }
            ?: pool.maxWithOrNull(compareBy<FpsRange> { it.max }.thenBy { it.min })
    }

    /** Stable ordering for reporting: ascending max, then ascending min. */
    fun sortedForReport(ranges: Collection<FpsRange>): List<FpsRange> =
        ranges.distinct().sortedWith(compareBy<FpsRange> { it.max }.thenBy { it.min })
}

/**
 * Frame rate measured from consecutive sensor timestamps with an exponential moving average.
 * Written by the analysis thread, read by any thread.
 */
class FpsMeter(
    private val alpha: Double = 0.1,
    /** Intervals longer than this (pause, camera reopen) restart the average instead of polluting it. */
    private val maxGapNs: Long = 500_000_000L,
) {
    private var lastTimestampNs = Long.MIN_VALUE
    private var emaIntervalNs = 0.0
    private var intervals = 0

    @Synchronized
    fun onFrame(timestampNs: Long) {
        val last = lastTimestampNs
        if (last != Long.MIN_VALUE && timestampNs <= last) return // duplicate / out of order
        lastTimestampNs = timestampNs
        if (last == Long.MIN_VALUE) return
        val dt = timestampNs - last
        if (dt > maxGapNs) {
            emaIntervalNs = 0.0
            intervals = 0
            return
        }
        emaIntervalNs = if (intervals == 0) dt.toDouble() else emaIntervalNs + alpha * (dt - emaIntervalNs)
        intervals++
    }

    /** Frames per second, or 0 when fewer than one interval has been measured. */
    @get:Synchronized
    val fps: Double
        get() = if (intervals == 0 || emaIntervalNs <= 0.0) 0.0 else 1e9 / emaIntervalNs

    /** Number of intervals in the current average. */
    @get:Synchronized
    val samples: Int
        get() = intervals

    @Synchronized
    fun reset() {
        lastTimestampNs = Long.MIN_VALUE
        emaIntervalNs = 0.0
        intervals = 0
    }
}
