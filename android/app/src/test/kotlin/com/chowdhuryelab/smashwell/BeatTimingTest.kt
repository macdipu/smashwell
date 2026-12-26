package com.chowdhuryelab.smashwell

import android.media.AudioTimestamp
import java.nio.ShortBuffer
import java.util.Random
import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

private const val RATE = LoopFormat.RATE

/**
 * A phone that plays [speed] times as fast as its other clock says, and is heard [delayMs] after
 * its start. It remembers what it was given until that is heard. The times it tells
 * are up to 10 ms off, each comes twice, and every 4 s they are 0.3 s wrong for half a second.
 */
private class PhoneOutput(
    private val time: FakeTime,
    private val speed: Double,
    private val delayMs: Long,
) : MusicOutput {
    private val samples = FloatArray(RATE)
    private var began = 0L
    private var written = 0L
    private var asked = 0
    private val told = AudioTimestamp()

    override val underruns = 0

    private fun heard(): Long {
        val nanos = time.nanos() - began - delayMs * 1_000_000
        return (nanos * speed * RATE / 1e9).toLong().coerceIn(0, written)
    }

    override fun play() {
        began = time.nanos()
    }

    override fun setVolume(volume: Float) = Unit

    override fun readTime(stamp: AudioTimestamp): Boolean {
        if (asked++ % 2 == 0) {
            val wrongMs = if (asked % 200 in 100..124) 300 else asked / 2 % 5 * 5 - 10
            told.nanoTime = time.nanos() - wrongMs * 1_000_000L
            told.framePosition = heard()
        }
        stamp.nanoTime = told.nanoTime
        stamp.framePosition = told.framePosition
        return stamp.framePosition > 0
    }

    override fun write(samples: FloatArray, from: Int, size: Int): Int {
        val taken = minOf(size, (RATE / 4 - (written - heard())).toInt() * 2)
        for (i in 0 until taken) {
            this.samples[((written * 2 + i) % RATE).toInt()] = samples[from + i]
        }
        written += taken / 2
        return taken
    }

    override fun release() = Unit

    /** The place in the loop that is heard now, or null in silence. Between two, in a fade. */
    fun place(): Double? {
        val frame = heard()
        if (frame == 0L || frame == written) return null
        val at = (frame * 2 % RATE).toInt()
        val scale = samples[at + 1]
        return if (scale < 0.01) null else samples[at] / scale * RIGHT * FRAMES_PER_VALUE.toDouble()
    }

    companion object {
        const val RIGHT = 16_384
        const val FRAMES_PER_VALUE = 100
    }
}

/**
 * The run as the Dart side has it: FrameClock makes steps of the time of the frames, and
 * MusicService tells where the run is. beat_timing_test.dart holds it to that.
 */
private class PhoneRun(private val framesPerSecond: Int = 60) {
    private val random = Random(1)
    var step = 0L
        private set

    /** Of the next step, from 0 to 1. */
    private var part = 0.0
    private var frameAt = 0.0
    private var told = 0L
    private var toldAt = 0.0

    /** Where the rules have the panes at [ms], in ms of the run. They are drawn one step later. */
    fun at(ms: Double) = (step + part) * STEP_MS + ms - frameAt

    fun begin() {
        frameAt = 0.0
        told = step
        toldAt = 0.0
    }

    /** The frame that is due at [ms]. Returns whether it tells the music where the run is. */
    fun frame(ms: Double): Boolean {
        part += (ms - frameAt) / STEP_MS
        frameAt = ms
        val due = part.toInt()
        part -= due
        step += minOf(due, 5)
        val lost = (ms - toldAt) / STEP_MS - (step - told)
        if (step - told < 30 && lost < 0.9) return false
        told = step
        toldAt = ms
        return true
    }

    /** Some frames take 2 to 5 times as long, as on a busy phone. No step is lost by that. */
    fun nextFrame() =
        1_000.0 / framesPerSecond * if (random.nextInt(40) == 0) 2 + random.nextInt(4) else 1

    companion object {
        const val STEP_MS = 1_000.0 / 60
    }
}

/** docs/audio.md: moving panes stay within 50 ms of the beat. They keep to the steps exactly. */
class BeatTimingTest {
    private val startDelay = StartDelay()
    private val first = wholeLoop(::sample)
    private val second = wholeLoop(::sample)

    /** Each sample tells its place, and the right ear how loud it is. */
    private fun sample(i: Int) = when {
        i % 2 == 0 -> (i / 2 / PhoneOutput.FRAMES_PER_VALUE).toShort()
        else -> PhoneOutput.RIGHT.toShort()
    }

