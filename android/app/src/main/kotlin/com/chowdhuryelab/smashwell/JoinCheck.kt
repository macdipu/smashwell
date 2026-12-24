package com.chowdhuryelab.smashwell

import android.media.AudioTimestamp
import java.nio.ShortBuffer
import kotlin.math.abs
import kotlin.math.roundToInt

/**
 * Looks at the samples that Android really took around each place where the loop starts again.
 * Runs only while the log is on.
 */
class JoinCheck {
    /** The last frames taken, in a circle. */
    private val taken = FloatArray(3 * NEAR * LoopFormat.CHANNELS)
    private var count = 0L
    private var joinAt = -1L
    private var lastJoin = -1L
    private var lastFrame = 0L
    private var lastNanos = 0L

    /** After [read] frames of a track, the loop is at [position]. */
    fun onRead(read: Long, position: Int, chunk: Int) {
        if (position < chunk && read - position > NEAR) joinAt = read - position
    }

    /** Returns a line for the log if a join is complete. */
    fun onTaken(
        samples: FloatArray, from: Int, size: Int,
        loop: ShortBuffer, stamp: AudioTimestamp, underruns: Int,
    ): String? {
        for (i in from until from + size) taken[(count++ % taken.size).toInt()] = samples[i]
        val join = joinAt * LoopFormat.CHANNELS
        // Android takes up to one chunk at once, and only the last frames are kept.
        if (joinAt < 0 || count < join + NEAR * LoopFormat.CHANNELS) return null
        joinAt = -1

        var different = 0
        var step = 0
        var largest = 0
        val total = LoopFormat.FRAMES * LoopFormat.CHANNELS
        // At least one chunk of it was before the join.
        for (at in count - taken.size until count) {
            val value = whole(at)
            if (value != loop[Math.floorMod(at - join, total.toLong()).toInt()].toInt()) different++
            if (at < count - taken.size + LoopFormat.CHANNELS) continue
            val change = abs(value - whole(at - LoopFormat.CHANNELS))
            if (at - join in 0 until LoopFormat.CHANNELS) {
                step = maxOf(step, change)
            } else {
                largest = maxOf(largest, change)
            }
        }
        val frame = join / LoopFormat.CHANNELS
        val since = if (lastJoin < 0) "first" else "${frame - lastJoin} frames after the last"
        val late = (stamp.nanoTime - lastNanos) / 1_000 -
            (stamp.framePosition - lastFrame) * 1_000_000 / LoopFormat.RATE
        val clock = if (lastJoin < 0) "" else ", output $late us behind the clock since then"
        lastJoin = frame
        lastFrame = stamp.framePosition
        lastNanos = stamp.nanoTime
        val before = (3 downTo 1).map { whole(join - it * LoopFormat.CHANNELS) }
        val after = (0..2).map { whole(join + it * LoopFormat.CHANNELS) }
        return "join at frame $frame, $since: left $before then $after, step $step, " +
            "largest beside it $largest, $different of ${taken.size} samples differ from the " +
            "loop, $underruns underruns$clock"
    }

    private fun whole(at: Long) = (taken[(at % taken.size).toInt()] * 32_768).roundToInt()

    private companion object {
        /** 20 ms, more than a chunk that Android takes at once. */
        const val NEAR = 960
    }
}
