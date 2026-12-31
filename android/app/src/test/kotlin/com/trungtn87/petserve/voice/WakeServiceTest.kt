package com.trungtn87.petserve.voice

import android.Manifest
import android.app.*
import android.content.ComponentName
import android.content.IntentFilter
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.speech.RecognitionService
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import org.robolectric.shadows.ShadowSpeechRecognizer
import android.content.Intent
import android.media.AudioManager
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.FlutterException
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowAudioRecord
import java.io.File
import java.nio.ByteBuffer
import java.time.Duration

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class WakeServiceTest {
    private val app = RuntimeEnvironment.getApplication()
    private val ui = Robolectric.buildActivity(Activity::class.java).setup().visible()
    private val bridge = WakeBridge(ui.get())
    private val service = Robolectric.buildService(WakeService::class.java).create().get()
    private val store = WakeStore(app)
    private val main = shadowOf(Looper.getMainLooper())
    private val codec = StandardMethodCodec.INSTANCE
    private val handlers = mutableMapOf<String, BinaryMessenger.BinaryMessageHandler>()
    private var detected: String? = null
    private var completion: BinaryMessenger.BinaryReply? = null
    private var recordingAtDetection = false
    private val messenger = object : BinaryMessenger {
        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {
            if (handler != null) handlers[channel] = handler else handlers.remove(channel)
        }
        override fun send(channel: String, message: ByteBuffer?) = error("Unexpected call")
        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {
            message!!.flip()
            val call = codec.decodeMethodCall(message)
            assertEquals("detected", call.method)
            recordingAtDetection = WakeAudio.active
            detected = call.arguments as String
            completion = callback
        }
    }
    private val voice = VoiceBridge.register(messenger,app)
    private val replies = mutableListOf<Any?>()

    private fun call(name: String, args: Map<String,Any> = emptyMap(), channel: String = "wake") {
        val message = codec.encodeMethodCall(MethodCall(name, args))
        message.flip()
        handlers.getValue("petserve/$channel").onMessage(message) { result ->
            result!!.flip()
            replies += try { codec.decodeEnvelope(result) } catch (e: FlutterException) { e }
        }
    }

    @Before fun setup() {
        shadowOf(app).grantPermissions(Manifest.permission.RECORD_AUDIO, Manifest.permission.POST_NOTIFICATIONS)
        ui.windowFocusChanged(true)
        bridge.attach(messenger)
        bridge.resume()
        input(emptyList())
    }

    @After fun release() {
        bridge.dispose()
        VoiceBridge.unregister(voice)
        service.onDestroy()
        store.delete()
        ShadowAudioRecord.clearSource()
        ui.pause().stop().destroy()
    }

    private fun input(data: List<ShortArray>) {
        val frames = data.iterator()
        ShadowAudioRecord.setSourceProvider {
            object : ShadowAudioRecord.AudioRecordSource {
                override fun readInShortArray(buffer: ShortArray, offset: Int, size: Int, blocking: Boolean): Int {
                    if (!frames.hasNext()) return 0
                    return frames.next().copyInto(buffer, offset).size
                }
            }
        }
    }

    /** A live mic that hears nothing useful. An empty source looks like a dead mic after 3.5 s of virtual
     * time, which the reader thread can burn through while the main looper is still idling. */
    private fun quietRoom() = ShadowAudioRecord.setSourceProvider {
        object : ShadowAudioRecord.AudioRecordSource {
            override fun readInShortArray(buffer: ShortArray, offset: Int, size: Int, blocking: Boolean): Int {
                Thread.sleep(1)
                buffer.fill(1, offset, offset + size)
                return size
            }
        }
    }

    private fun await(condition: () -> Boolean) {
        repeat(200) {
            main.idle()
            if (condition()) return
            Thread.sleep(5)
        }
        fail("Missing audio callback")
    }

    private fun arm(options: Map<String,Any> = emptyMap()) {
        store.save(wakeProfile())
        call("arm",options)
        assertNull(replies.last())
        val intent = shadowOf(app).nextStartedService
        assertNotNull(intent)
        assertEquals(Service.START_NOT_STICKY, service.onStartCommand(intent,0,1))
        assertTrue(WakeService.notice, WakeService.running)
    }

    @Test fun noAutoStartMissingPermissionAndStaleTicket() {
        assertEquals(Service.START_NOT_STICKY, service.onStartCommand(null,0,1))
        call("arm")
        assertTrue(replies.last() is FlutterException)
        store.save(wakeProfile())
        shadowOf(app).denyPermissions(Manifest.permission.RECORD_AUDIO)
        call("arm")
        assertTrue(replies.last() is FlutterException)
        assertFalse(WakeService.running)
        call("beginCommands", mapOf("wakeId" to "old"), "voice")
        assertEquals("BUSY", (replies.last() as FlutterException).code)
        assertTrue(VoiceBridge.idle)
    }

    @Test fun featuresRoundTripArePrivateAndCorruptionFailsClosed() {
        val profile = wakeProfile()
        store.save(profile)
        val file = File(app.noBackupFilesDir, "wake-pattern-v1")
        assertEquals(4L + profile.samples.sumOf { 4 + it.length * 13 * 4 }, file.length())
        assertTrue(store.read()!!.matches(profile.samples[0]))
        file.appendBytes(byteArrayOf(1))
        assertNull(store.read())
        file.writeBytes(byteArrayOf(0,1))
        assertNull(store.read())
        store.delete()
        assertFalse(file.exists())
    }

    @Test fun cancelOnPauseNoStorageBeforeThirdSampleTestNeverDispatchesAndDelete() {
        call("learn")
        assertTrue(bridge.sampling)
        call("listen", channel="voice")
        assertEquals("BUSY",(replies.last() as FlutterException).code)
        bridge.pause()
        assertFalse(WakeAudio.active)
        assertFalse(bridge.sampling)
        bridge.resume()
        repeat(3) { index ->
            assertNull(store.read())
            input(phrase(36 + index))
            call("learn")
            await { !bridge.sampling }
            assertEquals(true,replies.last())
        }
        assertNotNull(store.read())
        input(phrase())
        call("test")
        await { !bridge.sampling }
        assertEquals(true,replies.last())
        assertNull(detected)
        assertFalse(WakeService.running)
        call("delete")
        assertNull(store.read())
    }

    @Test fun movingToOtherAppKeepsMicButNotificationStopRevokesIt() {
        arm()
        bridge.pause()
        assertTrue(WakeAudio.active)
        val notification = shadowOf(service).lastForegroundNotification
        assertEquals("Dừng", notification.actions.single().title)
        val stop = shadowOf(notification.actions.single().actionIntent).savedIntent
        service.onStartCommand(stop,0,2)
        assertFalse(WakeAudio.active)
        assertFalse(WakeService.running)
        assertTrue(shadowOf(service).isForegroundStopped)
    }

    @Test fun screenOffAndAlarmBothReleaseMic() {
        arm()
        app.sendBroadcast(Intent(Intent.ACTION_SCREEN_OFF))
        main.idle()
        assertFalse(WakeService.running)
        assertFalse(WakeAudio.active)
        arm()
        VoiceBridge.interruptForAlarm()
        assertFalse(WakeService.running)
        assertFalse(WakeAudio.active)
    }

    @Test fun callModeAndDisabledNotificationsStopTheSession() {
        arm()
        app.getSystemService(AudioManager::class.java).mode = AudioManager.MODE_IN_COMMUNICATION
        main.idleFor(Duration.ofSeconds(1))
        assertFalse(WakeService.running)
        app.getSystemService(AudioManager::class.java).mode = AudioManager.MODE_NORMAL
        arm()
        shadowOf(app.getSystemService(NotificationManager::class.java)).setNotificationsEnabled(false)
        main.idleFor(Duration.ofSeconds(1))
        assertFalse(WakeService.running)
        assertFalse(WakeAudio.active)
    }

    @Test fun manualMicTakesPriorityAndCannotBeInterruptedByStopWake() {
        arm()
        call("beginCommands",channel="voice")
        val id = replies.last() as String
        assertFalse(WakeAudio.active)
        main.idleFor(Duration.ofSeconds(3))
        assertFalse(WakeAudio.active)
        call("stop")
        call("commandReady",mapOf("command" to id),"voice")
        assertEquals(true, replies.last())
    }

    @Test fun lockedDeviceAndPermissionRevocationStopTheRecorder() {
        arm()
        val keyguard = shadowOf(app.getSystemService(KeyguardManager::class.java))
        keyguard.setKeyguardLocked(true)
        main.idleFor(Duration.ofSeconds(1))
        assertFalse(WakeService.running)
        assertFalse(WakeAudio.active)
        keyguard.setKeyguardLocked(false)
        arm()
        shadowOf(app).denyPermissions(Manifest.permission.RECORD_AUDIO)
        main.idleFor(Duration.ofSeconds(1))
        assertFalse(WakeService.running)
        assertFalse(WakeAudio.active)
    }

    @Test fun staleLaunchAndExpiredNotificationCannotOpenMic() {
        input(phrase())
        arm()
        await { detected != null }
        call("beginCommands", mapOf("wakeId" to detected!!), "voice")
        val command = replies.last() as String
        call("listen", mapOf("command" to command), "voice")
        val launch = shadowOf(app).nextStartedActivity
        main.idleFor(Duration.ofSeconds(13))
        assertNull(replies.last())
        val late = Robolectric.buildActivity(VoiceActivity::class.java, launch).create().get()
        assertTrue(late.isFinishing)
        assertNull(VoiceBridge.recorder)
        call("stop")
        assertTrue(VoiceBridge.idle)
    }

    @Test fun detectionClosesRecorderFirstAndTicketOnlyWorksOnce() {
        input(phrase())
        arm()
        await { detected != null }
        assertFalse(recordingAtDetection)
        val id = detected!!
        call("beginCommands", mapOf("wakeId" to id), "voice")
        val command = replies.last() as String
        assertFalse(WakeService.claim(id))
        call("listen", mapOf("command" to command), "voice")
        val launch = shadowOf(app).nextStartedActivity
        assertEquals(VoiceActivity::class.java.name, launch.component!!.className)
        assertTrue(launch.getBooleanExtra("wake",false))
        val notification = shadowOf(app.getSystemService(NotificationManager::class.java))
            .getNotification(shadowOf(service).lastForegroundNotificationId)
        assertEquals(launch.getStringExtra("id"),
            shadowOf(notification.contentIntent).savedIntent.getStringExtra("id"))
        call("stop")
        assertTrue(VoiceBridge.idle)
        assertFalse(WakeService.valid(id))
        call("commandReady", mapOf("command" to command), "voice")
        assertEquals(false,replies.last())
        assertFalse(WakeAudio.active)
    }

    @Test fun controlsHaveSeparateLocalTemplatesAndAreOffByDefault() {
        repeat(3) {
            input(phrase())
            call("learn",mapOf("cue" to "stop"))
            await { !bridge.sampling }
            assertEquals(true,replies.last())
        }
        assertNull(store.read())
        assertNotNull(WakeStore(app,"stop").read())
        arm()
        assertFalse(WakeService.controlsActive)
        assertFalse(WakeService.inlineActive)
        call("stop")
        call("delete",mapOf("cue" to "stop"))
        assertNull(WakeStore(app,"stop").read())
        assertNotNull(store.read())
    }

    @Test fun controlDuringPlaybackCanOnlyReturnItsNameAndDoesNotLaunchSpeech() {
        WakeStore(app,"short").save(wakeProfile(shortWord = true))
        arm(mapOf("controls" to true))
        call("beginCommands",channel="voice")
        input(phrase())
        var control: String? = null
        WakeService.monitorReading { control = it }
        await { control != null }
        assertEquals("short",control)
        assertNull(detected)
        assertNull(shadowOf(app).nextStartedActivity)
        call("stop")
        call("delete")
        assertNull(WakeStore(app,"short").read())
    }

    @Test fun revokedTicketDestroysBufferedCommand() {
        input(joined())
        arm(mapOf("inline" to true))
        await { detected != null }
        val ticket = detected!!
        assertNull(WakeService.takeCommand(ticket))
        assertTrue(WakeService.claim(ticket))
        assertNull(WakeService.takeCommand("wrong"))
        call("stop")
        assertNull(WakeService.takeCommand(ticket))
    }

    @Test fun unclaimedAudioExpiresWhenFlutterDoesNotRespond() {
        input(joined())
        arm(mapOf("inline" to true))
        await { detected != null }
        main.idleFor(Duration.ofSeconds(16))
        assertFalse(WakeService.running)
        assertFalse(WakeService.claim(detected!!))
        assertNull(WakeService.takeCommand(detected!!))
    }

    private fun inlineActivity(): VoiceActivity {
        val component = ComponentName(VoiceEngines.GOOGLE_TTS, "fake.Recognizer")
        val packages = shadowOf(app.packageManager)
        packages.addServiceIfNotPresent(component).exported = true
        packages.addIntentFilterForService(component, IntentFilter(RecognitionService.SERVICE_INTERFACE))
        input(joined())
        arm(mapOf("inline" to true))
        await { detected != null }
        call("beginCommands",mapOf("wakeId" to detected!!),"voice")
        val owner = replies.last() as String
        call("listen",mapOf("command" to owner),"voice")
        val request = shadowOf(app).nextStartedActivity
        assertTrue(request.extras!!.keySet().none { request.extras!!.get(it) is ByteArray })
        val activity = Robolectric.buildActivity(VoiceActivity::class.java,request).create().start().resume().get()
        assertNull(WakeService.takeCommand(detected!!))
        main.idle()
        return activity
    }

    private fun words(text: String) = Bundle().apply {
        putStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION, arrayListOf(text))
    }

    @Test fun inlineSuppliesPcmToRecognizerAndReturnsOnlyOneFinalResult() {
        val activity = inlineActivity()
        val engine = shadowOf(ShadowSpeechRecognizer.getLatestSpeechRecognizer())
        val intent = engine.lastRecognizerIntent
        assertEquals(16000,intent.getIntExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE,0))
        assertEquals(1,intent.getIntExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT,0))
        assertFalse(intent.getBooleanExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS,true))
        val read = intent.getParcelableExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, ParcelFileDescriptor::class.java)!!
        // Robolectric implements dup() by opening another file with its own
        // cursor. Use the actual intent descriptor to simulate the pipe reader.
        val stream = ParcelFileDescriptor.AutoCloseInputStream(read)
        await { stream.available() >= 47 * 640 }
        val data = stream.readBytes()
        assertTrue("bytes=${data.size}",data.size in (47*640)..(54*640))
        engine.triggerOnPartialResults(words("tạm"))
        assertFalse(activity.isFinishing)
        engine.triggerOnResults(words("Đếm ngược 1 phút"))
        main.idle()
        assertEquals("Đếm ngược 1 phút",replies.last())
        assertTrue(activity.isFinishing)
    }

    @Test fun aFinalResultFromAnIgnoredPipeCannotExecute() {
        val activity = inlineActivity()
        val engine = shadowOf(ShadowSpeechRecognizer.getLatestSpeechRecognizer())
        val pipe = engine.lastRecognizerIntent.getParcelableExtra(
            RecognizerIntent.EXTRA_AUDIO_SOURCE, ParcelFileDescriptor::class.java)!!
        val unread = ParcelFileDescriptor.AutoCloseInputStream(pipe)
        await { unread.available() >= 47 * 640 }
        val count = replies.size
        engine.triggerOnResults(words("Đếm ngược 1 phút"))
        main.idleFor(Duration.ofMillis(500))
        assertEquals(count, replies.size)
        assertFalse(activity.isFinishing)
        val next = shadowOf(ShadowSpeechRecognizer.getLatestSpeechRecognizer())
        assertNotSame(engine,next)
        assertFalse(next.lastRecognizerIntent.hasExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE))
        call("stop")
        assertTrue(activity.isFinishing)
    }

    @Test fun ignoredSourceGoesBackToV3OnceWithoutExecutingStaleWords() {
        val activity = inlineActivity()
        val engine = shadowOf(ShadowSpeechRecognizer.getLatestSpeechRecognizer())
        engine.triggerOnError(SpeechRecognizer.ERROR_NO_MATCH)
        main.idleFor(Duration.ofMillis(500))
        val next = shadowOf(ShadowSpeechRecognizer.getLatestSpeechRecognizer())
        assertNotSame(engine,next)
        assertFalse(next.lastRecognizerIntent.hasExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE))
        assertFalse(activity.isFinishing)
        next.triggerOnResults(words("Còn bao lâu"))
        main.idle()
        assertEquals("Còn bao lâu",replies.last())
        assertTrue(activity.isFinishing)
    }

    private fun recognizer(pkg: String) {
        val component = ComponentName(pkg, "fake.Recognizer")
        val packages = shadowOf(app.packageManager)
        packages.addServiceIfNotPresent(component).exported = true
        packages.addIntentFilterForService(component, IntentFilter(RecognitionService.SERVICE_INTERFACE))
    }

    private fun begin(): String {
        input(phrase())
        arm()
        await { detected != null }
        call("beginCommands", mapOf("wakeId" to detected!!), "voice")
        return replies.last() as String
    }

    /** A live V3 turn, with both Google recognizers installed. */
    private fun liveActivity(): VoiceActivity {
        recognizer(VoiceEngines.GOOGLE_TTS)
        recognizer(VoiceEngines.GOOGLE_APP)
        call("listen", mapOf("command" to begin()), "voice")
        val request = shadowOf(app).nextStartedActivity
        return Robolectric.buildActivity(VoiceActivity::class.java, request).create().start().resume().get()
            .also { main.idle() }
    }

    private fun engine() = shadowOf(ShadowSpeechRecognizer.getLatestSpeechRecognizer())

    private fun notificationText() = shadowOf(app.getSystemService(NotificationManager::class.java))
        .getNotification(shadowOf(service).lastForegroundNotificationId)
        .extras.getCharSequence(Notification.EXTRA_TEXT).toString()

    private fun complete(result: String) {
        completion!!.reply(codec.encodeSuccessEnvelope(result).apply { flip() })
        main.idle()
    }

    @Test fun wakeTurnSwitchesToTheSecondRecognizer() {
        val activity = liveActivity()
        val first = engine()
        first.triggerOnError(SpeechRecognizer.ERROR_RECOGNIZER_BUSY)
        main.idle()
        val second = engine()
        assertNotSame(first, second)
        assertFalse(activity.isFinishing)
        first.triggerOnResults(words("Câu muộn"))
        assertFalse(activity.isFinishing)
        second.triggerOnResults(words("Còn bao lâu"))
        main.idle()
        assertEquals("Còn bao lâu", replies.last())
        assertTrue(activity.isFinishing)
    }

    @Test fun switchingNeverExtendsASilentTurnOrReturnsToTheBrokenService() {
        val activity = liveActivity()
        main.idleFor(Duration.ofSeconds(5))
        engine().triggerOnError(SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE)
        main.idle()
        val second = engine()
        second.triggerOnError(SpeechRecognizer.ERROR_SPEECH_TIMEOUT)
        main.idleFor(Duration.ofMillis(500))
        val third = engine()
        assertNotSame(second, third)
        assertFalse(activity.isFinishing)
        third.triggerOnError(SpeechRecognizer.ERROR_NETWORK)
        main.idle()
        assertTrue("The first service must not be tried again", activity.isFinishing)
        assertTrue(notificationText().contains("mạng"))
    }

    @Test fun silenceStillClosesQuietlyAfterEightSecondsWithASecondService() {
        val activity = liveActivity()
        main.idleFor(Duration.ofSeconds(6))
        engine().triggerOnError(SpeechRecognizer.ERROR_RECOGNIZER_BUSY)
        main.idleFor(Duration.ofMillis(1500))
        assertFalse(activity.isFinishing)
        main.idleFor(Duration.ofMillis(700))
        assertTrue(activity.isFinishing)
        assertNull(replies.last())
        assertEquals("Đang nhận lệnh", notificationText())
    }

    @Test fun exhaustedRecognizersExplainWhyAndKeepWaitingForZ() {
        val activity = liveActivity()
        repeat(2) {
            engine().triggerOnError(SpeechRecognizer.ERROR_RECOGNIZER_BUSY)
            main.idle()
        }
        assertTrue(activity.isFinishing)
        assertNull(replies.last())
        assertTrue(notificationText().contains("đang bận"))
        VoiceBridge.interrupt()
        complete("cancel")
        assertTrue(notificationText().contains("đang bận"))
        quietRoom()
        main.idleFor(Duration.ofSeconds(3))
        assertTrue(WakeService.running)
        assertTrue(notificationText().startsWith("Đang nghe “Z ơi”"))
        assertTrue(notificationText().contains("đang bận"))
    }

    @Test fun longConversationKeepsWaitingButAnAbandonedOneExpires() {
        val command = begin()
        main.idleFor(Duration.ofSeconds(100))
        call("listen", mapOf("command" to command), "voice")
        main.idleFor(Duration.ofSeconds(90))
        assertTrue(WakeService.running)
        call("commandReady", mapOf("command" to command), "voice")
        assertEquals(true, replies.last())
        main.idleFor(Duration.ofSeconds(200))
        assertFalse(WakeService.running)
        assertTrue(VoiceBridge.idle)
    }

    @Test fun transcriptIsShownOnlyForTheCurrentCall() {
        begin()
        call("heard", mapOf("id" to "old", "text" to "Câu cũ"))
        call("heard", mapOf("id" to detected!!, "text" to " Còn  bao lâu "))
        VoiceBridge.interrupt()
        complete("ok")
        assertEquals("Z nghe: “Còn bao lâu”", notificationText())
        main.idleFor(Duration.ofSeconds(3))
        assertEquals("Đang nghe “Z ơi” · Z nghe: “Còn bao lâu”", notificationText())
        assertTrue(WakeService.running)
    }

    @Test fun losingAudioInAManualCommandGivesAReason() {
        recognizer(VoiceEngines.GOOGLE_TTS)
        call("beginCommands", channel = "voice")
        call("listen", mapOf("command" to replies.last() as String), "voice")
        val request = shadowOf(app).nextStartedActivity
        val activity = Robolectric.buildActivity(VoiceActivity::class.java, request).create().start().resume().get()
        main.idle()
        shadowOf(app.getSystemService(AudioManager::class.java)).lastAudioFocusRequest.listener
            .onAudioFocusChange(AudioManager.AUDIOFOCUS_LOSS_TRANSIENT)
        assertTrue(activity.isFinishing)
        assertTrue((replies.last() as FlutterException).message!!.contains("âm thanh"))
    }
}
