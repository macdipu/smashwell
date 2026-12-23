package com.chowdhuryelab.smashwell

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.SoundPool
import android.os.Build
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
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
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
    private val lock = Any()
    private var pool: SoundPool? = null
    private var sampleIds = emptyMap<Int, Int>()
    private var loads = 0
    private var isRunning = false
    private var silence: AudioTrack? = null
    private var hasLostFocus = false

    /** The last sounds started, which may have ended. */
    private val streams = ArrayDeque<Int>()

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
            loads++
            pool?.release()
            pool = null
        }
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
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
                val (id, priority, askedAt) = call.arguments<List<Number>>()!!
                synchronized(lock) { play(id.toInt(), priority.toInt(), askedAt.toLong()) }
            }
            "vibrate" -> {
                val (milliseconds, strength, askedAt) = call.arguments<List<Number>>()!!
                vibrate(milliseconds.toLong(), strength.toInt(), askedAt.toLong())
            }
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    /** Loads each asset at each pitch asked for. Returns the places in [clips] that loaded. */
    private fun load(clips: List<List<Any>>): List<Int> {
        val began = System.nanoTime()
        val newPool = SoundPool.Builder()
            .setMaxStreams(MAX_SOUNDS)
            .setAudioAttributes(attributes)
            .build()
        val load = synchronized(lock) {
            pool?.release()
            pool = newPool
            sampleIds = emptyMap()
            ++loads
        }
        val folder = File(context.cacheDir, "pitched_sounds").apply {
            deleteRecursively()
            mkdirs()
        }
        val ready = ConcurrentHashMap.newKeySet<Int>()
        val waiting = CountDownLatch(clips.size)
        newPool.setOnLoadCompleteListener { _, sampleId, status ->
            if (status == 0) ready.add(sampleId)
            waiting.countDown()
        }
        val samples = mutableMapOf<Int, Int>()
        val lookup = FlutterInjector.instance().flutterLoader()
        for ((asset, places) in clips.indices.groupBy { clips[it][0] as String }) {
            var started = 0
            try {
                context.assets.openFd(lookup.getLookupKeyForAsset(asset)).use { source ->
                    val sound = lazy { PitchedSound(source) }
                    for (place in places) {
                        val pitch = clips[place][1] as Double
                        samples[place] = if (pitch == 1.0) {
                            newPool.load(source, 1)
                        } else {
                            val file = File(folder, "$place.wav")
                            sound.value.write(pitch, file)
                            newPool.load(file.path, 1)
                        }
                        started++
                    }
                }
            } catch (error: Exception) {
                Log.w(TAG, "$asset did not load", error)
                repeat(places.size - started) { waiting.countDown() }
            }
        }
        if (!waiting.await(10, TimeUnit.SECONDS)) Log.w(TAG, "some sounds are still loading")
        folder.deleteRecursively()
        val loaded = samples.filterValues { it in ready }
        synchronized(lock) {
            // Released, or loaded again, in the meantime.
            if (load != loads) return emptyList()
            sampleIds = loaded
            // The first sound of a pool is slower, so play one that nobody hears.
            loaded.values.firstOrNull()?.let { newPool.play(it, 0f, 0f, 0, 0, 1f) }
        }
        debug { "loaded ${loaded.size} of ${clips.size} in ${(System.nanoTime() - began) / 1_000_000} ms" }
        return loaded.keys.toList()
    }

    private fun start() {
        if (isRunning) return
        isRunning = true
        hasLostFocus = false
        // The player's own music goes on, and so does a call.
        if (audio.mode == AudioManager.MODE_NORMAL && !audio.isMusicActive) {
            hasLostFocus =
                audio.requestAudioFocus(focus) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        }
        silence = runCatching(::playSilence)
            .onFailure { Log.w(TAG, "the output may sleep", it) }.getOrNull()
        debug { "started, quiet: $hasLostFocus" }
    }

    private fun stop() {
        if (!isRunning) return
        isRunning = false
        stopSounds()
        silence?.release()
        silence = null
        audio.abandonAudioFocusRequest(focus)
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
        when (change) {
            AudioManager.AUDIOFOCUS_GAIN -> hasLostFocus = false
            AudioManager.AUDIOFOCUS_LOSS, AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                hasLostFocus = true
                stopSounds()
            }
            // Android itself lowers the volume for a short message.
        }
    }

    private fun stopSounds() {
        streams.forEach { pool?.stop(it) }
        streams.clear()
    }

    private fun play(id: Int, priority: Int, askedAt: Long) {
        val sample = sampleIds[id] ?: return
        // The mode also covers a call that rings or runs while we do not hold the focus.
        if (!isRunning || hasLostFocus || audio.mode != AudioManager.MODE_NORMAL) {
            debug { "sound $id not played" }
            return
        }
        val stream = pool?.play(sample, 1f, 1f, priority, 0, 1f) ?: 0
        if (stream != 0) {
            streams.addLast(stream)
            if (streams.size > MAX_SOUNDS) streams.removeFirst()
        }
        debug { "sound $id priority $priority stream $stream after ${since(askedAt)} us" }
    }

    private fun vibrate(milliseconds: Long, strength: Int, askedAt: Long) {
        if (!vibrator.hasVibrator()) return
        val used = if (vibrator.hasAmplitudeControl()) strength else VibrationEffect.DEFAULT_AMPLITUDE
        @Suppress("DEPRECATION") // The new call needs API 33.
        vibrator.vibrate(VibrationEffect.createOneShot(milliseconds, used), attributes)
        debug { "vibration $milliseconds ms strength $used after ${since(askedAt)} us" }
    }

    /** Dart's Timeline.now and nanoTime read the same clock. */
    private fun since(dartMicros: Long) = System.nanoTime() / 1000 - dartMicros

    private inline fun debug(message: () -> String) {
        if (Log.isLoggable(TAG, Log.DEBUG)) Log.d(TAG, message())
    }

    private companion object {
        const val TAG = "SmashwellSound"
        const val MAX_SOUNDS = 8
        const val SILENCE_RATE = 44_100
    }
}
