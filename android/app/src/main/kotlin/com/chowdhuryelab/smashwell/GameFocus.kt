package com.chowdhuryelab.smashwell

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager

/** What [GameFocus] needs from Android. A test has its own. */
interface AudioSystem {
    val mode: Int

    /** Those of all sounds that play now, in any app. */
    fun usages(): List<Int>

    /** Asks for the audio focus. [onChange] is told what becomes of it. */
    fun request(onChange: (Int) -> Unit): Int
    fun abandon()
}

class AndroidAudio(context: Context) : AudioSystem {
    private val audio = context.getSystemService(AudioManager::class.java)
    private var request: AudioFocusRequest? = null

    override val mode get() = audio.mode

    override fun usages() = audio.activePlaybackConfigurations.map { it.audioAttributes.usage }

    override fun request(onChange: (Int) -> Unit): Int {
        val asked = request ?: AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(GameFocus.attributes(AudioAttributes.CONTENT_TYPE_SONIFICATION))
            .setAcceptsDelayedFocusGain(true)
            .setOnAudioFocusChangeListener(onChange)
            .build()
            .also { request = it }
        return audio.requestAudioFocus(asked)
    }

    override fun abandon() {
        request?.let(audio::abandonAudioFocusRequest)
    }
}

/**
 * What the game may play beside other apps. The sounds and the music share one, because two
 * requests for the audio focus would take it from each other.
 */
class GameFocus(private val audio: AudioSystem) {
    private val quiet = Quiet()

    /** Who plays, and what to do for each when all must be quiet at once. */
    private val users = mutableMapOf<Any, () -> Unit>()
    private var isHeld = false

    /**
     * Call when [user] starts to play. Also looks if another app plays music, which then goes on.
     * Call it again to look anew. Without [leave] before it, a short interruption goes on until
     * Android ends it. To ask again would cut it off.
     *
     * Returns what Android answered, or null if it was not asked.
     */
    @Synchronized
    fun take(user: Any, onQuiet: () -> Unit = {}): Int? {
        users[user] = onQuiet
        val usages = audio.usages()
        quiet.onStart(usages)
        if (isHeld || !Quiet.shouldRequestFocus(audio.mode, usages)) return null
        return audio.request(::onChange).also {
            isHeld = it != AudioManager.AUDIOFOCUS_REQUEST_FAILED
            quiet.onRequested(it)
        }
    }

    @Synchronized
    fun leave(user: Any) {
        if (users.remove(user) == null || users.isNotEmpty()) return
        isHeld = false
        quiet.onStop()
        audio.abandon()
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
