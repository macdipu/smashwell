package com.chowdhuryelab.smashwell

import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.ShortBuffer

// Nothing here uses Android, so it runs in a plain test. A frame is one sample for each ear.

/** What every loop file has, by docs/audio.md. */
object LoopFormat {
    const val RATE = 48_000
    const val CHANNELS = 2
    const val FRAMES = 2_880_000

    /** 4 beats at 96 a minute. */
    const val BAR = 120_000
}

/**
 * A loop in memory, 11.5 MB. One thread decodes into it from the start on, while another may
 * play what is there already. [began] is when that work started, on the clock of System.nanoTime.
 */
class Loop(private val began: Long, private val samples: ShortBuffer = empty()) {
    private val writer = samples.duplicate()

    /** The frames from the start that can be played. Written after the samples of them. */
    @Volatile
    var frames = 0
        private set

    /** How many frames the decoder gave, also those that are too many. */
    @Volatile
    var decoded = 0L
        private set

    /** Seconds of music in a second of work. */
    @Volatile
    private var speed = 0.0

    val isWhole get() = frames == LoopFormat.FRAMES

    operator fun get(sample: Int) = samples[sample]

    /** Adds the next samples at the time [now]. */
    fun put(part: ShortBuffer, now: Long) {
        decoded += part.remaining() / LoopFormat.CHANNELS
        if (part.remaining() > writer.remaining()) {
            part.limit(part.position() + writer.remaining())
        }
        writer.put(part)
        val ready = writer.position() / LoopFormat.CHANNELS
        speed = ready * 1e9 / LoopFormat.RATE / (now - began).coerceAtLeast(1)
        frames = ready
    }

    /**
     * Call after the last [put]. Returns what is wrong with the length, or null. If only a little
     * is missing, it is silent, and may click. Otherwise this is no loop.
     */
    fun finish(): String? {
        val missing = LoopFormat.FRAMES - decoded
        if (missing == 0L) return null
        val text = "$decoded frames decoded, not ${LoopFormat.FRAMES}"
        check(missing in -LONGEST_ERROR..LONGEST_ERROR) { text }
        frames = LoopFormat.FRAMES
        return text
    }

    /** How many frames can be played from [position] on. */
    fun ahead(position: Int): Int {
        val ready = frames
        if (ready == LoopFormat.FRAMES) return Int.MAX_VALUE
        return (ready - position).coerceAtLeast(0)
    }

    /**
     * Whether to start at [position] now. The decoder must be some way ahead, and fast enough to
     * reach the end of the loop first.
     */
    fun mayStartAt(position: Int): Boolean {
        val ahead = ahead(position)
        if (ahead == Int.MAX_VALUE) return true
        val toDecode = LoopFormat.FRAMES - position - ahead
        return ahead >= HEAD_START && (LoopFormat.FRAMES - position) * speed >= toDecode
    }

    companion object {
        /** 2 s. */
        const val HEAD_START = 2 * LoopFormat.RATE

        /** 0.1 s. */
        private const val LONGEST_ERROR = LoopFormat.RATE / 10L

        private fun empty() = ByteBuffer
            .allocateDirect(LoopFormat.FRAMES * LoopFormat.CHANNELS * Short.SIZE_BYTES)
            .order(ByteOrder.nativeOrder())
            .asShortBuffer()
    }
}
