package com.trungtn87.petserve.voice

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.*
import com.trungtn87.petserve.MainActivity
import com.trungtn87.petserve.alarm.RingService
import java.util.UUID

/** Opt-in microphone session. Never scheduled, restarted or restored after a reboot. */
class WakeService : Service() {
    internal companion object {
        const val CHANNEL = "z_wake"
        private const val NOTIFICATION = 7463
        private const val STOP = "com.trungtn87.petserve.WAKE_STOP"
        private var requested: String? = null
        private var active: WakeService? = null
        val running get() = requested != null || active != null
        var notice: String? = null
            private set
        fun micAllowed(c: Context) =
            c.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

        fun canNotify(c: Context): Boolean {
            val nm = c.getSystemService(NotificationManager::class.java)
            return nm.areNotificationsEnabled() &&
                nm.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
        }

        fun safe(c: Context): Boolean = micAllowed(c) &&
            c.getSystemService(PowerManager::class.java).isInteractive &&
            c.getSystemService(AudioManager::class.java).mode == AudioManager.MODE_NORMAL &&
            VoiceBridge.available(c) && !RingService.ringing

        fun arm(activity: Activity) {
            check(!running)
            val id = UUID.randomUUID().toString()
            requested = id
            notice = null
            try {
                activity.startForegroundService(Intent(activity, WakeService::class.java).putExtra("start", id))
            } catch (e: RuntimeException) {
                requested = null
                throw e
            }
        }

        fun stop(reason: String? = null) {
            requested = null
            notice = reason
            active?.finish()
        }

        fun pauseAudio() {
            active?.let {
                WakeAudio.stop()
                it.resumeAfter = SystemClock.elapsedRealtime() + 1200
            }
        }

        fun claim(id: String): Boolean {
            val service = active ?: return false
            if (service.ticket != id || service.claimed || !safe(service) || !canNotify(service)) return false
            service.claimed = true
            return true
        }

        fun valid(id: String): Boolean {
            val service = active ?: return false
            return service.ticket == id && service.claimed && safe(service) && canNotify(service)
        }

        fun waiting(id: String, intent: Intent?) {
            val service = active ?: return
            if (!valid(id)) return
            service.display(if (intent == null) "Đang nhận lệnh" else "Chạm để nói nếu mic chưa mở", intent)
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private val notifications get() = getSystemService(NotificationManager::class.java)
    private val session = UUID.randomUUID().toString()
    private lateinit var profile: WakeProfile
    private var resumeAfter = 0L
    private var ticket: String? = null
    private var claimed = false
    private var lastMessage = ""
    private val screenOff = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) { stop("Đã dừng khi tắt màn hình.") }
    }
    private var removeListener: (() -> Unit)? = null

