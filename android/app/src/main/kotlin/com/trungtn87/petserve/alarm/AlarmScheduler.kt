package com.trungtn87.petserve.alarm

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.UserManager
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.Calendar

/** Native storage is the source of truth, including before Flutter starts. */
class AlarmScheduler(private val context: Context) {
    companion object {
        // Boot runs off the main thread. Serialize each read-modify-write across instances.
        private val scheduleLock = Any()
        private var clockChecked = false
    }

    private val device = if (Build.VERSION.SDK_INT >= 24) context.createDeviceProtectedStorageContext() else context
    val prefs = device.getSharedPreferences("z_alarm_runtime", Context.MODE_PRIVATE)
    val unlocked get() = Build.VERSION.SDK_INT < 24 || context.getSystemService(UserManager::class.java).isUserUnlocked
    private val privatePrefs get() = context.getSharedPreferences("z_alarm", Context.MODE_PRIVATE)
    private val manager = context.getSystemService(AlarmManager::class.java)
    private val scheduleFields = listOf("id", "time_hhmm", "repeat_days", "enabled", "triggerAtMillis", "targetDate", "revision", "missed")

    private fun minimal(alarm: JSONObject): JSONObject = JSONObject().apply {
        for (key in scheduleFields) if (alarm.has(key)) put(key, alarm.get(key))
        put("englishMission", alarm.optBoolean("englishMission", true))
        if (alarm.has("sessionId")) put("sessionId", alarm.getString("sessionId"))
    }

    init {
        synchronized(scheduleLock) { initialize() }
    }

    private fun initialize() {
        if (unlocked && !prefs.contains("alarms")) {
            val old = privatePrefs
            val root = JSONObject(old.getString("alarms", "{}")!!)
            for (id in root.keys().asSequence().toList()) {
                val alarm = minimal(root.getJSONObject(id))
                if (alarm.has("triggerAtMillis")) alarm.put("targetDate", dateOf(alarm.getLong("triggerAtMillis")))
                root.put(id, alarm)
            }
            val edit = prefs.edit().putString("alarms", root.toString())
            old.getString("active", null)?.let { edit.putString("active", minimal(JSONObject(it)).toString()) }
            val queue = JSONArray(old.getString("queue", "[]"))
            for (n in 0 until queue.length()) queue.put(n, minimal(queue.getJSONObject(n)))
            edit.putString("queue", queue.toString())
            old.getString("stage", null)?.let { edit.putString("stage", it) }
            for (key in listOf("deadline", "evaluationRemaining")) if (old.contains(key)) edit.putLong(key, old.getLong(key, 0))
            if (old.contains("deadline")) {
                val maximum = if (old.getString("stage", "") == "EVALUATING") 5000L else 60000L
                val left = (old.getLong("deadline", 0) - SystemClock.elapsedRealtime()).coerceIn(0L, maximum)
                edit.putLong("wallDeadline", System.currentTimeMillis() + left)
            }
            edit.putBoolean("fallback", old.getBoolean("fallback", false))
            check(edit.commit())
        }
        if (!clockChecked && prefs.contains("alarms")) {
            reconcileClock()
            clockChecked = true
        }
    }

    private fun records() = JSONObject(prefs.getString("alarms", "{}")!!)
    private fun details() = JSONObject(privatePrefs.getString("alarms", "{}")!!)
    fun hydrate(record: JSONObject, privateRows: JSONObject? = if (unlocked) details() else null): JSONObject {
        val result = privateRows?.optJSONObject(record.getString("id")) ?: JSONObject()
        for (key in record.keys()) result.put(key, record.get(key))
        // Only active sessions need a default here. Leave legacy schedule rows intact.
        if (record.has("sessionId") && !record.has("englishMission")) result.put("englishMission", true)
        return result
    }
    fun alarms(): List<JSONObject> = records().let { root ->
        val privateRows = if (unlocked) details() else null
        root.keys().asSequence().map { hydrate(root.getJSONObject(it), privateRows) }.toList()
    }

    fun portableAlarms() = synchronized(scheduleLock) {
        check(unlocked)
        alarms().sortedBy { it.getString("id") }.map { alarm ->
            val copy = JSONObject()
            for (key in listOf("id", "label", "time_hhmm", "repeat_days", "triggerAtMillis", "enabled", "englishMission")) {
                if (alarm.has(key)) copy.put(key, alarm.get(key))
            }
            copy
        }
    }

