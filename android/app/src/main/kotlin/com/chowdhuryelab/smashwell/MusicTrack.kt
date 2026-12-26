package com.chowdhuryelab.smashwell

import android.media.AudioTimestamp
import android.os.Process
import android.util.Log
import kotlin.concurrent.thread
import kotlin.math.abs

/** How long a new track takes until it is heard. Measured each time, for the next one. */
class StartDelay {
    @Volatile
    var nanos = 50_000_000L
}

/** The clock of a [MusicTrack]. A test has its own. */
interface MusicTime {
    /** Never goes back. */
    fun nanos(): Long
    fun sleep(ms: Long)

    object Real : MusicTime {
        override fun nanos() = System.nanoTime()

        override fun sleep(ms: Long) = Thread.sleep(ms)
    }
}

/**
 * Plays music from now until its end is called, on a thread of its own that does all the work.
 * The other calls only say what to do and return at once.
 */
class MusicTrack(
    first: Loop,
    private val clock: RunClock,
    db: Double,
    private val focus: GameFocus,
    private val startDelay: StartDelay,
    private val newOutput: () -> MusicOutput = ::AndroidOutput,
    private val time: MusicTime = MusicTime.Real,
) : PlayingMusic {
    private val lock = Any()
    private val mixer = LoopMixer(first)
    private val level = MusicLevel(db)

    init {
        thread(name = "music", block = ::run)
    }

    override fun change(to: Loop, ms: Long) = synchronized(lock) {
        mixer.change(to, (ms * LoopFormat.RATE / 1_000).toInt())
    }

    override fun sync(step: Long, atNanos: Long) = synchronized(lock) { clock.set(step, atNanos) }

    override fun move(db: Double, ms: Long) = synchronized(lock) { level.move(db, nowMs(), ms) }

    override fun dip(db: Double, ms: Long) = synchronized(lock) { level.dip(db, nowMs(), ms) }

    override fun end(ms: Long) = synchronized(lock) { level.end(nowMs(), ms) }

    private fun nowMs() = time.nanos() / 1_000_000

    private fun isOver() = synchronized(lock) { level.isOver(nowMs()) }

    /** Catches everything, also errors: one that leaves a thread ends the app. */
    private fun run() {
        try {
            Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
            focus.take(this)
            while (!isOver()) {
                try {
                    play()
                } catch (error: Throwable) {
                    // No output, for example. It may come back.
                    Log.w(TAG, "the music does not play", error)
                    val retry = nowMs() + RETRY_MS
                    while (nowMs() < retry && !isOver()) time.sleep(PAUSE_MS)
                }
            }
        } catch (error: Throwable) {
            Log.w(TAG, "the music ends", error)
        } finally {
            try {
                focus.leave(this)
            } catch (error: Throwable) {
                Log.w(TAG, "the audio focus stays", error)
            }
            debug { "music ended" }
        }
    }

    /** Until the end, or an error of the output. */
    private fun play() {
        val output = newOutput()
        try {
            val began = time.nanos()
            synchronized(lock) { mixer.start(clock.frameAt(began + startDelay.nanos)) }
            output.play()
            debug { "music starts at frame ${mixer.position}" }
            val chunk = FloatArray(CHUNK_FRAMES * LoopFormat.CHANNELS)
            val stamp = AudioTimestamp()
            val check = if (Log.isLoggable(TAG, Log.DEBUG)) JoinCheck() else null
            var read = 0L
            var left = 0
            // When the first frame was heard, by the last answer and by the last sure one.
            var answer = 0L
            var heard = 0L
            var wasOpen = false
            var allowed = true
            var askAt = 0L
            while (!isOver()) {
                val now = nowMs()
                if (now >= askAt) {
                    askAt = now + ASK_MS
                    allowed = focus.allowsMusic()
                }
                // Not in the samples, which are heard later. Android smooths each change.
                output.setVolume(if (allowed) synchronized(lock) { level.at(now) } else 0f)
                if (output.readTime(stamp) && stamp.framePosition > LoopFormat.RATE / 10) {
                    val before = answer
                    answer = stamp.nanoTime - nanosOf(stamp.framePosition)
                    // Android is wrong by up to 0.5 s at times, and then differs each time.
                    if (abs(answer - before) < STEADY_NS) {
                        if (heard == 0L) {
                            startDelay.nanos = (answer - began).coerceIn(0, LONGEST_DELAY_NS)
                            debug { "music heard ${(answer - began) / 1_000} us after its start" }
                        }
                        heard = answer
                    }
                }
                // Until the output is full.
                do {
                    if (left == 0) {
                        synchronized(lock) {
                            if (heard != 0L && mixer.framesToGap < CHUNK_FRAMES) {
                                keepTime(heard + nanosOf(read))
                            }
                            mixer.read(chunk)
                            read += CHUNK_FRAMES
                            check?.onRead(read, mixer.position, CHUNK_FRAMES)
                            if (mixer.isOpen != wasOpen) {
                                wasOpen = mixer.isOpen
                                debug { opened(read) }
                            }
                        }
                        left = chunk.size
                    }
                    val taken = output.write(chunk, chunk.size - left, left)
                    check(taken >= 0) { "write: $taken" }
                    check?.onTaken(
                        chunk, chunk.size - left, taken, mixer.loop, stamp, output.underruns,
                    )?.let { debug { it } }
                    left -= taken
                } while (left == 0)
                time.sleep(PAUSE_MS)
            }
            // The volume needs a moment to get to 0, or the end clicks.
            output.setVolume(0f)
            time.sleep(QUIET_MS)
        } finally {
            output.release()
        }
    }

    /** For the log, after [read] frames of this output. */
    private fun opened(read: Long): String {
        val ms = read * 1_000 / LoopFormat.RATE + startDelay.nanos / 1_000_000
        val what = if (mixer.isOpen) "comes in" else "waits for the decoder"
        return "music $what $ms ms after its start, at frame ${mixer.position}, " +
            "${mixer.loop.frames / LoopFormat.RATE} s decoded"
    }

    /** Just before each beat. The next frame is heard at [nanos]. */
    private fun keepTime(nanos: Long) {
        val wanted = clock.frameAt(nanos + nanosOf(mixer.framesToGap.toLong()))
        val drift = mixer.keepTime(wanted)
        debug {
            "music is ${-drift * 1_000L / LoopFormat.RATE} ms ahead, corrected: ${mixer.isJumping}"
        }
    }

    private fun nanosOf(frames: Long) = frames * 1_000_000_000 / LoopFormat.RATE

    companion object {
        private const val TAG = "SmashwellSound"
        private const val CHUNK_FRAMES = LoopFormat.RATE / 50
        private const val PAUSE_MS = 20L
        private const val QUIET_MS = 40L
        private const val ASK_MS = 200L
        private const val RETRY_MS = 2_000L
        private const val STEADY_NS = 5_000_000L
        private const val LONGEST_DELAY_NS = 500_000_000L

        inline fun debug(message: () -> String) {
            if (Log.isLoggable("SmashwellSound", Log.DEBUG)) Log.d("SmashwellSound", message())
        }
    }
}
