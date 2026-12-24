package com.chowdhuryelab.smashwell

import android.content.Context
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import kotlin.concurrent.thread

/** Loads music loops and plays one at a time. The Dart side is android_music.dart. */
class MusicChannel(
    private val context: Context,
    messenger: BinaryMessenger,
    focus: GameFocus,
) {
    private val channel = MethodChannel(
        messenger, "smashwell/music", StandardMethodCodec.INSTANCE,
        messenger.makeBackgroundTaskQueue(),
    )
    private val startDelay = StartDelay()
    private val player = MusicPlayer { loop, clock, db ->
        MusicTrack(loop, clock, db, focus, startDelay)
    }

    init {
        channel.setMethodCallHandler { call, result ->
            // Android ends the app for an error here, such as no memory for a loop.
            try {
                onCall(call, result)
            } catch (error: Throwable) {
                Log.w(TAG, "${call.method} failed", error)
                result.error("music", "$error", null)
            }
        }
    }

    fun release() {
        channel.setMethodCallHandler(null)
        player.clear()
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "load") {
            val asset = call.arguments<String>()!!
            // Here and not in the thread, so that a "start" that follows finds it.
            val loop = Loop(System.nanoTime())
            player.add(asset, loop)
            thread(name = "load music") { result.success(load(asset, loop)) }
            return
        }
        val arguments = call.arguments<List<Any>>().orEmpty()
        fun text(i: Int) = arguments[i] as String
        fun whole(i: Int) = (arguments[i] as Number).toLong()
        fun number(i: Int) = (arguments[i] as Number).toDouble()
        when (call.method) {
            "open" -> player.clear()
            "unload" -> player.remove(text(0))
            "start" -> player.start(text(0), RunClock(whole(1), whole(2) * 1_000), number(3))
            "change" -> player.change(text(0), whole(1))
            "sync" -> player.use { sync(whole(0), whole(1) * 1_000) }
            "level" -> player.use { move(number(0), whole(1)) }
            "dip" -> player.use { dip(number(0), whole(1)) }
            "stop" -> player.end(whole(0))
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    /** Returns when the whole loop is there, and whether it is good. It may play before that. */
    private fun load(asset: String, loop: Loop): Boolean = try {
        val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(asset)
        val began = System.nanoTime()
        context.assets.openFd(key).use { source ->
            decodeLoop(source, loop) { player.has(asset, loop) }
        }
        loop.finish()?.let { Log.w(TAG, "$asset: $it") }
        MusicTrack.debug {
            "$asset decoded in ${(System.nanoTime() - began) / 1_000_000} ms, " +
                "${loop.decoded} of ${LoopFormat.FRAMES} frames"
        }
        player.has(asset, loop)
    } catch (error: Throwable) {
        if (player.has(asset, loop)) Log.w(TAG, "$asset did not load", error)
        player.remove(asset, loop)
        false
    }

    private companion object {
        const val TAG = "SmashwellSound"
    }
}
