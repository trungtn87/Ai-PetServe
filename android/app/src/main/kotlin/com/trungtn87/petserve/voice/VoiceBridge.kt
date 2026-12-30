package com.trungtn87.petserve.voice

import android.app.KeyguardManager
import android.content.*
import android.media.AudioManager
import android.os.*
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.annotation.Keep
import com.trungtn87.petserve.alarm.AlarmForegroundService
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.UUID

/** The main looper arbitrates both Flutter engines and the visible recording activity. */
@Keep
object VoiceBridge {
    private val main = Handler(Looper.getMainLooper())
    private class Session(val channel: MethodChannel, val result: MethodChannel.Result, val id: String) {
        private var timeout: Runnable? = null

        fun scheduleTimeout(delayMillis: Long, action: () -> Unit) {
            timeout = Runnable(action).also { main.postDelayed(it, delayMillis) }
        }

        fun cancelTimeout() {
            timeout?.let { main.removeCallbacks(it) }
            timeout = null
        }
    }
    private var session: Session? = null

    // One command conversation across both Flutter engines. A late callback
    // from a cancelled turn cannot reopen the mic or approve a different card.
    private var commands: Session? = null
    private var commandRead = false
    private var wakeId: String? = null
    internal val idle get() = commands == null && session == null && reading == null

    internal fun stopWake(id: String) { if (id == wakeId) interrupt() }

    /** An abandoned conversation loses its owner after [renew] expires. */
    internal fun owns(id: String) = commands != null && id == wakeId

    internal fun interruptForAlarm() {
        WakeBridge.current?.cancel("Đã dừng lấy mẫu do báo thức.")
        if (WakeService.running) WakeService.stop("Đã dừng mic do báo thức.")
        interrupt()
    }

    private fun valid(context: Context, channel: MethodChannel, token: String?): Boolean {
        val owner = commands ?: return false
        return owner.channel === channel && owner.id == token && wakeId?.let(WakeService::valid) != false &&
            context.getSystemService(PowerManager::class.java).isInteractive && available(context)
    }

    private fun releaseCommands() {
        commands?.cancelTimeout()
        commands = null
        wakeId = null
    }

