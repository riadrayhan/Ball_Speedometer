package com.riad.ball_speedometer.video

import android.net.Uri
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.DataReader
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.ParsableByteArray
import androidx.media3.common.util.UnstableApi
import androidx.media3.container.MdtaMetadataEntry
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.FileDataSource
import androidx.media3.extractor.DefaultExtractorInput
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.DiscardingTrackOutput
import androidx.media3.extractor.Extractor
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.PositionHolder
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.TrackOutput
import androidx.media3.extractor.metadata.mp4.SlowMotionData
import androidx.media3.extractor.metadata.mp4.SmtaMetadataEntry
import androidx.media3.extractor.mp4.Mp4Extractor
import androidx.media3.extractor.text.SubtitleParser
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer

/**
 * Reads slow-motion capture metadata from an MP4 with Media3's MP4 parser (docs §5).
 *
 * Media3 1.11 moved `MetadataRetriever` out of media3-exoplayer (into media3-inspector), so this
 * drives the same [Mp4Extractor] that MetadataRetriever would use — built by
 * `DefaultExtractorsFactory().setMp4ExtractorFlags(FLAG_READ_SEF_DATA)` — directly over a
 * [FileDataSource] until it has emitted the track formats. With FLAG_READ_SEF_DATA the extractor
 * first reads Samsung's SEF trailer (SlowMotionData), then the moov box; the video track's
 * Format.metadata then carries the `com.android.capture.fps` mdta entry and/or the Samsung
 * `smta` entry. Sample data is never read.
 */
@OptIn(UnstableApi::class)
internal object CaptureFpsReader {
    private const val TAG = "CaptureFpsReader"
    private const val MAX_READS = 100_000
    private const val MAX_SEEKS = 64

    data class Found(
        /** `com.android.capture.fps` (Android / CameraX / Pixel convention). */
        val androidFps: Double?,
        /** Samsung `smta` capture frame rate. */
        val samsungFps: Double?,
        /** Largest Samsung SEF slow-motion segment speed divisor, if SEF data exists. */
        val sefMaxSpeedDivisor: Int?,
    )

    /** Null when the file is not an MP4 Media3 can parse (or parsing fails / times out). */
    fun read(path: String, timeoutMs: Long = 4_000L): Found? {
        val extractor = createExtractor()
        val output = FormatCollector()
        val dataSource = FileDataSource()
        val uri = Uri.fromFile(File(path))
        val deadline = System.nanoTime() + timeoutMs * 1_000_000L
        try {
            extractor.init(output)
            val positionHolder = PositionHolder()
            var position = 0L
            var seeks = 0
            var reads = 0
            while (!output.tracksEnded) {
                val opened = dataSource.open(DataSpec.Builder().setUri(uri).setPosition(position).build())
                val length = if (opened == C.LENGTH_UNSET.toLong()) C.LENGTH_UNSET.toLong() else position + opened
                val input = DefaultExtractorInput(dataSource, position, length)
                var result = Extractor.RESULT_CONTINUE
                while (result == Extractor.RESULT_CONTINUE && !output.tracksEnded) {
                    if (++reads > MAX_READS || System.nanoTime() > deadline) {
                        Log.w(TAG, "metadata scan of $path gave up after $reads reads")
                        return null
                    }
                    result = extractor.read(input, positionHolder)
                }
                dataSource.close()
                if (result != Extractor.RESULT_SEEK || output.tracksEnded) break
                if (++seeks > MAX_SEEKS) return null
                position = positionHolder.position
            }
            val video = output.formats.firstOrNull { (type, format) ->
                type == C.TRACK_TYPE_VIDEO || MimeTypes.isVideo(format.sampleMimeType)
            }?.second ?: return null
            return parse(video)
        } catch (e: IOException) {
            Log.w(TAG, "metadata scan of $path failed", e)
            return null
        } catch (e: RuntimeException) {
            // Media3 throws IllegalArgumentException / ParserException-like runtime errors for
            // malformed boxes (e.g. a non-float32 capture-fps entry); the platform key is the fallback.
            Log.w(TAG, "metadata scan of $path failed", e)
            return null
        } finally {
            try {
                dataSource.close()
            } catch (_: IOException) {
            }
            extractor.release()
        }
    }

    private fun createExtractor(): Extractor =
        DefaultExtractorsFactory()
            .setMp4ExtractorFlags(Mp4Extractor.FLAG_READ_SEF_DATA)
            .createExtractors()
            .firstOrNull { it is Mp4Extractor }
            ?: Mp4Extractor(SubtitleParser.Factory.UNSUPPORTED, Mp4Extractor.FLAG_READ_SEF_DATA)

    private fun parse(format: Format): Found {
        var androidFps: Double? = null
        var samsungFps: Double? = null
        var maxDivisor: Int? = null
        val metadata = format.metadata
        if (metadata != null) {
            for (i in 0 until metadata.length()) {
                when (val entry = metadata.get(i)) {
                    is MdtaMetadataEntry ->
                        if (entry.key == MdtaMetadataEntry.KEY_ANDROID_CAPTURE_FPS &&
                            entry.typeIndicator == MdtaMetadataEntry.TYPE_INDICATOR_FLOAT32 &&
                            entry.value.size == 4
                        ) {
                            // Big-endian float32 (ByteBuffer's default order).
                            val fps = ByteBuffer.wrap(entry.value).float.toDouble()
                            if (fps.isFinite() && fps > 0.0) androidFps = fps
                        }
                    is SmtaMetadataEntry ->
                        if (entry.captureFrameRate != C.RATE_UNSET && entry.captureFrameRate > 0f) {
                            samsungFps = entry.captureFrameRate.toDouble()
                        }
                    is SlowMotionData ->
                        entry.segments.maxOfOrNull { it.speedDivisor }?.let { maxDivisor = it }
                    else -> Unit
                }
            }
        }
        return Found(androidFps, samsungFps, maxDivisor)
    }

    /** Collects the format of every track; sample data (if the extractor gets that far) is discarded. */
    private class FormatCollector : ExtractorOutput {
        val outputs = ArrayList<Pair<Int, FormatCapture>>()
        var tracksEnded = false
            private set

        val formats: List<Pair<Int, Format>>
            get() = outputs.mapNotNull { (type, capture) -> capture.format?.let { type to it } }

        override fun track(id: Int, type: Int): TrackOutput = FormatCapture().also { outputs += type to it }

        override fun endTracks() {
            tracksEnded = true
        }

        override fun seekMap(seekMap: SeekMap) = Unit
    }

    private class FormatCapture : TrackOutput {
        private val discard = DiscardingTrackOutput()
        var format: Format? = null
            private set

        override fun format(format: Format) {
            this.format = format
        }

        override fun sampleData(input: DataReader, length: Int, allowEndOfInput: Boolean, sampleDataPart: Int): Int =
            discard.sampleData(input, length, allowEndOfInput, sampleDataPart)

        override fun sampleData(data: ParsableByteArray, length: Int, sampleDataPart: Int) =
            discard.sampleData(data, length, sampleDataPart)

        override fun sampleMetadata(timeUs: Long, flags: Int, size: Int, offset: Int, cryptoData: TrackOutput.CryptoData?) = Unit
    }
}
