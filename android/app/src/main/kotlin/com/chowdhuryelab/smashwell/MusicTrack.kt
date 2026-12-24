package com.chowdhuryelab.smashwell

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTimestamp
import android.media.AudioTrack
import android.os.Process
import android.util.Log
import java.nio.ShortBuffer
import kotlin.concurrent.thread
import kotlin.math.abs

/** How long a new track takes until it is heard. Measured each time, for the next one. */
class StartDelay {
    @Volatile
    var nanos = 50_000_000L
}

/**
 * Plays music from now until its end is called, on a thread of its own that does all the work.
 * The other calls only say what to do and return at once.
 */
class MusicTrack(
    first: ShortBuffer,
    private val clock: RunClock,
    db: Double,
    private val focus: GameFocus,
    private val startDelay: StartDelay,
) {
    private val lock = Any()
    private val mixer = LoopMixer(first)
    private val level = MusicLevel(db)

    init {
        thread(name = "music", block = ::run)
    }

    fun change(to: ShortBuffer, ms: Long) = synchronized(lock) {
        mixer.change(to, (ms * LoopFormat.RATE / 1_000).toInt())
    }

    fun sync(step: Long, atNanos: Long) = synchronized(lock) { clock.set(step, atNanos) }

    fun move(db: Double, ms: Long) = synchronized(lock) { level.move(db, nowMs(), ms) }

    fun dip(db: Double, ms: Long) = synchronized(lock) { level.dip(db, nowMs(), ms) }

    fun end(ms: Long) = synchronized(lock) { level.end(nowMs(), ms) }

    private fun nowMs() = System.nanoTime() / 1_000_000

    private fun isOver() = synchronized(lock) { level.isOver(nowMs()) }

    private fun run() {
        Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
        focus.take(this)
        try {
            while (!isOver()) {
                try {
                    play()
                } catch (error: Exception) {
                    // No output, for example. It may come back.
                    Log.w(TAG, "the music does not play", error)
                    val retry = nowMs() + RETRY_MS
                    while (nowMs() < retry && !isOver()) Thread.sleep(PAUSE_MS)
                }
            }
        } finally {
            focus.leave(this)
            debug { "music ended" }
        }
    }

    private fun newTrack() = AudioTrack.Builder()
        .setAudioAttributes(GameFocus.attributes(AudioAttributes.CONTENT_TYPE_MUSIC))
        .setAudioFormat(
            AudioFormat.Builder()
                .setSampleRate(LoopFormat.RATE)
                .setChannelMask(AudioFormat.CHANNEL_OUT_STEREO)
                // Two loops at once may be louder than 16 bits can hold.
                .setEncoding(AudioFormat.ENCODING_PCM_FLOAT)
                .build(),
        )
        .setTransferMode(AudioTrack.MODE_STREAM)
        .setBufferSizeInBytes(BUFFER_FRAMES * LoopFormat.CHANNELS * Float.SIZE_BYTES)
        .build()

    /** Until the end, or an error of the track. */
    private fun play() {
        val track = newTrack()
        try {
            val began = System.nanoTime()
            synchronized(lock) { mixer.start(clock.frameAt(began + startDelay.nanos)) }
            track.play()
            debug { "music starts at frame ${mixer.position}" }
            val chunk = FloatArray(CHUNK_FRAMES * LoopFormat.CHANNELS)
            val stamp = AudioTimestamp()
            val check = if (Log.isLoggable(TAG, Log.DEBUG)) JoinCheck() else null
            var read = 0L
            var left = 0
            var isMeasured = false
            var allowed = true
            var askAt = 0L
            while (!isOver()) {
                val now = nowMs()
                if (now >= askAt) {
                    askAt = now + ASK_MS
                    allowed = focus.allowsMusic()
                }
                // Not in the samples, which are heard later. Android smooths each change.
                track.setVolume(if (allowed) synchronized(lock) { level.at(now) } else 0f)
                val isTimed = track.getTimestamp(stamp) && stamp.framePosition > LoopFormat.RATE / 10
                if (isTimed && !isMeasured) {
                    isMeasured = true
                    val heard = stamp.nanoTime - nanosOf(stamp.framePosition)
                    startDelay.nanos = (heard - began).coerceIn(0, LONGEST_DELAY_NS)
                    debug { "music heard ${(heard - began) / 1_000} us after its start" }
                }
                // Until the track is full.
                do {
                    if (left == 0) {
                        synchronized(lock) {
                            if (isTimed && mixer.framesToBar < CHUNK_FRAMES) {
                                keepTime(stamp.nanoTime + nanosOf(read - stamp.framePosition))
                            }
                            mixer.read(chunk)
                            read += CHUNK_FRAMES
                            check?.onRead(read, mixer.position, CHUNK_FRAMES)
                        }
                        left = chunk.size
                    }
                    val taken =
                        track.write(chunk, chunk.size - left, left, AudioTrack.WRITE_NON_BLOCKING)
                    check(taken >= 0) { "write: $taken" }
                    check?.onTaken(
                        chunk, chunk.size - left, taken, mixer.loop, stamp, track.underrunCount,
                    )?.let { debug { it } }
                    left -= taken
                } while (left == 0)
                Thread.sleep(PAUSE_MS)
            }
            // The volume needs a moment to get to 0, or the end clicks.
            track.setVolume(0f)
            Thread.sleep(QUIET_MS)
        } finally {
            track.release()
        }
    }

    /** At a bar line. The next frame is heard at [nanos]. */
    private fun keepTime(nanos: Long) {
        val wanted = clock.frameAt(nanos + nanosOf(mixer.framesToBar.toLong()))
        val drift = mixer.drift(wanted)
        val isFar = abs(drift) > MAX_DRIFT_FRAMES
        if (isFar) mixer.jumpAtBar(wanted)
        debug { "music is ${-drift * 1_000L / LoopFormat.RATE} ms ahead, corrected: $isFar" }
    }

    private fun nanosOf(frames: Long) = frames * 1_000_000_000 / LoopFormat.RATE

    companion object {
        private const val TAG = "SmashwellSound"

        /** 0.25 s. Long enough for a busy phone, and the music is planned that far ahead. */
        private const val BUFFER_FRAMES = LoopFormat.RATE / 4
        private const val CHUNK_FRAMES = LoopFormat.RATE / 50
        private const val PAUSE_MS = 20L
        private const val QUIET_MS = 40L
        private const val ASK_MS = 200L
        private const val RETRY_MS = 2_000L
        private const val LONGEST_DELAY_NS = 500_000_000L

        /** 50 ms, docs/audio.md. */
        private const val MAX_DRIFT_FRAMES = LoopFormat.RATE / 20

        inline fun debug(message: () -> String) {
            if (Log.isLoggable("SmashwellSound", Log.DEBUG)) Log.d("SmashwellSound", message())
        }
    }
}
