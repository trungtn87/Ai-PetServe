package com.trungtn87.petserve

import android.app.Activity
import android.app.KeyguardManager
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import com.trungtn87.petserve.alarm.AlarmForegroundService
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.UUID
import java.util.concurrent.Executors

internal class MemoryShares(
    private val activity: Activity,
    private val transfers: TransferFiles
) {
    private class Ticket(val intent: Intent, val uri: Uri?, val text: String?) {
        val id = UUID.randomUUID().toString()
        val desk = uri != null || (intent.type == "text/plain" &&
            TransferFiles.deskLink(text.orEmpty()) != null)
        var claimed = false
        var working = false
        // Only read, change and release bitmap on worker, including after cancellation.
        var bitmap: Bitmap? = null
    }

    companion object {
        private val worker = Executors.newSingleThreadExecutor()
    }

    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var ticket: Ticket? = null

    fun bind(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "petserve/private-share")
        channel?.setMethodCallHandler(::method)
    }

    private fun allowed() = !activity.isDestroyed && !activity.isFinishing &&
        !activity.getSystemService(KeyguardManager::class.java).isKeyguardLocked &&
        AlarmForegroundService.snapshot(activity) == null

    private fun notice(message: String) =
        Toast.makeText(activity, message, Toast.LENGTH_SHORT).show()

    @Suppress("DEPRECATION")
    fun receive(input: Intent?) {
        if (input == null) return
        if (input.action != Intent.ACTION_SEND) return transfers.shared(input)
        val image = input.type?.startsWith("image/") == true
        if (!image && (input.type?.startsWith("text/") != true ||
                input.hasExtra(Intent.EXTRA_STREAM))) return transfers.shared(input)

        val copy = Intent(input)
        input.action = Intent.ACTION_MAIN
        input.removeExtra(Intent.EXTRA_TEXT)
        input.removeExtra(Intent.EXTRA_HTML_TEXT)
        input.removeExtra(Intent.EXTRA_STREAM)
        input.clipData = null
        if (!allowed()) return notice("Mở khóa và kết thúc báo thức trước khi chia sẻ.")
        if (ticket != null) return notice("Hãy đóng nội dung đang xem rồi chia sẻ lại.")
        val item = runCatching {
            if (image) {
                val uri = copy.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                    ?: copy.clipData?.takeIf { it.itemCount == 1 }?.getItemAt(0)?.uri
                require(uri != null && uri.scheme == "content")
                copy.putExtra(Intent.EXTRA_STREAM, uri)
                Ticket(copy, uri, null)
            } else {
                val text = copy.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
                require(!text.isNullOrBlank() && text.length <= 50000)
                copy.putExtra(Intent.EXTRA_TEXT, text)
                Ticket(copy, null, text)
            }
        }.getOrElse { return notice("Nội dung trống, quá dài hoặc không đúng định dạng.") }
        ticket = item
        channel?.invokeMethod("available", null)
        // During a cold start Dart also asks for the pending ticket on attachment.
        // A build without the host still has its previous, explicit Desk confirmation.
        main.postAtTime({
            if (ticket === item && !item.claimed) {
                clear(item)
                if (allowed()) {
                    if (item.desk) transfers.shared(copy)
                    else notice("Chưa mở được sổ riêng. Hãy thử chia sẻ lại.")
                }
            }
        }, item, android.os.SystemClock.uptimeMillis() + 6000)
    }

    private fun clear(item: Ticket) {
        if (ticket !== item) return
        ticket = null
        main.removeCallbacksAndMessages(item)
        worker.execute { item.bitmap?.recycle(); item.bitmap = null }
    }

    fun interrupt() {
        val item = ticket ?: return
        clear(item)
        channel?.invokeMethod("interrupt", item.id)
    }

    fun dispose() {
        interrupt()
        channel?.setMethodCallHandler(null)
        channel = null
    }

    internal fun method(call: MethodCall, result: MethodChannel.Result) {
        val item = ticket
        if (call.method == "take") {
            if (item == null || item.claimed || !allowed()) return result.success(null)
            item.claimed = true
            return result.success(mapOf("id" to item.id, "text" to item.text, "desk" to item.desk))
        }
        if (item == null || !item.claimed || item.id != call.argument<String>("id")) {
            return result.error("STALE", "Nội dung đã đóng.", null)
        }
        if (call.method == "close") {
            clear(item)
            return result.success(null)
        }
        if (!allowed() || item.working) return result.error("BUSY", "Chưa thể xử lý.", null)
        if (call.method == "desk" && item.desk) {
            clear(item)
            transfers.acceptShared(item.intent)
            return result.success(null)
        }
        val uri = item.uri ?: return result.notImplemented()
        if (call.method != "preview" && call.method != "recognize") return result.notImplemented()
        val rect = call.argument<List<Double>>("rect")
        item.working = true
        worker.execute {
            val answer = try {
                val bitmap = item.bitmap ?: NoteImage.read(activity, uri).also { item.bitmap = it }
                if (call.method == "preview") {
                    val bytes = ByteArrayOutputStream()
                    check(bitmap.compress(Bitmap.CompressFormat.JPEG, 90, bytes))
                    mapOf("bytes" to bytes.toByteArray(), "width" to bitmap.width, "height" to bitmap.height)
                } else {
                    val crop = NoteImage.crop(bitmap, requireNotNull(rect))
                    try { NoteImage.recognize(activity, crop) } finally { crop.recycle() }
                }
            } catch (_: Exception) { null } catch (_: LinkageError) { null } catch (_: OutOfMemoryError) { null }
            main.post {
                item.working = false
                if (channel != null) {
                    if (ticket !== item || !allowed()) result.error("STALE", "Phiên đã đóng.", null)
                    else if (answer == null) result.error("IMAGE", "Không đọc được ảnh.", null)
                    else result.success(answer)
                }
            }
        }
    }
}
