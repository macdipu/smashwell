package com.chowdhuryelab.smashwell

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTimestamp
import android.media.AudioTrack

/** Where a [MusicTrack] plays. A test has its own. */
interface MusicOutput {
    val underruns: Int

    fun play()
    fun setVolume(volume: Float)

    /** Whether [stamp] now tells when a frame was heard. */
    fun readTime(stamp: AudioTimestamp): Boolean

    /** Takes as many samples as it has room for, and returns how many. */
    fun write(samples: FloatArray, from: Int, size: Int): Int
    fun release()
}

class AndroidOutput : MusicOutput {
    private val track = AudioTrack.Builder()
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

    override val underruns get() = track.underrunCount

    override fun play() = track.play()

    override fun setVolume(volume: Float) {
        track.setVolume(volume)
    }

    override fun readTime(stamp: AudioTimestamp) = track.getTimestamp(stamp)

    override fun write(samples: FloatArray, from: Int, size: Int) =
        track.write(samples, from, size, AudioTrack.WRITE_NON_BLOCKING)

    override fun release() = track.release()

    private companion object {
        /** 0.25 s. Long enough for a busy phone, and the music is planned that far ahead. */
        const val BUFFER_FRAMES = LoopFormat.RATE / 4
    }
}
