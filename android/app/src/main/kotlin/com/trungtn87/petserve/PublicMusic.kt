package com.trungtn87.petserve

import android.content.Context
import android.content.ContentUris
import android.content.ContentValues
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.MediaStore.Audio.Media
import android.webkit.MimeTypeMap
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

/** Publish verified transfers to shared Music without storage permissions. */
class PublicMusic(private val context: Context) {
    private val resolver get() = context.contentResolver
    private val prefs = context.getSharedPreferences("public-music", Context.MODE_PRIVATE)
    private val collection get() = Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
    companion object {
        private const val folder = "Music/PetServe/"
        private val worker = Executors.newSingleThreadExecutor()
    }

    fun method(call: MethodCall, reply: MethodChannel.Result) {
        worker.execute {
            try {
                val value: Any? = when (call.method) {
                    "publish", "download" -> if (Build.VERSION.SDK_INT >= 29) publish(call) else null
                    "tracks" -> if (Build.VERSION.SDK_INT >= 29) tracks() else emptyList<Map<String, String>>()
                    "exists" -> resolver.query(Uri.parse(call.arguments as String), arrayOf(Media._ID), null, null, null)?.use { it.moveToFirst() } == true
                    "hide" -> {
                        prefs.edit().putBoolean("hide:" + call.arguments, true).apply()
                        null
                    }
                    else -> error("Unknown method")
                }
                android.os.Handler(context.mainLooper).post { reply.success(value) }
            } catch (e: Exception) {
                android.os.Handler(context.mainLooper).post { reply.error("PUBLIC_MUSIC", e.localizedMessage, null) }
            }
        }
    }

    private fun tracks(): List<Map<String, String>> {
        val result = mutableListOf<Map<String, String>>()
        resolver.query(collection, arrayOf(Media._ID, Media.DISPLAY_NAME),
            "${Media.RELATIVE_PATH} = ? AND ${Media.IS_PENDING} = 0", arrayOf(folder), null)?.use { rows ->
            while (rows.moveToNext()) {
                val uri = ContentUris.withAppendedId(collection, rows.getLong(0)).toString()
                if (!prefs.getBoolean("hide:$uri", false))
                    result.add(mapOf("uri" to uri, "name" to rows.getString(1)))
            }
        }
        return result
    }

    private fun publish(call: MethodCall): String {
        val id = UUID.fromString(call.argument<String>("id")).toString()
        val download = call.method == "download"
        val destination = if (download) MediaStore.Downloads.EXTERNAL_CONTENT_URI else collection
        val path = if (download) "Download/PetServe/" else folder
        val name = requireNotNull(call.argument<String>("name"))
        require(File(name).name == name && name.isNotBlank())
        val source = File(context.filesDir, "desk-transfers/$id/part")
        val expected = requireNotNull(call.argument<Number>("size")).toLong()
        val mime = if (download) MimeTypeMap.getSingleton()
            .getMimeTypeFromExtension(File(name).extension.lowercase()) ?: "application/octet-stream"
        else when (val ext = name.substringAfterLast('.').lowercase()) {
            "webm" -> "audio/webm"
            "m4a" -> "audio/mp4"
            "wav" -> "audio/wav"
            else -> MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)?.takeIf { it.startsWith("audio/") } ?: "audio/mpeg"
        }
        var previous = prefs.getString(id, null)?.let(Uri::parse)
        if (previous != null) {
            val pending = resolver.query(previous, arrayOf(Media.IS_PENDING), null, null, null)?.use {
                if (it.moveToFirst()) it.getInt(0) else null
            }
            if (pending == 0) return previous.toString()
            if (pending == null) previous = null
        }
        require(source.isFile && source.length() == expected) { "Thiếu tệp đã nhận." }
        var display = name
        if (download && previous == null) {
            var n = 2
            val base = File(name).nameWithoutExtension
            while (resolver.query(destination, arrayOf(Media._ID),
                    "${Media.RELATIVE_PATH} = ? AND ${Media.DISPLAY_NAME} = ?",
                    arrayOf(path, display), null)?.use { it.moveToFirst() } == true) {
                display = "$base (${n++})${name.removePrefix(base)}"
            }
        }
        val uri = previous ?: checkNotNull(resolver.insert(destination, ContentValues().apply {
            put(Media.DISPLAY_NAME, display)
            put(Media.MIME_TYPE, mime)
            put(Media.RELATIVE_PATH, path)
            put(Media.IS_PENDING, 1)
        }))
        try {
            check(prefs.edit().putString(id, uri.toString()).commit())
            val written = checkNotNull(resolver.openOutputStream(uri, "wt")).use { out ->
                source.inputStream().use { it.copyTo(out) }
            }
            check(written == expected)
            check(resolver.update(uri, ContentValues().apply { put(Media.IS_PENDING, 0) }, null, null) == 1)
            return uri.toString()
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            prefs.edit().remove(id).apply()
            throw e
        }
    }
}
