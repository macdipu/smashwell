package com.chowdhuryelab.smashwell

import android.media.AudioTimestamp
import java.util.Collections
import java.util.concurrent.CountDownLatch
import kotlin.math.roundToInt
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

private const val RATE = LoopFormat.RATE

/**
 * Time that passes only while the music thread sleeps, so a busy computer changes nothing. What
 * the test planned happens on that thread, exactly then.
 */
private class FakeTime : MusicTime {
    private val started = CountDownLatch(1)
    private val plans = sortedMapOf<Long, () -> Unit>()

    @Volatile
    private var ms = 0L

    override fun nanos() = (START_MS + ms) * 1_000_000

    override fun sleep(ms: Long) {
        started.await()
        repeat(ms.toInt()) {
            this.ms++
            plans.remove(this.ms)?.invoke()
        }
    }

    fun at(ms: Long, plan: () -> Unit) {
        plans[ms] = plan
    }

    /** Call after the last [at]. */
    fun start() = started.countDown()

    private companion object {
        const val START_MS = 5_000L
    }
}

/** Plays as fast as the time goes, and remembers the last frame it was given. */
private class FakeOutput(private val time: FakeTime) : MusicOutput {
    private var began = 0L
    private var written = 0L

    var last = 0f
    var loudness = -1f

    @Volatile
    var releases = 0
    var breaks = false

    override val underruns = 0

    private fun played() = minOf(written, (time.nanos() - began) * RATE / 1_000_000_000)

    override fun play() {
        began = time.nanos()
    }

    override fun setVolume(volume: Float) {
        loudness = volume
    }

    override fun readTime(stamp: AudioTimestamp): Boolean {
        stamp.nanoTime = time.nanos()
        stamp.framePosition = played()
        return true
    }

    override fun write(samples: FloatArray, from: Int, size: Int): Int {
        if (breaks) return -6
        val room = (RATE / 4 - (written - played())).toInt() * 2
        val taken = minOf(size, room)
        written += taken / 2
        if (taken > 0) last = samples[from + taken - 2]
        return taken
    }

    override fun release() {
        releases++
    }
}

class MusicTrackTest {
    private val audio = FakeAudio()
    private val focus = GameFocus(audio)
    private val time = FakeTime()
    private val outputs = Collections.synchronizedList(mutableListOf<FakeOutput>())

    /** Errors in a plan end here too, as Android would end the app. */
    private val uncaught = Collections.synchronizedList(mutableListOf<Throwable>())
    private var handler: Thread.UncaughtExceptionHandler? = null

    @Before
    fun watchThreads() {
        handler = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { _, error -> uncaught += error }
    }

    @After
    fun noThreadBroke() {
        Thread.setDefaultUncaughtExceptionHandler(handler)
        assertEquals(emptyList<Throwable>(), uncaught)
    }

    /** The output is heard at once. */
    private val noDelay = StartDelay().apply { nanos = 0 }

    private fun newOutput() = FakeOutput(time).also { outputs += it }

    private fun play(step: Long = 0, newOutput: () -> MusicOutput = ::newOutput) =
        MusicTrack(loop, RunClock(step, time.nanos()), 0.0, focus, noDelay, newOutput, time)

    /** Lets the time go until the music has given up the focus, which it does last. */
    private fun runToTheEnd() {
        time.start()
        val until = System.nanoTime() + 60_000_000_000
        while (audio.abandons == 0) {
            assertTrue("does not end", System.nanoTime() < until)
            Thread.sleep(1)
        }
    }

    @Test
    fun anEndAtOnceReleasesTheOutputAndTheFocus() {
        val track = play()
        val heard = mutableListOf<Float>()
        time.at(500) {
            heard += outputs.single().loudness
            track.end(0)
        }
        runToTheEnd()
        assertEquals(listOf(1f), heard)
        assertEquals(0f, outputs.single().loudness)
        assertEquals(1, outputs.single().releases)
    }

    @Test
    fun aFadeEndsWithTheSame() {
        val track = play()
        val heard = mutableListOf<Float>()
        time.at(500) { track.end(2_000) }
        time.at(1_519) { heard += outputs.single().loudness }
        time.at(2_480) { heard += outputs.single().releases.toFloat() }
        runToTheEnd()
        assertEquals(0.707f, heard[0], 0.02f)
        assertEquals("not yet", 0f, heard[1])
        assertEquals(0f, outputs.single().loudness)
        assertEquals(1, outputs.single().releases)
    }

    @Test
    fun tooFarFromTheRunItGoesToItsPlaceAtTheNextBar() {
        // 0.5 s before a bar line, which is written about 0.25 s before it is heard.
        val began = time.nanos()
        val track = play(step = 120)
        val places = mutableListOf<Int>()
        for (ms in listOf(100L, 200L, 1_000L)) {
            time.at(ms) {
                places += (outputs.single().last * 32_768).roundToInt() * FRAMES_PER_VALUE
            }
        }
        // The run is 0.2 s further than the clock said.
        time.at(50) { track.sync(132, began) }
        time.at(1_100) { track.end(0) }
        runToTheEnd()
        assertEquals("waits for the bar", RATE / 10.0, places[1] - places[0] + 0.0, 200.0)
        assertEquals("0.2 s more", RATE * (0.8 + 0.2), places[2] - places[1] + 0.0, 200.0)
    }

    @Test
    fun aBrokenOutputIsReleasedAndTriedAgain() {
        val track = play()
        time.at(500) { outputs[0].breaks = true }
        time.at(3_000) { track.end(0) }
        runToTheEnd()
        assertEquals(2, outputs.size)
        assertEquals(listOf(1, 1), outputs.map { it.releases })
        assertTrue(outputs[1].last != 0f)
    }

    @Test
    fun withoutMemoryItTriesAgain() {
        var tries = 0
        val track = play { if (tries++ == 0) throw OutOfMemoryError("full") else newOutput() }
        time.at(3_000) { track.end(0) }
        runToTheEnd()
        assertEquals(2, tries)
        assertTrue(outputs.single().last != 0f)
    }

    @Test
    fun anErrorInTheFocusOnlyEndsTheMusic() {
        audio.error = OutOfMemoryError("no focus")
        play()
        runToTheEnd()
        assertEquals(0, outputs.size)
    }

    private companion object {
        const val FRAMES_PER_VALUE = 100

        /** Each sample tells its place. */
        val loop = wholeLoop { (it / 2 / FRAMES_PER_VALUE).toShort() }
    }
}
