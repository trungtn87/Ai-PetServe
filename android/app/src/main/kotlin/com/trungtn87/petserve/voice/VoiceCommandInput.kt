package com.trungtn87.petserve.voice

import android.content.Intent
import android.media.AudioFormat
import android.os.ParcelFileDescriptor
import android.speech.RecognizerIntent
import java.io.Closeable

/** An in-process owner of a single PCM command. Android 13+ passes only the
 * read descriptor to the recognizer. Nothing is written to files or to Dart. */
internal class VoiceCommandInput(private val pcm: ByteArray) : Closeable {
    private val pipe = ParcelFileDescriptor.createPipe()
    private val reader = ParcelFileDescriptor.AutoCloseInputStream(pipe[0])
    private val writer = ParcelFileDescriptor.AutoCloseOutputStream(pipe[1])
    @Volatile private var complete = false
    @Volatile private var closed = false

    fun attach(intent: Intent) {
        intent.putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, pipe[0])
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1)
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
            .putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, 16000)
        // A pipe can be smaller than the utterance. Never block the main looper.
        Thread({
            try {
                writer.use {
                    if (!closed) {
                        it.write(pcm)
                        complete = true
                    }
                }
            } catch (_: java.io.IOException) {
                // Cancelled or recognizer rejected the descriptor.
            } finally {
                pcm.fill(0)
            }
        }, "Z-command-pipe").start()
    }

    // Recognizers may ignore EXTRA_AUDIO_SOURCE and open their own mic. Never
    // accept that result as the requested one-shot utterance.
    fun consumed(): Boolean = complete && !closed && runCatching { reader.available() == 0 }.getOrDefault(false)

    override fun close() {
        closed = true
        runCatching { reader.close() }
        runCatching { writer.close() }
        pcm.fill(0)
    }
}
