package com.chowdhuryelab.smashwell

import java.nio.ShortBuffer
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin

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
 * Reads a loop round and round, without a click where it joins, where it changes to another loop,
 * and where it jumps to another place.
 */
class LoopMixer(first: ShortBuffer) {
    var loop = first
        private set

    /** The next frame of the loop. */
    var position = 0
        private set

    private var old: ShortBuffer? = null
    private var next: ShortBuffer? = null
    private var fadeLength = 0
    private var nextLength = 0
    private var faded = 0

    private var jumpTo = -1
    private var jumpedFrom = 0
    private var jumped = JUMP_FRAMES
    private var started = 0

    /** Goes to [frame] and starts softly there. */
    fun start(frame: Int) {
        position = frame
        started = 0
        jumpTo = -1
        jumped = JUMP_FRAMES
    }

    /** Fades over to the same place in [to]. If a fade is still running, that one ends first. */
    fun change(to: ShortBuffer, frames: Int) {
        next = to.takeIf { it !== loop }
        nextLength = frames
    }

    val framesToBar get() = Math.floorMod(-position, LoopFormat.BAR)

    /** How far the next bar line is from [frame], from minus to plus half a loop. */
    fun drift(frame: Int): Int {
        val half = LoopFormat.FRAMES / 2
        return Math.floorMod(frame - position - framesToBar + half, LoopFormat.FRAMES) - half
    }

    /** At the next bar line, goes on at [frame] instead. */
    fun jumpAtBar(frame: Int) {
        jumpTo = frame
    }

    /** Fills [out] with the next frames, from -1 to 1. */
    fun read(out: FloatArray) {
        for (i in out.indices step LoopFormat.CHANNELS) {
            if (old == null && next != null) beginChange()
            if (jumpTo >= 0 && position % LoopFormat.BAR == 0) {
                jumpedFrom = position
                position = jumpTo
                jumpTo = -1
                jumped = 0
            }
            val fade = quarter(faded, fadeLength)
            val jump = quarter(jumped, JUMP_FRAMES)
            val start = started.toFloat() / START_FRAMES
            for (ear in 0 until LoopFormat.CHANNELS) {
                var value = sample(position, ear, fade)
                if (jumped < JUMP_FRAMES) {
                    value = value * sin(jump) + sample(jumpedFrom, ear, fade) * cos(jump)
                }
                out[i + ear] = value * start
            }
            position = (position + 1) % LoopFormat.FRAMES
            if (started < START_FRAMES) started++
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
