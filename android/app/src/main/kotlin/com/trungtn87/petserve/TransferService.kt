package com.trungtn87.petserve

import android.app.*
import android.content.*
import android.net.Uri
import android.os.*
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.lang.ref.WeakReference

@androidx.annotation.Keep
object TransferBridge {
    @JvmStatic fun register(messenger: io.flutter.plugin.common.BinaryMessenger, context: Context) {
        MethodChannel(messenger, "petserve/public-music").setMethodCallHandler(PublicMusic(context)::method)
        MethodChannel(messenger, "petserve/transfers").setMethodCallHandler { call, reply ->
            when (call.method) {
                "start" -> {
                    TransferService.start(context)
                    reply.success(null)
                }
                "outbox" -> {
                    val dir = File(context.filesDir, "transfer-outbox")
                    dir.mkdirs()
                    reply.success(dir.absolutePath)
                }
                "notice" -> {
                    val id = call.argument<String>("id")
                    val title = call.argument<String>("title")
                    if (id == null || title == null) reply.error("ARGS", "Thiếu mã hoặc tiêu đề tin.", null)
                    else {
                        DeskNotices.post(context, id, title, call.argument<String>("body") ?: "", call.argument<Boolean>("urgent") == true)
                        reply.success(null)
                    }
                }
                else -> reply.notImplemented()
            }
        }
    }
}

internal class TransferEngine(context: Context, poll: Boolean,
    handle: (String, Map<*, *>, MethodChannel.Result) -> Unit) {
    private val engine = FlutterEngine(context.applicationContext)
    private val messenger = engine.dartExecutor.binaryMessenger
    val control = MethodChannel(messenger, "petserve/transfer-worker")

    init {
        TransferBridge.register(messenger, context.applicationContext)
        control.setMethodCallHandler { call, reply ->
            if (call.method == "poll") reply.success(poll)
            else handle(call.method, call.arguments as Map<*, *>, reply)
        }
        val bundle = FlutterInjector.instance().flutterLoader().findAppBundlePath()
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(bundle, "transferMain"))
    }

    fun destroy() = engine.destroy()
}

open class TransferService : Service() {
    companion object {
        const val OPEN = "com.trungtn87.petserve.TRANSFERS"
        const val ID = 40320
        private const val CHANNEL = "desk-transfers"
        var ui: WeakReference<MethodChannel>? = null
        private var active: TransferService? = null
        fun running() = active != null

        fun start(context: Context, cancel: String? = null): Boolean {
            if (cancel != null && Regex("[a-fA-F0-9-]{36}").matches(cancel)) {
                val marker = File(context.filesDir, "desk-transfers/$cancel/cancel")
                if (marker.parentFile?.exists() == true) marker.createNewFile()
                active?.worker?.control?.invokeMethod("cancel", cancel)
            }
            active?.let { it.wake(); return true }
            val intent = Intent(context, TransferService::class.java)
            return try {
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                else context.startService(intent)
                true
            } catch (_: IllegalStateException) {
                // Android 12+ may require the scheduling job to stay bound.
                TransferJob.retry(context)
                false
            }
        }
    }