    fun importDisabled(rows: JSONArray) = synchronized(scheduleLock) {
        check(unlocked && records().length() == 0 && !prefs.contains("active"))
        val privateRows = JSONObject()
        val publicRows = JSONObject()
        for (i in 0 until rows.length()) {
            val source = rows.getJSONObject(i)
            val id = source.getString("id")
            val time = source.getString("time_hhmm")
            val repeat = source.getJSONArray("repeat_days")
            val trigger = source.getLong("triggerAtMillis")
            require(id.isNotBlank() && !publicRows.has(id) && trigger > 0)
            require(time.matches(Regex("(?:[01][0-9]|2[0-3]):[0-5][0-9]")))
            require(repeat.length() <= 7 && (0 until repeat.length()).all { repeat.get(it) is Int && repeat.getInt(it) in 1..7 })
            val alarm = JSONObject().put("id", id).put("time_hhmm", time).put("repeat_days", repeat)
                .put("label", source.optString("label")).put("englishMission", source.optBoolean("englishMission", true))
                .put("triggerAtMillis", trigger).put("targetDate", dateOf(trigger))
                .put("enabled", false).put("missed", false).put("revision", 1L)
            privateRows.put(id, alarm)
            publicRows.put(id, minimal(alarm))
        }
        val previous = privatePrefs.getString("alarms", null)
        try {
            check(privatePrefs.edit().putString("alarms", privateRows.toString()).commit())
            check(prefs.edit().putString("alarms", publicRows.toString()).commit())
        } catch (failure: Exception) {
            privatePrefs.edit().putString("alarms", previous).commit()
            prefs.edit().putString("alarms", "{}").commit()
            throw failure
        }
    }

    private fun dateOf(time: Long) = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(java.util.Date(time))

    // The same ID always replaces the same PendingIntent. A revision guards concurrent editors.
    private fun update(alarm: JSONObject, enabled: Boolean, saveDetails: Boolean = false) {
        val id = alarm.getString("id")
        val root = records()
        val old = root.optJSONObject(id)
        alarm.put("enabled", enabled).put("revision", (old?.optLong("revision") ?: 0L) + 1)
        if ((alarm.optJSONArray("repeat_days")?.length() ?: 0) == 0 && !alarm.has("targetDate"))
            alarm.put("targetDate", dateOf(alarm.getLong("triggerAtMillis")))
        val previousRecords = root.toString()
        val previousDetails = if (saveDetails) privatePrefs.getString("alarms", "{}") else null
        try {
            if (enabled) register(alarm) else manager.cancel(pending(id))
            if (saveDetails) check(privatePrefs.edit().putString("alarms", details().put(id, alarm).toString()).commit())
            check(prefs.edit().putString("alarms", root.put(id, minimal(alarm)).toString()).commit())
        } catch (error: Exception) {
            prefs.edit().putString("alarms", previousRecords).commit()
            if (previousDetails != null) privatePrefs.edit().putString("alarms", previousDetails).commit()
            if (old?.optBoolean("enabled") == true) runCatching { register(old) } else manager.cancel(pending(id))
            throw error
        }
    }

    private fun checkRevision(id: String, expected: Long) {
        val current = records().optJSONObject(id)
        check(current != null && current.optLong("revision") == expected) { "Lịch đã thay đổi. Hãy tải lại trước khi sửa." }
    }

    fun edit(changes: JSONObject) = synchronized(scheduleLock) {
        val id = changes.getString("id")
        checkRevision(id, changes.getLong("expectedRevision"))
        val old = hydrate(records().getJSONObject(id))
        for (key in listOf("label", "repeat_days", "time_hhmm")) old.put(key, changes.get(key))
        if (changes.has("englishMission")) old.put("englishMission", changes.getBoolean("englishMission"))
        val next = changes.getLong("triggerAtMillis")
        // A label-only edit must not move the date of a one-shot alarm.
        val previous = records().getJSONObject(id)
        val changedTime = old.optString("time_hhmm") != previous.optString("time_hhmm") ||
            old.optJSONArray("repeat_days")?.toString() != previous.optJSONArray("repeat_days")?.toString()
        if (changedTime) {
            require(next > System.currentTimeMillis()) { "Giờ báo thức phải ở tương lai." }
            old.put("triggerAtMillis", next).put("targetDate", dateOf(next)).put("missed", false)
        }
        update(old, old.getBoolean("enabled"), true)
    }

