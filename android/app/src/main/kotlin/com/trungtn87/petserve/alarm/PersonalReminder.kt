package com.trungtn87.petserve.alarm

import android.app.*
import android.content.*
import android.net.Uri
import android.os.Build
import android.provider.Settings
import org.json.JSONObject

/** Separate from wake-up missions, countdowns and finance notifications. */
class PersonalReminder(private val context: Context) {
    private val prefs = context.getSharedPreferences("personal_reminders", Context.MODE_PRIVATE)
    private val alarms = context.getSystemService(AlarmManager::class.java)
    private val notices = context.getSystemService(NotificationManager::class.java)
    private val channel = "personal_reminders"
    private fun token(id: String): PendingIntent {
        val intent = Intent(context, PersonalReminderReceiver::class.java)
            .setData(Uri.Builder().scheme("z-reminder").authority("once").appendPath(id).build())
        return PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_IMMUTABLE)
    }

    private fun allowed(): Boolean {
        if (!notices.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= 26) {
            notices.createNotificationChannel(NotificationChannel(channel, "Nhắc việc cá nhân", NotificationManager.IMPORTANCE_HIGH))
            return notices.getNotificationChannel(channel).importance != NotificationManager.IMPORTANCE_NONE
        }
        return true
    }

    private fun schedule(id: String, at: Long): Boolean {
        val exact = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()
        if (exact) alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, token(id))
        else alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, token(id))
        return exact
    }

    private fun entry(id: String) = prefs.getString(id, null)?.let { JSONObject(it) }

    fun list(): List<Map<String, Any>> = prefs.all.keys.mapNotNull { id ->
        val item = entry(id) ?: return@mapNotNull null
        mapOf("id" to id, "at" to item.getLong("at"), "title" to item.getString("title"))
    }.sortedBy { it["at"] as Long }

    fun put(args: JSONObject): String {
        val id = args.getString("id")
        val at = args.getLong("at")
        val title = args.getString("title").trim()
        require(id.isNotBlank() && title.length in 1..200)
        val previous = entry(id)
        if (previous != null && previous.getLong("at") == at && previous.getString("title") == title)
            return if (previous.optBoolean("exact")) "exact" else "approx"
        if (previous?.getLong("at") != (if (args.has("expected")) args.getLong("expected") else null)) return "changed"
        if (at <= System.currentTimeMillis()) return "past"
        if (!allowed()) return "blocked"
        val exact = schedule(id, at)
        val item = JSONObject().put("at", at).put("title", title).put("exact", exact)
        if (!prefs.edit().putString(id, item.toString()).commit()) {
            if (previous == null) alarms.cancel(token(id)) else schedule(id, previous.getLong("at"))
            prefs.edit().putString(id, previous?.toString()).apply()
            error("Không lưu được lịch.")
        }
        return if (exact) "exact" else "approx"
    }

    fun cancel(args: JSONObject): Boolean {
        val id = args.getString("id")
        if (entry(id)?.getLong("at") != args.getLong("expected")) return false
        alarms.cancel(token(id))
        return prefs.edit().remove(id).commit()
    }

    fun restore(id: String? = null) {
        for (key in if (id == null) prefs.all.keys.toList() else listOf(id)) {
            val item = entry(key) ?: continue
            val at = item.getLong("at")
            if (at > System.currentTimeMillis()) {
                schedule(key, at)
                continue
            }
            if (!allowed()) continue
            @Suppress("DEPRECATION")
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, channel)
                else Notification.Builder(context).setDefaults(Notification.DEFAULT_ALL)
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
            if (launch != null) builder.setContentIntent(PendingIntent.getActivity(context, 0, launch, PendingIntent.FLAG_IMMUTABLE))
            val title = item.getString("title")
            notices.notify(key, 4019, builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentTitle("Z nhắc bạn").setContentText(title)
                .setStyle(Notification.BigTextStyle().bigText(title))
                .setVisibility(Notification.VISIBILITY_PRIVATE).setAutoCancel(true)
                .setOnlyAlertOnce(true).setCategory(Notification.CATEGORY_REMINDER).build())
            prefs.edit().remove(key).commit()
        }
    }

    fun settings() {
        val intent = if (Build.VERSION.SDK_INT >= 26 && notices.areNotificationsEnabled() &&
            notices.getNotificationChannel(channel)?.importance == NotificationManager.IMPORTANCE_NONE)
            Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                .putExtra(Settings.EXTRA_CHANNEL_ID, channel)
        else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + context.packageName))
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}

class PersonalReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        PersonalReminder(context).restore(intent.data?.lastPathSegment)
    }
}
