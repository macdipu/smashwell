package com.chowdhuryelab.smashwell

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.SoundPool
import android.os.Build
import android.os.Process
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.nio.file.Files
import kotlin.concurrent.thread

/**
 * Plays short sounds and vibrates with little delay. The Dart side is android_feedback.dart.
 *
 * To log every sound and vibration, also in a release build:
 * adb shell setprop log.tag.SmashwellSound DEBUG
 */
class FeedbackChannel(private val context: Context, messenger: BinaryMessenger) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_GAME)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()

    private val vibrator: Vibrator = if (Build.VERSION.SDK_INT >= 31) {
        context.getSystemService(VibratorManager::class.java).defaultVibrator
    } else {
        context.getSystemService(Vibrator::class.java)
    }

    // Its own queue, so a sound does not wait until the frame is built.
    private val channel = MethodChannel(
        messenger, "smashwell/feedback", StandardMethodCodec.INSTANCE,
        messenger.makeBackgroundTaskQueue(),
    )

    // Loading, playing and focus changes come from different threads.
    @Suppress("PLATFORM_CLASS_MAPPED_TO_KOTLIN") // Any has no wait and notifyAll.
    private val lock = Object()
    private var pool: SoundPool? = null
    private val sampleIds = mutableMapOf<Int, Int>()
    private var isRunning = false
    private var silence: AudioTrack? = null
    private val quiet = Quiet()
    private val started = StartedSounds()

    /** How the loading of each SoundPool sample ended. 0 is good. */
    private val loadStatus = mutableMapOf<Int, Int>()

    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
        .setAudioAttributes(attributes)
        .setAcceptsDelayedFocusGain(true)
        .setOnAudioFocusChangeListener(::onFocusChange)
        .build()

    init {
        channel.setMethodCallHandler(::onCall)
    }

    fun release() {
        channel.setMethodCallHandler(null)
        synchronized(lock) {
            stop()
            closePool()
        }
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "open" -> synchronized(lock) { open() }
            "load" -> {
                val clips = call.arguments<List<List<Any>>>()!!
                thread(name = "load sounds") {
                    runCatching { load(clips) }.fold(
                        { result.success(it) },
                        { result.error("failed", it.toString(), null) },
                    )
                }
                return
            }
            "start" -> synchronized(lock) { start() }
            "stop" -> synchronized(lock) { stop() }
            "play" -> {
                val (id, priority, step, stepAt, askedAt) = call.arguments<List<Number>>()!!
                synchronized(lock) {
                    play(id.toInt(), priority.toInt()) { delays(step, stepAt, askedAt) }
                }
            }
            "vibrate" -> {
                val (milliseconds, strength, step, stepAt, askedAt) =
                    call.arguments<List<Number>>()!!
                vibrate(milliseconds.toLong(), strength.toInt()) { delays(step, stepAt, askedAt) }
            }
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    /** Makes an empty pool. A load that still runs for the old one ends at once. */
    private fun open() {
        closePool()
        // Left by an app that was closed while loading.
        File(context.cacheDir, FOLDER).deleteRecursively()
        val opened = SoundPool.Builder()
            .setMaxStreams(MAX_SOUNDS)
            .setAudioAttributes(attributes)
            .build()
        opened.setOnLoadCompleteListener { from, sample, status ->
            synchronized(lock) {
                if (from !== pool) return@synchronized
                loadStatus[sample] = status
                lock.notifyAll()
            }
        }
        pool = opened
    }

    private fun closePool() {
        pool?.release()
        pool = null
        sampleIds.clear()
        loadStatus.clear()
        lock.notifyAll()
    }

    /**
     * Loads clips, each a list of its number, asset and pitch. Returns the numbers that loaded, or
     * none if the pool was closed in the meantime.
     *
     * SoundPool can change the pitch while playing, but Android mixes such a sound on its slow
     * path, some tens of milliseconds later. A copy at another pitch keeps the sample rate and
     * stays on the fast path.
     */
    private fun load(clips: List<List<Any>>): List<Int> {
        val began = SystemClock.elapsedRealtime()
        val target = synchronized(lock) { pool } ?: return emptyList()
        val isOpen = { synchronized(lock) { pool === target } }
        val copies = clips.any { it[2] != 1.0 }
        // The copies are made while the player may already play.
        if (copies) Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
        val parent = File(context.cacheDir, FOLDER).apply { mkdirs() }
        val folder = Files.createTempDirectory(parent.toPath(), "load").toFile()
        val samples = mutableMapOf<Int, Int>()
        try {
            val lookup = FlutterInjector.instance().flutterLoader()
            for ((asset, group) in clips.groupBy { it[1] as String }) {
                if (!isOpen()) return emptyList()
                try {
                    context.assets.openFd(lookup.getLookupKeyForAsset(asset)).use { source ->
                        val sound = lazy { SoundDecoder(source) }
                        for ((id, _, pitch) in group) {
                            samples[id as Int] = if (pitch == 1.0) {
                                target.load(source, 1)
                            } else {
                                val changed = changePitch(sound.value.samples, pitch as Double)
                                val file = File(folder, "$id.wav")
                                file.writeBytes(wavFile(changed, sound.value.sampleRate))
                                target.load(file.path, 1)
                            }
                        }
                    }
                } catch (error: Exception) {
                    if (isOpen()) Log.w(TAG, "$asset did not load", error)
                }
            }
            return synchronized(lock) { finish(target, samples) }.also {
                val took = SystemClock.elapsedRealtime() - began
                debug { "loaded ${it.size} of ${clips.size} in $took ms, copies: $copies" }
            }
        } finally {
            folder.deleteRecursively()
        }
    }

    /** Waits for SoundPool to read the files, and then lets the sounds be played. */
    private fun finish(target: SoundPool, samples: Map<Int, Int>): List<Int> {
        val giveUp = SystemClock.elapsedRealtime() + LOAD_LIMIT_MS
        while (pool === target && samples.values.any { it !in loadStatus }) {
            val left = giveUp - SystemClock.elapsedRealtime()
            if (left <= 0) {
                Log.w(TAG, "some sounds are still loading")
                break
            }
            lock.wait(left)
        }
        if (pool !== target) return emptyList()
        val loaded = samples.filterValues { loadStatus[it] == 0 }
        // The first sound of a pool is slower, so play one that nobody hears.
        if (sampleIds.isEmpty()) {
            loaded.values.firstOrNull()?.let { target.play(it, 0f, 0f, 0, 0, 1f) }
        }
        sampleIds += loaded
        return loaded.keys.toList()
    }

    private fun start() {
        if (isRunning) return
        isRunning = true
        val usages = audio.activePlaybackConfigurations.map { it.audioAttributes.usage }
        val asks = Quiet.shouldRequestFocus(audio.mode, usages)
        val answer = if (asks) audio.requestAudioFocus(focus) else null
        if (answer != null) quiet.onRequested(answer)
        silence = runCatching(::playSilence)
            .onFailure { Log.w(TAG, "the output may sleep", it) }.getOrNull()
        debug { "started, focus ${answer ?: "not asked for"}" }
    }

    private fun stop() {
        if (!isRunning) return
        isRunning = false
        stopSounds()
        silence?.release()
        silence = null
        audio.abandonAudioFocusRequest(focus)
        quiet.onStop()
        debug { "stopped" }
    }

    /**
     * An endless silent sound. Without it Android turns the output off after some seconds, and the
     * next sound waits for it to wake. The odd sample rate keeps it out of the few fast places,
     * but the low latency mode puts it on the same output as the sounds.
     */
    private fun playSilence(): AudioTrack {
        val frames = SILENCE_RATE / 2
        val track = AudioTrack.Builder()
            .setAudioAttributes(attributes)
            .setAudioFormat(
                AudioFormat.Builder()
                    .setSampleRate(SILENCE_RATE)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .build(),
            )
            .setTransferMode(AudioTrack.MODE_STATIC)
            .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
            .setBufferSizeInBytes(frames * 2)
            .build()
        track.write(ShortArray(frames), 0, frames)
        track.setLoopPoints(0, frames, -1)
        track.play()
        return track
    }

    private fun onFocusChange(change: Int) = synchronized(lock) {
        debug { "focus $change" }
        if (quiet.onFocusChange(change)) stopSounds()
    }

    private fun stopSounds() {
        started.takeAll().forEach { pool?.stop(it) }
    }

    private fun play(id: Int, priority: Int, delays: () -> String) {
        val sample = sampleIds[id] ?: return
        if (!isRunning || quiet.isQuiet(audio.mode)) {
            debug { "sound $id not played" }
            return
        }
        val stream = pool?.play(sample, 1f, 1f, priority, 0, 1f) ?: 0
        if (stream != 0) started.add(stream, SystemClock.elapsedRealtime())
        debug { "sound $id priority $priority stream $stream, ${delays()}" }
    }

    private fun vibrate(milliseconds: Long, strength: Int, delays: () -> String) {
        if (!vibrator.hasVibrator()) return
        val used = if (vibrator.hasAmplitudeControl()) strength else VibrationEffect.DEFAULT_AMPLITUDE
        @Suppress("DEPRECATION") // The new call needs API 33.
        vibrator.vibrate(VibrationEffect.createOneShot(milliseconds, used), attributes)
        debug { "vibration $milliseconds ms strength $used, ${delays()}" }
    }

    /** The times are Dart's Timeline.now, which reads the same clock as nanoTime. */
    private fun delays(step: Number, stepAt: Number, askedAt: Number): String {
        val now = System.nanoTime() / 1000
        return "step $step, ${now - stepAt.toLong()} us after it began, " +
            "${now - askedAt.toLong()} us after the call"
    }

    private inline fun debug(message: () -> String) {
        if (Log.isLoggable(TAG, Log.DEBUG)) Log.d(TAG, message())
    }

    private companion object {
        const val TAG = "SmashwellSound"
        const val MAX_SOUNDS = 8
        const val SILENCE_RATE = 44_100
        const val FOLDER = "pitched_sounds"
        const val LOAD_LIMIT_MS = 10_000L
    }
}
