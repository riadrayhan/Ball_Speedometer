package com.riad.ball_speedometer.camera

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class CameraHelpersTest {
    @Test
    fun cropInsideTheBufferIsKept() {
        val t = FrameGeometry.transform(1280, 720, 0, 90, 1280, 630, 90)
        assertEquals(0, t.cropLeft)
        assertEquals(90, t.cropTop)
        assertEquals(1280, t.cropWidth)
        assertEquals(540, t.cropHeight)
        assertEquals(90, t.rotationDegrees)
        // r = 90: buffer top-left of the crop is the view's top-right.
        assertArrayEquals(doubleArrayOf(1.0, 0.0), t.bufferToView(0.0, 90.0), 1e-12)
        assertEquals(540.0 / 1280.0, t.viewAspect, 1e-12)
    }

    @Test
    fun cropIsClippedToTheBuffer() {
        val t = FrameGeometry.transform(1280, 720, -10, -5, 1300, 800, 0)
        assertEquals(0, t.cropLeft)
        assertEquals(0, t.cropTop)
        assertEquals(1280, t.cropWidth)
        assertEquals(720, t.cropHeight)
    }

    @Test
    fun emptyCropFallsBackToTheFullFrame() {
        val t = FrameGeometry.transform(640, 480, 0, 0, 0, 0, 270)
        assertEquals(640, t.cropWidth)
        assertEquals(480, t.cropHeight)
        assertEquals(270, t.rotationDegrees)
    }

    @Test
    fun sizeLabel() {
        assertEquals("1280x720", FrameGeometry.sizeLabel(1280, 720))
    }

    @Test
    fun linearZoomMatchesCameraXMapping() {
        assertEquals(1.0, ZoomMath.linearToRatio(0.0, 1.0, 5.0), 1e-12)
        assertEquals(5.0, ZoomMath.linearToRatio(1.0, 1.0, 5.0), 1e-12)
        assertEquals(1.0 / 0.6, ZoomMath.linearToRatio(0.5, 1.0, 5.0), 1e-12)
        assertEquals(5.0, ZoomMath.linearToRatio(3.0, 1.0, 5.0), 1e-12)
        assertEquals(1.0, ZoomMath.linearToRatio(0.5, 0.0, 5.0), 1e-12)
    }

    @Test
    fun cameraParamsDefaultsAndParsing() {
        assertEquals(CameraParams.DEFAULT, CameraParams.fromArgs(null))
        val p = CameraParams.fromArgs(
            mapOf("targetFps" to 60, "resolution" to "1080p", "motionFreeze" to false, "lighting" to "indoor"),
        )
        assertEquals(60, p.targetFps)
        assertEquals(StreamResolution.FHD_1080, p.resolution)
        assertFalse(p.motionFreeze)
        assertEquals(Lighting.INDOOR, p.lighting)
        assertEquals(CameraParams.MAX_TARGET_FPS, CameraParams.fromArgs(mapOf("targetFps" to 1000L)).targetFps)
        assertEquals(StreamResolution.HD_720, CameraParams.fromArgs(mapOf("targetFps" to 0)).resolution)
    }

    @Test(expected = IllegalArgumentException::class)
    fun unknownResolutionIsRejected() {
        CameraParams.fromArgs(mapOf("resolution" to "4k"))
    }

    @Test(expected = IllegalArgumentException::class)
    fun negativeFpsIsRejected() {
        CameraParams.fromArgs(mapOf("targetFps" to -30))
    }

    @Test(expected = IllegalArgumentException::class)
    fun mistypedFlagIsRejected() {
        CameraParams.fromArgs(mapOf("motionFreeze" to "yes"))
    }
}
