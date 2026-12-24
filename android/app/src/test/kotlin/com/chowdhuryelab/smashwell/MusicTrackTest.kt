package com.chowdhuryelab.smashwell

import android.media.AudioTimestamp
import java.util.Collections
import kotlin.math.roundToInt
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

private const val RATE = LoopFormat.RATE

/** Plays in real time like a phone, and remembers the last frame it was given. */
private class FakeOutput : MusicOutput {
    private var began = 0L
    private var written = 0L

    @Volatile
    var last = 0f

    @Volatile
    var loudness = -1f

    @Volatile
    var releases = 0

    @Volatile
    var breaks = false

    override val underruns = 0

    private fun played(now: Long) = minOf(written, (now - began) * RATE / 1_000_000_000)

    override fun play() {
        began = System.nanoTime()
    }

    override fun setVolume(volume: Float) {
        loudness = volume
    }

    override fun readTime(stamp: AudioTimestamp): Boolean {
        stamp.nanoTime = System.nanoTime()
        stamp.framePosition = played(stamp.nanoTime)
        return true
    }

    override fun write(samples: FloatArray, from: Int, size: Int): Int {
        if (breaks) return -6
        val room = (RATE / 4 - (written - played(System.nanoTime()))).toInt() * 2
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
    private val outputs = Collections.synchronizedList(mutableListOf<FakeOutput>())

    /** What reached the top of a thread. Android would end the app. */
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

    private fun waitFor(what: String, isTrue: () -> Boolean) {
        val until = System.nanoTime() + 10_000_000_000
        while (!isTrue()) {
            assertTrue(what, System.nanoTime() < until)
            Thread.sleep(5)
        }
    }

    private fun play(
        step: Long = 0, newOutput: () -> MusicOutput = { FakeOutput().also { outputs += it } },
    ) = MusicTrack(loop, RunClock(step, System.nanoTime()), 0.0, focus, StartDelay(), newOutput)

    @Test
    fun theEndReleasesTheOutputAndTheFocus() {
        for (ms in listOf(0L, 300L)) {
            val before = audio.abandons
            val track = play()
            waitFor("plays") { outputs.lastOrNull()?.let { it.last != 0f } == true }
            val output = outputs.last()
            assertEquals(1f, output.loudness)
            track.end(ms)
            waitFor("gives up the focus") { audio.abandons == before + 1 }
            assertEquals(1, output.releases)
            assertEquals(0f, output.loudness)
            outputs.clear()
        }
    }

    @Test
    fun tooFarFromTheRunItGoesToItsPlaceAtTheNextBar() {
        // 0.5 s before a bar line.
        val began = System.nanoTime()
        val track = play(step = 120)
        waitFor("starts") { outputs.isNotEmpty() }
        // The run is 0.2 s further than the clock said.
        track.sync(132, began)
        fun drift(): Int {
            val output = outputs.single()
            // About 0.25 s ahead of what is heard.
            val frame = (output.last * 32_768).roundToInt() * FRAMES_PER_VALUE
            val run = ((System.nanoTime() - began) * RATE / 1_000_000_000).toInt() + 132 * 800
            return run - frame
        }
        waitFor("is heard") { outputs.single().last != 0f }
        Thread.sleep(100)
        val before = drift()
        Thread.sleep(900)
        assertEquals("jumped 0.2 s", 0.2 * RATE, (before - drift()).toDouble(), 0.08 * RATE)
        track.end(0)
        waitFor("ends") { audio.abandons == 1 }
    }

    @Test
    fun aBrokenOutputIsReleasedAndTriedAgain() {
        val track = play()
        waitFor("plays") { outputs.size == 1 && outputs[0].last != 0f }
        outputs[0].breaks = true
        waitFor("a new one") { outputs.size == 2 && outputs[1].last != 0f }
        assertEquals(1, outputs[0].releases)
        track.end(0)
        waitFor("ends") { audio.abandons == 1 }
        assertEquals(1, outputs[1].releases)
    }

    @Test
    fun noErrorLeavesTheThread() {
        val track = play { throw OutOfMemoryError("no output") }
        Thread.sleep(100)
        track.end(0)
        waitFor("ends") { audio.abandons == 1 }
        audio.error = OutOfMemoryError("no focus")
        val before = Thread.getAllStackTraces().keys.count { it.name == "music" }
        play()
        waitFor("ends") {
            Thread.getAllStackTraces().keys.count { it.name == "music" } <= before
        }
    }

    private companion object {
        const val FRAMES_PER_VALUE = 100

        /** Each sample tells its place. */
        val loop = wholeLoop { (it / 2 / FRAMES_PER_VALUE).toShort() }
    }
}
