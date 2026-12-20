package com.trungtn87.petserve.alarm

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import java.util.UUID

// Boot restoration and main-thread callbacks share one countdown across instances.
class Countdown(private val context: Context) {
    private val storage = if (Build.VERSION.SDK_INT >= 24) context.createDeviceProtectedStorageContext() else context
    private val prefs = storage.getSharedPreferences("countdown", Context.MODE_PRIVATE)
    private val alarms = context.getSystemService(AlarmManager::class.java)
    private val notifications = context.getSystemService(NotificationManager::class.java)
    private val boot get() = Settings.Global.getInt(context.contentResolver, "boot_count", -1)

    companion object {
        private const val CHANNEL = "z_countdown"
        private const val NOTIFICATION = 7204
    }

    private fun pending(id: String): PendingIntent {
        val intent = Intent(context, CountdownReceiver::class.java)
            .setData(Uri.parse("petserve://countdown/$id"))
        return PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_IMMUTABLE)
    }

    private fun remainingMillis(): Long = if (prefs.getInt("boot", -2) == boot) {
        prefs.getLong("elapsed", 0) - SystemClock.elapsedRealtime()
    } else {
        prefs.getLong("wall", 0) - System.currentTimeMillis()
    }

    private fun schedule(id: String, elapsed: Long) {
        alarms.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, elapsed, pending(id))
    }

    fun status(): Map<String, Any>? = synchronized(Companion) {
        val id = prefs.getString("id", null) ?: return null
        val remaining = remainingMillis()
        if (remaining <= 0) {
            finish(id)
            return null
        }
        mapOf("id" to id, "seconds" to (remaining + 999) / 1000)
    }

    fun start(seconds: Long): Unit = synchronized(Companion) {
        require(seconds in 1..Int.MAX_VALUE.toLong()) { "Thời lượng đếm ngược không hợp lệ." }
        check(status() == null) { "Đang có một bộ đếm. Hãy hỏi thời gian còn lại hoặc hủy bộ đếm trước." }
        val sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(CHANNEL, "Hết giờ đếm ngược", NotificationManager.IMPORTANCE_HIGH)
            channel.setSound(sound, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build())
            notifications.createNotificationChannel(channel)
            check(notifications.getNotificationChannel(CHANNEL).importance != NotificationManager.IMPORTANCE_NONE) {
                "Hãy bật kênh thông báo Hết giờ đếm ngược trong cài đặt Android."
            }
        }
        check(Build.VERSION.SDK_INT < 24 || notifications.areNotificationsEnabled()) {
            "Hãy bật quyền Thông báo của PetServe để Z có thể báo hết giờ."
        }
        check(Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
            "Hãy cấp quyền Báo thức chính xác cho PetServe."
        }
        val id = UUID.randomUUID().toString()
        val duration = seconds * 1000
        val elapsed = SystemClock.elapsedRealtime() + duration
        schedule(id, elapsed)
        if (!prefs.edit().putString("id", id).putInt("boot", boot).putLong("elapsed", elapsed)
                .putLong("wall", System.currentTimeMillis() + duration).commit()) {
            alarms.cancel(pending(id))
            error("Chưa lưu được bộ đếm.")
        }
    }

    fun cancel(id: String) = synchronized(Companion) {
        check(prefs.getString("id", null) == id && remainingMillis() > 0) { "Bộ đếm đã kết thúc hoặc đã đổi." }
        check(prefs.edit().clear().commit())
        alarms.cancel(pending(id))
    }

    fun restore(): Unit = synchronized(Companion) {
        val id = prefs.getString("id", null) ?: return
        val remaining = remainingMillis()
        if (remaining <= 0) {
            finish(id)
            return
        }
        val elapsed = SystemClock.elapsedRealtime() + remaining
        prefs.edit().putInt("boot", boot).putLong("elapsed", elapsed)
            .putLong("wall", System.currentTimeMillis() + remaining).commit()
        try {
            schedule(id, elapsed)
        } catch (_: SecurityException) {
            // Retain the deadline. Android sends a broadcast when exact-alarm access returns.
        }
    }

    fun finish(id: String): Unit = synchronized(Companion) {
        if (prefs.getString("id", null) != id || remainingMillis() > 0) return
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL)
            else Notification.Builder(context).setDefaults(Notification.DEFAULT_SOUND)
        val notification = builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle("Hết giờ đếm ngược").setContentText("Bộ đếm của Z đã kết thúc.")
            .setCategory(Notification.CATEGORY_ALARM).setOnlyAlertOnce(true).setAutoCancel(true).build()
        notifications.notify(id, NOTIFICATION, notification)
        prefs.edit().clear().commit()
    }
}

class CountdownReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.data?.lastPathSegment ?: return
        Countdown(context).finish(id)
    }
}
