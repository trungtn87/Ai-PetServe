package com.trungtn87.petserve.voice

import android.content.Context

/**
 * Remembers that Google's listening screen works on this phone while its
 * background service does not, so one tap no longer opens two windows.
 * Keeps an error label only, never spoken words.
 */
internal object VoiceRoute {
    private fun prefs(context: Context) = context.getSharedPreferences("voice_route", Context.MODE_PRIVATE)

    /** Why the listener inside Z is skipped, or null when it is still used. */
    fun reason(context: Context, language: String): String? = prefs(context).getString(language, null)

    /** A failure which may be a lost connection counts only when it happens twice in a row. */
    fun remember(context: Context, language: String, reason: String, certain: Boolean) {
        val saved = prefs(context)
        val key = if (certain || saved.contains("$language?")) language else "$language?"
        saved.edit().putString(key, reason).apply()
    }

    fun forget(context: Context, language: String) {
        prefs(context).edit().remove(language).remove("$language?").apply()
    }
}
