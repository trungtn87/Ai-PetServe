package com.trungtn87.petserve.voice

import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.*
import android.speech.*
import android.widget.*
import java.util.Locale

/** Foreground microphone owner even when the request originates in the overlay service. */
class VoiceActivity : Activity(), RecognitionListener {
    private val id get() = intent.getStringExtra("id").orEmpty()
    private val main = Handler(Looper.getMainLooper())
    private val timeout = Runnable { end(error = "Đã hết thời gian nghe. Bạn có thể thử lại.") }
    private var speech: SpeechRecognizer? = null
    private var awaitingGrant = false
    private var closing = false
    private var asked = false
    private lateinit var status: TextView
    private lateinit var done: Button
    private var lastPartial = ""
    private var stopped = false
    private val language get() = intent.getStringExtra("language") ?: "vi-VN"
    private val languageName get() = Locale.forLanguageTag(language).getDisplayLanguage(Locale.forLanguageTag("vi"))

    /** Bộ nhận giọng sẽ thử, theo thứ tự: dịch vụ Google, rồi bộ trên máy, rồi dịch vụ mặc định. */
    private sealed class Engine {
        class Service(val component: ComponentName) : Engine()
        object OnDevice : Engine()
        object System : Engine()
    }
    private val engines = ArrayDeque<Engine>()
    private var wrongLanguageSeen = false
    private var removeCallListener: (() -> Unit)? = null

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        if (!VoiceBridge.attach(id, this)) { end(); return }
        title = "Nói với Z"
        val box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            val pad = (16 * resources.displayMetrics.density).toInt()
            setPadding(pad, pad, pad, pad)
        }
        status = TextView(this).apply {
            text = "Chuẩn bị mic…"
            accessibilityLiveRegion = android.view.View.ACCESSIBILITY_LIVE_REGION_POLITE
            maxLines = 5
        }
        done = Button(this).apply {
            text = "Dừng để xem lại"
            isEnabled = false
            setOnClickListener {
                stopped = true
                isEnabled = false
                speech?.stopListening()
                main.removeCallbacks(timeout)
                main.postDelayed({
                    if (!closing) lastPartial.ifBlank { null }?.let { accept(it) } ?: end()
                }, 2500)
            }
        }
        box.addView(status); box.addView(done)
        box.addView(Button(this).apply { text = "Hủy"; setOnClickListener { end() } })
        setContentView(box)
        setFinishOnTouchOutside(true)
    }

    override fun onResume() {
        super.onResume()
        if (closing || speech != null || awaitingGrant) return
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            if (!asked) {
                asked = true; awaitingGrant = true
                main.postDelayed(timeout, 90000)
                requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 92)
            }
        } else listen()
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code != 92 || closing) return
        awaitingGrant = false
        main.removeCallbacks(timeout)
        if (results.firstOrNull() != PackageManager.PERMISSION_GRANTED) {
            end(error = "Chưa có quyền mic. Bạn vẫn có thể gõ trong chat.")
        } else if (hasWindowFocus()) listen()
    }

    override fun onWindowFocusChanged(focused: Boolean) {
        super.onWindowFocusChanged(focused)
        if (focused && !closing && !awaitingGrant && speech == null && asked &&
            checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) listen()
    }

    private fun listen() {
        if (speech != null || closing) return
        engines.clear()
        @Suppress("DEPRECATION")
        val services = try {
            packageManager.queryIntentServices(Intent(RecognitionService.SERVICE_INTERFACE), 0)
                .mapNotNull { it.serviceInfo }.map { it.packageName to it.name }
        } catch (e: Exception) { emptyList() }
        VoiceEngines.googleRecognizers(services).forEach { (pkg, cls) ->
            engines.addLast(Engine.Service(ComponentName(pkg, cls)))
        }
        if (Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(this)) engines.addLast(Engine.OnDevice)
        if (SpeechRecognizer.isRecognitionAvailable(this)) engines.addLast(Engine.System)
        if (!nextEngine()) end(error = "Android chưa cung cấp dịch vụ nhận giọng cho Z.")
    }

    /** Chuyển sang bộ nhận giọng kế tiếp; false khi không còn bộ nào để thử. */
    private fun nextEngine(): Boolean {
        if (closing || stopped) return false
        val engine = engines.removeFirstOrNull() ?: return false
        main.removeCallbacks(timeout)
        val previous = speech
        speech = null
        previous?.destroy()
        lastPartial = ""
        startEngine(engine)
        return true
    }

    private fun startEngine(choice: Engine) {
        if (closing || !VoiceBridge.attach(id, this)) { end(); return }
        try {
            val audio = getSystemService(AudioManager::class.java)
            if (Build.VERSION.SDK_INT >= 31 && removeCallListener == null) {
                val onMode = AudioManager.OnModeChangedListener { mode ->
                    if (mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_IN_COMMUNICATION ||
                        mode == AudioManager.MODE_RINGTONE) end()
                }
                audio.addOnModeChangedListener(mainExecutor, onMode)
                removeCallListener = { audio.removeOnModeChangedListener(onMode) }
            } else if (Build.VERSION.SDK_INT < 31 && removeCallListener == null) {
                val checkMode = object : Runnable {
                    override fun run() {
                        if (closing) return
                        if (!VoiceBridge.attach(id, this@VoiceActivity)) end()
                        else main.postDelayed(this, 250)
                    }
                }
                main.post(checkMode)
                removeCallListener = { main.removeCallbacks(checkMode) }
            }
            val engine = when (choice) {
                is Engine.Service -> SpeechRecognizer.createSpeechRecognizer(this, choice.component)
                Engine.OnDevice -> if (Build.VERSION.SDK_INT >= 31)
                    SpeechRecognizer.createOnDeviceSpeechRecognizer(this) else SpeechRecognizer.createSpeechRecognizer(this)
                Engine.System -> SpeechRecognizer.createSpeechRecognizer(this)
            }
            speech = engine
            engine.setRecognitionListener(object : RecognitionListener by this@VoiceActivity {
                override fun onError(error: Int) {
                    if (speech === engine && !closing) this@VoiceActivity.onError(error)
                }
                override fun onResults(results: Bundle?) {
                    if (speech === engine && !closing) this@VoiceActivity.onResults(results)
                }
                override fun onPartialResults(partialResults: Bundle?) {
                    if (speech === engine && !closing) this@VoiceActivity.onPartialResults(partialResults)
                }
            })
            engine.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, language)
                putExtra(RecognizerIntent.EXTRA_ONLY_RETURN_LANGUAGE_PREFERENCE, true)
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            })
            val source = when (choice) {
                is Engine.Service -> "Google"
                Engine.OnDevice -> "Trên máy"
                Engine.System -> "Dịch vụ Android"
            }
            val again = if (wrongLanguageSeen) "Bộ trước không ra $languageName, hãy nói lại. " else ""
            status.text = "${again}Đang nghe · $languageName · $source"
            done.isEnabled = true
            main.postDelayed(timeout, 40000)
        } catch (e: SecurityException) {
            end(error = "Android chưa cho phép Z dùng mic.")
        } catch (e: Exception) {
            if (!nextEngine()) end(error = "Android chưa mở được dịch vụ nhận giọng. Bạn có thể thử lại.")
        }
    }

    override fun onPartialResults(data: Bundle?) {
        if (closing) return
        data?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.let {
            lastPartial = it
            if (it.isNotBlank()) status.text = it
        }
    }
    override fun onResults(data: Bundle?) {
        val text = data?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
        if (text.isNullOrBlank()) onError(SpeechRecognizer.ERROR_NO_MATCH) else accept(text)
    }
    /** Không chèn bản chép sai hệ chữ (ví dụ chữ Trung khi đang nghe tiếng Việt); thử bộ khác nếu còn. */
    private fun accept(text: String) {
        if (!VoiceEngines.wrongScript(text, language)) { end(text); return }
        wrongLanguageSeen = true
        if (!nextEngine()) end(error = wrongLanguageMessage())
    }
    private fun wrongLanguageMessage() =
        "Bộ nhận giọng trên máy không trả về $languageName. Hãy cập nhật app Google và tải gói giọng $languageName, rồi thử lại."
    override fun onError(code: Int) {
        if (stopped && lastPartial.isNotBlank()) { accept(lastPartial); return }
        if (!stopped && lastPartial.isBlank() && code in switchCodes && nextEngine()) return
        if (wrongLanguageSeen) { end(error = wrongLanguageMessage()); return }
        end(error = when (code) {
            SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED, SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE ->
                "Dịch vụ nhận giọng chưa có $languageName. Hãy tải gói giọng $languageName cho Google."
            SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "Quyền mic đã tắt. Bạn vẫn có thể gõ."
            SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "Z chưa nghe rõ. Hãy thử lại hoặc gõ."
            else -> "Nhận giọng bị gián đoạn. Bạn có thể thử lại."
        })
    }
    private val switchCodes = setOf(
        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED, SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE,
        SpeechRecognizer.ERROR_SERVER_DISCONNECTED, SpeechRecognizer.ERROR_CLIENT, SpeechRecognizer.ERROR_SERVER,
    )
    private fun end(text: String? = null, error: String? = null) {
        if (closing) return
        VoiceBridge.finish(id, text, error)
        if (!closing) closeMic()
    }
    fun closeMic() {
        if (closing) return
        closing = true
        main.removeCallbacksAndMessages(null)
        removeCallListener?.invoke(); removeCallListener = null
        speech?.cancel(); speech?.destroy(); speech = null
        finishAndRemoveTask()
    }
    override fun onPause() {
        if (!awaitingGrant && speech != null) end()
        super.onPause()
    }
    override fun onDestroy() { end(); super.onDestroy() }
    override fun onReadyForSpeech(params: Bundle?) {}
    override fun onBeginningOfSpeech() {}
    override fun onRmsChanged(rms: Float) {}
    override fun onBufferReceived(buffer: ByteArray?) {}
    override fun onEndOfSpeech() {}
    override fun onEvent(event: Int, params: Bundle?) {}
}
