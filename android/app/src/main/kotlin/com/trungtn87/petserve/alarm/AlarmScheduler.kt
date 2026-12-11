package com.trungtn87.petserve.alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import org.json.JSONObject
import java.util.Calendar

/** Native storage is the source of truth, including before Flutter starts. */
class AlarmScheduler(private val context: Context) {
    val prefs = context.getSharedPreferences("z_alarm", Context.MODE_PRIVATE)
    private val manager = context.getSystemService(AlarmManager::class.java)

    fun alarms(): List<JSONObject> = JSONObject(prefs.getString("alarms", "{}")!!).let { root ->
        root.keys().asSequence().map { root.getJSONObject(it) }.toList()
    }

    fun save(alarm: JSONObject) {
        val root = JSONObject(prefs.getString("alarms", "{}")!!)
        root.put(alarm.getString("id"), alarm)
        check(prefs.edit().putString("alarms", root.toString()).commit())
    }

    private fun pending(id: String) = PendingIntent.getBroadcast(context, 0,
        Intent(context, AlarmReceiver::class.java).setAction("com.petserve.ALARM")
            .setData(Uri.parse("petserve://alarm/${Uri.encode(id)}")).putExtra("id", id),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    fun schedule(alarm: JSONObject) {
        require(alarm.getString("id").isNotBlank())
        require(alarm.getLong("triggerAtMillis") > System.currentTimeMillis()) { "Giờ báo thức phải ở tương lai." }
        val old = alarms().find { it.getString("id") == alarm.getString("id") }
        register(alarm) // Permission failures must not create a phantom alarm.
        try { save(alarm.put("enabled", true)) } catch (e: Exception) {
            manager.cancel(pending(alarm.getString("id")))
            if (old?.optBoolean("enabled") == true) register(old)
            throw e
        }
    }

    private fun register(alarm: JSONObject) {
        val show = AlarmForegroundService.screenIntent(context)
        manager.setAlarmClock(AlarmManager.AlarmClockInfo(alarm.getLong("triggerAtMillis"), show), pending(alarm.getString("id")))
    }

    fun cancel(id: String, delete: Boolean = false) {
        manager.cancel(pending(id))
        val root = JSONObject(prefs.getString("alarms", "{}")!!)
        if (delete) root.remove(id) else root.optJSONObject(id)?.put("enabled", false)
        check(prefs.edit().putString("alarms", root.toString()).commit())
    }

    fun nextTrigger(alarm: JSONObject, now: Long = System.currentTimeMillis()): Long {
        val time = alarm.optString("time_hhmm", "")
        if (!Regex("(?:[01]\\d|2[0-3]):[0-5]\\d").matches(time)) return -1
        val days = alarm.optJSONArray("repeat_days")
        val parts = time.split(":").map { it.toInt() }
        for (offset in 0..7) {
            val c = Calendar.getInstance().apply {
                timeInMillis = now
                add(Calendar.DAY_OF_YEAR, offset)
                set(Calendar.HOUR_OF_DAY, parts[0]); set(Calendar.MINUTE, parts[1])
                set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
            }
            val weekday = (c.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1
            if (c.timeInMillis > now && (days == null || days.length() == 0 ||
                (0 until days.length()).any { days.getInt(it) == weekday })) return c.timeInMillis
        }
        return -1
    }

    fun consume(id: String): JSONObject? {
        val alarm = alarms().find { it.getString("id") == id && it.optBoolean("enabled") } ?: return null
        val fired = JSONObject(alarm.toString())
        val days = alarm.optJSONArray("repeat_days")
        if (days != null && days.length() > 0) {
            val next = nextTrigger(alarm)
            if (next > 0) schedule(alarm.put("triggerAtMillis", next)) else cancel(id)
        } else cancel(id)
        return fired
    }

    fun restore() {
        alarms().filter { it.optBoolean("enabled") }.forEach { alarm ->
            try {
                val next = if (alarm.optString("time_hhmm").isNotEmpty()) nextTrigger(alarm)
                    else alarm.getLong("triggerAtMillis")
                if (next > System.currentTimeMillis()) schedule(alarm.put("triggerAtMillis", next)) else cancel(alarm.getString("id"))
            } catch (_: SecurityException) { /* Re-register after exact-alarm permission is granted. */ }
        }
    }

    fun recoverActiveAfterBoot() {
        if (prefs.getString("active", null) == null) return
        val recovery = PendingIntent.getBroadcast(context, 7202,
            Intent(context, AlarmReceiver::class.java).setAction("com.petserve.RECOVER_ALARM"),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        try {
            // The subsequent exact-alarm broadcast may start a foreground service,
            // unlike starting mediaPlayback directly inside BOOT_COMPLETED.
            manager.setAlarmClock(AlarmManager.AlarmClockInfo(System.currentTimeMillis() + 2000, AlarmForegroundService.screenIntent(context)), recovery)
        } catch (_: SecurityException) { /* App launch can recover if exact access was revoked. */ }
    }
}
