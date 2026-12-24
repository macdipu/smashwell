package com.chowdhuryelab.smashwell

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager

/**
 * What the game may play beside other apps. The sounds and the music share one, because two
 * requests for the audio focus would take it from each other.
 */
class GameFocus(context: Context) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val quiet = Quiet()

    /** Who plays, and what to do for each when all must be quiet at once. */
    private val users = mutableMapOf<Any, () -> Unit>()
    private var isHeld = false

    private val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
        .setAudioAttributes(attributes(AudioAttributes.CONTENT_TYPE_SONIFICATION))
        .setAcceptsDelayedFocusGain(true)
        .setOnAudioFocusChangeListener(::onChange)
        .build()

    /**
     * Call when [user] starts to play. Also looks if another app plays music, which then goes on.
     * Returns what Android answered, or null if it was not asked.
     */
    @Synchronized
    fun take(user: Any, onQuiet: () -> Unit = {}): Int? {
        users[user] = onQuiet
        val usages = audio.activePlaybackConfigurations.map { it.audioAttributes.usage }
        quiet.onStart(usages)
        if (isHeld || !Quiet.shouldRequestFocus(audio.mode, usages)) return null
        return audio.requestAudioFocus(request).also {
            isHeld = it != AudioManager.AUDIOFOCUS_REQUEST_FAILED
            quiet.onRequested(it)
        }
    }

    @Synchronized
    fun leave(user: Any) {
        if (users.remove(user) == null || users.isNotEmpty()) return
        audio.abandonAudioFocusRequest(request)
        isHeld = false
        quiet.onStop()
    }

    @Synchronized
    fun isQuiet() = quiet.isQuiet(audio.mode)

    @Synchronized
    fun allowsMusic() = quiet.allowsMusic(audio.mode)

    private fun onChange(change: Int) {
        MusicTrack.debug { "focus $change" }
        val told = synchronized(this) {
            if (change == AudioManager.AUDIOFOCUS_LOSS) isHeld = false
            if (quiet.onFocusChange(change)) users.values.toList() else emptyList()
        }
        // Not inside the lock: they have locks of their own.
        told.forEach { it() }
    }

    companion object {
        /** Everything the game plays is game audio, never media. */
        fun attributes(contentType: Int): AudioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(contentType)
            .build()
    }
}
