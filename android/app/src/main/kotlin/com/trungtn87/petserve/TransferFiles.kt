package com.trungtn87.petserve

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.widget.Toast
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

/** SAF grants apply only to the selected documents. Stage by streaming on a worker thread. */
class TransferFiles(private val activity: Activity) {
    private val staging get() = File(activity.filesDir, "transfer-outbox")
    private var export: Pair<() -> java.io.InputStream, MethodChannel.Result>? = null
    companion object {
        private val worker = Executors.newSingleThreadExecutor()
        private const val PICK = 6141
        private const val SAVE = 6142
        internal fun deskLink(text: String): String? {
            val link = Regex("https://[^\\s]+").find(text)?.value ?: return null
            return link.takeIf { Uri.parse(it).host in setOf(
                "youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com", "youtu.be"
            ) }
        }
    }
    fun method(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "paired" -> {
                TransferJob.configure(activity, call.arguments == true)
                result.success(null)
            }
            "start", "cancel" -> {
                TransferService.start(activity, call.arguments as? String)
                result.success(null)
            }
            "outbox" -> { staging.mkdirs(); result.success(staging.absolutePath) }
            "notice" -> {
                val id = call.argument<String>("id")
                val title = call.argument<String>("title")
                if (id == null || title == null) { result.error("ARGS","Thiếu mã hoặc tiêu đề tin.",null); return }
                DeskNotices.post(activity.applicationContext, id, title, call.argument<String>("body") ?: "", call.argument<Boolean>("urgent") == true)
                result.success(null)
            }
            "pick" -> {
                val i = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("*/*").putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                activity.startActivityForResult(i, PICK)
                result.success(null)
            }
            "save" -> {
                if (export != null) { result.error("BUSY","Đang chọn nơi lưu.",null); return }
                val id = call.argument<String>("id") ?: ""
                if (!Regex("[a-fA-F0-9-]{36}").matches(id)) { result.error("ID","Mã tệp sai.",null); return }
                val legacy = call.argument<String>("libraryFile")
                val source = if (legacy == null) File(activity.filesDir,"desk-transfers/$id/part") else {
                    val library = File(activity.filesDir, "local_music").canonicalFile
                    val track = File(legacy).canonicalFile
                    if (track.parentFile != library) { result.error("FILE","Tệp nằm ngoài thư viện Z.",null); return }
                    track
                }
                val download = if (call.argument<Boolean>("download") == true)
                    activity.getSharedPreferences("public-music", 0).getString(id, null)?.let(Uri::parse)
                else null
                if (download == null && !source.isFile) { result.error("FILE","Không thấy tệp đã nhận.",null); return }
                val open = {
                    if (download == null) source.inputStream()
                    else checkNotNull(activity.contentResolver.openInputStream(download))
                }
                export = open to result
                activity.startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE).setType("application/octet-stream")
                    .putExtra(Intent.EXTRA_TITLE,call.argument<String>("name")), SAVE)
            }
            else -> result.notImplemented()
        }
    }
    fun shared(intent: Intent?) {
        if (intent == null || intent.action !in listOf(Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE)) return
        val shared = Intent(intent)
        intent.action = Intent.ACTION_MAIN
        android.app.AlertDialog.Builder(activity).setTitle("Gửi đến Z Desk?")
            .setMessage("Đưa nội dung vừa chia sẻ vào hàng chuyển tới máy tính đã ghép đôi.")
            .setPositiveButton("Gửi") { _, _ -> acceptShared(shared) }
            .setNegativeButton("Hủy",null).show()
    }
    internal fun acceptShared(intent: Intent) {
        val text = intent.getStringExtra(Intent.EXTRA_TEXT)
        if (intent.type == "text/plain" && text != null && !intent.hasExtra(Intent.EXTRA_STREAM)) {
            worker.execute {
                try {
                    val link = deskLink(text) ?: error("link")
                    publish { dir -> File(dir,"youtube").writeText(link) }
                    toast("Đã thêm link vào Máy tính, mục Chuyển tệp.")
                } catch (_: Exception) { toast("Chỉ nhận link video YouTube.") }
            }
        } else {
            @Suppress("DEPRECATION")
            val uris = if (intent.action == Intent.ACTION_SEND_MULTIPLE)
                intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()
            else listOfNotNull(intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
            stage(uris)
        }
        intent.action = Intent.ACTION_MAIN
    }
    fun result(request: Int, code: Int, data: Intent?) {
        if (request == PICK && code == Activity.RESULT_OK && data != null) {
            val clip = data.clipData
            stage(if (clip == null) listOfNotNull(data.data) else (0 until clip.itemCount).map { clip.getItemAt(it).uri })
        }
        if (request == SAVE) {
            val pending = export ?: return
            export = null
            val uri = data?.data
            if (code != Activity.RESULT_OK || uri == null) { pending.second.success(false); return }
            worker.execute {
                try {
                    val sink = activity.contentResolver.openOutputStream(uri,"wt") ?: error("open")
                    sink.use { out -> pending.first.invoke().use { it.copyTo(out) } }
                    activity.runOnUiThread { pending.second.success(true) }
                } catch (_: Exception) { activity.runOnUiThread { pending.second.error("SAVE","Không lưu được tệp.",null) } }
            }
        }
    }
    private fun publish(fill: (File)->Unit) {
        staging.mkdirs()
        val id = UUID.randomUUID().toString()
        val tmp = File(staging,".$id")
        check(tmp.mkdir())
        try { fill(tmp); check(tmp.renameTo(File(staging,id))) }
        finally { if (tmp.exists()) tmp.deleteRecursively() }
        activity.runOnUiThread { TransferService.start(activity.applicationContext) }
    }
    private fun stage(uris: List<Uri>) = worker.execute {
        for (uri in uris) try {
            require(uri.scheme == "content")
            val resolver = activity.contentResolver
            val name = resolver.query(uri,arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)?.use {
                if (it.moveToFirst()) it.getString(0) else null
            } ?: "Tệp"
            publish { dir ->
                File(dir,"name").writeText(name)
                val stream = resolver.openInputStream(uri) ?: error("open")
                stream.use { input -> File(dir,"data").outputStream().use { out -> input.copyTo(out) } }
            }
            toast("Đã thêm $name vào hàng gửi.")
        } catch (_: Exception) { toast("Không đọc được tệp đã chọn.") }
    }
    private fun toast(text: String) = activity.runOnUiThread { Toast.makeText(activity,text,Toast.LENGTH_SHORT).show() }
}
