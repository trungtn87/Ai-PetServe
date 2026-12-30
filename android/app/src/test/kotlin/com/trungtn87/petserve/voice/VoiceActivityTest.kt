package com.trungtn87.petserve.voice

import android.Manifest
import android.app.Activity
import android.app.Application
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Configuration
import android.os.Bundle
import android.os.Looper
import android.speech.RecognitionService
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.widget.TextView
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
import org.robolectric.android.controller.ActivityController
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadows.ShadowSpeechRecognizer
import java.nio.ByteBuffer
import java.time.Duration

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class VoiceActivityTest {
    private val app = RuntimeEnvironment.getApplication()
    private val packages = shadowOf(app.packageManager)
    private val main = shadowOf(Looper.getMainLooper())
    private lateinit var controller: ActivityController<VoiceActivity>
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
        VoiceBridge.unregister(channel)
        if (::controller.isInitialized) controller.close()
    }

    private fun listen(): VoiceActivity {
        shadowOf(app).grantPermissions(Manifest.permission.RECORD_AUDIO)
        val codec = StandardMethodCodec.INSTANCE
        val call = codec.encodeMethodCall(MethodCall("listen", mapOf("language" to "vi-VN")))
        call.flip()
        messenger.handler.onMessage(call) { buffer ->
            buffer!!.flip()
            replies.add(try {
                codec.decodeEnvelope(buffer)
            } catch (e: FlutterException) { e.message })
        }
        val intent = shadowOf(app).nextStartedActivityForResult.intent
        assertEquals(ComponentName(app, VoiceActivity::class.java), intent.component)
        controller = Robolectric.buildActivity(VoiceActivity::class.java, intent).create().start().resume()
        return controller.get()
    }

    private fun service(pkg: String): ComponentName {
        val component = ComponentName(pkg, "$pkg.Recognizer")
        packages.addServiceIfNotPresent(component).exported = true
        packages.addIntentFilterForService(component, IntentFilter(RecognitionService.SERVICE_INTERFACE))
        return component
    }

    private fun ui(pkg: String) {
        val component = ComponentName(pkg, "$pkg.Listen")
        packages.addActivityIfNotPresent(component).exported = true
        packages.addIntentFilterForActivity(component, IntentFilter(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            addCategory(Intent.CATEGORY_DEFAULT)
        })
    }

    @Implements(SpeechRecognizer::class)
    class FailingServices {
        companion object {
            val attempts = mutableListOf<ComponentName?>()
            @JvmStatic @Implementation
            fun createSpeechRecognizer(context: Context, component: ComponentName?): SpeechRecognizer {
                attempts.add(component)
                throw IllegalStateException("Service unavailable")
            }
            @JvmStatic @Implementation
            fun createSpeechRecognizer(context: Context): SpeechRecognizer = throw AssertionError("Default recognizer")
            @JvmStatic @Implementation
            fun createOnDeviceSpeechRecognizer(context: Context): SpeechRecognizer =
                throw AssertionError("On-device recognizer")
            @JvmStatic @Implementation fun isOnDeviceRecognitionAvailable(context: Context) = true
            @JvmStatic @Implementation fun isRecognitionAvailable(context: Context) = true
        }
    }

    @Test @Config(shadows = [FailingServices::class])
    fun onlyExplicitGoogleServicesThenGoogleScreensEvenWhenEveryAttemptFails() {
        service("com.xiaomi.speech")
        service("com.google.android.tts.fake")
        val google = service(VoiceEngines.GOOGLE_APP)
        val tts = service(VoiceEngines.GOOGLE_TTS)
        ui("com.xiaomi.speech")
        ui(VoiceEngines.GOOGLE_APP)
        ui(VoiceEngines.GOOGLE_TTS)
        val activity = listen()
        val screen = shadowOf(activity)
        for (pkg in listOf(VoiceEngines.GOOGLE_TTS, VoiceEngines.GOOGLE_APP)) {
            val request = screen.nextStartedActivityForResult
            assertEquals(pkg, request.intent.`package`)
            assertEquals("vi-VN", request.intent.getStringExtra(RecognizerIntent.EXTRA_LANGUAGE))
            screen.receiveResult(request.intent, RecognizerIntent.RESULT_NETWORK_ERROR, null)
        }
        assertEquals(listOf(tts, google), FailingServices.attempts)
        assertNull(screen.nextStartedActivityForResult)
        assertTrue(activity.isFinishing)
        assertTrue(replies.single().toString().contains("Google Speech Services"))
        assertTrue(replies.single().toString().contains("Tiếng Việt"))
    }

    @Test fun vendorOnlyStopsWithoutCreatingAnyRecognizer() {
        service("com.xiaomi.speech")
        ui("com.xiaomi.speech")
        val activity = listen()
        assertTrue(activity.isFinishing)
        assertNull(ShadowSpeechRecognizer.getLatestSpeechRecognizer())
        assertNull(shadowOf(activity).nextStartedActivityForResult)
        assertTrue(replies.single().toString().contains("Thiếu bộ nhận giọng Google"))
    }

    @Test fun googleUiTimesOutOnceAndReleasesBridgeEvenWhenResultArrivesLate() {
        ui(VoiceEngines.GOOGLE_APP)
        val activity = listen()
        val screen = shadowOf(activity)
        val request = screen.nextStartedActivityForResult
        assertEquals(VoiceEngines.GOOGLE_APP, request.intent.`package`)
        controller.pause()
        main.idleFor(Duration.ofMillis(59_999))
        assertSame(replies.toString(), activity, VoiceBridge.recorder)
        assertTrue(replies.isEmpty())
        main.idleFor(Duration.ofMillis(1))
        assertTrue(activity.isFinishing)
        assertNull(VoiceBridge.recorder)
        assertTrue(replies.single().toString().contains("hết thời gian"))
        screen.receiveResult(request.intent, Activity.RESULT_OK,
            Intent().putStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS, arrayListOf("câu muộn")))
        main.idleFor(Duration.ofMinutes(1))
        assertEquals(1, replies.size)
    }

    private fun engine() = shadowOf(ShadowSpeechRecognizer.getLatestSpeechRecognizer())

    private fun speak(activity: VoiceActivity, words: String): String? {
        val screen = shadowOf(activity)
        val request = screen.nextStartedActivityForResult
        screen.receiveResult(request.intent, Activity.RESULT_OK,
            Intent().putStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS, arrayListOf(words)))
        return request.intent.`package`
    }

    @Test fun aBrokenServiceIsStartedOnceMoreThenTheNextTurnOpensOnlyGooglesScreen() {
        service(VoiceEngines.GOOGLE_TTS)
        ui(VoiceEngines.GOOGLE_TTS)
        val first = listen()
        main.idle()
        val broken = engine()
        broken.triggerOnError(SpeechRecognizer.ERROR_SERVER_DISCONNECTED)
        main.idle()
        assertNull(shadowOf(first).nextStartedActivityForResult)
        main.idleFor(Duration.ofMillis(300))
        val again = engine()
        assertNotSame(broken, again)
        again.triggerOnError(SpeechRecognizer.ERROR_SERVER_DISCONNECTED)
        main.idle()
        assertEquals(VoiceEngines.GOOGLE_TTS, speak(first, "xin chào"))
        assertEquals(listOf<Any?>("xin chào"), replies)
        assertTrue(VoiceRoute.reason(app, "vi-VN")!!.contains("lỗi 11"))
        assertFalse(VoiceRoute.reason(app, "vi-VN")!!.contains("xin chào"))

        val latest = ShadowSpeechRecognizer.getLatestSpeechRecognizer()
        val second = listen()
        main.idle()
        assertSame("The service must be skipped", latest, ShadowSpeechRecognizer.getLatestSpeechRecognizer())
        speak(second, "lần hai")
        assertEquals("lần hai", replies.last())
        assertTrue(second.isFinishing)

        VoiceRoute.forget(app, "vi-VN")
        listen()
        assertNotSame(latest, ShadowSpeechRecognizer.getLatestSpeechRecognizer())
    }

    @Test fun aServiceWhichRecoversKeepsTheSingleWindowOfZ() {
        service(VoiceEngines.GOOGLE_TTS)
        ui(VoiceEngines.GOOGLE_TTS)
        val activity = listen()
        main.idle()
        engine().triggerOnError(SpeechRecognizer.ERROR_CLIENT)
        main.idleFor(Duration.ofMillis(300))
        engine().triggerOnResults(Bundle().apply {
            putStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION, arrayListOf("xin chào"))
        })
        main.idle()
        assertEquals(listOf<Any?>("xin chào"), replies)
        assertNull(shadowOf(activity).nextStartedActivityForResult)
        assertNull(VoiceRoute.reason(app, "vi-VN"))
    }

    @Test fun aLostNetworkMustHappenTwiceBeforeZSkipsItsOwnListener() {
        service(VoiceEngines.GOOGLE_TTS)
        ui(VoiceEngines.GOOGLE_TTS)
        repeat(2) { turn ->
            val activity = listen()
            main.idle()
            engine().triggerOnError(SpeechRecognizer.ERROR_NETWORK)
            main.idle()
            speak(activity, "xin chào")
            assertEquals(turn == 1, VoiceRoute.reason(app, "vi-VN") != null)
        }
    }

    @Test fun cancellingWhileZReconnectsNeverReopensTheMic() {
        service(VoiceEngines.GOOGLE_TTS)
        ui(VoiceEngines.GOOGLE_TTS)
        val activity = listen()
        main.idle()
        val before = ShadowSpeechRecognizer.getLatestSpeechRecognizer()
        engine().triggerOnError(SpeechRecognizer.ERROR_RECOGNIZER_BUSY)
        main.idle()
        VoiceBridge.interrupt()
        main.idleFor(Duration.ofSeconds(2))
        assertTrue(activity.isFinishing)
        assertSame(before, ShadowSpeechRecognizer.getLatestSpeechRecognizer())
        assertNull(shadowOf(activity).nextStartedActivityForResult)
        assertNull(replies.single())
    }

    @Test fun immediateCancellationNeverStartsSecondGoogleScreen() {
        ui(VoiceEngines.GOOGLE_TTS)
        ui(VoiceEngines.GOOGLE_APP)
        val activity = listen()
        val screen = shadowOf(activity)
        val request = screen.nextStartedActivityForResult
        screen.receiveResult(request.intent, Activity.RESULT_CANCELED, null)
        assertNull(screen.nextStartedActivityForResult)
        assertTrue(activity.isFinishing)
        main.idleFor(Duration.ofMinutes(1))
        assertNull(replies.single())
    }

    @Test fun secondGoogleScreenGetsItsOwnTimeoutAfterWrongScript() {
        ui(VoiceEngines.GOOGLE_TTS)
        ui(VoiceEngines.GOOGLE_APP)
        val activity = listen()
        val screen = shadowOf(activity)
        fun answer(words: String) {
            val request = screen.nextStartedActivityForResult
            val data = Intent().putStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS, arrayListOf(words))
            screen.receiveResult(request.intent, Activity.RESULT_OK, data)
        }
        main.idleFor(Duration.ofSeconds(30))
        answer("文字")
        main.idleFor(Duration.ofSeconds(31))
        assertSame(activity, VoiceBridge.recorder)
        assertTrue(replies.isEmpty())
        answer("xin chào")
        main.idleFor(Duration.ofMinutes(1))
        assertEquals(listOf("xin chào"), replies)
        assertNull(VoiceBridge.recorder)
    }

    @Test fun rotationKeepsTheActiveMicrophone() {
        service(VoiceEngines.GOOGLE_TTS)
        val activity = listen()
        val recognizer = ShadowSpeechRecognizer.getLatestSpeechRecognizer()
        assertNotNull(recognizer)
        controller.configurationChange(Configuration(activity.resources.configuration).apply {
            orientation = Configuration.ORIENTATION_LANDSCAPE
        })
        assertSame(activity, controller.get())
        assertSame(activity, VoiceBridge.recorder)
        assertSame(recognizer, ShadowSpeechRecognizer.getLatestSpeechRecognizer())
        assertTrue(replies.isEmpty())
    }

    @Test fun wrongPartialNeverReachesScreenAndLastNoMatchIsReported() {
        service(VoiceEngines.GOOGLE_TTS)
        service(VoiceEngines.GOOGLE_APP)
        val activity = listen()
        activity.onError(SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE)
        val views = arrayListOf<android.view.View>()
        activity.window.decorView.findViewsWithText(views, "Đang nghe", android.view.View.FIND_VIEWS_WITH_TEXT)
        val status = views.single() as TextView
        for (words in listOf("xin chào", "文字", "かな", "한글")) {
            activity.onPartialResults(Bundle().apply {
                putStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION, arrayListOf(words))
            })
            if (words == "xin chào") assertEquals(words, status.text)
            else assertFalse(status.text.contains(words))
        }
        activity.onError(SpeechRecognizer.ERROR_NO_MATCH)
        assertTrue(replies.single().toString().contains("chưa nghe rõ"))
    }
}
