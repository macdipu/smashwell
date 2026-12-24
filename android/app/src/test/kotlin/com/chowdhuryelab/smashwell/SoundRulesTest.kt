package com.chowdhuryelab.smashwell

import android.media.AudioAttributes.USAGE_GAME
import android.media.AudioAttributes.USAGE_MEDIA
import android.media.AudioManager.AUDIOFOCUS_GAIN
import android.media.AudioManager.AUDIOFOCUS_LOSS
import android.media.AudioManager.AUDIOFOCUS_LOSS_TRANSIENT
import android.media.AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK
import android.media.AudioManager.AUDIOFOCUS_REQUEST_DELAYED
import android.media.AudioManager.AUDIOFOCUS_REQUEST_FAILED
import android.media.AudioManager.AUDIOFOCUS_REQUEST_GRANTED
import android.media.AudioManager.MODE_IN_CALL
import android.media.AudioManager.MODE_NORMAL
import android.media.AudioManager.MODE_RINGTONE
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SoundRulesTest {
    private val quiet = Quiet()

    @Test
    fun aShortInterruptionIsQuietUntilTheFocusReturns() {
        assertTrue(quiet.onFocusChange(AUDIOFOCUS_LOSS_TRANSIENT))
        assertTrue(quiet.isQuiet(MODE_NORMAL))
        assertFalse(quiet.onFocusChange(AUDIOFOCUS_GAIN))
        assertFalse(quiet.isQuiet(MODE_NORMAL))
    }

    @Test
    fun aLossForGoodPlaysOn() {
        assertFalse(quiet.onFocusChange(AUDIOFOCUS_LOSS))
        assertFalse(quiet.isQuiet(MODE_NORMAL))
        // Also when it follows a short one.
        quiet.onFocusChange(AUDIOFOCUS_LOSS_TRANSIENT)
        quiet.onFocusChange(AUDIOFOCUS_LOSS)
        assertFalse(quiet.isQuiet(MODE_NORMAL))
    }

    @Test
    fun ourMusicGivesWayToThatOfThePlayer() {
        quiet.onStart(listOf(USAGE_GAME))
        assertTrue(quiet.allowsMusic(MODE_NORMAL))
        assertFalse(quiet.allowsMusic(MODE_IN_CALL))
        quiet.onFocusChange(AUDIOFOCUS_LOSS_TRANSIENT)
        assertFalse(quiet.allowsMusic(MODE_NORMAL))
        quiet.onFocusChange(AUDIOFOCUS_GAIN)
        assertTrue(quiet.allowsMusic(MODE_NORMAL))
        // The player starts music in the middle of a run.
        quiet.onFocusChange(AUDIOFOCUS_LOSS)
        assertFalse(quiet.allowsMusic(MODE_NORMAL))
        assertFalse(quiet.isQuiet(MODE_NORMAL))
        // Looked at again at the next start.
        quiet.onStart(listOf(USAGE_MEDIA))
        assertFalse(quiet.allowsMusic(MODE_NORMAL))
        quiet.onStart(emptyList())
        assertTrue(quiet.allowsMusic(MODE_NORMAL))
    }

    @Test
    fun aShortMessageOnlyLowersTheVolume() {
        assertFalse(quiet.onFocusChange(AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK))
        assertFalse(quiet.isQuiet(MODE_NORMAL))
    }

    @Test
    fun aRefusedRequestPlaysOnButADelayedOneWaits() {
        quiet.onRequested(AUDIOFOCUS_REQUEST_FAILED)
        assertFalse(quiet.isQuiet(MODE_NORMAL))
        quiet.onRequested(AUDIOFOCUS_REQUEST_DELAYED)
        assertTrue(quiet.isQuiet(MODE_NORMAL))
        quiet.onRequested(AUDIOFOCUS_REQUEST_GRANTED)
        assertFalse(quiet.isQuiet(MODE_NORMAL))
        quiet.onRequested(AUDIOFOCUS_REQUEST_DELAYED)
        quiet.onStop()
        assertFalse(quiet.isQuiet(MODE_NORMAL))
    }

    @Test
    fun aCallIsAlwaysQuiet() {
        assertTrue(quiet.isQuiet(MODE_RINGTONE))
        assertTrue(quiet.isQuiet(MODE_IN_CALL))
    }

    @Test
    fun theFocusIsTakenUnlessMusicOrACallIsOn() {
        assertTrue(Quiet.shouldRequestFocus(MODE_NORMAL, emptyList()))
        // Our own last sound, after a quick pause.
        assertTrue(Quiet.shouldRequestFocus(MODE_NORMAL, listOf(USAGE_GAME)))
        assertFalse(Quiet.shouldRequestFocus(MODE_NORMAL, listOf(USAGE_GAME, USAGE_MEDIA)))
        assertFalse(Quiet.shouldRequestFocus(MODE_IN_CALL, emptyList()))
    }

    @Test
    fun aLongSoundIsStillStoppedAfterManyShortOnes() {
        val sounds = StartedSounds()
        for (stream in 1..30) sounds.add(stream, nowMs = stream * 40L)
        assertEquals((1..30).toList(), sounds.takeAll())
        assertEquals(emptyList<Int>(), sounds.takeAll())
    }

    @Test
    fun soundsThatMustHaveEndedAreForgotten() {
        val sounds = StartedSounds()
        sounds.add(1, nowMs = 0)
        sounds.add(2, nowMs = 5_000)
        sounds.add(3, nowMs = StartedSounds.LONGEST_MS + 1)
        assertEquals(listOf(2, 3), sounds.takeAll())
    }
}
