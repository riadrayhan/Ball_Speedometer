package com.riad.ball_speedometer.video

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Matrix
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.os.Build
import android.util.Log
import com.riad.ball_speedometer.engine.FrameInfo
import com.riad.ball_speedometer.engine.Measurement
import com.riad.ball_speedometer.engine.SportProfile
import com.riad.ball_speedometer.vision.FramePipeline
import com.riad.ball_speedometer.vision.FrameTransform
import com.riad.ball_speedometer.vision.PipelineListener
import com.riad.ball_speedometer.vision.PipelineStats
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToLong

/**
 * Slow-motion video import & analysis (docs/ARCHITECTURE.md §5 "VideoAnalyzer").
 * All methods block; call them off the main thread. One open video at a time.
 * [frameJpeg] and [analyze] may run concurrently (they use separate decoders).
 */
class VideoAnalyzer(private val context: Context) {
    data class Info(
        val frameCount: Int,
        val durationMs: Double,
        /** Upright (display) size. */
        val width: Int,
        val height: Int,
        val rotation: Int,
        val captureFps: Double?,
        /** "android" (com.android.capture.fps), "samsung" (smta/SEF), "platform" (METADATA_KEY_CAPTURE_FRAMERATE) or null. */
        val captureFpsSource: String?,
        val fileFps: Double,
        val timeStretched: Boolean,
        /** False below API 28 (no frame-accurate extraction). */
        val supported: Boolean,
    )

    data class Outcome(
        val ok: Boolean,
        val measurement: Measurement?,
        /** View-normalized track points of the measurement (upright frame). */
        val trackView: List<DoubleArray>,
        val firstFrame: Int,
        val lastFrame: Int,
        /** noBallFound | cancelled | calibration:<code> | decodeError | notOpen */
        val error: String?,
        val detail: String?,
    )

    private class OpenVideo(
        val path: String,
        val trackIndex: Int,
        /** Presentation timestamps (µs), sorted: index i == frame i == getFrameAtIndex(i). */
        val pts: LongArray,
        val storedWidth: Int,
        val storedHeight: Int,
        val rotation: Int,
        val info: Info,
    )

    private val lock = Any()
    private var video: OpenVideo? = null
    private var retriever: MediaMetadataRetriever? = null

