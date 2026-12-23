package com.chowdhuryelab.smashwell

import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * The samples of a sound that is [pitch] times as high, and that much shorter, at the same sample
 * rate.
 */
fun changePitch(samples: ShortArray, pitch: Double) =
    ShortArray((samples.size / pitch).toInt()) { i ->
        val at = i * pitch
        val before = at.toInt()
        val row = ((at - before) * PHASES).toInt() * TAPS
        var sum = 0f
        for (tap in 0 until TAPS) {
            val place = before + tap - TAPS / 2 + 1
            if (place in samples.indices) sum += samples[place] * FILTER[row + tap]
        }
        sum.roundToInt().coerceIn(-32768, 32767).toShort()
    }

/** A mono 16 bit WAV file. */
fun wavFile(samples: ShortArray, sampleRate: Int): ByteArray {
    val bytes = samples.size * 2
    val wav = ByteBuffer.allocate(44 + bytes).order(ByteOrder.LITTLE_ENDIAN)
    wav.put("RIFF".toByteArray()).putInt(36 + bytes)
    wav.put("WAVEfmt ".toByteArray()).putInt(16)
    wav.putShort(1).putShort(1).putInt(sampleRate).putInt(sampleRate * 2)
    wav.putShort(2).putShort(16)
    wav.put("data".toByteArray()).putInt(bytes)
    wav.asShortBuffer().put(samples)
    return wav.array()
}

private const val TAPS = 16
private const val PHASES = 512

/** Reads between samples: a sinc curve under a Hann window, for each of PHASES places. */
private val FILTER = FloatArray(PHASES * TAPS) { i ->
    val x = i % TAPS - TAPS / 2 + 1 - (i / TAPS) / PHASES.toDouble()
    val sinc = if (x == 0.0) 1.0 else sin(PI * x) / (PI * x)
    (sinc * (0.5 + 0.5 * cos(PI * x / (TAPS / 2)))).toFloat()
}
