package com.chowdhuryelab.smashwell

import android.media.AudioAttributes
import android.media.AudioManager

/**
 * Whether the game must be quiet because of other apps. Android's values are only compared here,
 * so this runs in a plain test.
 *
 * Only a call or a short interruption makes the game quiet. When another app takes the sound for
 * good, such as the player's own music, the sounds play over it, but our music does not.
 */
class Quiet {
    private var interrupted = false
    private var otherMusic = false

    /** [usages] are those of all sounds playing when the game starts to play. */
    fun onStart(usages: List<Int>) {
        otherMusic = AudioAttributes.USAGE_MEDIA in usages
    }

    /** What Android answered when asked for the focus. */
    fun onRequested(answer: Int) {
        // Delayed means that something holds the focus for now, and we get it afterwards.
        interrupted = answer == AudioManager.AUDIOFOCUS_REQUEST_DELAYED
    }

    /** True if the sounds that play now must end. */
    fun onFocusChange(change: Int): Boolean {
        interrupted = change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT
        // Most likely the player started music. Ours stays silent until it starts again.
        if (change == AudioManager.AUDIOFOCUS_LOSS) otherMusic = true
        // For AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK Android itself lowers the volume.
        return interrupted
    }

    fun onStop() {
        interrupted = false
    }

    /** The mode also covers a call while we do not hold the focus. */
    fun isQuiet(audioMode: Int) = interrupted || audioMode != AudioManager.MODE_NORMAL

    /** Two pieces of music at once are only noise, so that of the player goes first. */
    fun allowsMusic(audioMode: Int) = !otherMusic && !isQuiet(audioMode)

    companion object {
        /**
         * Whether to ask for the focus, which stops other music. The player's own music goes on,
         * and so does a call. [usages] are those of all sounds playing now. Ours are games, so our
         * own last sound does not count as music.
         */
        fun shouldRequestFocus(audioMode: Int, usages: List<Int>) =
            audioMode == AudioManager.MODE_NORMAL && AudioAttributes.USAGE_MEDIA !in usages
    }
}

/**
 * The sounds that may still play. SoundPool does not tell when one ends, and stopping one that
 * has ended does nothing.
 */
class StartedSounds {
    private val sounds = ArrayDeque<Pair<Int, Long>>()

    fun add(stream: Int, nowMs: Long) {
        while (sounds.isNotEmpty() && nowMs - sounds.first().second > LONGEST_MS) {
            sounds.removeFirst()
        }
        sounds.addLast(stream to nowMs)
    }

    fun takeAll(): List<Int> = sounds.map { it.first }.also { sounds.clear() }

    companion object {
        /** Far longer than any sound effect. */
        const val LONGEST_MS = 10_000L
    }
}