    /**
     * Plays [run] on for [seconds] and returns how many ms the music that is heard is from the
     * panes, at each ms. It is the larger one of the ways to where the rules have them and to where
     * they are drawn. NaN is silence. The first frame of each second in [stalls] takes that long.
     */
    private fun play(
        run: PhoneRun,
        seconds: Int,
        speed: Double = 1.0,
        delayMs: Long = 90,
        stalls: Map<Int, Int> = emptyMap(),
        loop: Loop = first,
        plans: Map<Long, () -> Unit> = emptyMap(),
    ): DoubleArray {
        val time = FakeTime()
        val audio = FakeAudio()
        val end = seconds * 1_000
        val far = DoubleArray(end) { Double.NaN }
        lateinit var output: PhoneOutput
        run.begin()
        val track = MusicTrack(
            loop, RunClock(run.step, time.nanos()), 0.0, GameFocus(audio), startDelay,
            { PhoneOutput(time, speed, delayMs).also { output = it } }, time,
        )
        var next = run.nextFrame()
        val left = stalls.toMutableMap()
        var before = 0.0
        val began = time.nanos()
        for (ms in 1 until end) {
            time.at(ms.toLong()) {
                plans[ms.toLong()]?.invoke()
                if (next <= ms) {
                    if (run.frame(next)) track.sync(run.step, began + (next * 1e6).toLong())
                    next += left.remove(ms / 1_000)?.toDouble() ?: run.nextFrame()
                }
                if (ms % 100_000 == 50_000) track.change(second, 2_000)
                if (ms % 100_000 == 0) track.change(first, 2_000)
                output.place()?.let {
                    val place = it * 1_000 / RATE
                    // In the 20 ms of a jump it may be anywhere between two places.
                    if (abs(place - before) < 10) {
                        var ahead = place - run.at(ms.toDouble())
                        ahead -= LOOP_MS * Math.round(ahead / LOOP_MS)
                        far[ms] = maxOf(abs(ahead), abs(ahead + PhoneRun.STEP_MS))
                    }
                    before = place
                }
            }
        }
        time.at(end.toLong()) { track.end(0) }
        time.start()
        val until = System.nanoTime() + 120_000_000_000
        while (audio.abandons == 0) {
            assertTrue("does not end", System.nanoTime() < until)
            Thread.sleep(1)
        }
        return far
    }

    private fun DoubleArray.most(from: Int = 0, to: Int = size) =
        (from until to).maxOf { if (this[it].isNaN()) 0.0 else this[it] }

    private fun DoubleArray.heard() = count { !it.isNaN() } / 1_000.0

    @Test
    fun forMoreThanFiveMinutesTheMusicStaysWithThePanes() {
        // Clocks in phones differ by up to about 1 in 10,000. This is twice that.
        for ((speed, frames) in listOf(1.0002 to 60, 0.9998 to 60, 1.0002 to 120, 0.9998 to 120)) {
            startDelay.nanos = 90_000_000
            val run = PhoneRun(frames)
            // Between them the run is paused. The sound does not always start equally fast.
            for ((seconds, delayMs) in listOf(130 to 90L, 21 to 80L, 200 to 95L)) {
                val far = play(run, seconds, speed, delayMs)
                println("$speed, $frames fps, $seconds s: ${far.most()} ms at most")
                assertTrue("${far.most()} ms at $speed", far.most() <= 50)
                assertEquals(seconds.toDouble(), far.heard(), 1.0)
            }
            assertTrue(run.step > 5 * 60 * 60)
        }
    }

    @Test
    fun whenTheRunLosesTimeTheMusicIsBackWithinASecond() {
        val stalls = (5..110 step 7).associateWith { 300 }
        val far = play(PhoneRun(), 120, stalls = stalls)
        for (second in stalls.keys) {
            // Or up to 83 ms later, with a late frame before it.
            val end = second * 1_000 + 300
            assertTrue("the run lost 0.2 s", far.most(end, end + 200) > 150)
            val most = far.most(end + 1_000, end + 5_000)
            assertTrue("$most ms after the stall at $second s", most <= 50)
            // Exactly there again, but for a part of a step and the uneven times.
            val then = far.most(end + 1_000, end + 1_500)
            assertTrue("$then ms", then <= PhoneRun.STEP_MS + 8)
        }
    }

    @Test
    fun aStepLostEachSecondIsTooFarForLessThanATenthOfTheTime() {
        // The frame takes 100 ms, and the run makes up 5 steps of 6..
        val far = play(PhoneRun(), 60, stalls = (2..59).associateWith { 100 })
        assertTrue("${far.most()} ms", far.most() <= 70)
        val over = far.count { it > 50 }
        assertTrue("$over ms are over 50", over < 5_900)
    }

    @Test
    fun aStartThatTakesLongerThanGuessedIsMadeGoodWithinASecondAndAHalf() {
        for (delayMs in listOf(5L, 200, 400)) {
            startDelay.nanos = 50_000_000
            val run = PhoneRun()
            val far = play(run, 20, delayMs = delayMs)
            assertTrue("$delayMs: ${far.most(1_500)}", far.most(1_500) <= 50)
            // The next start knows it, for example after a pause.
            val next = play(run, 20, delayMs = delayMs)
            assertTrue("$delayMs: ${next.most()}", next.most() <= 50)
        }
    }

    @Test
    fun aLoopThatIsLateComesInAtItsPlace() {
        startDelay.nanos = 90_000_000
        val late = Loop(0)
        val rest = ShortArray(LoopFormat.FRAMES * 2) { sample(it) }
        val far = play(
            PhoneRun(), 30, loop = late,
            plans = mapOf(7_300L to { late.put(ShortBuffer.wrap(rest), 7_300_000_000) }),
        )
        assertTrue(far.copyOf(7_300).all { it.isNaN() })
        assertTrue("${far.most()} ms", far.most() <= 50)
        assertEquals(22.4, far.heard(), 0.4)
    }

    private companion object {
        const val LOOP_MS = 60_000
    }
}
