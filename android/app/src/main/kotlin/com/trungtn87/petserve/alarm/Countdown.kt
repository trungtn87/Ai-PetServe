package com.trungtn87.petserve.alarm

import android.app.*
import android.content.*
import android.net.Uri
import android.os.*
import android.provider.Settings
import android.text.format.DateUtils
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
    val frozen: Long = 0, val until: Long = 0,
    val rounds: Int = 1, val work: Long = total, val rest: Long = 0,
    val round: Int = 1, val resting: Boolean = false, val chimeAt: Long = 0
) {
    val paused get() = state == "paused"
    val ringing get() = state == "ringing"
    val left get() = if (paused) frozen else (end - SystemClock.elapsedRealtime()).coerceAtLeast(0)
    val wall get() = System.currentTimeMillis() + (if (paused) frozen else end - SystemClock.elapsedRealtime())
    val chiming get() = !ringing && until > 0
    val short get() = rounds > 1 && (work < 600 || rest in 1..599)
    val allEnds get() = wall + ((rounds - round) * (work + rest) - if (resting) rest else 0) * 1000
    val heading get() = when {
        rounds == 1 -> "Hết giờ"
        ringing -> "Xong cả $rounds lượt"
        resting -> "Hết lượt $round/$rounds"
        rest > 0 -> "Vào lượt $round/$rounds"
        else -> "Hết lượt ${round - 1}/$rounds"
    }

    // Anchor the next phase to the scheduled boundary, never to delivery time.
    fun next(): TimerState {
        val pause = !resting && rest > 0
        val length = if (pause) rest else work
        return copy(round = if (pause) round else round + 1, resting = pause,
            total = length, end = end + length * 1000, until = 0, chimeAt = end)
    }
    val title get() = "Đếm ngược ${duration(total)}"
    fun snapshot(): Map<String, Any> {
        val millis = left
        return mapOf("id" to id, "state" to state, "seconds" to (millis + 999) / 1000,
            "round" to round, "rounds" to rounds, "roundSeconds" to work, "restSeconds" to rest,
            "phase" to if (resting) "rest" else "work", "chiming" to chiming, "allEndsAt" to allEnds,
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
            prefs.getLong("frozen", 0), prefs.getLong("until", 0),
            prefs.getInt("rounds", 1), prefs.getLong("work", prefs.getLong("total", 1)),
            prefs.getLong("rest", 0), prefs.getInt("round", 1), prefs.getBoolean("resting", false),
            prefs.getLong("chimeAt", 0))
    }

    private fun save(t: TimerState) {
        check(prefs.edit().putString("id", t.id).putString("state", t.state).putLong("total", t.total)
            .putInt("boot", boot).putLong("elapsed", t.end).putLong("wall", t.wall)
            .putInt("rounds", t.rounds).putInt("round", t.round).putLong("work", t.work)
            .putLong("rest", t.rest).putBoolean("resting", t.resting).putLong("chimeAt", t.chimeAt)
            .putLong("frozen", t.frozen).putLong("until", t.until).commit()) { "Chưa lưu được bộ đếm." }
    }

    private fun schedule(t: TimerState) {
        check(Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
            "Hãy cấp quyền Báo thức chính xác cho PetServe."
        }
        if (t.short) {
            val show = PendingIntent.getActivity(context, 0, open(context), PendingIntent.FLAG_IMMUTABLE)
            alarms.setAlarmClock(AlarmManager.AlarmClockInfo(t.wall, show), action(context, t.id, "tick"))
            return
        }
        alarms.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, t.end, action(context, t.id, "tick"))
    }

    private fun changed(t: TimerState?) {
        if (t == null || t.ringing || t.chiming) notices.cancel(NOTICE) else runningNotice(t)
        Handler(Looper.getMainLooper()).post { AlarmMethodHandler.emit("onCountdownChanged", null) }
    }

    private fun runningNotice(t: TimerState) {
        val builder = Notification.Builder(context, RUN).setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(when {
                t.rounds == 1 -> t.title
                t.resting -> "Nghỉ · sắp vào lượt ${t.round + 1}/${t.rounds}"
                else -> "Lượt ${t.round}/${t.rounds} · ${duration(t.total)}"
            }).setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(PendingIntent.getActivity(context, 0, open(context), PendingIntent.FLAG_IMMUTABLE))
            .setOngoing(true).setOnlyAlertOnce(true)
        fun button(label: String, op: String) {
            builder.addAction(Notification.Action.Builder(null, label, action(context, t.id, op)).build())
        }
        if (t.paused) {
            val s = (t.left + 999) / 1000
            builder.setShowWhen(false).setContentText("Còn ${DateUtils.formatElapsedTime(s)}, đang tạm dừng")
            button("Chạy tiếp", "resume")
        } else {
            builder.setUsesChronometer(true).setChronometerCountDown(true).setWhen(t.wall)
                .setContentText(if (t.rounds > 1) "Xong hết lúc ${clock(t.allEnds)}" else "Hết giờ lúc ${clock(t.wall)}")
            button("Tạm dừng", "pause")
        }
        button("+1 phút", "extend")
        button("Hủy", "cancel")
        runCatching { notices.notify(NOTICE, builder.build()) }
    }

    fun status(): Map<String, Any>? = synchronized(Companion) {
        val t = read() ?: return null
        if (!t.paused && t.left == 0L) finish(t.id)
        else if (t.chiming && now >= t.until) stopSound(true)
        read()?.snapshot()
    }

    fun start(seconds: Long, rounds: Int = 1, restSeconds: Long = 0): Map<String, Any> = synchronized(Companion) {
        require(seconds in 1..Int.MAX_VALUE.toLong()) { "Thời lượng đếm ngược không hợp lệ." }
        val rest = if (rounds == 1) 0L else restSeconds
        require(rounds in 1..99 && (rounds == 1 || seconds >= 10) &&
            (rest == 0L || rest in 5..3600) && seconds * rounds + rest * (rounds - 1) <= Int.MAX_VALUE) {
            "Kiểm tra số lượt (1–99), thời gian mỗi lượt và quãng nghỉ."
        }
        val replacing = status()
        check(replacing == null || replacing["state"] == "ringing") { "Đang có một bộ đếm. Hãy hủy bộ đếm trước." }
        channels()
        check(notices.areNotificationsEnabled() && listOf(RUN, RingService.CHANNEL).all {
            notices.getNotificationChannel(it).importance != NotificationManager.IMPORTANCE_NONE
        }) { "Hãy bật quyền Thông báo và kênh Đếm ngược của PetServe." }
        val t = TimerState(UUID.randomUUID().toString(), "running", seconds, now + seconds * 1000, rounds = rounds, rest = rest)
        schedule(t)
        try { save(t) } catch (error: Exception) {
            alarms.cancel(action(context, t.id, "tick"))
            throw error
        }
        changed(t)
        if (replacing != null) RingService.refresh(context)
        t.snapshot()
    }

    fun cancel(id: String) = control(id, "cancel")

    fun control(id: String, op: String): Unit = synchronized(Companion) {
        val t = read()?.takeIf { it.id == id } ?: return
        val next = when (op) {
            "cancel", "silence" -> {
                if (op == "silence" && !t.ringing) {
                    if (t.chiming) stopSound(false)
                    return
                }
                clear(t)
                return
            }
            "pause" -> if (t.state == "running" && t.left > 0)
                t.copy(state = "paused", frozen = t.left, until = 0) else return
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
        if (t.chiming && !next.chiming) RingService.refresh(context)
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
            if (t.ringing && active() != null) RingService.restore(context)
            return
        }
        val restored = if (rebooted || now >= t.until) t.copy(until = 0) else t
        save(restored)
        if (!restored.paused) runCatching { schedule(restored) }
        changed(restored)
        if (restored.chiming) RingService.restore(context)
    }

    internal fun current(): TimerState? = synchronized(Companion) { read() }
    internal fun active(): TimerState? = synchronized(Companion) { read()?.takeIf { it.ringing || it.chiming } }

    internal fun stopSound(expired: Boolean) = synchronized(Companion) {
        active()?.let {
            if (it.chiming) {
                val next = it.copy(until = 0)
                save(next)
                changed(next)
                RingService.refresh(context)
            } else clear(it, "Hết giờ lúc ${clock(it.wall)}." + if (expired) " Chuông đã reo 5 phút rồi tự tắt." else "")
        }
    }

    fun finish(id: String): Unit = synchronized(Companion) {
        var t = read()?.takeIf { it.id == id && !it.paused && it.left == 0L } ?: return
        if (t.ringing && !rebooted) {
            if (now >= t.until) stopSound(true)
            return
        }
        channels()
        while (t.end <= now && t.round < t.rounds) t = t.next()
        if (t.end > now) {
            val length = if (!t.resting && t.rest > 0) 3000L else minOf(60_000L, t.total * 500)
            val bootChanged = rebooted
            val canRing = !AlarmForegroundService.hasAlarm(AlarmScheduler(context))
            val next = t.copy(until = if (canRing) minOf(t.end, now + length) else 0)
            // If permission was revoked, keep the actual deadline for restore().
            runCatching { schedule(next) }
            save(next)
            changed(next)
            when {
                !canRing -> RingService.refresh(context)
                bootChanged -> RingService.fallback(context)
                else -> RingService.start(context)
            }
            return
        }
        when {
            rebooted -> clear(t, "Đếm ngược đã hết giờ lúc ${clock(t.wall)}, khi máy đang tắt.")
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
