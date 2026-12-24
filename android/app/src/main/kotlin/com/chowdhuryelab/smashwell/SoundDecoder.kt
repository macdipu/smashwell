package com.chowdhuryelab.smashwell

import android.content.res.AssetFileDescriptor
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Process
import java.nio.ByteOrder
import java.nio.ShortBuffer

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
 * Decodes a whole music loop into [loop], from the start on. Decoded once, it can be played in a
 * circle and from any place without a gap. A decoder that runs along would have to start again in
 * each round, exactly in time, and differs from phone to phone.
 *
 * The first seconds come as fast as they can, because a run may wait for them. The rest leaves the
 * phone to the game, on the thread of the caller. Gives up with an error if [isWanted] says no.
 */
fun decodeLoop(source: AssetFileDescriptor, loop: Loop, isWanted: () -> Boolean) {
    var isBehind = false
    decodeSound(source, LoopFormat.CHANNELS, LoopFormat.RATE) { part ->
        check(isWanted()) { "no longer wanted" }
        loop.put(part, System.nanoTime())
        if (!isBehind && loop.frames >= FIRST_FRAMES) {
            isBehind = true
            Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
        }
    }
}

/** Gives the 16 bit samples of a file to [onPart], bit by bit. Returns the sample rate. */
private fun decodeSound(
    source: AssetFileDescriptor,
    channels: Int,
    rate: Int? = null,
    onPart: (ShortBuffer) -> Unit,
): Int {
    val extractor = MediaExtractor()
    try {
        extractor.setDataSource(source)
        val format = extractor.getTrackFormat(0)
        extractor.selectTrack(0)
        val found = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        check(found == channels) { "$found channels" }
        val foundRate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        check(rate == null || foundRate == rate) { "$foundRate Hz" }
        decode(extractor, format, onPart)
        return foundRate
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
        // Counted, because the clock goes on while Android has frozen the app.
        var waits = 0
        while (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM == 0) {
            check(waits++ < MOST_WAITS) { "the decoder hangs" }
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
                waits = 0
            }
        }
    } finally {
        codec.release()
    }
}

/** 5 s of music. */
private const val FIRST_FRAMES = 5 * LoopFormat.RATE
private const val WAIT_US = 5_000L

/** 5 s. */
private const val MOST_WAITS = 1_000
