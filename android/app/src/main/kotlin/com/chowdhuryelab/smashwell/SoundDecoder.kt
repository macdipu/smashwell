package com.chowdhuryelab.smashwell

import android.content.res.AssetFileDescriptor
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.nio.ByteOrder

/** Decodes a short mono sound file. */
class SoundDecoder(source: AssetFileDescriptor) {
    val sampleRate: Int
    val samples: ShortArray

    init {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(source)
            val format = extractor.getTrackFormat(0)
            extractor.selectTrack(0)
            sampleRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            check(format.getInteger(MediaFormat.KEY_CHANNEL_COUNT) == 1) { "not mono" }
            samples = decode(extractor, format)
        } finally {
            extractor.release()
        }
    }

    private fun decode(extractor: MediaExtractor, format: MediaFormat): ShortArray {
        val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
        try {
            codec.configure(format, null, null, 0)
            codec.start()
            var decoded = ShortArray(0)
            val info = MediaCodec.BufferInfo()
            var allSent = false
            val giveUp = System.nanoTime() + 5_000_000_000
            while (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM == 0) {
                check(System.nanoTime() < giveUp) { "the decoder hangs" }
                val input = if (allSent) -1 else codec.dequeueInputBuffer(WAIT_US)
                if (input >= 0) {
                    val size = extractor.readSampleData(codec.getInputBuffer(input)!!, 0)
                    allSent = size < 0
                    val flags = if (allSent) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0
                    codec.queueInputBuffer(
                        input, 0, size.coerceAtLeast(0), extractor.sampleTime.coerceAtLeast(0), flags,
                    )
                    extractor.advance()
                }
                val output = codec.dequeueOutputBuffer(info, WAIT_US)
                if (output == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    val encoding = codec.outputFormat
                        .getInteger(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
                    check(encoding == AudioFormat.ENCODING_PCM_16BIT) { "not 16 bit" }
                } else if (output >= 0) {
                    val part = codec.getOutputBuffer(output)!!
                        .order(ByteOrder.nativeOrder()).asShortBuffer()
                    val start = decoded.size
                    decoded = decoded.copyOf(start + info.size / 2)
                    part.get(decoded, start, info.size / 2)
                    codec.releaseOutputBuffer(output, false)
                }
            }
            return decoded
        } finally {
            codec.release()
        }
    }

    private companion object {
        const val WAIT_US = 5_000L
    }
}
