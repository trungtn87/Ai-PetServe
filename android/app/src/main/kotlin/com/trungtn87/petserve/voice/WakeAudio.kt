package com.trungtn87.petserve.voice

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.AtomicFile
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File

/** Only the final three feature sequences reach disk. No shared storage or backup. */
internal class WakeStore(context: Context, cue: String = "wake") {
    private val file = AtomicFile(File(context.noBackupFilesDir, when (cue) {
        "wake" -> "wake-pattern-v1"
        in CONTROLS -> "reading-$cue-v1"
        else -> error("Unknown cue")
    }))

    fun read(): WakeProfile? = runCatching {
        DataInputStream(file.openRead().buffered()).use { input ->
            require(input.readInt() == MAGIC)
            val samples = List(3) { WakePattern.read(input) }
            require(input.read() == -1)
            WakeProfile(samples)
        }
    }.getOrNull()

    fun save(profile: WakeProfile) {
        val stream = file.startWrite()
        try {
            val output = DataOutputStream(stream.buffered())
            output.writeInt(MAGIC)
            profile.samples.forEach { it.write(output) }
            output.flush()
            file.finishWrite(stream)
        } catch (e: Exception) {
            file.failWrite(stream)
            throw e
        }
    }

    fun delete() {
        file.delete()
        check(!file.baseFile.exists())
    }

    companion object {
        private const val MAGIC = 0x5A4F4901
        val CONTROLS = listOf("stop", "repeat", "short")
    }
}

/** A single, revocable reader shared by enrolment, local testing and the service.
 * Nonblocking reads let the main looper close the mic before opening SpeechRecognizer. */
internal object WakeAudio {
    private val main = Handler(Looper.getMainLooper())
    private var current: AudioRecord? = null
    val active get() = current != null

    @SuppressLint("MissingPermission")
    fun start(
        accept: (WakePattern) -> Boolean,
        segment: WakeSegmenter = WakeSegmenter(),
        duringSpeech: Boolean = false,
        done: (WakePattern?) -> Unit
    ) {
        check(!active)
        val min = AudioRecord.getMinBufferSize(16000, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        require(min > 0)
        // VOICE_COMMUNICATION requests the handset's echo cancellation when available.
        val source = if (duringSpeech) MediaRecorder.AudioSource.VOICE_COMMUNICATION
            else MediaRecorder.AudioSource.VOICE_RECOGNITION
        val record = AudioRecord(source, 16000,
            AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, maxOf(min, 6400))
        current = record
        try {
            check(record.state == AudioRecord.STATE_INITIALIZED)
            record.startRecording()
            check(record.recordingState == AudioRecord.RECORDSTATE_RECORDING)
            Thread({
                val segments = if (duringSpeech) WakeSegmenter.reading() else listOf(segment)
                val result = runCatching { capture(record, accept, segments) }.getOrNull()
                main.post {
                    if (current === record) {
                        stop()
                        done(result)
                    } else segment.takeCommand()?.fill(0)
                }
            }, "Z-wake").start()
        } catch (e: Exception) {
            stop()
            throw e
        }
    }

    private fun capture(record: AudioRecord, accept: (WakePattern) -> Boolean, segments: List<WakeSegmenter>): WakePattern? {
        val frame = ShortArray(WakeSegmenter.FRAME)
        var offset = 0
        var good = SystemClock.elapsedRealtime()
        while (true) {
            val count = synchronized(this) {
                if (record !== current) return null
                record.read(frame, offset, frame.size - offset, AudioRecord.READ_NON_BLOCKING)
            }
            if (count < 0 || SystemClock.elapsedRealtime() - good > 3500) return null
            offset += count
            if (offset == frame.size) {
                if (frame.any { it.toInt() != 0 }) good = SystemClock.elapsedRealtime()
                for (segment in segments) {
                    val pattern = segment.add(frame)
                    if (pattern != null && accept(pattern)) return pattern
                }
                offset = 0
            } else {
                SystemClock.sleep(12)
            }
        }
    }

    @Synchronized fun stop() {
        val old = current ?: return
        current = null
        runCatching { old.stop() }
        runCatching { old.release() }
    }
}