    private fun pending(id: String, occurrence: Long = 0) = PendingIntent.getBroadcast(context, 0,
        Intent(context, AlarmReceiver::class.java).setAction("com.petserve.ALARM")
            .setData(Uri.parse("petserve://alarm/${Uri.encode(id)}")).putExtra("id", id).putExtra("occurrence", occurrence),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    fun schedule(alarm: JSONObject) = synchronized(scheduleLock) {
        require(alarm.getString("id").isNotBlank())
        require(alarm.getLong("triggerAtMillis") > System.currentTimeMillis()) { "Giờ báo thức phải ở tương lai." }
        if (alarm.has("expectedRevision")) checkRevision(alarm.getString("id"), alarm.getLong("expectedRevision"))
        alarm.remove("expectedRevision")
        alarm.put("targetDate", dateOf(alarm.getLong("triggerAtMillis"))).put("missed", false)
        update(alarm, true, true)
    }

    private fun register(alarm: JSONObject) {
        val show = AlarmForegroundService.screenIntent(context)
        manager.setAlarmClock(AlarmManager.AlarmClockInfo(alarm.getLong("triggerAtMillis"), show), pending(alarm.getString("id"), alarm.getLong("triggerAtMillis")))
    }

    fun cancel(id: String, delete: Boolean = false, expectedRevision: Long? = null): Unit = synchronized(scheduleLock) {
        if (expectedRevision != null) checkRevision(id, expectedRevision)
        val root = records()
        val old = root.optJSONObject(id) ?: return
        if (!delete) { update(old, false); return }
        val previousRecords = root.toString()
        val previousDetails = if (unlocked) details().toString() else null
        try {
            manager.cancel(pending(id))
            root.remove(id)
            if (previousDetails != null) {
                val privateRows = JSONObject(previousDetails)
                privateRows.remove(id)
                check(privatePrefs.edit().putString("alarms", privateRows.toString()).commit())
            }
            check(prefs.edit().putString("alarms", root.toString()).commit())
        } catch (error: Exception) {
            prefs.edit().putString("alarms", previousRecords).commit()
            if (previousDetails != null) privatePrefs.edit().putString("alarms", previousDetails).commit()
            if (old.optBoolean("enabled")) runCatching { register(old) }
            throw error
        }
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

    fun consume(id: String, occurrence: Long): Boolean = synchronized(scheduleLock) {
        val root = records()
        val alarm = root.optJSONObject(id) ?: return false
        if (!alarm.optBoolean("enabled") || (occurrence != 0L && occurrence != alarm.getLong("triggerAtMillis"))) return false
        if (System.currentTimeMillis() < alarm.getLong("triggerAtMillis")) {
            try { register(alarm) } catch (_: SecurityException) { /* Restore on grant, never ring early. */ }
            return false
        }
        val next = if ((alarm.optJSONArray("repeat_days")?.length() ?: 0) > 0) nextTrigger(alarm) else -1
        if (next < 0 && System.currentTimeMillis() - alarm.getLong("triggerAtMillis") > 600000) {
            update(alarm.put("missed", true), false)
            return false
        }
        val queue = JSONArray(prefs.getString("queue", "[]"))
        queue.put(minimal(alarm))
        alarm.put("enabled", next > 0).put("revision", alarm.optLong("revision") + 1)
        if (next > 0) alarm.put("triggerAtMillis", next)
        check(prefs.edit().putString("alarms", root.toString()).putString("queue", queue.toString()).commit())
        if (next > 0) try { register(alarm) } catch (_: SecurityException) { /* restore on grant */ }
        true
    }

    fun restore() {
        val now = System.currentTimeMillis()
        for (id in records().keys()) {
            try {
                restoreOne(id, now)
            } catch (error: Exception) {
                Log.w("AlarmScheduler", "RESTORE_SKIPPED ${error.javaClass.simpleName}")
            }
        }
    }

    private fun restoreOne(id: String, now: Long) = synchronized(scheduleLock) {
        // The alarm may have been edited, consumed or deleted since we read the IDs.
        val alarm = records().optJSONObject(id) ?: return@synchronized
        if (!alarm.optBoolean("enabled")) return@synchronized
        check(alarm.getString("id") == id)
        val old = alarm.getLong("triggerAtMillis")
        val hhmm = alarm.optString("time_hhmm")
        val target = alarm.optString("targetDate", dateOf(old))
        val next = when {
            hhmm.isEmpty() -> old
            (alarm.optJSONArray("repeat_days")?.length() ?: 0) > 0 -> nextTrigger(alarm, now)
            else -> SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.US).parse("$target $hhmm")!!.time
        }
        when {
            next > now -> update(alarm.put("triggerAtMillis", next), true)
            now - next <= 600000 -> update(alarm.put("targetDate", target).put("triggerAtMillis", next), true)
            else -> update(alarm.put("missed", true), false)
        }
    }

    fun reconcileClock(): Unit = synchronized(scheduleLock) {
        val boot = Settings.Global.getInt(context.contentResolver, "boot_count", -1)
        if (prefs.getInt("boot", -2) == boot) return
        val edit = prefs.edit().putInt("boot", boot)
        if (prefs.contains("deadline")) {
            val remaining = prefs.getLong("wallDeadline", 0) - System.currentTimeMillis()
            edit.putLong("deadline", SystemClock.elapsedRealtime() + remaining.coerceAtLeast(0))
            if (remaining <= 0) {
                val grace = prefs.getLong("evaluationRemaining", 0) + remaining
                if (prefs.getString("stage", "") == "EVALUATING" && grace > 0) {
                    edit.putString("stage", "OFFLINE_FALLBACK").putBoolean("fallback", true)
                        .putLong("deadline", SystemClock.elapsedRealtime() + grace)
                        .putLong("wallDeadline", System.currentTimeMillis() + grace)
                } else edit.putString("stage", "RINGING").remove("deadline").remove("wallDeadline")
            }
        }
        check(edit.commit())
    }

    fun recoverActiveAfterBoot() {
        if (prefs.getString("active", null) == null && JSONArray(prefs.getString("queue", "[]")).length() == 0) return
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
