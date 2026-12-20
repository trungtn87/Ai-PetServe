package com.trungtn87.petserve.voice

import android.app.Application
import android.content.BroadcastReceiver
import android.media.AudioManager
import android.os.Looper
import android.os.SystemClock
import android.speech.tts.TextToSpeech
import android.speech.tts.Voice
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.FlutterException
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadows.ShadowTextToSpeech
import java.nio.ByteBuffer
import java.time.Duration
import java.util.Locale

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = VoiceBridgeTest.TestApplication::class)
class VoiceBridgeTest {
    class TestApplication : Application() {
        var failUnregister = false
        var unregisterFailed = false

        override fun unregisterReceiver(receiver: BroadcastReceiver) {
            super.unregisterReceiver(receiver)
            if (failUnregister) {
                unregisterFailed = true
                throw IllegalArgumentException("Receiver already removed")
            }
        }
    }

    @Implements(TextToSpeech::class)
    class BrokenVoices : ShadowTextToSpeech() {
        @Implementation
        override fun getVoices(): Set<Voice> = throw IllegalStateException("Engine unavailable")
    }

    private val app = RuntimeEnvironment.getApplication() as TestApplication
    private val main = shadowOf(Looper.getMainLooper())
    private val audio = shadowOf(app.getSystemService(AudioManager::class.java))
    private val replies = mutableListOf<Any?>()
    private val messenger = object : BinaryMessenger {
        lateinit var handler: BinaryMessenger.BinaryMessageHandler
        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {
            if (handler != null) this.handler = handler
        }
        override fun send(channel: String, message: ByteBuffer?) = error("Unexpected send")
        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) =
            error("Unexpected send")
    }
    private val channel = VoiceBridge.register(messenger, app)

    @After fun tearDown() {
        app.failUnregister = false
        VoiceBridge.unregister(channel)
    }

    private fun request(method: String) {
        val codec = StandardMethodCodec.INSTANCE
        val call = codec.encodeMethodCall(MethodCall(method, mapOf("text" to "Xin chào")))
        call.flip()
        messenger.handler.onMessage(call) { buffer ->
            buffer!!.flip()
            replies.add(try { codec.decodeEnvelope(buffer) } catch (e: FlutterException) { e })
        }
        assertTrue(replies.isEmpty())
    }

    private fun speak(): ShadowTextToSpeech {
        request("speak")
        return shadowOf(ShadowTextToSpeech.getLastTextToSpeechInstance())
    }

    private fun voice(name: String, tag: String, network: Boolean = false, features: Set<String> = emptySet()) =
        Voice(name, Locale.forLanguageTag(tag), Voice.QUALITY_NORMAL, Voice.LATENCY_NORMAL, network, features)

    @Test @Config(shadows = [BrokenVoices::class])
    fun engineThrowingDuringVoiceLookupReturnsOneErrorAndReleasesFocus() {
        val engine = speak()
        engine.onInitListener.onInit(TextToSpeech.SUCCESS)
        main.idle()
        assertEquals("VOICE", (replies.single() as FlutterException).code)
        assertTrue(engine.isShutdown)
        assertNotNull(audio.lastAbandonedAudioFocusListener)
        main.idleFor(Duration.ofMinutes(2))
        assertEquals(1, replies.size)
    }

    @Test fun skipsMissingAndNetworkVoicesEvenWhenTheyMatchTheExactLocale() {
        val missing = setOf(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)
        ShadowTextToSpeech.addVoice(voice("missing", "vi-VN", features = missing))
        ShadowTextToSpeech.addVoice(voice("online", "vi-VN", network = true))
        val installed = voice("offline", "vi")
        ShadowTextToSpeech.addVoice(installed)
        val engine = speak()
        engine.onInitListener.onInit(TextToSpeech.SUCCESS)
        main.idle()
        assertEquals(installed, engine.currentVoice)
        assertEquals("Xin chào", engine.lastSpokenText)
    }

    @Test fun missingVoiceCannotBeUsedAsLanguageFallback() {
        val missing = setOf(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)
        ShadowTextToSpeech.addVoice(voice("missing", "vi", features = missing))
        val engine = speak()
        engine.onInitListener.onInit(TextToSpeech.SUCCESS)
        main.idle()
        assertNull(engine.lastSpokenText)
        assertEquals("VOICE", (replies.single() as FlutterException).code)
    }

    @Test fun interruptRemovesPendingMicAndReaderTimeouts() {
        for ((method, delay) in mapOf("listen" to 4500L, "speak" to 120000L)) {
            val deadline = Duration.ofMillis(SystemClock.uptimeMillis() + delay)
            request(method)
            assertEquals(deadline, main.lastScheduledTaskTime)
            VoiceBridge.interrupt()
            assertTrue(main.lastScheduledTaskTime < deadline)
            assertNull(replies.single())
            replies.clear()
        }
    }

    @Test fun unregisterFailureStillCompletesPendingSpeakAndIgnoresLateInit() {
        val engine = speak()
        app.failUnregister = true
        VoiceBridge.interrupt()
        assertTrue(app.unregisterFailed)
        assertNotNull(audio.lastAbandonedAudioFocusListener)
        assertTrue(engine.isShutdown)
        assertNull(replies.single())
        engine.onInitListener.onInit(TextToSpeech.SUCCESS)
        main.idleFor(Duration.ofMinutes(2))
        assertEquals(1, replies.size)
        assertNull(engine.lastSpokenText)
    }
}
