package com.trungtn87.petserve.tasks

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import android.os.Build
import android.provider.Settings
import com.trungtn87.petserve.MainActivity
import com.trungtn87.petserve.alarm.PersonalReminderReceiver
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.util.concurrent.Executors

internal class TaskReminders(private val context: Context, private val clock: () -> Long = System::currentTimeMillis) {
    companion object {
        // All native mutations and Android deliveries use this process-wide queue.
        val worker = Executors.newSingleThreadExecutor()
        const val OPEN_TASKS = "com.petserve.OPEN_TASKS"
        private const val CHANNEL = "z_tasks"
        private const val MISSED_CHANNEL = "z_tasks_missed"
        private const val NOTICE = 4020
    }

    private val alarms get() = context.getSystemService(AlarmManager::class.java)
    private val notices get() = context.getSystemService(NotificationManager::class.java)
    private val helper = TaskDatabase(context)
    private val db get() = helper.writableDatabase
    private val legacy = context.getSharedPreferences("personal_reminders", Context.MODE_PRIVATE)
    private val summary = context.getSharedPreferences("z_task_notifications", Context.MODE_PRIVATE)
    private val joined = """SELECT t.*, r.rule, r.local_time, r.zone, r.rule_day, r.rule_month,
        r.leap_march, r.next_at, r.registration FROM tasks t JOIN reminders r ON t.id=r.task_id"""

    fun close() = helper.close()

    private fun token(authority: String, id: String? = null, occurrence: Long? = null, version: Long? = null): PendingIntent {
        val uri = Uri.Builder().scheme("z-reminder").authority(authority)
        id?.let { uri.appendPath(it) }
        occurrence?.let { uri.appendPath(it.toString()) }
        version?.let { uri.appendPath(it.toString()) }
        return PendingIntent.getBroadcast(context, 0,
            Intent(context, PersonalReminderReceiver::class.java).setData(uri.build()),
            PendingIntent.FLAG_IMMUTABLE)
    }

