package com.chowdhuryelab.smashwell

import android.media.AudioAttributes.USAGE_MEDIA
import android.media.AudioManager.AUDIOFOCUS_GAIN
import android.media.AudioManager.AUDIOFOCUS_LOSS
import android.media.AudioManager.AUDIOFOCUS_LOSS_TRANSIENT
import android.media.AudioManager.AUDIOFOCUS_REQUEST_GRANTED
import android.media.AudioManager.MODE_NORMAL
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FakeAudio : AudioSystem {
    override var mode = MODE_NORMAL
    var playing = emptyList<Int>()
    var tell: (Int) -> Unit = {}

    @Volatile
    var requests = 0

    @Volatile
    var abandons = 0

    /** Thrown by the next question. */
    var error: Throwable? = null

    override fun usages(): List<Int> {
        error?.let { throw it }
        return playing
    }

    override fun request(onChange: (Int) -> Unit): Int {
        requests++
        tell = onChange
        return AUDIOFOCUS_REQUEST_GRANTED
    }

    override fun abandon() {
        abandons++
    }
}

class GameFocusTest {
    private val audio = FakeAudio()
    private val focus = GameFocus(audio)

    @Test
    fun soundsAndMusicShareOneRequestAndTheLastGivesItUp() {
        focus.take("sounds")
        focus.take("music")
        assertEquals(1, audio.requests)
        focus.leave("sounds")
        focus.leave("sounds")
        assertEquals(0, audio.abandons)
        focus.leave("music")
        assertEquals(1, audio.abandons)
        focus.take("sounds")
        assertEquals("asks again", 2, audio.requests)
    }

    @Test
    fun aCallSilencesAllAndEndsWithTheCall() {
        var told = 0
        focus.take("sounds") { told++ }
        focus.take("music")
        audio.tell(AUDIOFOCUS_LOSS_TRANSIENT)
        assertEquals(1, told)
        assertFalse(focus.allowsMusic())
        audio.tell(AUDIOFOCUS_GAIN)
        assertTrue(focus.allowsMusic())
    }

    /** An assistant that speaks must not be cut off by a pause. */
    @Test
    fun aPauseDuringAShortInterruptionStaysQuietUntilItIsOver() {
        focus.take("sounds")
        audio.tell(AUDIOFOCUS_LOSS_TRANSIENT)
        focus.take("sounds")
        assertEquals(1, audio.requests)
        assertEquals(0, audio.abandons)
        assertTrue(focus.isQuiet())
        audio.tell(AUDIOFOCUS_GAIN)
        assertFalse(focus.isQuiet())
        // Taken for good, it is asked for again.
        audio.tell(AUDIOFOCUS_LOSS)
        focus.take("sounds")
        assertEquals(2, audio.requests)
    }

    @Test
    fun theMusicOfThePlayerGoesOnAndOursIsSilentUntilTheNextStart() {
        audio.playing = listOf(USAGE_MEDIA)
        focus.take("music")
        assertEquals("would stop it", 0, audio.requests)
        assertFalse(focus.allowsMusic())
        assertFalse("sounds go on", focus.isQuiet())
        focus.leave("music")
        audio.playing = emptyList()
        focus.take("music")
        assertTrue(focus.allowsMusic())
        audio.tell(AUDIOFOCUS_LOSS)
        assertFalse(focus.allowsMusic())
        focus.take("music")
        assertEquals("was lost", 2, audio.requests)
        assertTrue(focus.allowsMusic())
    }
}