    private val notifications get() = getSystemService(NotificationManager::class.java)
    private val handler = Handler(Looper.getMainLooper())
    private var worker: TransferEngine? = null
    private var delayed: MethodChannel.Result? = null
    private var dirty = false
    private var foreground = false
    private var lock: PowerManager.WakeLock? = null
    internal var finished: ((Boolean) -> Unit)? = null
    inner class LocalBinder : Binder() { val service get() = this@TransferService }
    override fun onBind(intent: Intent) = LocalBinder()

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val cancel = intent?.getStringExtra("cancel")
        begin(true)
        cancel?.let { start(this, it) }
        return START_STICKY
    }

    internal fun begin(promote: Boolean) {
        if (promote && !foreground) {
            startForeground(ID, notification(emptyMap<Any, Any>()))
            foreground = true
        }
        if (active === this) { wake(); return }
        active = this
        notifications.cancel(ID + 1)
        if (!promote) notifications.notify(ID, notification(emptyMap<Any, Any>()))
        lock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PetServe:Transfers")
            .apply { acquire(6 * 3600_000L) }
        launchWorker()
    }

    internal open fun launchWorker() {
        worker = TransferEngine(this, false, ::handle)
    }

    private fun wake() {
        val reply = delayed
        if (reply == null) dirty = true
        else {
            delayed = null
            handler.removeCallbacksAndMessages(null)
            reply.success(true)
        }
    }

    internal fun handle(method: String, data: Map<*, *>, reply: MethodChannel.Result) {
        ui?.get()?.invokeMethod("changed", data)
        if (method == "progress") {
            notifications.notify(ID, notification(data))
            val target = data["target"] as? String
            if (target != null && data["state"] == "done") {
                if (data["kind"] == "music") ui?.get()?.invokeMethod("track", data)
                if (target.startsWith("content://media/")) complete(data, Uri.parse(target))
            }
            reply.success(null)
            return
        }
        val waiting = data["waiting"] == true
        val remaining = data["remaining"] as Int
        when {
            dirty -> { dirty = false; reply.success(true) }
            waiting || remaining == 0 -> {
                reply.success(false)
                finishWork(waiting && remaining > 0)
            }
            else -> {
                delayed = reply
                handler.postDelayed({ wake() }, 8000)
            }
        }
    }

    internal fun finishWork(waiting: Boolean) {
        if (foreground) stopForeground(STOP_FOREGROUND_REMOVE)
        foreground = false
        notifications.cancel(ID)
        if (waiting) {
            notifications.notify(ID + 1, notification(mapOf("name" to "Chờ mạng"), true))
            if (finished == null) TransferJob.retry(this)
        } else notifications.cancel(ID + 1)
        release()
        finished?.invoke(waiting)
        finished = null
        stopSelf()
    }

    private fun builder(): Notification.Builder {
        if (Build.VERSION.SDK_INT >= 26) {
            notifications.createNotificationChannel(NotificationChannel(CHANNEL, "Chuyển tệp", NotificationManager.IMPORTANCE_LOW))
            return Notification.Builder(this, CHANNEL)
        }
        @Suppress("DEPRECATION")
        return Notification.Builder(this)
    }

    internal fun notification(data: Map<*, *>, waiting: Boolean = false): Notification {
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        val open = Intent(this, MainActivity::class.java).setAction(OPEN)
        val b = builder().setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(data["name"] as? String ?: "Chuyển tệp")
            .setOnlyAlertOnce(true).setOngoing(!waiting)
            .setContentIntent(PendingIntent.getActivity(this, ID, open, flags))
        if (waiting) return b.build()
        val size = (data["size"] as? Number)?.toLong() ?: 0L
        val offset = (data["offset"] as? Number)?.toLong() ?: 0L
        val percent = (offset * 100 / size.coerceAtLeast(1)).toInt().coerceIn(0, 100)
        b.setProgress(100, percent, size == 0L)
            .setContentText("$percent% · Còn ${data["remaining"] ?: 1} việc")
        val id = data["id"] as? String
        if (id != null && data["state"] in listOf("request", "receive", "queued")) {
            val intent = Intent(this, TransferService::class.java).setAction(id).putExtra("cancel", id)
            val cancel = if (Build.VERSION.SDK_INT >= 26) PendingIntent.getForegroundService(this, ID, intent, flags)
                else PendingIntent.getService(this, ID, intent, flags)
            b.addAction(Notification.Action.Builder(null, "Hủy", cancel).build())
        }
        return b.build()
    }

    private fun complete(data: Map<*, *>, uri: Uri) {
        val intent = Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        val open = PendingIntent.getActivity(this, ID, intent, PendingIntent.FLAG_IMMUTABLE)
        notifications.notify(uri.toString(), ID, builder().setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle(data["name"] as String).setContentText("Hoàn tất")
            .setContentIntent(open).setAutoCancel(true).build())
    }

    private fun release() {
        active = null
        handler.removeCallbacksAndMessages(null)
        delayed = null
        worker?.destroy()
        worker = null
        lock?.let { if (it.isHeld) it.release() }
        lock = null
    }

    override fun onTimeout(startId: Int, fgsType: Int) = finishWork(true)
    override fun onDestroy() {
        if (active === this) notifications.cancel(ID)
        release()
        super.onDestroy()
    }
}
