package com.chowdhuryelab.smashwell

import java.nio.ShortBuffer
import kotlin.math.abs
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

private const val SECOND = 1_000_000_000L
private const val RATE = LoopFormat.RATE
private const val FRAMES = LoopFormat.FRAMES

/** Decoded to the end. */
fun wholeLoop(sample: (Int) -> Short) = Loop(0).apply {
    put(ShortBuffer.wrap(ShortArray(FRAMES * LoopFormat.CHANNELS, sample)), 1)
    finish()
}

class MusicLoopTest {
    /** Every sample is as loud as it can be, so that any stop without a fade clicks. */
    private fun part(frames: Int) = ShortBuffer.wrap(ShortArray(frames * 2) { 32_000 })

    private fun LoopMixer.take(frames: Int) = FloatArray(frames * 2).also(::read)

    private fun largestStep(samples: FloatArray) =
        (2 until samples.size).maxOf { abs(samples[it] - samples[it - 2]) }

    private val fadeStep = 1.5f / LoopMixer.START_FRAMES

    @Test
    fun theExactLengthIsGood() {
        val loop = Loop(0)
        for (i in 1..60) loop.put(part(RATE), i * SECOND)
        assertEquals(FRAMES.toLong(), loop.decoded)
        assertNull(loop.finish())
        assertTrue(loop.isWhole)
    }

    @Test
    fun anotherLengthIsReported() {
        for (missing in listOf(1, 128, 4_800, -1, -4_800)) {
            val loop = Loop(0).apply { put(part(FRAMES - missing), SECOND) }
            assertEquals("${FRAMES - missing} frames decoded, not $FRAMES", loop.finish())
            assertTrue(loop.isWhole)
        }
        for (missing in listOf(4_801, FRAMES, -4_801)) {
            val loop = Loop(0).apply { put(part(FRAMES - missing), SECOND) }
            assertThrows(IllegalStateException::class.java) { loop.finish() }
        }
    }

    @Test
    fun itStartsWhenTheDecoderIsTwoSecondsAhead() {
        val loop = Loop(0)
        assertFalse(loop.mayStartAt(0))
        // 8 times as fast as it plays.
        loop.put(part(2 * RATE - 1), SECOND / 4)
        assertFalse(loop.mayStartAt(0))
        loop.put(part(1), SECOND / 4)
        assertTrue(loop.mayStartAt(0))
        assertFalse(loop.mayStartAt(1))
        assertEquals(2 * RATE - 10, loop.ahead(10))
        assertEquals(0, loop.ahead(3 * RATE))
    }

    @Test
    fun aSlowDecoderNeedsMoreOfAStart() {
        // Half as fast as it plays: 60 s of music take 120 s.
        val loop = Loop(0)
        loop.put(part(29 * RATE), 58 * SECOND)
        assertFalse(loop.mayStartAt(0))
        loop.put(part(RATE + 1), 60 * SECOND)
        assertTrue(loop.mayStartAt(0))
    }

    @Test
    fun theMusicComesInAtItsPlaceWhenEnoughIsDecoded() {
        val loop = Loop(0).apply { put(part(RATE), SECOND / 8) }
        val mixer = LoopMixer(loop).apply { start(1_000) }
        assertTrue(mixer.take(5_000).all { it == 0f })
        assertFalse(mixer.isOpen)
        loop.put(part(3 * RATE), SECOND / 2)
        val part = mixer.take(5_000)
        assertTrue(mixer.isOpen)
        assertEquals(11_000, mixer.position)
        assertEquals(0f, part[0])
        assertTrue(largestStep(part) < fadeStep)
        assertEquals(32_000 / 32_768f, part.last(), 0.001f)
    }

    @Test
    fun ifItCatchesUpItFadesOutAndComesBack() {
        val loop = Loop(0).apply { put(part(3 * RATE), SECOND / 8) }
        val mixer = LoopMixer(loop).apply { start(0) }
        val part = mixer.take(4 * RATE)
        assertFalse(mixer.isOpen)
        assertTrue("does not click", largestStep(part) < fadeStep)
        assertTrue("plays to the end", part[(3 * RATE - 3_000) * 2] > 0.9f)
        assertTrue((3 * RATE until 4 * RATE).all { part[it * 2] == 0f })
        loop.put(part(4 * RATE), SECOND / 2)
        val back = mixer.take(RATE)
        assertTrue(mixer.isOpen)
        assertEquals(5 * RATE, mixer.position)
        assertTrue(largestStep(back) < fadeStep)
    }

    @Test
    fun itOnlyJumpsToWhatIsDecoded() {
        val gap = 4 * LoopFormat.BEAT - LoopMixer.GAP
        val loop = Loop(0).apply { put(part(gap + 2 * RATE), SECOND / 4) }
        val mixer = LoopMixer(loop).apply { start(0) }
        mixer.take(gap - 100)
        assertEquals(5_000, mixer.keepTime(gap + 5_000))
        assertFalse(mixer.isJumping)
        mixer.keepTime(gap - 5_000)
        assertTrue(mixer.isJumping)
    }

    @Test
    fun aChangeIsSilentWhereTheOldLoopEnds() {
        val old = Loop(0).apply { put(part(3 * RATE), SECOND / 8) }
        val new = Loop(0).apply { put(part(FRAMES), SECOND) }
        val mixer = LoopMixer(old).apply { start(0) }
        val before = mixer.take(2 * RATE)
        mixer.change(new, 2 * RATE)
        val part = before + mixer.take(3 * RATE)
        assertTrue("does not click", largestStep(part) < 2 * fadeStep)
        assertEquals("the new one alone", 32_000 / 32_768f, part.last(), 0.001f)
    }

    @Test
    fun aJumpBackFromTheLastDecodedFramesDoesNotClick() {
        val gap = 4 * LoopFormat.BEAT - LoopMixer.GAP
        // The gap is in the fade before the end of what is decoded.
        val loop = Loop(0).apply { put(part(gap + 500), SECOND / 4) }
        val mixer = LoopMixer(loop).apply { start(0) }
        val before = mixer.take(gap - 100)
        assertFalse(mixer.isOpen)
        mixer.keepTime(10_000)
        assertTrue(mixer.isJumping)
        val part = before + mixer.take(10_000)
        assertTrue("does not click", largestStep(part) < 2 * fadeStep)
        assertEquals("is back", 32_000 / 32_768f, part.last(), 0.001f)
    }

    @Test
    fun moreThanOneLoopDoesNotFit() {
        val loop = Loop(0).apply { put(part(FRAMES - 10), SECOND) }
        loop.put(part(20), SECOND)
        assertEquals(FRAMES + 10L, loop.decoded)
        assertTrue(loop.isWhole)
    }
}
