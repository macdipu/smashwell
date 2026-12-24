package com.chowdhuryelab.smashwell

import android.content.Context
import android.os.Process
import android.os.SystemClock
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.nio.ShortBuffer
import kotlin.concurrent.thread

/** Loads music loops and plays one at a time. The Dart side is android_music.dart. */
class MusicChannel(
    private val context: Context,
    messenger: BinaryMessenger,
    private val focus: GameFocus,
) {
    private val channel = MethodChannel(
        messenger, "smashwell/music", StandardMethodCodec.INSTANCE,
        messenger.makeBackgroundTaskQueue(),
    )
    private val startDelay = StartDelay()

    /** The decoded loops by asset. A new map for each "open", so that old loads end. */
    @Volatile
    private var loops: MutableMap<String, ShortBuffer>? = null
    private var track: MusicTrack? = null

    init {
        channel.setMethodCallHandler(::onCall)
    }

    fun release() {
        channel.setMethodCallHandler(null)
        close()
    }

    @Synchronized
    private fun close() {
        end(0)
        loops = null
    }

    private fun end(ms: Long) {
        track?.end(ms)
        // A track that fades out can still be ended sooner.
        if (ms == 0L) track = null
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "load") {
            val asset = call.arguments<String>()!!
            thread(name = "load music") { result.success(load(asset)) }
            return
        }
        val arguments = call.arguments<List<Any>>().orEmpty()
        fun whole(i: Int) = (arguments[i] as Number).toLong()
        fun number(i: Int) = (arguments[i] as Number).toDouble()
        synchronized(this) {
            when (call.method) {
                "open" -> {
                    close()
                    loops = mutableMapOf()
                }
                "unload" -> loops?.remove(arguments[0])
                "start" -> loops?.get(arguments[0])?.let {
                    end(0)
                    val clock = RunClock(whole(1), whole(2) * 1_000)
                    track = MusicTrack(it, clock, number(3), focus, startDelay)
                }
                "change" -> loops?.get(arguments[0])?.let { track?.change(it, whole(1)) }
                "sync" -> track?.sync(whole(0), whole(1) * 1_000)
                "level" -> track?.move(number(0), whole(1))
                "dip" -> track?.dip(number(0), whole(1))
                "stop" -> end(whole(0))
                else -> return result.notImplemented()
            }
        }
        result.success(null)
    }

    /** Whether the loop can be played now. */
    private fun load(asset: String): Boolean {
        val target = loops ?: return false
        if (synchronized(this) { asset in target }) return true
        // It may run beside the game.
        Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
        val began = SystemClock.elapsedRealtime()
        val loop = try {
            val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(asset)
            context.assets.openFd(key).use { source ->
                decodeLoop(source) { loops === target }
            }
        } catch (error: Exception) {
            if (loops === target) Log.w("SmashwellSound", "$asset did not load", error)
            return false
        }
        MusicTrack.debug { "$asset decoded in ${SystemClock.elapsedRealtime() - began} ms" }
        synchronized(this) { target[asset] = loop }
        return loops === target
    }
}