    override fun onBind(intent: Intent?) = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == STOP) {
            if (active === this && intent.getStringExtra("session") == session) stop()
            if (active == null && requested == null) stopSelf(startId)
            return START_NOT_STICKY
        }
        if (active === this) return START_NOT_STICKY
        if (requested == null || intent?.getStringExtra("start") != requested) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        requested = null
        active = this
        try {
            notifications.createNotificationChannel(NotificationChannel(
                CHANNEL, "Gọi Z", NotificationManager.IMPORTANCE_LOW
            ).apply { setShowBadge(false); setSound(null, null) })
            startForeground(NOTIFICATION, notification("Đang chuẩn bị mic"))
            check(safe(this) && canNotify(this) && WakeBridge.current != null)
            profile = checkNotNull(WakeStore(this).read())
            val filter = IntentFilter(Intent.ACTION_SCREEN_OFF)
            if (Build.VERSION.SDK_INT >= 33) registerReceiver(screenOff, filter, RECEIVER_NOT_EXPORTED)
            else registerReceiver(screenOff, filter)
            if (Build.VERSION.SDK_INT >= 31) {
                val audio = getSystemService(AudioManager::class.java)
                val listener = AudioManager.OnModeChangedListener {
                    if (active === this && !safe(this)) stop("Đã dừng mic khi âm thanh thay đổi.")
                }
                audio.addOnModeChangedListener(mainExecutor, listener)
                removeListener = { audio.removeOnModeChangedListener(listener) }
            }
            tick.run()
        } catch (_: Exception) {
            stop("Không thể bật mic. Kiểm tra quyền, thông báo và mẫu đã lưu.")
        }
        return START_NOT_STICKY
    }

    private val tick = object : Runnable {
        override fun run() {
            if (active !== this@WakeService) return
            try {
                if (!safe(this@WakeService) || !canNotify(this@WakeService) || WakeBridge.current == null) {
                    stop("Mic đã dừng. Mở khóa và bật lại trong Z.")
                    return
                }
                val now = SystemClock.elapsedRealtime()
                if (!VoiceBridge.idle || ticket != null) {
                    resumeAfter = now + 1200
                } else if (!WakeAudio.active && now >= resumeAfter) {
                    display("Đang nghe “Z ơi” trên máy")
                    WakeAudio.start(profile::matches) { phrase ->
                        if (active !== this@WakeService) return@start
                        if (phrase == null) stop("Mic không còn khả dụng. Hãy kiểm tra quyền.")
                        else if (safe(this@WakeService) && VoiceBridge.idle) matched()
                    }
                }
                main.postDelayed(this, if (Build.VERSION.SDK_INT < 31) 300 else 700)
            } catch (_: RuntimeException) {
                stop("Mic đang bận hoặc quyền mic đã tắt.")
            }
        }
    }

    private fun matched() {
        val bridge = WakeBridge.current ?: return stop()
        val id = UUID.randomUUID().toString()
        ticket = id
        claimed = false
        display("Đã nghe “Z ơi” · Chờ rung rồi nói")
        if (active !== this) return
        val timeout = Runnable {
            if (active === this && ticket == id) stop("Phiên nói hết hạn. Hãy bật lại nếu cần.")
        }
        main.postDelayed(timeout, 180000)
        bridge.detected(id) { result ->
            main.removeCallbacks(timeout)
            if (active !== this || ticket != id) return@detected
            ticket = null
            claimed = false
            resumeAfter = SystemClock.elapsedRealtime() + 1200
            when (result) {
                "stop" -> stop()
                "ok" -> display("Đã kết thúc lượt nói")
                "review" -> {
                    display("Có thẻ cần xem lại trong Chat")
                    resumeAfter += 3000
                }
                "cancel" -> display("Đã đóng lượt nghe")
                else -> stop("Không thể nhận hoặc đọc lệnh. Kiểm tra giọng tiếng Việt và quyền mở mic.")
            }
        }
    }

    private fun display(message: String, listen: Intent? = null) {
        if (message == lastMessage && listen == null) return
        lastMessage = message
        if (runCatching { notifications.notify(NOTIFICATION, notification(message, listen)) }.isFailure) {
            stop("Không hiện được thông báo mic.")
        }
    }

    private fun notification(message: String, listen: Intent? = null): Notification {
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        val stop = Intent(this, WakeService::class.java).setAction(STOP).putExtra("session", session)
        val open = listen ?: Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val tap = PendingIntent.getActivity(this, NOTIFICATION, open, flags)
        return Notification.Builder(this, CHANNEL)
            .apply {
                if (Build.VERSION.SDK_INT >= 31)
                    setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
            }
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("Gọi Z · Mic đang bật")
            .setContentText(message).setContentIntent(tap)
            .setDeleteIntent(PendingIntent.getService(this, NOTIFICATION, stop, flags))
            .setOngoing(true).setOnlyAlertOnce(true).setShowWhen(false)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .addAction(Notification.Action.Builder(null, "Dừng", PendingIntent.getService(
                this, NOTIFICATION, stop, flags)).build())
            .build()
    }

    private fun finish() {
        if (active !== this) return
        release()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun release() {
        active = null
        main.removeCallbacksAndMessages(null)
        runCatching { unregisterReceiver(screenOff) }
        runCatching { removeListener?.invoke() }
        removeListener = null
        WakeAudio.stop()
        ticket?.let { VoiceBridge.stopWake(it) }
        ticket = null
    }

    override fun onTaskRemoved(rootIntent: Intent?) { if (active === this) stop() }
    override fun onDestroy() {
        if (active === this) release()
        super.onDestroy()
    }
}
