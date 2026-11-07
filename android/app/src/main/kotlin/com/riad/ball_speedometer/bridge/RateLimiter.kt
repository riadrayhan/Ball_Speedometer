package com.riad.ball_speedometer.bridge

/** Lets one event through per [minIntervalNs]. Confined to one thread (no synchronization). */
class RateLimiter(private val minIntervalNs: Long) {
    init {
        require(minIntervalNs >= 0) { "interval must be >= 0" }
    }

    private var lastNs = 0L
    private var hasLast = false

    /** True (and the window restarts) if at least [minIntervalNs] passed since the last true. */
    fun tryAcquire(nowNs: Long): Boolean {
        if (hasLast && nowNs - lastNs < minIntervalNs) return false
        lastNs = nowNs
        hasLast = true
        return true
    }

    fun reset() {
        hasLast = false
    }
}
