package com.trungtn87.petserve.alarm

import android.app.*
import android.content.*
import android.net.Uri
import android.os.*
import android.provider.Settings
import com.trungtn87.petserve.MainActivity
import java.text.SimpleDateFormat
import java.util.*

internal fun clock(at: Long) = SimpleDateFormat("HH:mm", Locale.ROOT).format(Date(at))
internal fun duration(seconds: Long) = listOfNotNull(
    (seconds / 3600).takeIf { it > 0 }?.let { "$it giờ" },
    (seconds / 60 % 60).takeIf { it > 0 }?.let { "$it phút" },
    (seconds % 60).takeIf { it > 0 }?.let { "$it giây" }
).joinToString(" ")

internal data class TimerState(
    val id: String, val state: String, val total: Long, val end: Long,
    val frozen: Long = 0, val until: Long = 0
) {
    val paused get() = state == "paused"
    val ringing get() = state == "ringing"
    val left get() = if (paused) frozen else (end - SystemClock.elapsedRealtime()).coerceAtLeast(0)
    val wall get() = System.currentTimeMillis() + (if (paused) frozen else end - SystemClock.elapsedRealtime())
    val title get() = "Đếm ngược ${duration(total)}"
    fun snapshot(): Map<String, Any> {
        val millis = left
        return mapOf("id" to id, "state" to state, "seconds" to (millis + 999) / 1000,
            "remainingMillis" to millis, "totalSeconds" to total, (if (ringing) "endedAt" else "endsAt") to wall)
    }
}

class Countdown(private val context: Context) {
    private val prefs = context.createDeviceProtectedStorageContext().getSharedPreferences("countdown", 0)
    private val alarms = context.getSystemService(AlarmManager::class.java)
    private val notices = context.getSystemService(NotificationManager::class.java)
    private val boot get() = Settings.Global.getInt(context.contentResolver, "boot_count", -1)
    private val rebooted get() = prefs.getInt("boot", -2) != boot
    private val now get() = SystemClock.elapsedRealtime()

    companion object {
        const val OPEN = "com.petserve.OPEN_COUNTDOWN"
        private const val RUN = "z_countdown_running"
        private const val NOTICE = 7204
        fun open(c: Context) = Intent(c, MainActivity::class.java).setAction(OPEN)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        internal fun action(c: Context, id: String, op: String): PendingIntent {
            val intent = Intent(c, CountdownReceiver::class.java).setAction(op.takeUnless { it == "tick" })
                .setData(Uri.parse("petserve://countdown/$id"))
            return PendingIntent.getBroadcast(c, 0, intent, PendingIntent.FLAG_IMMUTABLE)
        }
    }

    private fun channels() {
        notices.deleteNotificationChannel("z_countdown")
        notices.createNotificationChannel(NotificationChannel(RUN, "Đếm ngược", NotificationManager.IMPORTANCE_LOW)
            .apply { setSound(null, null); enableVibration(false) })
        RingService.channels(context)
    }

    private fun read(): TimerState? {
        val id = prefs.getString("id", null) ?: return null
        val end = if (rebooted) now + prefs.getLong("wall", 0) - System.currentTimeMillis()
            else prefs.getLong("elapsed", 0)
        if (!prefs.contains("total")) prefs.edit().putLong("total", ((end - now + 999) / 1000).coerceAtLeast(1)).commit()
        return TimerState(id, prefs.getString("state", null) ?: "running", prefs.getLong("total", 1), end,
            prefs.getLong("frozen", 0), prefs.getLong("until", 0))
    }

    private fun save(t: TimerState) {
        check(prefs.edit().putString("id", t.id).putString("state", t.state).putLong("total", t.total)
            .putInt("boot", boot).putLong("elapsed", t.end).putLong("wall", t.wall)
            .putLong("frozen", t.frozen).putLong("until", t.until).commit()) { "Chưa lưu được bộ đếm." }
    }

