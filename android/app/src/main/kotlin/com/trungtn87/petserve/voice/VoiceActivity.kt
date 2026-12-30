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
    private val commandMode get() = intent.getBooleanExtra("commandMode", false)
    private val wake get() = intent.getBooleanExtra("wake", false)
    private val followUp get() = wake || intent.getBooleanExtra("followUp", false)
    // Separate from the engine timeout so retries cannot reset the silence limit.
    private val silence = Runnable { end() }
    private var armed = false
    private var source: VoiceCommandInput? = null
    private val sourceTimeout = Runnable { fallbackToLive() }

    private var began = false
    private val timeout = Runnable {
        when {
            awaitingGrant -> end(error = "Chưa có quyền mic. Bạn vẫn có thể gõ trong chat.")
            awaitingUi -> end(error = failMessage("Google hết thời gian nghe."))
            followUp -> end()
            else -> retry("hết thời gian nghe", certain = false)
        }
    }
    private var speech: SpeechRecognizer? = null
    private var hasFocus = false
    // The recognizer itself may take focus on some phones. Say why listening
    // stopped, so this can be told apart from silence or a cancelled turn.
    private val focus = AudioManager.OnAudioFocusChangeListener {
        if (it < 0 && !closing) end(error = "Z dừng nghe vì phần khác trên máy đang giữ âm thanh.")
    }
    @Suppress("DEPRECATION")
    private fun releaseFocus() {
        if (hasFocus) getSystemService(AudioManager::class.java).abandonAudioFocus(focus)
        hasFocus = false
    }
    private var awaitingGrant = false
    private var closing = false
    private var asked = false
    private lateinit var status: TextView
    private lateinit var done: Button
    private var lastPartial = ""
    private var stopped = false
    private val language get() = intent.getStringExtra("language") ?: "vi-VN"
    private val languageName get() = Locale.forLanguageTag(language).getDisplayLanguage(Locale.forLanguageTag("vi"))

    private sealed class Engine {
        class Service(val component: ComponentName) : Engine()
        class GoogleUi(val pkg: String) : Engine()
    }
    private val engines = ArrayDeque<Engine>()
    // Reopening the mic after silence rebuilds the list. Never go back to a
    // service which already failed in this turn.
    private val broken = mutableSetOf<ComponentName>()
    private var service: ComponentName? = null
    // Each service gets one more start, before the user has to repeat anything.
    private var reopened = false
    private var reopening = false
    /** Why the listener inside Z failed in this turn, and whether that is surely not the network. */
    private var failure: Pair<String, Boolean>? = null
    private var wrongLanguageSeen = false
    private var awaitingUi = false
    private var current = ""
    /** Các bộ đã thử và kết quả, để báo lỗi rõ hơn. */
    private val trail = mutableListOf<String>()
    private var removeCallListener: (() -> Unit)? = null

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        if (!VoiceBridge.attach(id, this)) { closeMic(); return }
        if (wake && Build.VERSION.SDK_INT >= 33) {
            VoiceBridge.takeCommand(id, this)?.let { audio ->
                source = try { VoiceCommandInput(audio) } catch (_: Exception) {
                    audio.fill(0)
                    null
                }
            }
        }
        title = when {
            source != null -> "Z đã nghe · Đang nhận lệnh"
            wake -> "Z đã nghe · Nói lệnh sau khi rung"
            followUp -> "Z đang nghe tiếp · 8 giây"
            commandMode -> "Ra lệnh cho Z"
            else -> "Nói với Z"
        }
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
            text = if (commandMode) "Nói xong" else "Dừng để xem lại"
            isEnabled = false
            setOnClickListener {
                stopped = true
                isEnabled = false
                speech?.stopListening()
                main.removeCallbacks(timeout)
                main.postDelayed({
                    if (!closing) { if (commandMode || lastPartial.isBlank()) end() else accept(lastPartial) }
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
        if (closing || speech != null || awaitingGrant || awaitingUi || reopening) return
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            if (followUp) { end(); return }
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
        if (focused && !closing && !awaitingGrant && !awaitingUi && !reopening && speech == null && asked &&
            checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) listen()
    }

    private fun listen() {
        if (speech != null || closing || awaitingUi || reopening) return
        engines.clear()
        trail.clear()
        @Suppress("DEPRECATION")
        val services = try {
            packageManager.queryIntentServices(Intent(RecognitionService.SERVICE_INTERFACE), 0)
                .mapNotNull { it.serviceInfo }.map { it.packageName to it.name }
        } catch (e: Exception) { emptyList() }
        VoiceEngines.googleRecognizers(services).map { (pkg, cls) -> ComponentName(pkg, cls) }
            .filter { it !in broken }.forEach { engines.addLast(Engine.Service(it)) }
        val screens = mutableListOf<Engine>()
        for (pkg in VoiceEngines.googlePackages) {
            @Suppress("DEPRECATION")
            val available = try {
                packageManager.queryIntentActivities(recognizeIntent().setPackage(pkg), 0)
                    .any { it.activityInfo?.packageName == pkg }
            } catch (e: Exception) { false }
            // A second full-screen Google activity has no silence callbacks.
            if (available && !followUp) screens += Engine.GoogleUi(pkg)
        }
        // Go straight to the screen which worked last time on this phone.
        if (VoiceRoute.reason(this, language) != null) engines.addAll(0, screens) else engines.addAll(screens)
        if (!nextEngine()) end(error = failMessage("Thiếu bộ nhận giọng Google."))
    }

    private fun closeSource() {
        main.removeCallbacks(sourceTimeout)
        source?.close()
        source = null
    }

    // Fall back once. A late callback from the discarded recognizer cannot
    // execute the command or race the new live turn.
    private fun fallbackToLive() {
        if (closing || source == null) return
        closeSource()
        if (stopped || !VoiceBridge.attach(id, this)) { end(); return }
        val previous = speech
        speech = null
        runCatching { previous?.cancel() }
        runCatching { previous?.destroy() }
        main.removeCallbacks(timeout)
        main.removeCallbacks(silence)
        armed = false
        began = false
        lastPartial = ""
        title = "Chưa nhận được câu liền · Nói lại sau khi rung"
        status.text = "Đang chuyển sang nghe trực tiếp…"
        main.postDelayed({ if (!closing) listen() }, 350)
    }

    /** Start the same service once more, after Android has released the failed connection. */
    private fun reopen(component: ComponentName) {
        reopened = true
        reopening = true
        val previous = speech
        speech = null
        previous?.destroy()
        main.removeCallbacks(timeout)
        done.isEnabled = false
        status.text = "Đang nối lại bộ nhận giọng · $languageName"
        main.postDelayed({
            reopening = false
            if (!closing && !stopped && speech == null) startEngine(Engine.Service(component))
        }, 300)
    }

    /** Learn from a turn which produced words, so the next one opens a single window. */
    private fun learnRoute() {
        if (service != null) VoiceRoute.forget(this, language)
        else failure?.let { (reason, certain) -> VoiceRoute.remember(this, language, reason, certain) }
    }

    private fun retry(reason: String, certain: Boolean = true) {
        if (source != null) { fallbackToLive(); return }
        if (followUp) service?.let(broken::add)
        trail += "$current: $reason"
        if (service != null) failure = trail.joinToString("; ") to certain
        if (!nextEngine()) end(error = failMessage())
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
        reopened = false
        startEngine(engine)
        return true
    }

    private fun recognizeIntent() = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
        putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
        putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
        putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, language)
        putExtra(RecognizerIntent.EXTRA_ONLY_RETURN_LANGUAGE_PREFERENCE, true)
        putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
    }

    /** Mở màn nghe của chính app Google; dùng khi dịch vụ nền của Google không chạy. */
    private fun launchGoogleUi(pkg: String) {
        releaseFocus()
        service = null
        current = "${googleName(pkg)} (màn nghe)"
        status.text = "Đang mở Google để nghe · $languageName"
        done.isEnabled = false
        try {
            awaitingUi = true
            @Suppress("DEPRECATION")
            startActivityForResult(recognizeIntent().setPackage(pkg), GOOGLE_UI)
            main.postDelayed(timeout, 60_000)
        } catch (e: Exception) {
            awaitingUi = false
            retry("không mở được")
        }
    }

    @Deprecated("Activity result API")
    override fun onActivityResult(code: Int, result: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(code, result, data)
        if (code != GOOGLE_UI || !awaitingUi || closing) return
        main.removeCallbacks(timeout)
        awaitingUi = false
        val text = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
        when {
            result == RESULT_OK && !text.isNullOrBlank() -> accept(text)
            result == RESULT_CANCELED -> end()
            result == RecognizerIntent.RESULT_NO_MATCH || result == RESULT_OK ->
                onError(SpeechRecognizer.ERROR_NO_MATCH)
            else -> retry("lỗi màn nghe $result")
        }
    }

    private fun googleName(pkg: String) =
        if (pkg == VoiceEngines.GOOGLE_TTS) "Google Speech Services" else "Google"

    private fun startEngine(choice: Engine) {
        if (closing || !VoiceBridge.attach(id, this)) { end(); return }
        val component = when (choice) {
            is Engine.GoogleUi -> return launchGoogleUi(choice.pkg)
            is Engine.Service -> choice.component
        }
        current = googleName(component.packageName)
        service = component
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
            if (commandMode && !hasFocus) {
                @Suppress("DEPRECATION")
                val granted = audio.requestAudioFocus(focus, AudioManager.STREAM_MUSIC,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                if (granted != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
                    end(error = "Chưa thể dùng mic lúc này.")
                    return
                }
                hasFocus = true
            }
            val engine = SpeechRecognizer.createSpeechRecognizer(this, component)
            speech = engine
            engine.setRecognitionListener(object : RecognitionListener by this@VoiceActivity {
                override fun onBeginningOfSpeech() {
                    if (speech === engine && !closing) {
                        began = true
                        main.removeCallbacks(silence)
                    }
                }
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
            if (followUp && !armed) {
                armed = true
                if (wake) runCatching {
                    @Suppress("DEPRECATION")
                    getSystemService(Vibrator::class.java)?.vibrate(
                        VibrationEffect.createOneShot(70, VibrationEffect.DEFAULT_AMPLITUDE))
                }
                if (source != null) main.postDelayed(sourceTimeout, 10000)
                else main.postDelayed(silence, 8000)
            }
            engine.startListening(recognizeIntent().apply {
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, source == null)
                source?.attach(this)
            })
            val again = if (wrongLanguageSeen) "Bộ trước không ra $languageName, hãy nói lại. " else ""
            status.text = if (source == null) "${again}Đang nghe · $languageName · $current"
                else "Đang nhận phần lệnh sau tiếng gọi · $current"
            done.isEnabled = source == null
            main.postDelayed(timeout, 40000)
        } catch (e: SecurityException) {
            if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED)
                end(error = "Chưa có quyền mic. Bạn vẫn có thể gõ trong chat.")
            else retry("không được phép mở")
        } catch (e: Exception) {
            retry("không mở được")
        }
    }

    override fun onPartialResults(data: Bundle?) {
        if (closing || source != null) return
        data?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.let {
            if (VoiceEngines.wrongScript(it, language)) {
                lastPartial = ""
                status.text = "Đang nghe · $languageName · $current"
                return
            }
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
        if (source?.consumed() == false) { fallbackToLive(); return }
        if (!VoiceEngines.wrongScript(text, language)) { learnRoute(); end(text); return }
        wrongLanguageSeen = true
        retry("ra chữ khác $languageName")
    }

    private fun failMessage(reason: String = "Google chưa nhận được $languageName."): String {
        val pack = if (language == "vi-VN") "Tiếng Việt" else languageName
        val help = "$reason Hãy cài hoặc cập nhật Google Speech Services và tải gói $pack."
        return if (trail.isEmpty()) help else "$help Đã thử: ${trail.joinToString("; ")}."
    }
    override fun onError(code: Int) {
        if (source != null) { fallbackToLive(); return }
        if (stopped && !commandMode && lastPartial.isNotBlank()) { accept(lastPartial); return }
        if (followUp && !stopped && !began && lastPartial.isBlank() &&
            (code == SpeechRecognizer.ERROR_SPEECH_TIMEOUT || code == SpeechRecognizer.ERROR_NO_MATCH)) {
            // Some services return early on silence. Stay inside the original
            // eight-second window and never reopen after user cancellation.
            val old = speech
            speech = null
            old?.destroy()
            main.removeCallbacks(timeout)
            main.postDelayed({ if (!closing && !stopped) listen() }, 350)
            return
        }
        if (followUp && !stopped && VoiceEngines.shouldSwitch(code)) {
            // A silent turn keeps its original eight seconds. Words cut off by
            // a failing service need one more signal and window to be repeated.
            if (began) {
                began = false
                armed = false
            }
            retry(VoiceEngines.errorLabel(code))
            return
        }
        if (followUp || commandMode && stopped) { end(); return }
        when {
            code == SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS ->
                end(error = "Quyền mic đã tắt. Bạn vẫn có thể gõ.")
            VoiceEngines.mayReopen(code) && !reopened && !began && lastPartial.isBlank() && service != null ->
                reopen(service!!)
            VoiceEngines.shouldSwitch(code) -> retry(VoiceEngines.errorLabel(code),
                certain = code != SpeechRecognizer.ERROR_NETWORK && code != SpeechRecognizer.ERROR_NETWORK_TIMEOUT &&
                    code != SpeechRecognizer.ERROR_SERVER)
            else -> end(error = "Google chưa nghe rõ. Hãy thử lại hoặc gõ.")
        }
    }
    private companion object { const val GOOGLE_UI = 93 }
    private fun end(text: String? = null, error: String? = null) {
        if (closing) return
        VoiceBridge.finish(id, text, error)
        if (!closing) closeMic()
    }
    fun closeMic() {
        if (closing) return
        closing = true
        closeSource()
        main.removeCallbacksAndMessages(null)
        releaseFocus()
        if (awaitingUi) {
            awaitingUi = false
            finishActivity(GOOGLE_UI)
        }
        removeCallListener?.invoke(); removeCallListener = null
        speech?.cancel(); speech?.destroy(); speech = null
        finishAndRemoveTask()
    }
    override fun onPause() {
        if (!awaitingGrant && !awaitingUi && (speech != null || reopening || commandMode)) end()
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