    private fun renew(owner: Session) {
        owner.cancelTimeout()
        owner.scheduleTimeout(150000) { if (owner === commands) interrupt() }
    }
    var recorder: VoiceActivity? = null
        private set
    private var reader: TextToSpeech? = null
    private var reading: Session? = null
    private var app: Context? = null
    private var audio: AudioManager? = null
    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        if (change < 0) interrupt()
    }
    private val screenOff = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) { interrupt() }
    }

    @JvmStatic fun register(messenger: BinaryMessenger, context: Context): MethodChannel {
        val channel = MethodChannel(messenger, "petserve/voice")
        channel.setMethodCallHandler { call, result ->
            try {
                val token = call.argument<String>("command")
                if (token != null && (call.method == "listen" || call.method == "speak") &&
                    !valid(context, channel, token)) {
                    result.error("STALE", "Phiên nói đã kết thúc.", null)
                    return@setMethodCallHandler
                }
                if (call.method == "listen" || call.method == "beginCommands" || call.method == "speak") {
                    if (WakeBridge.current?.sampling == true) {
                        result.error("BUSY", "Z đang lấy mẫu giọng.", null)
                        return@setMethodCallHandler
                    }
                    WakeService.pauseAudio()
                }
                when (call.method) {
                    "beginCommands" -> {
                        val wake = call.argument<String>("wakeId")
                        if (session != null || commands != null || !available(context) ||
                            !context.getSystemService(PowerManager::class.java).isInteractive ||
                            (wake != null && !WakeService.claim(wake))) {
                            result.error("BUSY", "Hãy mở khóa và kết thúc cuộc gọi hoặc báo thức.", null)
                        } else {
                            stopReading()
                            val owner = Session(channel, result, UUID.randomUUID().toString())
                            commands = owner
                            wakeId = wake
                            renew(owner)
                            result.success(owner.id)
                        }
                    }
                    "commandReady" -> result.success(valid(context, channel, token))
                    "endCommands" -> {
                        if (commands?.channel === channel && commands?.id == token) interrupt()
                        result.success(null)
                    }
                    "listen" -> {
                        if (!available(context) || session != null) {
                            result.error("BUSY", "Mic chưa sẵn sàng. Bạn vẫn có thể gõ.", null)
                        } else {
                            if (token == null) releaseCommands() else commands?.let(::renew)
                            stopReading()
                            val request = Session(channel, result, UUID.randomUUID().toString())
                            session = request
                            val wake = wakeId
                            val intent = Intent(context, VoiceActivity::class.java)
                                .putExtra("wake", wake != null && call.argument<Boolean>("followUp") != true)
                                .putExtra("commandMode", token != null)
                                .putExtra("followUp", token != null && call.argument<Boolean>("followUp") == true)
                                .putExtra("id", request.id).putExtra("language", call.argument<String>("language") ?: "vi-VN")
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_MULTIPLE_TASK)
                            if (wake != null) WakeService.waiting(wake, intent)
                            if (session !== request) return@setMethodCallHandler
                            request.scheduleTimeout(if (wake == null) 4500 else 12000) {
                                if (session === request && recorder == null)
                                    finish(request.id, null, if (wake == null)
                                        "Android chưa mở được mic. Hãy dùng chat trong app." else null)
                            }
                            try { context.startActivity(intent) } catch (e: Exception) {
                                // Android may require a direct tap on the notification.
                                if (wake == null) finish(request.id, null, "Hãy mở chat trong app để dùng mic.")
                            }
                        }
                    }
                    "cancel" -> {
                        if (session?.channel === channel) interruptRecording()
                        result.success(null)
                    }
                    "speak" -> {
                        if (token == null && session == null) releaseCommands()
                        if (token != null) commands?.let(::renew)
                        speak(context, channel, result, call.argument<String>("text").orEmpty(),
                            call.argument<String>("language") ?: "vi-VN",
                            call.argument<Number>("rate")?.toFloat() ?: 1f, token != null)
                    }
                    "route" -> result.success(VoiceRoute.reason(context, "vi-VN"))
                    "forgetRoute" -> { VoiceRoute.forget(context, "vi-VN"); result.success(null) }
                    "stopSpeaking" -> { stopReading(); result.success(null) }
                    "stopReading" -> { if (reading?.channel === channel) stopReading(); result.success(null) }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("VOICE", "Chưa dùng được giọng nói trên máy này.", null)
            }
        }
        return channel
    }

    internal fun available(context: Context): Boolean {
        val mode = context.getSystemService(AudioManager::class.java).mode
        return !context.getSystemService(KeyguardManager::class.java).isKeyguardLocked &&
            mode != AudioManager.MODE_IN_CALL && mode != AudioManager.MODE_IN_COMMUNICATION && mode != AudioManager.MODE_RINGTONE &&
            AlarmForegroundService.snapshot(context) == null
    }

    fun attach(id: String, activity: VoiceActivity): Boolean {
        if (session?.id != id || !available(activity) || recorder != null && recorder !== activity) return false
        val wake = wakeId
        if (wake != null && !WakeService.valid(wake)) return false
        if (wake != null && recorder == null) WakeService.waiting(wake, null)
        if (session?.id != id) return false
        session?.cancelTimeout()
        recorder = activity
        return true
    }

    internal fun takeCommand(id: String, activity: VoiceActivity): ByteArray? {
        if (session?.id != id || recorder !== activity) return null
        return wakeId?.let(WakeService::takeCommand)
    }

    fun finish(id: String, text: String?, error: String? = null) {
        val request = session ?: return
        if (request.id != id) return
        session = null
        request.cancelTimeout()
        val activity = recorder
        recorder = null
        activity?.closeMic()
        val wake = wakeId
        if (error != null && wake != null) {
            // There is no panel to show this on. Keep waiting for the next call.
            WakeService.failed(wake, error)
            request.result.success(null)
        } else if (error == null) request.result.success(text)
        else request.result.error("VOICE", error, null)
    }

    private fun interruptRecording() { session?.let { finish(it.id, null) } }
    fun interrupt() { releaseCommands(); interruptRecording(); stopReading() }

    private fun speak(context: Context, channel: MethodChannel, result: MethodChannel.Result, text: String, language: String, rate: Float, command: Boolean) {
        if (text.isBlank() || session != null || !available(context)) {
            result.error("BUSY", "Chưa thể đọc thành tiếng lúc này.", null); return
        }
        stopReading()
        val active = Session(channel, result, UUID.randomUUID().toString())
        reading = active
        commandRead = command
        try {
            val application = context.applicationContext
            val filter = IntentFilter(Intent.ACTION_SCREEN_OFF)
            if (Build.VERSION.SDK_INT >= 33) {
                application.registerReceiver(screenOff, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                application.registerReceiver(screenOff, filter)
            }
            app = application
            val manager = context.getSystemService(AudioManager::class.java)
            audio = manager
            @Suppress("DEPRECATION")
            val granted = manager.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            if (granted != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) { stopReading("Không có quyền phát âm thanh lúc này."); return }
            @Suppress("DEPRECATION")
            val engines = try {
                application.packageManager.queryIntentServices(Intent(TextToSpeech.Engine.INTENT_ACTION_TTS_SERVICE), 0)
                    .mapNotNull { it.serviceInfo?.packageName }
            } catch (e: Exception) { emptyList() }
            // Bộ đọc mặc định của một số hãng chỉ có giọng Trung; dùng Google khi máy có.
            val preferred = VoiceEngines.ttsEngine(engines)
            val onReady = TextToSpeech.OnInitListener { status ->
                main.post {
                    try {
                        if (reading === active) startReading(active, status, text, language, rate)
                    } catch (_: Exception) {
                        stopReading("Chưa đọc được câu trả lời.")
                    }
                }
            }
            reader = if (preferred != null) TextToSpeech(application, onReady, preferred) else TextToSpeech(application, onReady)
            active.scheduleTimeout(120000) { if (reading === active) stopReading() }
        } catch (e: Exception) { stopReading("Không khởi động được bộ đọc trên máy.") }
    }

    private fun TextToSpeech.selectOfflineVoice(locale: Locale): Boolean {
        val installed = voices.orEmpty().filter {
            it.locale.language == locale.language && !it.isNetworkConnectionRequired &&
                TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty()
        }
        val voice = installed.firstOrNull { it.locale == locale } ?: installed.firstOrNull() ?: return false
        return setVoice(voice) == TextToSpeech.SUCCESS
    }

    private fun startReading(active: Session, status: Int, text: String, language: String, rate: Float) {
        val engine = reader
        val locale = Locale.forLanguageTag(language)
        if (status != TextToSpeech.SUCCESS || engine == null || !engine.selectOfflineVoice(locale)) {
            stopReading(if (locale.language == "vi")
                "Máy chưa có giọng đọc tiếng Việt ngoại tuyến. Hãy cài Google Speech Services và tải giọng Tiếng Việt."
                else "Máy chưa có giọng đọc ngoại tuyến cho ngôn ngữ này.")
            return
        }
        engine.setSpeechRate(rate.coerceIn(0.6f, 1.5f))
        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String) {
                main.post {
                    if (reading !== active || !commandRead || id != active.id) return@post
                    WakeService.monitorReading { cue ->
                        if (reading === active) {
                            stopReading(control = cue)
                            if (cue == "stop") WakeService.stop()
                        }
                    }
                }
            }
            override fun onDone(id: String) { main.post { if (reading === active) stopReading(completed = true) } }
            @Deprecated("Android callback") override fun onError(id: String) {
                main.post { if (reading === active) stopReading("Chưa đọc được câu trả lời.") }
            }
        })
        if (text.length > TextToSpeech.getMaxSpeechInputLength() ||
            engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, active.id) == TextToSpeech.ERROR)
            stopReading("Không đọc được đoạn này. Hãy yêu cầu Z rút ngắn câu trả lời.")
    }

    private fun stopReading(error: String? = null, completed: Boolean = false, control: String? = null) {
        val active = reading ?: return
        reading = null
        if (commandRead) WakeService.pauseAudio()
        active.cancelTimeout()
        runCatching { reader?.stop() }
        runCatching { reader?.shutdown() }
        reader = null
        runCatching { app?.unregisterReceiver(screenOff) }
        app = null
        @Suppress("DEPRECATION")
        runCatching { audio?.abandonAudioFocus(focusListener) }
        audio = null
        val answer = if (commandRead) control ?: completed else null
        commandRead = false
        if (error == null) active.result.success(answer) else active.result.error("VOICE", error, null)
    }

    @JvmStatic fun unregister(channel: MethodChannel) {
        if (commands?.channel === channel) releaseCommands()
        if (session?.channel === channel) interruptRecording()
        if (reading?.channel === channel) stopReading()
        channel.setMethodCallHandler(null)
    }
}
