package com.riad.ball_speedometer.engine

import kotlin.math.roundToInt

/**
 * Per-frame orchestration: detections → tracks → (on track close) trajectory fit → events.
 * Not thread-safe; the caller serializes calls. Deterministic for identical inputs.
 *
 * Events of one call come in this order: the outcome of every track that closed during the frame
 * (MeasurementReady / Rejected, oldest track first), then at most one TrackUpdate for the live
 * overlay (an empty point list when the displayed track ended).
 *
 * Cooldown: once a measurement is emitted, every track that started before
 * `emission frame timestamp + cooldownMs` (frame time) is muted: it is still tracked so it cannot
 * be re-detected as new, but it is never displayed and never produces an event.
 */
class SpeedEngine(
    val config: EngineConfig,
    val calibration: PathCalibration,
) {
    private val sensitivity = config.sensitivity.coerceIn(0.0, 1.0)
    private val tracker = BallTracker(config.profile, calibration, sensitivity)
    private val fitter = TrajectoryFitter(config.profile, calibration, sensitivity)

    private var cooldownUntilNs = Long.MIN_VALUE
    private var lastFrameTimestampNs: Long? = null

    private var shownId = NONE
    private var shownSize = 0
    private var shownConfirmed = false

    /** True while a track that looks like a ball is open. */
    val isTracking: Boolean get() = tracker.displayTrack() != null

    /**
     * Feed one frame. [detections] are in buffer coords; [globalMotion] marks frames ruined by
     * shake or an exposure jump — they count as missed frames, never as data.
     *
     * A frame whose timestamp equals the previous one is ignored. A timestamp that goes backwards
     * (a new video or a camera restart without [reset]) silently discards the open tracks and the
     * cooldown, because times across the jump cannot be compared.
     */
    fun processFrame(frame: FrameInfo, detections: List<Detection>, globalMotion: Boolean): List<EngineEvent> {
        val previous = lastFrameTimestampNs
        if (previous != null && frame.timestampNs == previous) return emptyList()
        val events = ArrayList<EngineEvent>(2)
        if (previous != null && frame.timestampNs < previous) {
            tracker.clear()
            cooldownUntilNs = Long.MIN_VALUE
        }
        lastFrameTimestampNs = frame.timestampNs
        val closed = tracker.step(frame, detections, globalMotion, cooldownUntilNs)
        handleClosed(closed, frame.timestampNs, events)
        updateDisplay(events)
        return events
    }

    /** Finalize any open track (end of a video). */
    fun flush(): List<EngineEvent> {
        val events = ArrayList<EngineEvent>(2)
        val closed = tracker.closeAll()
        handleClosed(closed, lastFrameTimestampNs ?: 0L, events)
        updateDisplay(events)
        return events
    }

    fun reset() {
        tracker.clear()
        cooldownUntilNs = Long.MIN_VALUE
        lastFrameTimestampNs = null
        shownId = NONE
        shownSize = 0
        shownConfirmed = false
    }

    private fun handleClosed(closed: List<Track>, nowNs: Long, events: MutableList<EngineEvent>) {
        if (closed.isEmpty()) return
        val ordered = if (closed.size == 1) closed else closed.sortedWith(compareBy({ it.originNs }, { it.id }))
        for (track in ordered) {
            if (track.muted || track.originNs < cooldownUntilNs) continue
            if (!track.confirmed) {
                val reason = tracker.nearMissReason(track) ?: continue
                val kmh = (track.lineSpeed * 3.6).roundToInt()
                events += EngineEvent.Rejected(reason, "track of ${track.size} points at ~$kmh km/h was not confirmed")
                continue
            }
            when (val outcome = fitter.fit(track.points)) {
                is FitOutcome.Success -> {
                    events += EngineEvent.MeasurementReady(outcome.measurement)
                    cooldownUntilNs = nowNs + config.cooldownMs.coerceAtLeast(0L) * NANOS_PER_MILLI
                    tracker.muteAll()
                }
                is FitOutcome.Failure -> events += EngineEvent.Rejected(outcome.reason, outcome.detail)
            }
        }
    }

    private fun updateDisplay(events: MutableList<EngineEvent>) {
        val track = tracker.displayTrack()
        if (track == null) {
            if (shownId != NONE) {
                events += EngineEvent.TrackUpdate(emptyList(), false)
                shownId = NONE
                shownSize = 0
                shownConfirmed = false
            }
            return
        }
        if (track.id == shownId && track.size == shownSize && track.confirmed == shownConfirmed) return
        shownId = track.id
        shownSize = track.size
        shownConfirmed = track.confirmed
        events += EngineEvent.TrackUpdate(track.points.map { Vec2(it.u, it.v) }, track.confirmed)
    }

    private companion object {
        const val NONE = -1L
        const val NANOS_PER_MILLI = 1_000_000L
    }
}
