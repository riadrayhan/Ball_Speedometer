package com.riad.ball_speedometer.bridge

import com.riad.ball_speedometer.camera.ExposureStats
import com.riad.ball_speedometer.camera.FpsRange
import com.riad.ball_speedometer.engine.Measurement
import com.riad.ball_speedometer.engine.Vec2
import com.riad.ball_speedometer.video.VideoAnalyzer
import com.riad.ball_speedometer.vision.CalibrationOutcome
import com.riad.ball_speedometer.vision.PipelineStats
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ChannelMapsTest {
    private fun measurement(
        endSpeed: Double? = 128.0,
        postBounce: Double? = 101.5,
        bounceIndex: Int? = 9,
        releaseHeight: Double? = 2.1,
        speed: Double = 131.4,
    ) = Measurement(
        speedKmh = speed,
        releaseSpeedKmh = speed,
        averageSpeedKmh = 129.9,
        endSpeedKmh = endSpeed,
        postBounceSpeedKmh = postBounce,
        confidence = 0.86,
        errorMarginKmh = 3.2,
        pointsUsed = 14,
        fps = 59.94,
        flightTimeMs = 412.0,
        distanceM = 15.1,
        bounceIndex = bounceIndex,
        releaseHeightM = releaseHeight,
        track = listOf(Vec2(100.0, 200.0), Vec2(300.0, 210.0)),
        trackTimesNs = listOf(0L, 16_683_350L),
        warnings = listOf("lowFps"),
    )

    private val trackView = listOf(doubleArrayOf(0.1, 0.5), doubleArrayOf(0.3, 0.52))

    @Test
    fun measurementMapHasEveryContractKey() {
        val map = ChannelMaps.measurement(measurement(), trackView)
        assertEquals(
            setOf(
                "speedKmh", "releaseSpeedKmh", "averageSpeedKmh", "endSpeedKmh", "postBounceSpeedKmh",
                "confidence", "errorMarginKmh", "pointsUsed", "fps", "flightTimeMs", "distanceM",
                "bounceIndex", "releaseHeightM", "track", "warnings",
            ),
            map.keys,
        )
        assertEquals(131.4, map["speedKmh"])
        assertEquals(14, map["pointsUsed"])
        assertEquals(9, map["bounceIndex"])
        assertEquals(listOf("lowFps"), map["warnings"])
        // The view-normalized track replaces the engine's buffer-space one.
        assertEquals(listOf(listOf(0.1, 0.5), listOf(0.3, 0.52)), map["track"])
    }

    @Test
    fun optionalMeasurementValuesAreOmittedWhenAbsent() {
        val map = ChannelMaps.measurement(
            measurement(endSpeed = null, postBounce = null, bounceIndex = null, releaseHeight = Double.NaN),
            emptyList(),
        )
        assertFalse(map.containsKey("endSpeedKmh"))
        assertFalse(map.containsKey("postBounceSpeedKmh"))
        assertFalse(map.containsKey("bounceIndex"))
        assertFalse(map.containsKey("releaseHeightM"))
        assertEquals(emptyList<Any>(), map["track"])
    }

    @Test
    fun nonFiniteNumbersNeverCrossTheChannel() {
        val map = ChannelMaps.measurement(measurement(speed = Double.POSITIVE_INFINITY), trackView)
        assertEquals(0.0, map["speedKmh"])
        val points = ChannelMaps.points(listOf(doubleArrayOf(0.2, Double.NaN), doubleArrayOf(0.4), doubleArrayOf(0.5, 0.6)))
        assertEquals(listOf(listOf(0.5, 0.6)), points)
    }

    @Test
    fun calibrationOutcomes() {
        val ok = ChannelMaps.calibration(
            CalibrationOutcome(
                ok = true, error = null,
                roiView = listOf(doubleArrayOf(0.0, 0.2), doubleArrayOf(1.0, 0.2), doubleArrayOf(1.0, 0.8)),
                ballSizePx = 5.5, pixelsPerMeter = 61.0, axisAngleDeg = 3.0, warnings = listOf("shortBaseline"),
            ),
        )
        assertEquals(true, ok["ok"])
        assertEquals(3, (ok["roi"] as List<*>).size)
        assertEquals(5.5, ok["ballSizePx"])
        assertEquals(61.0, ok["pixelsPerMeter"])
        assertEquals(3.0, ok["axisAngleDeg"])
        assertEquals(listOf("shortBaseline"), ok["warnings"])

        val failed = ChannelMaps.calibration(
            CalibrationOutcome(false, "axisTooVertical", emptyList(), 0.0, 0.0, 0.0, emptyList()),
        )
        assertEquals(mapOf("ok" to false, "error" to "axisTooVertical"), failed)
        assertEquals(mapOf("ok" to false, "error" to "noFrame"), ChannelMaps.calibrationError("noFrame"))
    }

    @Test
    fun statsMergeExposureAndTilt() {
        val stats = PipelineStats(fps = 59.9, processingMs = 4.2, brightness = 121.0, globalMotion = true, tracking = false)
        val exposure = ExposureStats(exposureUs = 1000.0, iso = 640, motionFreeze = true, mode = "manual", note = null)
        val map = ChannelMaps.stats(stats, cameraFps = 60.0, exposure = exposure, rollDeg = -1.5, pitchDeg = 4.0)
        assertEquals("stats", map["type"])
        assertEquals(59.9, map["fps"])
        assertEquals(4.2, map["processingMs"])
        assertEquals(121.0, map["brightness"])
        assertEquals(true, map["motionFreeze"])
        assertEquals(true, map["shake"])
        assertEquals(false, map["tracking"])
        assertEquals(1000.0, map["exposureUs"])
        assertEquals(640, map["iso"])
        assertEquals(-1.5, map["rollDeg"])
        assertEquals(4.0, map["pitchDeg"])
        assertEquals("manual", map["exposureMode"])
        assertFalse(map.containsKey("exposureNote"))
    }

    @Test
    fun statsWithoutExposureOrGravity() {
        val stats = PipelineStats(fps = 0.0, processingMs = 1.0, brightness = 80.0, globalMotion = false, tracking = true)
        val map = ChannelMaps.stats(stats, cameraFps = 29.97, exposure = null, rollDeg = null, pitchDeg = Double.NaN)
        assertEquals(29.97, map["fps"])
        assertEquals(false, map["motionFreeze"])
        assertEquals(true, map["tracking"])
        for (key in listOf("exposureUs", "iso", "rollDeg", "pitchDeg", "exposureMode")) {
            assertFalse(key, map.containsKey(key))
        }
    }

    @Test
    fun cameraStateEvents() {
        assertEquals(mapOf("type" to "cameraState", "state" to "stopped"), ChannelMaps.cameraState("stopped"))
        val running = ChannelMaps.cameraState("running", fps = 60, resolution = "1280x720", manualExposure = true)
        assertEquals(60, running["fps"])
        assertEquals("1280x720", running["resolution"])
        assertEquals(true, running["manualExposure"])
        assertFalse(running.containsKey("message"))
        assertEquals("noPreview", ChannelMaps.cameraState("error", message = "noPreview")["message"])
    }

    @Test
    fun smallEvents() {
        val track = ChannelMaps.track(trackView, confirmed = true)
        assertEquals("track", track["type"])
        assertEquals(true, track["confirmed"])
        assertEquals(2, (track["points"] as List<*>).size)
        assertEquals(emptyList<Any>(), ChannelMaps.track(emptyList(), false)["points"])
        assertEquals(
            mapOf("type" to "rejected", "reason" to "tooSlow", "detail" to "22 km/h"),
            ChannelMaps.rejected("tooSlow", "22 km/h"),
        )
        assertEquals(1.0, ChannelMaps.videoProgress(1.7)["progress"])
        assertEquals(0.0, ChannelMaps.videoProgress(Double.NaN)["progress"])
        val event = ChannelMaps.measurementEvent(measurement(), trackView)
        assertEquals("measurement", event["type"])
        assertTrue(event["data"] is Map<*, *>)
    }

    @Test
    fun startAndZoomReplies() {
        val start = ChannelMaps.startResult(
            fps = 60, resolution = "1280x720", manualExposureSupported = true,
            fpsRanges = listOf(FpsRange(15, 30), FpsRange(60, 60)), viewAspect = Double.NaN,
        )
        assertEquals(60, start["fps"])
        assertEquals("1280x720", start["resolution"])
        assertEquals(true, start["manualExposureSupported"])
        assertEquals(listOf(listOf(15, 30), listOf(60, 60)), start["fpsRanges"])
        assertEquals(16.0 / 9.0, start["viewAspect"] as Double, 1e-12)
        assertEquals(mapOf("zoomRatio" to 2.5), ChannelMaps.zoomResult(2.5))
    }

    @Test
    fun videoInfoKeepsNullableKeys() {
        val map = ChannelMaps.videoInfo(
            VideoAnalyzer.Info(
                frameCount = 900, durationMs = 30_000.0, width = 1080, height = 1920, rotation = 90,
                captureFps = null, captureFpsSource = null, fileFps = 30.0, timeStretched = false, supported = true,
            ),
        )
        assertTrue(map.containsKey("captureFps"))
        assertNull(map["captureFps"])
        assertTrue(map.containsKey("captureFpsSource"))
        assertEquals(900, map["frameCount"])
        assertEquals(1080, map["width"])
        assertEquals(1920, map["height"])
        assertEquals(90, map["rotation"])
        assertEquals(30.0, map["fileFps"])
        assertEquals(false, map["timeStretched"])
        assertEquals(true, map["supported"])
    }

    @Test
    fun videoOutcomes() {
        val ok = ChannelMaps.videoOutcome(
            VideoAnalyzer.Outcome(true, measurement(), trackView, firstFrame = 10, lastFrame = 40, error = null, detail = null),
        )
        assertEquals(true, ok["ok"])
        assertEquals(10, ok["firstFrame"])
        assertEquals(40, ok["lastFrame"])
        assertEquals(listOf(listOf(0.1, 0.5), listOf(0.3, 0.52)), (ok["measurement"] as Map<*, *>)["track"])

        val failed = ChannelMaps.videoOutcome(
            VideoAnalyzer.Outcome(false, null, emptyList(), 0, 0, error = "calibration:pointsTooClose", detail = "12 px"),
        )
        assertEquals(mapOf("ok" to false, "error" to "calibration:pointsTooClose", "detail" to "12 px"), failed)

        val inconsistent = ChannelMaps.videoOutcome(VideoAnalyzer.Outcome(true, null, emptyList(), 0, 0, null, null))
        assertEquals(mapOf("ok" to false, "error" to "noBallFound"), inconsistent)
    }

    @Test
    fun parsePointsAcceptsDartIntsAndDoubles() {
        val points = ChannelMaps.parsePoints(listOf(listOf(0.1, 0.9, 0), listOf(0.8, 0.85, 20.12, "extra")), dims = 3)
        assertEquals(2, points.size)
        assertEquals(listOf(0.1, 0.9, 0.0), points[0].toList())
        assertEquals(listOf(0.8, 0.85, 20.12), points[1].toList())
        assertEquals(0, ChannelMaps.parsePoints(emptyList<Any>(), dims = 3).size)
    }

    @Test
    fun parsePointsRejectsMalformedInput() {
        val bad = listOf(
            null,
            "points",
            listOf(listOf(0.1, 0.2)),
            listOf(listOf(0.1, "a", 3.0)),
            listOf(listOf(0.1, Double.NaN, 3.0)),
            listOf(0.1, 0.2, 3.0),
        )
        for (raw in bad) {
            try {
                ChannelMaps.parsePoints(raw, dims = 3)
                throw AssertionError("accepted $raw")
            } catch (expected: IllegalArgumentException) {
                // ok
            }
        }
    }
}