    private fun open(missed: Boolean): PendingIntent = PendingIntent.getActivity(context, if (missed) 2 else 1,
        Intent(context, MainActivity::class.java).setAction(OPEN_TASKS)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra("missed", missed), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    private fun channels() {
        if (Build.VERSION.SDK_INT >= 26) {
            notices.createNotificationChannel(NotificationChannel(CHANNEL, "Việc và nhắc lặp", NotificationManager.IMPORTANCE_HIGH))
            notices.createNotificationChannel(NotificationChannel(MISSED_CHANNEL, "Nhắc đã lỡ", NotificationManager.IMPORTANCE_LOW).apply {
                setSound(null, null)
                enableVibration(false)
            })
        }
    }

    private fun allowed(channel: String): Boolean = notices.areNotificationsEnabled() &&
        (Build.VERSION.SDK_INT < 26 || notices.getNotificationChannel(channel)?.importance != NotificationManager.IMPORTANCE_NONE)

    private fun recurrence(args: JSONObject, at: Long, zone: ZoneId): Recurrence {
        val local = Instant.ofEpochMilli(at).atZone(zone)
        val rule = args.optString("rule", "once")
        return Recurrence(rule, LocalTime.parse(args.optString("localTime", local.toLocalTime().toString())),
            zone, args.optInt("ruleDay", if (rule == "weekly") local.dayOfWeek.value else local.dayOfMonth),
            args.optInt("ruleMonth", local.monthValue), args.optBoolean("leapMarch"))
    }

    private fun Map<String, Any?>.recurrence() = Recurrence(
        this["rule"] as String, LocalTime.parse(this["local_time"] as String), ZoneId.of(this["zone"] as String),
        (this["rule_day"] as Long).toInt(), (this["rule_month"] as Long).toInt(), this["leap_march"] == 1L,
    )

    private fun insert(id: String, title: String, note: String, source: String, at: Long, recurrence: Recurrence) {
        val now = clock()
        db.insertOrThrow("tasks", null, values("id" to id, "title" to title, "note" to note, "due_at" to at,
            "source" to source, "created_at" to now, "updated_at" to now))
        db.insertOrThrow("reminders", null, values("id" to id, "task_id" to id, "rule" to recurrence.rule,
            "local_time" to recurrence.time.toString(), "zone" to recurrence.zone.id, "rule_day" to recurrence.day,
            "rule_month" to recurrence.month, "leap_march" to if (recurrence.march) 1 else 0, "next_at" to at))
    }

    private fun migrate() {
        for ((key, raw) in legacy.all) {
            val old = runCatching { JSONObject(raw as String) }.getOrNull() ?: continue
            val at = old.optLong("at")
            val title = old.optString("title")
            if (at <= 0L || title.isBlank()) continue
            val id = "legacy:$key"
            db.atomic {
                if (db.rows("SELECT id FROM tasks WHERE id=?", id).isEmpty()) {
                    insert(id, title, "", "1.3.4", at, recurrence(JSONObject(), at, ZoneId.systemDefault()))
                }
            }
            val saved = db.rows("$joined WHERE t.id=? AND t.source='1.3.4' AND r.id=?", id, id)
            if (saved.singleOrNull()?.let { it["title"] == title && it["due_at"] == at } == true) {
                alarms.cancel(token("once", key))
                check(legacy.edit().remove(key).commit())
            }
        }
    }

    fun prepare(restore: Boolean = false): String {
        channels()
        migrate()
        collect()
        val mode = register()
        publish(restore)
        return mode
    }

    fun list(): List<Map<String, Any?>> {
        prepare()
        return db.rows("""$joined WHERE t.status='active' ORDER BY t.due_at""").map {
            it + ("at" to it["due_at"])
        }
    }

    fun put(args: JSONObject): String {
        prepare()
        val id = args.getString("id")
        val title = args.getString("title").trim()
        val note = args.optString("note")
        require(id.isNotBlank() && title.length in 1..200 && note.length <= 2000)
        val requested = args.getLong("at")
        val old = db.rows("$joined WHERE t.id=?", id).firstOrNull()
        if (old != null && !args.has("version") && !args.has("expected")) {
            if (old["title"] != title || old["status"] != "active") return "changed"
            return old["registration"] as String
        }
        if (old != null && !matches(old, args)) return "changed"
        if (old == null && (args.has("version") || args.has("expected"))) return "changed"
        if (old != null && args.optBoolean("keepSchedule")) {
            if (!updateTask(id, old["version"] as Long, values("title" to title, "note" to note))) return "changed"
            return prepare()
        }
        val zone = ZoneId.of(args.optString("zone", old?.get("zone") as? String ?: ZoneId.systemDefault().id))
        val repeat = recurrence(args, requested, zone)
        val now = clock()
        val at = if (repeat.rule == "once") {
            if (args.has("wallDate")) LocalDate.parse(args.getString("wallDate"))
                .atTime(repeat.time).atZone(zone).toInstant().toEpochMilli() else requested
        }
            else repeat.next(if (args.has("anchor")) maxOf(now, args.getLong("anchor") - 1) else now)!!
        if (at <= now) return "past"
        db.atomic {
            if (old == null) {
                insert(id, title, note, "local", at, repeat)
            } else {
                check(updateTask(id, old["version"] as Long, values("title" to title, "note" to note, "due_at" to at)))
                val reminder = db.rows("SELECT version FROM reminders WHERE id=?", id).single()
                val version = reminder["version"] as Long
                check(db.update("reminders", values("rule" to repeat.rule, "local_time" to repeat.time.toString(),
                    "zone" to zone.id, "rule_day" to repeat.day, "rule_month" to repeat.month,
                    "leap_march" to if (repeat.march) 1 else 0, "next_at" to at, "registration" to "pending",
                    "version" to version + 1), "id=? AND version=?", arrayOf(id, version.toString())) == 1)
                db.execSQL("""UPDATE occurrences SET status='cancelled', version=version+1
                    WHERE reminder_id=? AND status IN ('snoozed','pending','posted','missed')""", arrayOf(id))
            }
        }
        return prepare()
    }

    private fun matches(row: Map<String, Any?>, args: JSONObject) = row["status"] == "active" &&
        if (args.has("version")) row["version"] == args.getLong("version")
        else args.has("expected") && row["due_at"] == args.getLong("expected")

    private fun updateTask(id: String, version: Long, fields: android.content.ContentValues): Boolean {
        fields.put("version", version + 1)
        fields.put("updated_at", clock())
        return db.update("tasks", fields, "id=? AND version=? AND status='active'", arrayOf(id, version.toString())) == 1
    }

    fun change(args: JSONObject, action: String): Boolean {
        prepare()
        val id = args.getString("id")
        val row = db.rows("$joined WHERE t.id=?", id).firstOrNull() ?: return false
        if (!matches(row, args)) return false
        val done = db.atomic {
            if (action == "stop") stop(row, "cancelled")
            else if (args.optBoolean("upcoming")) applyUpcoming(row, action, args.optInt("minutes", 15))
            else {
                val selected = if (args.has("occurrence"))
                    occurrence(id, args.getLong("occurrence"))
                else db.rows("""SELECT * FROM occurrences WHERE reminder_id=?
                    AND status IN ('posted','pending','missed','snoozed') ORDER BY scheduled_at LIMIT 1""", id).firstOrNull()
                if (args.has("occurrence") && selected == null) return@atomic false
                if (selected != null) applyOccurrence(row, selected, action, args.optInt("minutes", 15))
                else applyUpcoming(row, action, args.optInt("minutes", 15))
            }
        }
        if (done) prepare()
        return done
    }

    private fun stop(row: Map<String, Any?>, status: String): Boolean {
        val id = row["id"] as String
        if (!updateTask(id, row["version"] as Long, values("status" to status))) return false
        db.execSQL("UPDATE reminders SET next_at=NULL, registration='inactive', version=version+1 WHERE id=?", arrayOf(id))
        db.execSQL("""UPDATE occurrences SET status='cancelled', version=version+1
            WHERE reminder_id=? AND status IN ('snoozed','pending','posted','missed')""", arrayOf(id))
        return true
    }

    private fun occurrence(id: String, at: Long) = db.rows(
        "SELECT * FROM occurrences WHERE reminder_id=? AND scheduled_at=?", id, at).firstOrNull()

    private fun insertOccurrence(id: String, at: Long, fire: Long, status: String) {
        db.insertWithOnConflict("occurrences", null, values("reminder_id" to id, "scheduled_at" to at,
            "fire_at" to fire, "status" to status), SQLiteDatabase.CONFLICT_IGNORE)
    }

    private fun applyUpcoming(row: Map<String, Any?>, action: String, minutes: Int): Boolean {
        val id = row["id"] as String
        val at = row["next_at"] as? Long ?: return false
        insertOccurrence(id, at, at, "pending")
        advance(id, at, row.recurrence().next(at))
        return applyOccurrence(row, occurrence(id, at)!!, action, minutes)
    }

    private fun applyOccurrence(row: Map<String, Any?>, item: Map<String, Any?>, action: String, minutes: Int): Boolean {
        if (item["status"] !in listOf("posted", "pending", "snoozed", "missed")) return false
        require(action == "done" || (action == "snooze" && minutes > 0))
        val id = row["id"] as String
        val at = item["scheduled_at"] as Long
        val version = item["version"] as Long
        val previousFire = item["fire_at"] as Long
        val fire = if (action == "done") previousFire else maxOf(clock(), previousFire) + minutes * 60_000L
        val status = if (action == "done") "done" else "snoozed"
        if (db.update("occurrences", values("status" to status, "fire_at" to fire, "version" to version + 1),
                "reminder_id=? AND scheduled_at=? AND version=?", arrayOf(id, at.toString(), version.toString())) != 1) return false
        if (action == "done" && row["rule"] == "once") return stop(row, "done")
        return updateTask(id, row["version"] as Long, values("due_at" to (activeDue(id) ?: at)))
    }

    fun notification(action: String, id: String, at: Long, version: Long) {
        prepare()
        val row = db.rows("$joined WHERE t.id=? AND t.status='active'", id).firstOrNull() ?: return
        val item = occurrence(id, at) ?: return
        if (item["status"] != "posted" || item["version"] != version) return
        db.atomic { applyOccurrence(row, item, action, 15) }
        prepare()
    }

    private fun advance(id: String, from: Long, next: Long?) {
        db.execSQL("UPDATE reminders SET next_at=?, version=version+1 WHERE id=? AND next_at=?", arrayOf<Any?>(next, id, from))
    }

    private fun activeDue(id: String): Long? = db.rows("""SELECT MIN(at) AS at FROM (
        SELECT next_at AS at FROM reminders WHERE id=? UNION ALL
        SELECT fire_at AS at FROM occurrences WHERE reminder_id=? AND status IN ('snoozed','pending','posted','missed')
        )""", id, id).single()["at"] as? Long

    private fun collect() {
        val now = clock()
        db.atomic {
            for (row in db.rows("$joined WHERE t.status='active' AND r.next_at<=?", now)) {
                val id = row["id"] as String
                val start = row["next_at"] as Long
                val repeat = row.recurrence()
                var at: Long? = start
                while (at != null && at <= now) {
                    insertOccurrence(id, at, at, deliveryState(at, now))
                    at = repeat.next(at)
                }
                advance(id, start, at)
                val due = activeDue(id)
                if (due != row["due_at"]) updateTask(id, row["version"] as Long, values("due_at" to due))
            }
            db.execSQL("""UPDATE occurrences SET status=CASE WHEN fire_at<=? THEN 'missed' ELSE 'pending' END
                WHERE status IN ('snoozed','pending') AND fire_at<=? AND (status='snoozed' OR fire_at<=?)""",
                arrayOf(now - 30 * 60_000L, now, now - 30 * 60_000L))
        }
    }

    private fun register(): String {
        val next = db.rows("""SELECT MIN(at) AS at FROM (
            SELECT next_at AS at FROM reminders UNION ALL SELECT fire_at AS at FROM occurrences WHERE status='snoozed'
            )""").single()["at"] as? Long
        val pending = token("tasks")
        var exact = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()
        if (next == null) alarms.cancel(pending)
        else {
            if (exact) try {
                alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, pending)
            } catch (_: SecurityException) {
                exact = false
            }
            if (!exact) alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, pending)
        }
        val mode = if (!allowed(CHANNEL)) "blocked" else if (exact) "exact" else "approx"
        db.execSQL("""UPDATE reminders SET registration=?, version=version+1
            WHERE registration!='inactive' AND registration!=?""", arrayOf(mode, mode))
        return mode
    }

    @Suppress("DEPRECATION")
    private fun builder(channel: String): Notification.Builder =
        (if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, channel) else Notification.Builder(context)
            .setDefaults(if (channel == CHANNEL) Notification.DEFAULT_ALL else 0))
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm).setVisibility(Notification.VISIBILITY_PRIVATE)
            .setAutoCancel(true).setOnlyAlertOnce(true).setCategory(Notification.CATEGORY_REMINDER)

    private fun publish(restore: Boolean) {
        for (notice in notices.activeNotifications) {
            val tag = notice.tag ?: continue
            if (notice.id != NOTICE || !tag.startsWith("task:")) continue
            val id = tag.substringAfter("task:").substringBeforeLast(':')
            val at = tag.substringAfterLast(':').toLong()
            if (occurrence(id, at)?.get("status") !in listOf("posted", "pending")) notices.cancel(tag, NOTICE)
        }
        if (allowed(CHANNEL)) for (row in db.rows("""SELECT o.*,t.title FROM occurrences o
            JOIN tasks t ON o.reminder_id=t.id WHERE o.status='pending' AND t.status='active'""")) {
            val id = row["reminder_id"] as String
            val at = row["scheduled_at"] as Long
            val version = row["version"] as Long
            val title = row["title"] as String
            notices.notify("task:$id:$at", NOTICE, builder(CHANNEL).setContentTitle("Z nhắc bạn")
                .setContentText(title).setStyle(Notification.BigTextStyle().bigText(title)).setContentIntent(open(false))
                .addAction(Notification.Action.Builder(null, "Hoãn", token("snooze", id, at, version)).build())
                .addAction(Notification.Action.Builder(null, "Xong", token("done", id, at, version)).build()).build())
            db.execSQL("UPDATE occurrences SET status='posted' WHERE reminder_id=? AND scheduled_at=? AND version=?",
                arrayOf<Any>(id, at, version))
        }
        val count = db.rows("SELECT COUNT(*) AS count FROM occurrences WHERE status='missed'").single()["count"] as Long
        if (count == 0L) {
            notices.cancel("missed", NOTICE)
            if (summary.contains("count")) summary.edit().remove("count").apply()
        } else if (allowed(MISSED_CHANNEL) && (restore || summary.getLong("count", 0L) != count)) {
            notices.notify("missed", NOTICE, builder(MISSED_CHANNEL)
                .setContentTitle("Bạn đã lỡ $count nhắc").setContentIntent(open(true)).build())
            summary.edit().putLong("count", count).apply()
        }
    }

    fun settings() {
        channels()
        val intent = if (Build.VERSION.SDK_INT >= 26 && notices.areNotificationsEnabled())
            Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                .putExtra(Settings.EXTRA_CHANNEL_ID, CHANNEL)
        else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + context.packageName))
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}
