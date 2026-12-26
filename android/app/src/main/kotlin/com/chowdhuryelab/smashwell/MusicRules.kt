package com.chowdhuryelab.smashwell

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin

// Nothing here uses Android, so it runs in a plain test.

/**
 * Where the run is, as a place in the loop. The first step of a run is the first beat, and the
 * run takes 60 steps a second, also while a Feather works.
 */
class RunClock(private var step: Long, private var atNanos: Long) {
    fun set(step: Long, atNanos: Long) {
        this.step = step
        this.atNanos = atNanos
    }

    /** The frame that should be heard at [nanos] on the clock of System.nanoTime. */
    fun frameAt(nanos: Long): Int {
        val frame = step * FRAMES_PER_STEP + (nanos - atNanos) * LoopFormat.RATE / 1_000_000_000
        return Math.floorMod(frame, LoopFormat.FRAMES.toLong()).toInt()
    }

    private companion object {
        const val FRAMES_PER_STEP = LoopFormat.RATE / 60L
    }
}

/**
 * When the first frame of an output was heard, by many answers of Android. Each may be wrong. The
 * middle one of those of the last 1.2 s holds as long as most of them are right, also if the others
 * are far off or all of them are a little uneven.
 */
class HeardStart {
    private val answers = LongArray(MOST)
    private var count = 0

    /** Whether there are enough of them to use [nanos]. */
    val isKnown get() = count >= LEAST

    /** Whether it no longer gets better with more of them. */
    val isSettled get() = count >= MOST

    fun add(nanos: Long) {
        answers[count++ % MOST] = nanos
        // The count must not run over. The oldest still goes next.
        if (count == 2 * MOST) count = MOST
    }

    private fun sorted() = answers.copyOf(minOf(count, MOST)).apply { sort() }

    val nanos get() = sorted().let { it[it.size / 2] }

    /** How far the answers are apart. */
    val spread get() = sorted().let { it.last() - it.first() }

    companion object {
        /** One comes every 20 ms. */
        const val LEAST = 5
        const val MOST = 61
    }
}

/**
 * Reads a loop round and round, without a click where it joins, where it changes to another loop,
 * and where it jumps to another place. It is silent while the loop is not decoded far enough, but
 * goes on counting, so it comes in at the right place.
 */
class LoopMixer(first: Loop) {
    var loop = first
        private set

    /** The next frame of the loop. */
    var position = 0
        private set

    private var old: Loop? = null
    private var next: Loop? = null
    private var fadeLength = 0
    private var nextLength = 0
    private var faded = 0

    private var jumpTo = -1
    private var jumpedFrom = 0
    private var jumped = JUMP_FRAMES

    /** From 0, silent, to [START_FRAMES]. */
    private var gain = 0

    /** Whether it is heard, or on the way to it. */
    var isOpen = false
        private set

    /** Goes to [frame] and starts softly there. */
    fun start(frame: Int) {
        position = frame
        gain = 0
        isOpen = false
        jumpTo = -1
        jumped = JUMP_FRAMES
    }

    /**
     * Fades over to the same place in [to], which must be whole. If a fade is still running, that
     * one ends first.
     */
    fun change(to: Loop, frames: Int) {
        next = to.takeIf { it !== loop }
        nextLength = frames
    }

    /** To the next place where it may jump. */
    val framesToGap get() = Math.floorMod(-GAP - position, LoopFormat.BEAT)

    /** How far that place is from [frame], from minus to plus half a loop. */
    fun drift(frame: Int): Int {
        val half = LoopFormat.FRAMES / 2
        return Math.floorMod(frame - position - framesToGap + half, LoopFormat.FRAMES) - half
    }

    /** Whether it goes on at another place from the next gap on. */
    val isJumping get() = jumpTo >= 0

    /**
     * Goes on at [frame] from the next gap on, if that is too far from where it would be. Only to a
     * place that is decoded. Returns how far that is.
     */
    fun keepTime(frame: Int): Int {
        val drift = drift(frame)
        if (abs(drift) > MAX_DRIFT && (!isOpen || mayPlayAt(frame))) jumpTo = frame
        return drift
    }

    private fun mayPlayAt(frame: Int) = loop.mayStartAt(frame) && old?.mayStartAt(frame) != false

    /** How many frames can be played without a stop. */
    private fun ahead() = minOf(
        loop.ahead(position),
        old?.ahead(position) ?: Int.MAX_VALUE,
        if (jumped < JUMP_FRAMES) loop.ahead(jumpedFrom) else Int.MAX_VALUE,
    )

