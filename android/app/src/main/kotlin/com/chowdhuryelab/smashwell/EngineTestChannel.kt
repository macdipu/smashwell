package com.chowdhuryelab.smashwell

import android.app.Activity
import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Point
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.GLES20
import android.os.BatteryManager
import android.os.Build
import android.os.Debug
import android.os.PowerManager
import android.os.Process
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/**
 * Phone facts and sharing for the engine test. The Dart side is test_device.dart, and
 * phone_model.dart for the model, which the game asks for too.
 */
class EngineTestChannel(private val activity: Activity) {
    fun attach(messenger: BinaryMessenger) {
        MethodChannel(messenger, "smashwell/engine_test").setMethodCallHandler { call, result ->
            when (call.method) {
                "model" -> result.success(Build.MODEL)
                "describe" -> inBackground(result) { describe() }
                "status" -> inBackground(result) { status() }
                "memory" -> inBackground(result) { memory() }
                "keepScreenOn" -> {
                    val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                    if (call.arguments as Boolean) {
                        activity.window.addFlags(flag)
                    } else {
                        activity.window.clearFlags(flag)
                    }
                    result.success(null)
                }
                "share" -> {
                    val send = Intent(Intent.ACTION_SEND)
                        .setType("text/plain")
                        .putExtra(Intent.EXTRA_SUBJECT, "Smashwell engine test")
                        .putExtra(Intent.EXTRA_TEXT, call.arguments as String)
                    activity.startActivity(Intent.createChooser(send, null))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any) {
        thread {
            val answer = runCatching(work)
            activity.runOnUiThread {
                answer.fold(
                    { result.success(it) },
                    { result.error("failed", it.toString(), null) },
                )
            }
        }
    }

    private fun describe(): Map<String, Any> {
        val memory = ActivityManager.MemoryInfo()
        (activity.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager)
            .getMemoryInfo(memory)
        val chip = if (Build.VERSION.SDK_INT >= 31) {
            "${Build.SOC_MANUFACTURER} ${Build.SOC_MODEL}"
        } else {
            Build.HARDWARE
        }
        return mapOf(
            "model" to "${Build.MANUFACTURER} ${Build.MODEL} (${Build.DEVICE})",
            "system" to "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})," +
                " ${Build.SUPPORTED_ABIS.first()}",
            "chip" to chip,
            "memoryMb" to (memory.totalMem / MB).toInt(),
            "gpu" to runCatching(::gpuName).getOrElse { "unknown ($it)" },
            "backend" to runCatching(::backend).getOrElse { "unknown ($it)" },
            "refreshRates" to display().supportedModes
                .map { it.refreshRate.toDouble() }.distinct().sorted(),
            // The Dart side decides from these whether this is an emulator.
            "hardware" to Build.HARDWARE,
            "product" to Build.PRODUCT,
            "fingerprint" to Build.FINGERPRINT,
            "modelName" to Build.MODEL,
            "abi" to Build.SUPPORTED_ABIS.first(),
        )
    }

    private fun status(): Map<String, Any> {
        val power = activity.getSystemService(Context.POWER_SERVICE) as PowerManager
        // The system keeps the last battery message, so this does not wait.
        val battery = activity.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        fun read(key: String) = battery?.getIntExtra(key, 0) ?: 0
        val heat = listOf(
            "none", "light", "moderate", "severe", "critical", "emergency", "shutdown",
        )
        @Suppress("DEPRECATION") // The new call needs API 30.
        val size = Point().also { display().getRealSize(it) }
        return mapOf(
            "displayWidth" to size.x,
            "displayHeight" to size.y,
            "sharesScreen" to activity.isInMultiWindowMode,
            "refreshRate" to display().refreshRate.toDouble(),
            "heat" to (heat.getOrNull(power.currentThermalStatus) ?: "unknown"),
            "batteryCelsius" to read(BatteryManager.EXTRA_TEMPERATURE) / 10.0,
            "batteryPercent" to read(BatteryManager.EXTRA_LEVEL) * 100 /
                read(BatteryManager.EXTRA_SCALE).coerceAtLeast(1),
            "charging" to (read(BatteryManager.EXTRA_PLUGGED) != 0),
            "batterySaver" to power.isPowerSaveMode,
        )
    }

    private fun memory(): Map<String, Any> {
        val info = Debug.MemoryInfo()
        Debug.getMemoryInfo(info)
        return mapOf(
            "totalMb" to info.totalPss / 1024,
            "graphicsMb" to (info.getMemoryStat("summary.graphics")?.toInt() ?: 0) / 1024,
        )
    }

    // Activity.getDisplay() needs API 30.
    @Suppress("DEPRECATION")
    private fun display() = activity.windowManager.defaultDisplay

    /** Flutter has no call for this, but it writes its choice to the app's own log. */
    private fun backend(): String {
        val process = ProcessBuilder("logcat", "-d", "--pid=${Process.myPid()}")
            .redirectErrorStream(true)
            .start()
        val line = process.inputStream.bufferedReader().useLines { lines ->
            lines.firstOrNull { "rendering backend" in it }
        }
        return line?.substringAfter("Using the ")?.trim() ?: "unknown (not in the log)"
    }

    /** The name the graphics driver gives itself, read through a 1 pixel surface. */
    private fun gpuName(): String {
        val display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        // Flutter may share this display, so it is never terminated here.
        check(EGL14.eglInitialize(display, null, 0, null, 0)) { "no EGL" }
        val configs = arrayOfNulls<EGLConfig>(1)
        EGL14.eglChooseConfig(
            display,
            intArrayOf(
                EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
                EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT,
                EGL14.EGL_NONE,
            ),
            0, configs, 0, 1, IntArray(1), 0,
        )
        val context = EGL14.eglCreateContext(
            display, configs[0], EGL14.EGL_NO_CONTEXT,
            intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE), 0,
        )
        val surface = EGL14.eglCreatePbufferSurface(
            display, configs[0],
            intArrayOf(EGL14.EGL_WIDTH, 1, EGL14.EGL_HEIGHT, 1, EGL14.EGL_NONE), 0,
        )
        try {
            check(EGL14.eglMakeCurrent(display, surface, surface, context)) { "no context" }
            return "${GLES20.glGetString(GLES20.GL_RENDERER)}," +
                " ${GLES20.glGetString(GLES20.GL_VERSION)}"
        } finally {
            EGL14.eglMakeCurrent(
                display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT,
            )
            EGL14.eglDestroySurface(display, surface)
            EGL14.eglDestroyContext(display, context)
        }
    }

    private companion object {
        const val MB = 1024L * 1024L
    }
}