    /** @throws IOException when the file cannot be read or has no decodable video track. */
    fun open(path: String): Info {
        close()
        val file = File(path)
        if (!file.isFile || !file.canRead()) throw FileNotFoundException("cannot read $path")
        val mmr = MediaMetadataRetriever()
        try {
            try {
                mmr.setDataSource(path)
            } catch (e: RuntimeException) {
                throw IOException("not a readable video: $path", e)
            }
            val track = scanVideoTrack(path)
            val format = track.format
            val storedWidth = mmr.intMeta(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
                ?: format.intOrNull(MediaFormat.KEY_WIDTH) ?: throw IOException("video has no width")
            val storedHeight = mmr.intMeta(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
                ?: format.intOrNull(MediaFormat.KEY_HEIGHT) ?: throw IOException("video has no height")
            val rotation = normalizeRotation(
                mmr.intMeta(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
                    ?: format.intOrNull(MediaFormat.KEY_ROTATION) ?: 0,
            )
            val retrieverFrames =
                if (Build.VERSION.SDK_INT >= 28) mmr.intMeta(MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT) else null
            // Frame indices must be valid for both getFrameAtIndex and the decoder's PTS list.
            val frameCount = if (retrieverFrames != null && retrieverFrames in 2 until track.pts.size) retrieverFrames else track.pts.size
            val pts = track.pts.copyOf(frameCount)
            val fileFps = fileFps(pts, format)
            val (captureFps, source) = detectCaptureFps(path, mmr, fileFps)
            val durationMs = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toDoubleOrNull()
                ?.takeIf { it > 0.0 }
                ?: ((pts.last() - pts.first()) / 1000.0 + 1000.0 / fileFps)
            val upright = rotation % 180 == 0
            val info = Info(
                frameCount = frameCount,
                durationMs = durationMs,
                width = if (upright) storedWidth else storedHeight,
                height = if (upright) storedHeight else storedWidth,
                rotation = rotation,
                captureFps = captureFps,
                captureFpsSource = source,
                fileFps = fileFps,
                timeStretched = captureFps != null && captureFps >= TIME_STRETCH_RATIO * fileFps,
                supported = Build.VERSION.SDK_INT >= 28,
            )
            synchronized(lock) {
                video = OpenVideo(path, track.index, pts, storedWidth, storedHeight, rotation, info)
                retriever = mmr
            }
            return info
        } catch (e: IOException) {
            releaseQuietly(mmr)
            throw e
        } catch (e: RuntimeException) {
            releaseQuietly(mmr)
            throw IOException("cannot open video: ${e.message}", e)
        }
    }

    /** Upright JPEG of frame [index], scaled to at most [maxWidth] px wide; null on failure. */
    fun frameJpeg(index: Int, maxWidth: Int): ByteArray? = synchronized(lock) {
        val v = video ?: return null
        val mmr = retriever ?: return null
        if (index !in 0 until v.info.frameCount || maxWidth <= 0) return null
        val bitmap = try {
            if (Build.VERSION.SDK_INT >= 28) {
                val params = MediaMetadataRetriever.BitmapParams().apply { preferredConfig = Bitmap.Config.ARGB_8888 }
                mmr.getFrameAtIndex(index, params)
            } else {
                mmr.getFrameAtTime(v.pts[index], MediaMetadataRetriever.OPTION_CLOSEST)
            }
        } catch (e: RuntimeException) {
            Log.w(TAG, "frame $index could not be extracted", e)
            null
        } ?: return null
        try {
            encodeUpright(bitmap, v, maxWidth)
        } finally {
            bitmap.recycle()
        }
    }

    /**
     * Runs the shared FramePipeline over frames [startIndex]..[endIndex] using real elapsed time
     * derived from PTS and [captureFps]. [pointsView] = [nx, ny, meters] in the upright frame.
     */
    fun analyze(
        pointsView: List<DoubleArray>,
        profile: SportProfile,
        sensitivity: Double,
        captureFps: Double,
        startIndex: Int,
        endIndex: Int,
        progress: (Double) -> Unit,
        cancelled: () -> Boolean,
    ): Outcome {
        val v = synchronized(lock) { video } ?: return failure("notOpen", "no video is open")
        val count = v.pts.size
        val first = startIndex.coerceIn(0, count - 1)
        val last = endIndex.coerceIn(0, count - 1)
        if (last - first + 1 < MIN_ANALYSIS_FRAMES) {
            return failure("noBallFound", "frames $first..$last are too few to track a ball")
        }
        // Real elapsed time: a time-stretched slow-motion file plays captureFps/fileFps times slower.
        val stretch = if (captureFps.isFinite() && captureFps >= TIME_STRETCH_RATIO * v.info.fileFps) {
            captureFps / v.info.fileFps
        } else {
            1.0
        }
        // Two frames before the range fill the detector's three-frame history, so the first frame
        // of the range can already produce a detection.
        val feedFrom = max(0, first - WARMUP_FRAMES)
        val ptsBase = v.pts[feedFrom]
        val span = (last - feedFrom).coerceAtLeast(1)

        val collector = Collector()
        val pipeline = FramePipeline(collector)
        val fedTimes = LongArray(last - feedFrom + 1)
        val fedIndices = IntArray(last - feedFrom + 1)
        var fedCount = 0
        var transform: FrameTransform? = null
        var calibrationError: String? = null
        var wasCancelled = false
        var lastIndex = -1
        var lastTimeNs = Long.MIN_VALUE
        var reported = -1.0
        try {
            pipeline.configure(profile, sensitivity)
            progress(0.0)
            LumaDecoder(v.path, v.trackIndex).decode(v.pts[feedFrom], stop = { wasCancelled || cancelled() }) { frame ->
                if (cancelled()) {
                    wasCancelled = true
                    return@decode false
                }
                val index = frameIndexOf(v.pts, frame.presentationTimeUs)
                if (index < feedFrom || index <= lastIndex) return@decode true // pre-roll since the sync frame
                if (index > last) return@decode false
                var t = transform
                if (t == null) {
                    t = FrameTransform(
                        frame.width, frame.height, frame.crop.left, frame.crop.top,
                        frame.crop.width(), frame.crop.height(), v.rotation,
                    )
                    transform = t
                    pipeline.primeTransform(t)
                    val outcome = pipeline.setCalibration(pointsView, null)
                    if (!outcome.ok) {
                        calibrationError = outcome.error ?: "unknown"
                        return@decode false
                    }
                } else if (frame.width != t.bufferWidth || frame.height != t.bufferHeight) {
                    throw DecodeException("frame size changed from ${t.bufferWidth}x${t.bufferHeight} to ${frame.width}x${frame.height}")
                }
                val timeNs = ((v.pts[index] - ptsBase) * 1000.0 / stretch).roundToLong()
                if (timeNs <= lastTimeNs) return@decode true
                pipeline.process(frame.buffer, frame.rowStride, t, FrameInfo(timeNs, 0L, 0L, frame.width, frame.height))
                fedTimes[fedCount] = timeNs
                fedIndices[fedCount] = index
                fedCount++
                lastIndex = index
                lastTimeNs = timeNs
                val fraction = (index - feedFrom).toDouble() / span
                if (fraction - reported >= PROGRESS_STEP) {
                    reported = fraction
                    progress(fraction.coerceIn(0.0, 1.0))
                }
                index < last
            }
            if (wasCancelled || cancelled()) return failure("cancelled", "analysis cancelled")
            calibrationError?.let { return failure("calibration:$it", "calibration rejected: $it") }
            if (fedCount == 0) return failure("decodeError", "no frames in $first..$last could be decoded")
            pipeline.flush()
            progress(1.0)

            val best = collector.best()
                ?: return failure("noBallFound", collector.lastRejection ?: "no ball-like track in frames $first..$last")
            val (measurement, trackView) = best
            val times = measurement.trackTimesNs
            return Outcome(
                ok = true,
                measurement = measurement,
                trackView = trackView,
                firstFrame = if (times.isEmpty()) first else nearestFed(fedTimes, fedIndices, fedCount, times.first()),
                lastFrame = if (times.isEmpty()) last else nearestFed(fedTimes, fedIndices, fedCount, times.last()),
                error = null,
                detail = null,
            )
        } catch (e: IOException) {
            Log.e(TAG, "analysis of ${v.path} failed", e)
            return failure("decodeError", e.message ?: e.toString())
        } catch (e: MediaCodec.CodecException) {
            Log.e(TAG, "analysis of ${v.path} failed", e)
            return failure("decodeError", e.diagnosticInfo ?: e.toString())
        } catch (e: IllegalStateException) {
            Log.e(TAG, "analysis of ${v.path} failed", e)
            return failure("decodeError", e.message ?: e.toString())
        } catch (e: IllegalArgumentException) {
            Log.e(TAG, "analysis of ${v.path} failed", e)
            return failure("decodeError", e.message ?: e.toString())
        } finally {
            pipeline.release()
        }
    }

    fun close() {
        synchronized(lock) {
            retriever?.let { releaseQuietly(it) }
            retriever = null
            video = null
        }
    }

    // ---------------------------------------------------------------------------------------------

    private class TrackScan(val index: Int, val format: MediaFormat, val pts: LongArray)

    private fun scanVideoTrack(path: String): TrackScan {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(path)
            val index = (0 until extractor.trackCount).firstOrNull { i ->
                extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true
            } ?: throw IOException("no video track in $path")
            extractor.selectTrack(index)
            var times = LongArray(1024)
            var n = 0
            while (true) {
                val t = extractor.sampleTime
                if (t < 0) break
                if (n == times.size) times = times.copyOf(n * 2)
                times[n++] = t
                if (!extractor.advance()) break
            }
            if (n < 2) throw IOException("video has fewer than two frames")
            val sorted = times.copyOf(n).also { it.sort() }
            return TrackScan(index, extractor.getTrackFormat(index), sorted)
        } finally {
            extractor.release()
        }
    }

    private fun detectCaptureFps(path: String, mmr: MediaMetadataRetriever, fileFps: Double): Pair<Double?, String?> {
        val media3 = CaptureFpsReader.read(path)
        media3?.androidFps?.let { return it to SOURCE_ANDROID }
        media3?.samsungFps?.let { return it to SOURCE_SAMSUNG }
        media3?.sefMaxSpeedDivisor?.takeIf { it >= 2 }?.let { return fileFps * it to SOURCE_SAMSUNG }
        val platform = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_CAPTURE_FRAMERATE)?.toDoubleOrNull()
        if (platform != null && platform.isFinite() && platform > 0.0) return platform to SOURCE_PLATFORM
        return null to null
    }

    private fun encodeUpright(bitmap: Bitmap, v: OpenVideo, maxWidth: Int): ByteArray? {
        // The platform normally returns upright frames; rotate only if this one is still in stored
        // orientation (detectable for 90/270 on non-square video).
        val stillStored = (v.rotation == 90 || v.rotation == 270) && v.storedWidth != v.storedHeight &&
            bitmap.width == v.storedWidth && bitmap.height == v.storedHeight
        val rotate = if (stillStored) v.rotation else 0
        val uprightWidth = if (rotate % 180 == 0) bitmap.width else bitmap.height
        val scale = if (uprightWidth > maxWidth) maxWidth.toFloat() / uprightWidth else 1f
        val out = if (rotate == 0 && scale == 1f) {
            bitmap
        } else {
            val matrix = Matrix().apply {
                postRotate(rotate.toFloat())
                postScale(scale, scale)
            }
            Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
        }
        return try {
            ByteArrayOutputStream(64 * 1024).use { stream ->
                if (!out.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, stream)) return null
                stream.toByteArray()
            }
        } finally {
            if (out !== bitmap) out.recycle()
        }
    }