    private fun schedule(t: TimerState) {
        check(Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
            "Hãy cấp quyền Báo thức chính xác cho PetServe."
        }
        alarms.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, t.end, action(context, t.id, "tick"))
    }

    private fun changed(t: TimerState?) {
        if (t == null || t.ringing) notices.cancel(NOTICE) else runningNotice(t)
        Handler(Looper.getMainLooper()).post { AlarmMethodHandler.emit("onCountdownChanged", null) }
    }

    private fun runningNotice(t: TimerState) {
        val builder = Notification.Builder(context, RUN).setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(t.title).setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(PendingIntent.getActivity(context, 0, open(context), PendingIntent.FLAG_IMMUTABLE))
            .setOngoing(true).setOnlyAlertOnce(true)
        fun button(label: String, op: String) {
            builder.addAction(Notification.Action.Builder(null, label, action(context, t.id, op)).build())
        }
        if (t.paused) {
            val s = (t.left + 999) / 1000
            builder.setShowWhen(false).setContentText("Còn %02d:%02d, đang tạm dừng".format(s / 60, s % 60))
            button("Chạy tiếp", "resume")
        } else {
            builder.setUsesChronometer(true).setChronometerCountDown(true).setWhen(t.wall)
                .setContentText("Hết giờ lúc ${clock(t.wall)}")
            button("Tạm dừng", "pause")
        }
        button("+1 phút", "extend")
        button("Hủy", "cancel")
        runCatching { notices.notify(NOTICE, builder.build()) }
    }

    fun status(): Map<String, Any>? = synchronized(Companion) {
        val t = read() ?: return null
        if (!t.paused && t.left == 0L) finish(t.id)
        read()?.snapshot()
    }

    fun start(seconds: Long): Map<String, Any> = synchronized(Companion) {
        require(seconds in 1..Int.MAX_VALUE.toLong()) { "Thời lượng đếm ngược không hợp lệ." }
        check(status()?.get("state") in listOf(null, "ringing")) { "Đang có một bộ đếm. Hãy hủy bộ đếm trước." }
        channels()
        check(notices.areNotificationsEnabled() && listOf(RUN, RingService.CHANNEL).all {
            notices.getNotificationChannel(it).importance != NotificationManager.IMPORTANCE_NONE
        }) { "Hãy bật quyền Thông báo và kênh Đếm ngược của PetServe." }
        val t = TimerState(UUID.randomUUID().toString(), "running", seconds, now + seconds * 1000)
        schedule(t)
        try { save(t) } catch (error: Exception) {
            alarms.cancel(action(context, t.id, "tick"))
            throw error
        }
        changed(t)
        RingService.refresh(context)
        t.snapshot()
    }

    fun cancel(id: String) = control(id, "cancel")

    fun control(id: String, op: String): Unit = synchronized(Companion) {
        val t = read()?.takeIf { it.id == id } ?: return
        val next = when (op) {
            "cancel", "silence" -> {
                if (op == "silence" && !t.ringing) return
                clear(t)
                return
            }
            "pause" -> if (t.state == "running" && t.left > 0)
                t.copy(state = "paused", frozen = t.left) else return
            "resume" -> if (t.paused) t.copy(state = "running", end = now + t.frozen, frozen = 0) else return
            "extend" -> {
                if (t.ringing) { start(60); return }
                t.copy(total = t.total + 60, end = t.end + 60_000, frozen = if (t.paused) t.frozen + 60_000 else 0)
            }
            else -> return
        }
        if (next.paused) alarms.cancel(action(context, id, "tick")) else schedule(next)
        save(next)
        changed(next)
    }

    private fun clear(t: TimerState, message: String? = null) {
        check(prefs.edit().clear().commit())
        alarms.cancel(action(context, t.id, "tick"))
        changed(null)
        RingService.refresh(context)
        if (message != null) {
            val notice = Notification.Builder(context, RUN).setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentTitle("Hết giờ").setContentText(message).setAutoCancel(true).build()
            runCatching { notices.notify(t.id, NOTICE, notice) }
        }
    }

    fun restore(): Unit = synchronized(Companion) {
        channels()
        val t = read() ?: return
        if (!t.paused && t.left == 0L) {
            finish(t.id)
            if (t.ringing && active() != null) RingService.start(context)
            return
        }
        save(t)
        if (!t.paused) runCatching { schedule(t) }
        changed(t)
    }

    internal fun active(): TimerState? = synchronized(Companion) { read()?.takeIf { it.ringing } }

    internal fun stopSound(expired: Boolean) = synchronized(Companion) {
        active()?.let {
            clear(it, "Hết giờ lúc ${clock(it.wall)}." + if (expired) " Chuông đã reo 5 phút rồi tự tắt." else "")
        }
    }

    fun finish(id: String): Unit = synchronized(Companion) {
        val t = read()?.takeIf { it.id == id && !it.paused && it.left == 0L } ?: return
        channels()
        when {
            rebooted -> clear(t, "Đếm ngược đã hết giờ lúc ${clock(t.wall)}, khi máy đang tắt.")
            t.ringing -> if (now >= t.until) stopSound(true)
            now - t.end > 600_000 || AlarmForegroundService.hasAlarm(AlarmScheduler(context)) ->
                clear(t, "Hết giờ lúc ${clock(t.wall)}.")
            else -> {
                alarms.cancel(action(context, t.id, "tick"))
                val next = t.copy(state = "ringing", until = now + 300_000)
                save(next)
                changed(next)
                RingService.start(context)
            }
        }
    }
}

class CountdownReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.data?.lastPathSegment ?: return
        val timer = Countdown(context)
        if (intent.action == "tick" || intent.action == null) timer.finish(id)
        else runCatching { timer.control(id, intent.action!!) }
    }
}
