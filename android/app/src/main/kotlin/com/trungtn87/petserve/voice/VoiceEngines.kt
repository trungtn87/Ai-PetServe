package com.trungtn87.petserve.voice

import java.util.Locale

/**
 * Chọn bộ nhận giọng và bộ đọc. Một số máy (ví dụ MIUI) đặt bộ nhận giọng mặc định
 * của hãng, bộ này bỏ qua ngôn ngữ yêu cầu và trả chữ Trung. Z ưu tiên dịch vụ của Google
 * khi máy có, và không chèn chữ khác hệ chữ của ngôn ngữ đã chọn.
 */
object VoiceEngines {
    const val GOOGLE_TTS = "com.google.android.tts"
    const val GOOGLE_APP = "com.google.android.googlequicksearchbox"
    private val recognizerOrder = listOf(
        GOOGLE_APP,
        GOOGLE_TTS,
        "com.google.android.as",
    )
    private val cjkLanguages = setOf("zh", "ja", "ko", "yue", "cmn")
    private val cjkScripts = setOf(
        Character.UnicodeScript.HAN, Character.UnicodeScript.HIRAGANA,
        Character.UnicodeScript.KATAKANA, Character.UnicodeScript.HANGUL,
        Character.UnicodeScript.BOPOMOFO,
    )

    /** Thứ tự ưu tiên của một gói có RecognitionService; null nghĩa là không phải dịch vụ Google. */
    fun recognizerRank(packageName: String): Int? {
        val known = recognizerOrder.indexOf(packageName)
        return when {
            known >= 0 -> known
            packageName.startsWith("com.google.android.") -> recognizerOrder.size
            else -> null
        }
    }

    /** Các dịch vụ Google theo thứ tự nên thử, giữ nguyên cặp (gói, lớp). */
    fun googleRecognizers(services: List<Pair<String, String>>): List<Pair<String, String>> =
        services.mapNotNull { service -> recognizerRank(service.first)?.let { it to service } }
            .sortedBy { it.first }.map { it.second }.distinct()

    /**
     * Có nên chuyển sang bộ nhận giọng kế tiếp khi gặp lỗi này không. Chỉ giữ lại khi người dùng
     * chưa nói gì (7: không khớp, 6: hết giờ chờ nói), vì bộ khác cũng sẽ như vậy.
     */
    fun shouldSwitch(code: Int): Boolean = code != 6 && code != 7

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
