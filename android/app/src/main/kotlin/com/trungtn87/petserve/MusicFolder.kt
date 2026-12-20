package com.trungtn87.petserve

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract as Docs
import android.provider.DocumentsContract.Document as Doc
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MusicFolder(private val activity: Activity) {
    private companion object {
        val scans = Executors.newSingleThreadExecutor()
    }

    private val resolver get() = activity.contentResolver
    private val prefs = activity.getSharedPreferences("music-folder", Activity.MODE_PRIVATE)
    private var pending: MethodChannel.Result? = null
    private val audioExtensions = setOf("mp3", "m4a", "aac", "flac", "ogg", "oga", "opus", "wav", "weba", "webm", "amr", "aiff", "mid", "midi")
    private val request = 7462

    fun method(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pick" -> {
                if (pending != null) { result.error("busy", "Đang chọn thư mục.", null); return }
                pending = result
                try {
                    activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION), request)
                } catch (e: Exception) {
                    pending = null
                    result.error("picker", e.message, null)
                }
            }
            "list" -> scans.execute {
                try {
                    val rows = listTracks()
                    activity.runOnUiThread { result.success(rows) }
                } catch (e: Exception) {
                    activity.runOnUiThread { result.error("folder", e.message, null) }
                }
            }
            "library" -> { select(null); result.success(null) }
            "hide" -> {
                val tree = prefs.getString("tree", null)
                val id = call.arguments as? String
                if (id.isNullOrBlank()) {
                    result.error("argument", "Thiếu mã bài nhạc.", null)
                    return
                }
                if (tree == null) { result.error("folder", "Chưa chọn thư mục.", null); return }
                val hidden = prefs.getStringSet("hidden:$tree", emptySet()).orEmpty() + id
                prefs.edit().putStringSet("hidden:$tree", hidden).apply()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun select(tree: Uri?) {
        val old = prefs.getString("tree", null)
        prefs.edit().putString("tree", tree?.toString()).apply()
        if (old != null && old != tree?.toString()) {
            try { resolver.releasePersistableUriPermission(Uri.parse(old), Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            catch (_: SecurityException) {}
        }
    }

    fun result(code: Int, status: Int, data: Intent?) {
        if (code != request) return
        val reply = pending ?: return
        pending = null
        val uri = data?.data
        if (status != Activity.RESULT_OK || uri == null) { reply.success(false); return }
        try {
            resolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            select(uri)
            reply.success(true)
        } catch (e: Exception) { reply.error("permission", e.message, null) }
    }

    private fun listTracks(): Map<String, Any>? {
        val key = prefs.getString("tree", null) ?: return null
        val tree = Uri.parse(key)
        val root = Docs.getTreeDocumentId(tree)
        val folder = Docs.buildDocumentUriUsingTree(tree, root)
        val name = resolver.query(folder, arrayOf(Doc.COLUMN_DISPLAY_NAME), null, null, null)?.use {
            check(it.moveToFirst())
            it.getString(0)
        } ?: error("Thư mục không khả dụng.")
        val hidden = prefs.getStringSet("hidden:$key", emptySet()).orEmpty()
        val tracks = mutableListOf<Map<String, String>>()
        val children = Docs.buildChildDocumentsUriUsingTree(tree, root)
        val columns = arrayOf(Doc.COLUMN_DOCUMENT_ID, Doc.COLUMN_DISPLAY_NAME, Doc.COLUMN_MIME_TYPE)
        val cursor = resolver.query(children, columns, null, null, null) ?: error("Thư mục không khả dụng.")
        cursor.use {
            while (it.moveToNext()) {
                val title = it.getString(1) ?: continue
                val mime = it.getString(2).orEmpty()
                if (mime == Doc.MIME_TYPE_DIR || !(mime.startsWith("audio/") || title.substringAfterLast('.').lowercase() in audioExtensions)) continue
                val uri = Docs.buildDocumentUriUsingTree(tree, it.getString(0)).toString()
                if (uri !in hidden) tracks.add(mapOf("uri" to uri, "name" to title))
            }
        }
        return mapOf("name" to name, "tracks" to tracks.sortedBy { it["name"]?.lowercase() })
    }
}
