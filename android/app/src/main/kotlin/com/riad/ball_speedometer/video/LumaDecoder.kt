package com.riad.ball_speedometer.video

import android.graphics.ImageFormat
import android.graphics.Rect
import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaCodecList
import android.media.MediaExtractor
import android.media.MediaFormat
import android.util.Log
import java.io.IOException
import java.nio.Buffer
import java.nio.ByteBuffer

/** Decoding failed in a way the user cannot fix by changing the analysis inputs. */
internal class DecodeException(message: String, cause: Throwable? = null) : IOException(message, cause)

/**
 * One decoded frame's 8-bit luma plane in the decoder's stored (unrotated) orientation.
 * Valid only inside the [LumaDecoder.decode] callback.
 */
internal class LumaFrame(
    val buffer: ByteBuffer,
    val rowStride: Int,
    val width: Int,
    val height: Int,
    /** Valid picture area inside the buffer. */
    val crop: Rect,
    val presentationTimeUs: Long,
)

/**
 * Sequential MediaCodec decode of one video track into luma planes (flexible YUV via
 * [MediaCodec.getOutputImage], with a raw-buffer fallback for linear YUV 4:2:0 layouts and
 * 10-bit P010 converted to 8 bit).
 */
internal class LumaDecoder(private val path: String, private val trackIndex: Int) {

    /**
     * Decodes from the sync frame at or before [fromPtsUs]. [onFrame] gets every output frame in
     * presentation order and returns false to stop; [stop] is polled between codec calls.
     */
    fun decode(fromPtsUs: Long, stop: () -> Boolean, onFrame: (LumaFrame) -> Boolean) {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(path)
            extractor.selectTrack(trackIndex)
            val format = extractor.getTrackFormat(trackIndex)
            codec = startDecoder(format)
            extractor.seekTo(fromPtsUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            loop(extractor, codec, stop, onFrame)
        } finally {
            codec?.let { c ->
                try {
                    c.stop()
                } catch (_: IllegalStateException) {
                }
                c.release()
            }
            extractor.release()
        }
    }