    /** Fills [out] with the next frames, from -1 to 1. */
    fun read(out: FloatArray) {
        for (i in out.indices step LoopFormat.CHANNELS) {
            if (old == null && next != null) beginChange()
            if (jumpTo >= 0 && framesToGap == 0) {
                jumpedFrom = position
                position = jumpTo
                jumpTo = -1
                jumped = 0
            }
            // Never louder than it can fade out again in the frames that are left.
            isOpen = ahead() > gain && (isOpen || mayPlayAt(position))
            val fade = quarter(faded, fadeLength)
            val jump = quarter(jumped, JUMP_FRAMES)
            val start = gain.toFloat() / START_FRAMES
            for (ear in 0 until LoopFormat.CHANNELS) {
                var value = sample(position, ear, fade)
                if (jumped < JUMP_FRAMES) {
                    value = value * sin(jump) + sample(jumpedFrom, ear, fade) * cos(jump)
                }
                out[i + ear] = value * start
            }
            position = (position + 1) % LoopFormat.FRAMES
            gain = if (isOpen) minOf(gain + 1, START_FRAMES) else maxOf(gain - 1, 0)
            if (jumped < JUMP_FRAMES) {
                jumped++
                jumpedFrom = (jumpedFrom + 1) % LoopFormat.FRAMES
            }
            if (old != null && ++faded >= fadeLength) old = null
        }
    }

    private fun beginChange() {
        old = loop
        loop = next!!
        next = null
        faded = 0
        fadeLength = nextLength
    }

    private fun sample(frame: Int, ear: Int, fade: Float): Float {
        val at = frame * LoopFormat.CHANNELS + ear
        val new = loop[at] / FULL
        val before = old ?: return new
        return new * sin(fade) + before[at] / FULL * cos(fade)
    }

    /** Sine and cosine of it keep the loudness of two different sounds the same. */
    private fun quarter(done: Int, length: Int) =
        if (done >= length) HALF_PI else HALF_PI * done / length

    companion object {
        const val JUMP_FRAMES = LoopFormat.RATE / 50
        const val START_FRAMES = LoopFormat.RATE / 20

        /**
         * How long before a beat it jumps: half of a quarter beat, 78 ms. Most notes begin on
         * quarter beats, so a short jump from here seldom repeats one or leaves one out.
         */
        const val GAP = LoopFormat.BEAT / 8

        /** 25 ms, docs/audio.md. */
        const val MAX_DRIFT = LoopFormat.RATE / 40
        private const val FULL = 32_768f
        private const val HALF_PI = (PI / 2).toFloat()
    }
}

/** The volume over time, in milliseconds on any clock. */
class MusicLevel(private var to: Double) {
    private var from = to
    private var moveBegan = 0L
    private var moveTime = 0L

    private var dipFrom = 0.0
    private var dip = 0.0
    private var dipBegan = 0L
    private var dipTime = -DIP_UP

    private var endBegan = 0L
    private var endTime = -1L

    /** Goes to [db] in [time]. */
    fun move(db: Double, now: Long, time: Long) {
        from = moved(now)
        to = db
        moveBegan = now
        moveTime = time
    }

    /** Is [db] lower or higher for [time], and then comes back. */
    fun dip(db: Double, now: Long, time: Long) {
        dipFrom = dipped(now)
        dip = db
        dipBegan = now
        dipTime = time
    }

    /** Fades out in [time], unless it ends sooner anyway. */
    fun end(now: Long, time: Long) {
        if (endTime >= 0 && endBegan + endTime <= now + time) return
        endBegan = now
        endTime = time
    }

    fun isOver(now: Long) = endTime >= 0 && now - endBegan >= endTime

    /** What to multiply the samples by. */
    fun at(now: Long): Float {
        if (isOver(now)) return 0f
        val fade = if (endTime < 0) 1.0 else cos(PI / 2 * (now - endBegan) / endTime)
        return (10.0.pow((moved(now) + dipped(now)) / 20) * fade).toFloat()
    }

    private fun moved(now: Long) = between(from, to, now - moveBegan, moveTime)

    private fun dipped(now: Long): Double {
        val since = now - dipBegan
        return if (since < dipTime) {
            between(dipFrom, dip, since, DIP_DOWN)
        } else {
            between(dip, 0.0, since - dipTime, DIP_UP)
        }
    }

    private fun between(from: Double, to: Double, since: Long, time: Long) =
        if (since >= time) to else from + (to - from) * since / time

    private companion object {
        const val DIP_DOWN = 20L
        const val DIP_UP = 200L
    }
}