    private class Collector : PipelineListener {
        val results = ArrayList<Pair<Measurement, List<DoubleArray>>>()
        var lastRejection: String? = null
            private set

        override fun onTrack(pointsView: List<DoubleArray>, confirmed: Boolean) = Unit

        override fun onMeasurement(m: Measurement, trackView: List<DoubleArray>) {
            results += m to trackView
        }

        override fun onRejected(reason: String, detail: String) {
            lastRejection = "$reason: $detail"
        }

        override fun onStats(stats: PipelineStats) = Unit

        /** The most confident measurement; the earliest one wins ties. */
        fun best(): Pair<Measurement, List<DoubleArray>>? {
            var best: Pair<Measurement, List<DoubleArray>>? = null
            for (r in results) if (best == null || r.first.confidence > best.first.confidence) best = r
            return best
        }
    }

    private companion object {
        const val TAG = "VideoAnalyzer"
        const val SOURCE_ANDROID = "android"
        const val SOURCE_SAMSUNG = "samsung"
        const val SOURCE_PLATFORM = "platform"
        const val TIME_STRETCH_RATIO = 1.5
        const val WARMUP_FRAMES = 2
        const val MIN_ANALYSIS_FRAMES = 5
        const val PROGRESS_STEP = 0.01
        const val JPEG_QUALITY = 85

        fun failure(code: String, detail: String) = Outcome(
            ok = false, measurement = null, trackView = emptyList(), firstFrame = -1, lastFrame = -1,
            error = code, detail = detail,
        )

        fun MediaMetadataRetriever.intMeta(key: Int): Int? = extractMetadata(key)?.trim()?.toIntOrNull()

        fun MediaFormat.intOrNull(key: String): Int? = if (containsKey(key)) getInteger(key) else null

        fun normalizeRotation(degrees: Int): Int {
            val r = ((degrees % 360) + 360) % 360
            return if (r % 90 == 0) r else 0
        }

        /** fileFps = (n − 1)·1e6 / (last − first) over the sorted PTS (docs §5). */
        fun fileFps(pts: LongArray, format: MediaFormat): Double {
            val spanUs = pts.last() - pts.first()
            if (pts.size >= 2 && spanUs > 0) return (pts.size - 1) * 1e6 / spanUs
            return format.intOrNull(MediaFormat.KEY_FRAME_RATE)?.toDouble()?.takeIf { it > 0.0 } ?: 30.0
        }

        /** Index of the sorted PTS equal to [ptsUs] (or within 1 ms of it), else −1. */
        fun frameIndexOf(pts: LongArray, ptsUs: Long): Int {
            val found = pts.binarySearch(ptsUs)
            if (found >= 0) return found
            val insertion = -found - 1
            var best = -1
            var bestDelta = Long.MAX_VALUE
            for (i in intArrayOf(insertion - 1, insertion)) {
                if (i in pts.indices) {
                    val d = abs(pts[i] - ptsUs)
                    if (d < bestDelta) {
                        bestDelta = d
                        best = i
                    }
                }
            }
            return if (bestDelta <= PTS_MATCH_TOLERANCE_US) best else -1
        }

        const val PTS_MATCH_TOLERANCE_US = 1_000L

        fun nearestFed(times: LongArray, indices: IntArray, count: Int, timeNs: Long): Int {
            var lo = 0
            var hi = count - 1
            while (lo < hi) {
                val mid = (lo + hi) ushr 1
                if (times[mid] < timeNs) lo = mid + 1 else hi = mid
            }
            val candidate = lo
            val previous = candidate - 1
            return if (previous >= 0 && abs(times[previous] - timeNs) < abs(times[candidate] - timeNs)) {
                indices[previous]
            } else {
                indices[candidate]
            }
        }

        fun releaseQuietly(mmr: MediaMetadataRetriever) {
            try {
                mmr.release()
            } catch (_: IOException) {
            } catch (_: RuntimeException) {
            }
        }
    }
}
