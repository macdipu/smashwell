package com.chowdhuryelab.smashwell

import android.content.res.AssetFileDescriptor
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Makes copies of a sound at other pitches.
 *
 * SoundPool can change the pitch while playing, but Android mixes such a sound on its slow path,
 * some tens of milliseconds later. A copy keeps the sample rate and stays on the fast path.
 */
class PitchedSound(source: AssetFileDescriptor) {
    private val sampleRate: Int
    private val samples: ShortArray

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

    /** Writes a WAV file that sounds [pitch] times as high, and is that much shorter. */
    fun write(pitch: Double, file: File) {
        val length = (samples.size / pitch).toInt()
        val wav = ByteBuffer.allocate(WAV_HEADER + length * 2).order(ByteOrder.LITTLE_ENDIAN)
        wav.put("RIFF".toByteArray()).putInt(WAV_HEADER - 8 + length * 2)
        wav.put("WAVEfmt ".toByteArray()).putInt(16)
        wav.putShort(1).putShort(1).putInt(sampleRate).putInt(sampleRate * 2)
        wav.putShort(2).putShort(16)
        wav.put("data".toByteArray()).putInt(length * 2)
        for (i in 0 until length) {
            val at = i * pitch
            val before = at.toInt()
            val row = ((at - before) * PHASES).toInt() * TAPS
            var sum = 0f
            for (tap in 0 until TAPS) {
                val place = before + tap - TAPS / 2 + 1
                if (place in samples.indices) sum += samples[place] * FILTER[row + tap]
            }
            wav.putShort(sum.roundToInt().coerceIn(-32768, 32767).toShort())
        }
        file.writeBytes(wav.array())
    }

    private companion object {
        const val WAIT_US = 5_000L
        const val WAV_HEADER = 44
        const val TAPS = 16
        const val PHASES = 512

        /** Reads between samples: a sinc curve under a Hann window, for each of PHASES places. */
        val FILTER = FloatArray(PHASES * TAPS) { i ->
            val x = i % TAPS - TAPS / 2 + 1 - (i / TAPS) / PHASES.toDouble()
            val sinc = if (x == 0.0) 1.0 else sin(PI * x) / (PI * x)
            (sinc * (0.5 + 0.5 * cos(PI * x / (TAPS / 2)))).toFloat()
        }
    }
}