    private fun loop(extractor: MediaExtractor, codec: MediaCodec, stop: () -> Boolean, onFrame: (LumaFrame) -> Boolean) {
        val info = MediaCodec.BufferInfo()
        var outputFormat: MediaFormat? = null
        var inputDone = false
        var idleLoops = 0
        while (true) {
            if (stop()) return
            var progressed = false
            if (!inputDone) {
                val inIndex = codec.dequeueInputBuffer(INPUT_TIMEOUT_US)
                if (inIndex >= 0) {
                    val input = codec.getInputBuffer(inIndex) ?: throw DecodeException("codec returned no input buffer")
                    val size = extractor.readSampleData(input, 0)
                    if (size < 0) {
                        codec.queueInputBuffer(inIndex, 0, 0, 0L, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inputDone = true
                    } else {
                        codec.queueInputBuffer(inIndex, 0, size, extractor.sampleTime, 0)
                        extractor.advance()
                    }
                    progressed = true
                }
            }
            val outIndex = codec.dequeueOutputBuffer(info, OUTPUT_TIMEOUT_US)
            if (outIndex >= 0) {
                progressed = true
                val endOfStream = (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0
                var keepGoing = true
                if (info.size > 0) {
                    keepGoing = withLuma(codec, outIndex, info, outputFormat ?: codec.outputFormat, onFrame)
                }
                codec.releaseOutputBuffer(outIndex, false)
                if (endOfStream || !keepGoing) return
            } else if (outIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                outputFormat = codec.outputFormat
                progressed = true
            }
            if (progressed) {
                idleLoops = 0
            } else if (++idleLoops > MAX_IDLE_LOOPS) {
                throw DecodeException("decoder stalled")
            }
        }
    }

    private fun withLuma(
        codec: MediaCodec, index: Int, info: MediaCodec.BufferInfo, format: MediaFormat, onFrame: (LumaFrame) -> Boolean,
    ): Boolean {
        val image: Image? = try {
            codec.getOutputImage(index)
        } catch (_: IllegalStateException) {
            null
        }
        if (image != null) {
            image.use { img ->
                val plane = img.planes[0]
                val crop = validCrop(img.cropRect, img.width, img.height)
                return when {
                    plane.pixelStride == 1 && img.format != ImageFormat.YCBCR_P010 ->
                        onFrame(LumaFrame(plane.buffer, plane.rowStride, img.width, img.height, crop, info.presentationTimeUs))
                    plane.pixelStride == 2 -> {
                        val luma = highBytes(plane.buffer, plane.rowStride, img.width, img.height)
                        onFrame(LumaFrame(luma, img.width, img.width, img.height, crop, info.presentationTimeUs))
                    }
                    else -> throw DecodeException("unsupported luma layout (pixelStride ${plane.pixelStride}, format ${img.format})")
                }
            }
        }
        // Raw-buffer fallback: only linear layouts whose first plane is 8-bit Y.
        val colorFormat = format.intOr(MediaFormat.KEY_COLOR_FORMAT, -1)
        if (colorFormat !in LINEAR_YUV420) throw DecodeException("unsupported decoder color format $colorFormat")
        val width = format.intOr(MediaFormat.KEY_WIDTH, 0)
        val height = format.intOr(MediaFormat.KEY_HEIGHT, 0)
        if (width <= 0 || height <= 0) throw DecodeException("decoder output has no size")
        val stride = format.intOr(MediaFormat.KEY_STRIDE, width).let { if (it >= width) it else width }
        val output = codec.getOutputBuffer(index) ?: throw DecodeException("codec returned no output buffer")
        val view = output.duplicate()
        (view as Buffer).position(info.offset)
        val luma = view.slice()
        val crop = if (format.containsKey(KEY_CROP_LEFT) && format.containsKey(KEY_CROP_RIGHT) &&
            format.containsKey(KEY_CROP_TOP) && format.containsKey(KEY_CROP_BOTTOM)
        ) {
            Rect(
                format.getInteger(KEY_CROP_LEFT), format.getInteger(KEY_CROP_TOP),
                format.getInteger(KEY_CROP_RIGHT) + 1, format.getInteger(KEY_CROP_BOTTOM) + 1,
            )
        } else {
            Rect(0, 0, width, height)
        }
        return onFrame(LumaFrame(luma, stride, width, height, validCrop(crop, width, height), info.presentationTimeUs))
    }

    /** P010 stores 10-bit samples in the top bits of little-endian 16-bit words: the high byte is the 8-bit value. */
    private var p010Scratch: ByteBuffer? = null

    private fun highBytes(src: ByteBuffer, rowStride: Int, width: Int, height: Int): ByteBuffer {
        val size = width * height
        val dst = p010Scratch?.takeIf { it.capacity() == size } ?: ByteBuffer.allocateDirect(size).also { p010Scratch = it }
        for (r in 0 until height) {
            val srcRow = r * rowStride
            val dstRow = r * width
            for (c in 0 until width) dst.put(dstRow + c, src.get(srcRow + 2 * c + 1))
        }
        return dst
    }

    private fun startDecoder(format: MediaFormat): MediaCodec {
        val mime = format.getString(MediaFormat.KEY_MIME) ?: throw DecodeException("video track has no MIME type")
        format.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
        val names = LinkedHashSet<String>()
        try {
            MediaCodecList(MediaCodecList.REGULAR_CODECS).findDecoderForFormat(format)?.let { names += it }
        } catch (_: IllegalArgumentException) {
        }
        MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos
            .filter { !it.isEncoder && it.supportedTypes.any { t -> t.equals(mime, ignoreCase = true) } }
            .forEach { names += it.name }
        var lastError: Exception? = null
        for (name in names) {
            val codec = try {
                MediaCodec.createByCodecName(name)
            } catch (e: IOException) {
                lastError = e
                continue
            } catch (e: IllegalArgumentException) {
                lastError = e
                continue
            }
            try {
                codec.configure(format, null, null, 0)
                codec.start()
                return codec
            } catch (e: IllegalStateException) {
                lastError = e
            } catch (e: IllegalArgumentException) {
                lastError = e
            }
            Log.w(TAG, "decoder $name rejected $mime", lastError)
            codec.release()
        }
        throw DecodeException("no decoder could start for $mime", lastError)
    }

    private companion object {
        const val TAG = "LumaDecoder"
        const val INPUT_TIMEOUT_US = 2_000L
        const val OUTPUT_TIMEOUT_US = 10_000L
        /** ~10 s of no progress at OUTPUT_TIMEOUT_US per idle loop. */
        const val MAX_IDLE_LOOPS = 1_000
        const val KEY_CROP_LEFT = "crop-left"
        const val KEY_CROP_TOP = "crop-top"
        const val KEY_CROP_RIGHT = "crop-right"
        const val KEY_CROP_BOTTOM = "crop-bottom"

        @Suppress("DEPRECATION")
        val LINEAR_YUV420 = setOf(
            MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Planar,
            MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420PackedPlanar,
            MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420SemiPlanar,
            MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420PackedSemiPlanar,
            MediaCodecInfo.CodecCapabilities.COLOR_TI_FormatYUV420PackedSemiPlanar,
            // OMX_QCOM_COLOR_FormatYUV420PackedSemiPlanar32m: linear NV12 with aligned stride.
            0x7FA30C04,
        )

        fun MediaFormat.intOr(key: String, fallback: Int): Int =
            if (containsKey(key)) getInteger(key) else fallback

        fun validCrop(crop: Rect?, width: Int, height: Int): Rect {
            val full = Rect(0, 0, width, height)
            if (crop == null || crop.isEmpty) return full
            val clipped = Rect(crop)
            return if (clipped.intersect(full) && !clipped.isEmpty) clipped else full
        }
    }
}
