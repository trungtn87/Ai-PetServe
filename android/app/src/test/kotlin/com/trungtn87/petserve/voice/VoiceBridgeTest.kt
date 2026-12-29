package com.trungtn87.petserve.voice

import android.Manifest
import android.app.Application
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.IntentFilter
import android.media.AudioManager
import android.os.Looper
import android.os.SystemClock
import android.os.Bundle
import android.speech.RecognitionService
import android.speech.SpeechRecognizer
import android.speech.tts.TextToSpeech
import android.speech.tts.Voice
import com.trungtn87.petserve.alarm.AlarmScheduler
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.FlutterException
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadows.ShadowSpeechRecognizer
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

    private fun send(method: String, args: Map<String, Any> = mapOf("text" to "Xin chào")) {
        val codec = StandardMethodCodec.INSTANCE
        val call = codec.encodeMethodCall(MethodCall(method, args))
        call.flip()
        messenger.handler.onMessage(call) { buffer ->
            buffer!!.flip()
            replies.add(try { codec.decodeEnvelope(buffer) } catch (e: FlutterException) { e })
        }
    }

    private fun request(method: String) {
        send(method)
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

    private fun assertVoiceBusy() {
        for (method in listOf("listen", "speak")) {
            send(method)
            assertEquals(method, "BUSY", (replies.single() as FlutterException).code)
            replies.clear()
        }
        assertNull(shadowOf(app).nextStartedActivity)
        assertNull(ShadowTextToSpeech.getLastTextToSpeechInstance())
    }

    @Test fun ringingAlarmBlocksBothListeningAndSpeaking() {
        AlarmScheduler(app).prefs.edit()
            .putString("active", """{"id":"sample","sessionId":"ring"}""")
            .putString("stage", "RINGING").commit()
        assertVoiceBusy()
    }

    @Test fun lockedScreenBlocksBothListeningAndSpeaking() {
        shadowOf(app.getSystemService(KeyguardManager::class.java)).setKeyguardLocked(true)
        assertVoiceBusy()
    }

    @Test fun callsAndRingtoneBlockBothListeningAndSpeaking() {
        val manager = app.getSystemService(AudioManager::class.java)
        for (mode in listOf(AudioManager.MODE_IN_CALL, AudioManager.MODE_IN_COMMUNICATION, AudioManager.MODE_RINGTONE)) {
            manager.mode = mode
            assertVoiceBusy()
        }
    }

    @Test fun interruptDestroysAttachedRecognizerAndIgnoresLateTranscript() {
        shadowOf(app).grantPermissions(Manifest.permission.RECORD_AUDIO)
        val service = ComponentName(VoiceEngines.GOOGLE_TTS, "sample.Recognizer")
        shadowOf(app.packageManager).apply {
            addServiceIfNotPresent(service).exported = true
            addIntentFilterForService(service, IntentFilter(RecognitionService.SERVICE_INTERFACE))
        }
        request("listen")
        val intent = shadowOf(app).nextStartedActivity
        Robolectric.buildActivity(VoiceActivity::class.java, intent).use { controller ->
            val activity = controller.create().start().resume().get()
            val recognizer = shadowOf(ShadowSpeechRecognizer.getLatestSpeechRecognizer())
            assertSame(activity, VoiceBridge.recorder)
            assertFalse(recognizer.isDestroyed)

            VoiceBridge.interrupt()
            assertNull(VoiceBridge.recorder)
            assertTrue(activity.isFinishing)
            assertTrue(recognizer.isDestroyed)
            VoiceBridge.finish(intent.getStringExtra("id")!!, "kết quả muộn")
            main.idleFor(Duration.ofMinutes(2))
            assertNull(replies.single())
        }
    }

    @Test fun interruptStopsActiveSpeechReleasesFocusAndCompletesOnlyOnce() {
        ShadowTextToSpeech.addVoice(voice("offline", "vi-VN"))
        val engine = speak()
        engine.onInitListener.onInit(TextToSpeech.SUCCESS)
        // Run initialization before the shadow delivers its automatic onDone callback.
        main.runOneTask()
        assertEquals("Xin chào", engine.lastSpokenText)
        assertTrue(replies.isEmpty())
        VoiceBridge.interrupt()
        assertTrue(engine.isStopped)
        assertTrue(engine.isShutdown)
        assertNotNull(audio.lastAbandonedAudioFocusListener)
        VoiceBridge.interrupt()
        main.idleFor(Duration.ofMinutes(2))
        assertNull(replies.single())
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

    private fun command(): String {
        send("beginCommands")
        val token = replies.single() as String
        replies.clear()
        return token
    }

    @Test fun staleTurnCannotResumeOrCloseNewConversation() {
        val old = mapOf("command" to command())
        send("beginCommands")
        assertEquals("BUSY", (replies.single() as FlutterException).code)
        replies.clear()
        VoiceBridge.interrupt()
        val fresh = command()
        send("listen", old)
        assertEquals("STALE", (replies.single() as FlutterException).code)
        assertNull(shadowOf(app).nextStartedActivity)
        replies.clear()
        send("endCommands", old)
        send("commandReady", mapOf("command" to fresh))
        assertEquals(listOf(null, true), replies)
    }

    @Test fun interruptedCommandSpeechCannotRequestAnotherTurn() {
        ShadowTextToSpeech.addVoice(voice("offline", "vi-VN"))
        val args = mapOf("command" to command(), "text" to "Đã đặt")
        send("speak", args)
        val engine = shadowOf(ShadowTextToSpeech.getLastTextToSpeechInstance())
        engine.onInitListener.onInit(TextToSpeech.SUCCESS)
        main.runOneTask()
        VoiceBridge.interrupt()
        main.idle()
        send("commandReady", args)
        assertEquals(listOf(false, false), replies)
    }

    private fun openFollowUp(): android.content.Intent {
        shadowOf(app).grantPermissions(Manifest.permission.RECORD_AUDIO)
        val service = ComponentName(VoiceEngines.GOOGLE_TTS, "sample.Recognizer")
        shadowOf(app.packageManager).apply {
            addServiceIfNotPresent(service).exported = true
            addIntentFilterForService(service, IntentFilter(RecognitionService.SERVICE_INTERFACE))
        }
        send("listen", mapOf("command" to command(), "followUp" to true))
        return shadowOf(app).nextStartedActivity
    }

    @Test fun pausesDuringRetryDoNotReopenMicrophone() {
        val intent = openFollowUp()
        Robolectric.buildActivity(VoiceActivity::class.java, intent).use { controller ->
            val activity = controller.create().start().resume().get()
            activity.onError(SpeechRecognizer.ERROR_NO_MATCH)
            controller.pause()
            main.idleFor(Duration.ofSeconds(1))
            assertTrue(activity.isFinishing)
            assertNull(VoiceBridge.recorder)
            assertNull(replies.single())
        }
    }

    @Test fun interruptedApprovalNeverUsesPartialWords() {
        val intent = openFollowUp()
        Robolectric.buildActivity(VoiceActivity::class.java, intent).use { controller ->
            val activity = controller.create().start().resume().get()
            activity.onPartialResults(Bundle().apply {
                putStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION, arrayListOf("Đồng ý"))
            })
            val buttons = ArrayList<android.view.View>()
            activity.window.decorView.findViewsWithText(buttons, "Nói xong", android.view.View.FIND_VIEWS_WITH_TEXT)
            assertTrue(buttons.single().performClick())
            main.idleFor(Duration.ofMillis(2500))
            assertTrue(activity.isFinishing)
            assertNull(replies.single())
        }
    }

    @Test fun silenceEndsVisibleFollowUpAndIgnoresLateSpeech() {
        val intent = openFollowUp()
        Robolectric.buildActivity(VoiceActivity::class.java, intent).use { controller ->
            val activity = controller.create().start().resume().get()
            assertSame(activity, VoiceBridge.recorder)
            main.idleFor(Duration.ofMillis(4000))
            activity.onError(SpeechRecognizer.ERROR_SPEECH_TIMEOUT)
            main.idleFor(Duration.ofMillis(3999))
            assertTrue("unexpected response before silence deadline: $replies", replies.isEmpty())
            main.idleFor(Duration.ofMillis(1))
            assertTrue(activity.isFinishing)
            VoiceBridge.finish(intent.getStringExtra("id")!!, "Đồng ý")
            assertNull(replies.single())
        }
    }
}
