package com.chowdhuryelab.smashwell

import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PitchTest {
    private fun tone(hertz: Double, length: Int) =
        ShortArray(length) { (20_000 * sin(2 * PI * hertz * it / 48_000)).toInt().toShort() }

    @Test
    fun aToneBecomesThatMuchHigherAndShorter() {
        for (pitch in listOf(0.94, 1.06)) {
            val changed = changePitch(tone(3_000.0, 4_800), pitch)
            assertEquals((4_800 / pitch).toInt(), changed.size)
            val wanted = tone(3_000 * pitch, changed.size)
            // The ends have too few neighbours to be exact.
            for (i in 20 until changed.size - 20) {
                assertTrue("sample $i", abs(changed[i] - wanted[i]) < 200)
            }
        }
    }

    @Test
    fun pitchOneChangesNothing() {
        val sound = tone(1_000.0, 500)
        assertArrayEquals(sound, changePitch(sound, 1.0))
    }

    @Test
    fun aLoudSoundIsCutOffAndNotTurnedOver() {
        // Between full samples of opposite sign the curve goes over the limit.
        val loud = ShortArray(400) { if (it / 4 % 2 == 0) 32_767 else -32_768 }
        val changed = changePitch(loud, 0.94)
        assertTrue(changed.any { it == Short.MAX_VALUE })
        for (i in 20 until changed.size - 20) {
            val at = i * 0.94
            val (left, right) = loud[at.toInt()] to loud[at.toInt() + 1]
            if (left == right) assertTrue("sample $i", changed[i] * left > 0)
        }
    }

    @Test
    fun theWavFileHasTheRightHeader() {
        val wav = ByteBuffer.wrap(wavFile(shortArrayOf(1, -2, 3), 48_000))
            .order(ByteOrder.LITTLE_ENDIAN)
        assertEquals(50, wav.capacity())
        assertEquals("RIFF", String(wav.array(), 0, 4))
        assertEquals(42, wav.getInt(4))
        assertEquals("WAVEfmt ", String(wav.array(), 8, 8))
        assertEquals(1, wav.getShort(22).toInt())
        assertEquals(48_000, wav.getInt(24))
        assertEquals(96_000, wav.getInt(28))
        assertEquals("data", String(wav.array(), 36, 4))
        assertEquals(6, wav.getInt(40))
        assertEquals(listOf(1, -2, 3), listOf(44, 46, 48).map { wav.getShort(it).toInt() })
    }
}
