package com.trungtn87.petserve.voice

import android.speech.SpeechRecognizer
import java.util.Locale

/**
 * Chọn bộ nhận giọng và bộ đọc. Một số máy (ví dụ MIUI) đặt bộ nhận giọng mặc định
 * của hãng, bộ này bỏ qua ngôn ngữ yêu cầu và trả chữ Trung. Mic chỉ dùng hai gói Google.
 */
object VoiceEngines {
    const val GOOGLE_TTS = "com.google.android.tts"
    const val GOOGLE_APP = "com.google.android.googlequicksearchbox"
    val googlePackages = listOf(GOOGLE_TTS, GOOGLE_APP)
    private val cjkLanguages = setOf("zh", "ja", "ko", "yue", "cmn")
    private val cjkScripts = setOf(
        Character.UnicodeScript.HAN, Character.UnicodeScript.HIRAGANA,
        Character.UnicodeScript.KATAKANA, Character.UnicodeScript.HANGUL,
        Character.UnicodeScript.BOPOMOFO,
    )

    /** Các dịch vụ Google theo thứ tự nên thử, giữ nguyên cặp (gói, lớp). */
    fun googleRecognizers(services: List<Pair<String, String>>): List<Pair<String, String>> =
        googlePackages.flatMap { pkg -> services.filter { it.first == pkg } }.distinct()

    /** Không yêu cầu nói lại ở bộ tiếp theo khi chưa nghe rõ hoặc thiếu quyền mic. */
    fun shouldSwitch(code: Int): Boolean = when (code) {
        SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT,
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> false
        else -> true
    }

    /** The service lost its connection or the mic for a moment. Opening it once more may be enough. */
    fun mayReopen(code: Int): Boolean = code in setOf(SpeechRecognizer.ERROR_AUDIO, SpeechRecognizer.ERROR_CLIENT,
        SpeechRecognizer.ERROR_RECOGNIZER_BUSY, SpeechRecognizer.ERROR_TOO_MANY_REQUESTS,
        SpeechRecognizer.ERROR_SERVER_DISCONNECTED)

    /** Tên ngắn của mã lỗi SpeechRecognizer, để báo lỗi dễ hiểu. */
    fun errorLabel(code: Int): String = "lỗi $code" + when (code) {
        1, 2 -> " (mạng)"
        3 -> " (thu âm)"
        4 -> " (máy chủ)"
        5 -> " (app nhận giọng)"
        8 -> " (đang bận)"
        9 -> " (thiếu quyền mic)"
        10 -> " (quá nhiều yêu cầu)"
        11 -> " (mất kết nối dịch vụ)"
        12, 13 -> " (chưa có ngôn ngữ)"
        else -> ""
    }

    /** Bộ đọc nên dùng: Google nếu máy có, không thì để Android chọn mặc định. */
    fun ttsEngine(packages: Collection<String>): String? = GOOGLE_TTS.takeIf { it in packages }

    /** True khi bản chép có chữ Hán, Kana hoặc Hangul trong khi ngôn ngữ đã chọn không dùng các chữ đó. */
    fun wrongScript(text: String, languageTag: String): Boolean {
        if (Locale.forLanguageTag(languageTag).language in cjkLanguages) return false
        var index = 0
        while (index < text.length) {
            val point = text.codePointAt(index)
            if (Character.UnicodeScript.of(point) in cjkScripts) return true
            index += Character.charCount(point)
        }
        return false
    }
}
