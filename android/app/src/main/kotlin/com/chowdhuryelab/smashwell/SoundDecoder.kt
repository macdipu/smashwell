package com.chowdhuryelab.smashwell

import android.content.res.AssetFileDescriptor
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.ShortBuffer
import kotlin.math.abs

/** Decodes a short mono sound file. */
class SoundDecoder(source: AssetFileDescriptor) {
    val sampleRate: Int
    val samples: ShortArray

    init {
        var decoded = ShortArray(0)
        sampleRate = decodeSound(source, channels = 1) { part ->
            val start = decoded.size
            decoded = decoded.copyOf(start + part.remaining())
            part.get(decoded, start, decoded.size - start)
        }
        samples = decoded
    }
}

/**
 * Decodes a whole music loop, 11.5 MB. Decoded once, it can be played in a circle and from any
 * place without a gap. A decoder that runs along would have to start again in each round, exactly
 * in time, and differs from phone to phone.
 *
 * Gives up with an error if [isWanted] says no.
 */
fun decodeLoop(source: AssetFileDescriptor, isWanted: () -> Boolean): ShortBuffer {
    val size = LoopFormat.FRAMES * LoopFormat.CHANNELS
    val loop = ByteBuffer.allocateDirect(size * 2).order(ByteOrder.nativeOrder()).asShortBuffer()
    var decoded = 0
    val rate = decodeSound(source, LoopFormat.CHANNELS) { part ->
        check(isWanted()) { "no longer wanted" }
        decoded += part.remaining()
        if (part.remaining() > loop.remaining()) part.limit(part.position() + loop.remaining())
        loop.put(part)
    }
    check(rate == LoopFormat.RATE) { "$rate Hz" }
    // The rest of the buffer is silent. A phone whose decoder leaves out a little may click.
    check(abs(decoded - size) < rate / 5) { "${decoded / LoopFormat.CHANNELS} frames" }
    loop.clear()
    return loop
}

/** Gives the 16 bit samples of a file to [onPart], bit by bit. Returns the sample rate. */
private fun decodeSound(
    source: AssetFileDescriptor,
    channels: Int,
    onPart: (ShortBuffer) -> Unit,
): Int {
    val extractor = MediaExtractor()
    try {
        extractor.setDataSource(source)
        val format = extractor.getTrackFormat(0)
        extractor.selectTrack(0)
        val found = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        check(found == channels) { "$found channels" }
        decode(extractor, format, onPart)
        return format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
    } finally {
        extractor.release()
    }
}

private fun decode(extractor: MediaExtractor, format: MediaFormat, onPart: (ShortBuffer) -> Unit) {
    val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
    try {
        codec.configure(format, null, null, 0)
        codec.start()
        val info = MediaCodec.BufferInfo()
        var allSent = false
        var giveUp = System.nanoTime() + LONGEST_WAIT_NS
        while (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM == 0) {
            check(System.nanoTime() < giveUp) { "the decoder hangs" }
            // All that it takes, because waiting for each packet alone is many times slower.
            var sent = false
            while (!allSent) {
                val input = codec.dequeueInputBuffer(0)
                if (input < 0) break
                sent = true
                val size = extractor.readSampleData(codec.getInputBuffer(input)!!, 0)
                allSent = size < 0
                val flags = if (allSent) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0
                codec.queueInputBuffer(
                    input, 0, size.coerceAtLeast(0), extractor.sampleTime.coerceAtLeast(0), flags,
                )
                extractor.advance()
            }
            val output = codec.dequeueOutputBuffer(info, if (sent) 0 else WAIT_US)
            if (output == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                val encoding = codec.outputFormat
                    .getInteger(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
                check(encoding == AudioFormat.ENCODING_PCM_16BIT) { "not 16 bit" }
            } else if (output >= 0) {
                val part = codec.getOutputBuffer(output)!!.order(ByteOrder.nativeOrder())
                onPart(part.asShortBuffer().apply { limit(info.size / 2) })
                codec.releaseOutputBuffer(output, false)
                giveUp = System.nanoTime() + LONGEST_WAIT_NS
            }
        }
    } finally {
        codec.release()
    }
}

private const val WAIT_US = 5_000L
private const val LONGEST_WAIT_NS = 5_000_000_000
