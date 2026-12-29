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
import android.os.SystemClock
import com.trungtn87.petserve.alarm.AlarmForegroundService
import com.trungtn87.petserve.alarm.AlarmScheduler
import com.trungtn87.petserve.alarm.RingItem
import com.trungtn87.petserve.alarm.RingService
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
        // Snapshots, mutations and Android deliveries share this process-wide queue.
        val worker = Executors.newSingleThreadExecutor()
        const val OPEN_TASKS = "com.petserve.OPEN_TASKS"
        private const val CHANNEL = "z_tasks"
        private const val LEGACY_CHANNEL = "personal_reminders"
        private const val MISSED_CHANNEL = "z_tasks_missed"
        private const val ADVANCE_CHANNEL = "z_tasks_advance"
        private const val NOTICE = 4020
        private const val MAX_OCCURRENCES = 366

        fun openSettings(context: Context) {
            val notices = context.getSystemService(NotificationManager::class.java)
            channels(notices)
            val intent = if (Build.VERSION.SDK_INT >= 26 && notices.areNotificationsEnabled())
                Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                    .putExtra(Settings.EXTRA_CHANNEL_ID, CHANNEL)
            else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + context.packageName))
            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }

        private fun channels(notices: NotificationManager) {
            if (Build.VERSION.SDK_INT < 26) return
            if (notices.getNotificationChannel(LEGACY_CHANNEL) != null) {
                notices.deleteNotificationChannel(LEGACY_CHANNEL)
            }
            notices.createNotificationChannel(NotificationChannel(CHANNEL, "Việc và nhắc lặp", NotificationManager.IMPORTANCE_HIGH))
            notices.createNotificationChannel(NotificationChannel(ADVANCE_CHANNEL, "Nhắc trước ngày", NotificationManager.IMPORTANCE_DEFAULT))
            notices.createNotificationChannel(NotificationChannel(MISSED_CHANNEL, "Nhắc đã lỡ", NotificationManager.IMPORTANCE_LOW).apply {
                setSound(null, null)
                enableVibration(false)
            })
        }
    }

    private val alarms get() = context.getSystemService(AlarmManager::class.java)
    private val notices get() = context.getSystemService(NotificationManager::class.java)
    private val helper = TaskDatabase.getInstance(context)
    private val db get() = helper.writableDatabase
    private val legacy = context.getSharedPreferences("personal_reminders", Context.MODE_PRIVATE)
    private val summary = context.getSharedPreferences("z_task_notifications", Context.MODE_PRIVATE)
    private val fields = """t.*, r.rule, r.local_time, r.zone, r.rule_day, r.rule_month,
        r.leap_march, r.calendar, r.advance_days, r.next_at, r.registration, r.ring"""
    private val joined = "SELECT $fields FROM tasks t JOIN reminders r ON t.id=r.task_id"
    private val activeFields = """$fields, (
        SELECT scheduled_at FROM occurrences WHERE reminder_id=r.id
            AND r.rule='once' AND status='missed' LIMIT 1
        ) AS one_shot_missed_at"""

    private val activeSchedule = """SELECT task_id, next_at AS at, next_at AS scheduled_at, NULL AS occurrence_status
        FROM reminders WHERE next_at IS NOT NULL
        UNION ALL SELECT reminder_id, fire_at, scheduled_at, status FROM occurrences
        WHERE status IN ('snoozed','pending','posted')"""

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

    private fun allowed(channel: String): Boolean = notices.areNotificationsEnabled() &&
        (Build.VERSION.SDK_INT < 26 || notices.getNotificationChannel(channel)?.importance != NotificationManager.IMPORTANCE_NONE)

    private fun recurrence(args: JSONObject, at: Long, zone: ZoneId): Recurrence {
        val local = Instant.ofEpochMilli(at).atZone(zone)
        val rule = args.optString("rule", "once")
        val defaultTime = local.toLocalTime().truncatedTo(java.time.temporal.ChronoUnit.SECONDS).toString()
        return Recurrence(rule, LocalTime.parse(args.optString("localTime", defaultTime)),
            zone, args.optInt("ruleDay", if (rule == "weekly") local.dayOfWeek.value else local.dayOfMonth),
            args.optInt("ruleMonth", local.monthValue), args.optBoolean("leapMarch"), args.optString("calendar", "solar"))
    }

    private fun Map<String, Any?>.recurrence() = Recurrence(
        this["rule"] as String, LocalTime.parse(this["local_time"] as String), ZoneId.of(this["zone"] as String),
        (this["rule_day"] as Long).toInt(), (this["rule_month"] as Long).toInt(), this["leap_march"] == 1L,
        this["calendar"] as String,
    )

    private fun Recurrence.advances(args: JSONObject, old: Map<String, Any?>?): String {
        val defaults = when {
            rule == "yearly" -> "7,1"
            calendar == "lunar" -> "1"
            else -> return ""
        }
        if (!args.has("advanceDays")) {
            return if (old != null && old["rule"] == rule && old["calendar"] == calendar)
                old["advance_days"] as? String ?: defaults else defaults
        }
        val days = args.getJSONArray("advanceDays")
        require(days.length() <= 3)
        return (0 until days.length()).map { days.getInt(it).also { day -> require(day in 0..30) } }
            .distinct().sortedDescending().joinToString(",")
    }

    private fun insert(id: String, title: String, note: String, source: String, at: Long, recurrence: Recurrence, advances: String = "") {
        val now = clock()
        db.insertOrThrow("tasks", null, values("id" to id, "title" to title, "note" to note, "due_at" to at,
            "source" to source, "created_at" to now, "updated_at" to now))
        db.insertOrThrow("reminders", null, values("id" to id, "task_id" to id, "rule" to recurrence.rule,
            "local_time" to recurrence.time.toString(), "zone" to recurrence.zone.id, "rule_day" to recurrence.day,
            "calendar" to recurrence.calendar, "advance_days" to advances, "advance_from" to now,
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

    // The regular startup migration owns older reminders. Until it finishes,
    // the database alone is neither a complete snapshot nor an empty target.
    fun memorySnapshot(): Map<String, List<Map<String, Any?>>> {
        check(legacy.all.isEmpty())
        return TaskArchive.read(db)
    }

    fun restoreMemory(data: Map<*, *>): String {
        check(legacy.all.isEmpty())
        TaskArchive.restore(db, data)
        return runCatching { prepare(restore = true) }.getOrDefault("blocked")
    }

    fun prepare(restore: Boolean = false): String {
        channels(notices)
        migrate()
        collect()
        val mode = register(advanceNotices())
        publish(restore)
        return mode
    }

    fun list(): List<Map<String, Any?>> {
        prepare()
        return db.rows("""SELECT $activeFields FROM tasks t JOIN reminders r ON t.id=r.task_id
            WHERE t.status='active' ORDER BY t.due_at""")
            .map { it.withWallTime() + ("at" to it["due_at"]) }
    }

    private fun Map<String, Any?>.withWallTime(): Map<String, Any?> {
        val at = (this["next_at"] ?: this["due_at"]) as Long
        val wall = Instant.ofEpochMilli(at).atZone(ZoneId.of(this["zone"] as String))
        return this + mapOf("wallDate" to wall.toLocalDate().toString(),
            "wallTime" to wall.toLocalTime().withSecond(0).withNano(0).toString())
    }

    fun loadTasksSnapshot(): Map<String, Any> {
        val mode = prepare()
        // The screen acts on individual occurrences. Keep the original key even after snoozing.
        val active = db.rows("""SELECT $activeFields, s.scheduled_at, s.at AS fire_at, s.occurrence_status
            FROM tasks t JOIN reminders r ON t.id=r.task_id
            LEFT JOIN ($activeSchedule) s ON s.task_id=t.id
            WHERE t.status='active' ORDER BY COALESCE(s.at, t.due_at)""").map { it.withWallTime() }
        val (done, missed) = db.rows("""SELECT $fields, o.scheduled_at, o.fire_at, o.status AS occurrence_status
            FROM occurrences o JOIN reminders r ON o.reminder_id=r.id
            JOIN tasks t ON r.task_id=t.id
            WHERE o.status IN ('done','missed') ORDER BY o.scheduled_at DESC""")
            .partition { it["occurrence_status"] == "done" }
        return mapOf("active" to active, "done" to done, "missed" to missed, "mode" to mode)
    }

    fun put(args: JSONObject): String {
        prepare()
        val id = args.getString("id")
        val title = args.getString("title").trim()
        val note = args.optString("note")
        require(id.isNotBlank() && title.length in 1..200 && note.length <= 2000)
        val requested = args.getLong("at")
        val old = db.rows("$joined WHERE t.id=?", id).firstOrNull()
        val ring = if (args.has("ring")) {
            if (args.optBoolean("ring") || args.optInt("ring") == 1) 1 else 0
        } else (old?.get("ring") as? Long)?.toInt() ?: 0
        if (old != null && !args.has("version") && !args.has("expected")) {
            if (old["title"] != title || old["status"] != "active" ||
                old["due_at"] != requested || old["rule"] != args.optString("rule", "once")) return "changed"
            return old["registration"] as String
        }
        if (old != null && !matches(old, args)) return "changed"
        if (old == null && (args.has("version") || args.has("expected"))) return "changed"
        if (old != null && args.optBoolean("keepSchedule")) {
            val advances = old.recurrence().advances(args, old)
            val changed = db.atomic(commitIf = { it }) {
                if (!updateTask(id, old["version"] as Long, values("title" to title, "note" to note))) return@atomic false
                db.update("reminders", values("ring" to ring), "id=?", arrayOf(id))
                // Editing an already posted task silences it, without moving snoozes.
                db.execSQL("UPDATE occurrences SET ring_until=0 WHERE reminder_id=? AND status='posted' AND ring_until IS NOT NULL", arrayOf(id))
                if (advances != old["advance_days"]) {
                    check(db.update("reminders", values("advance_days" to advances, "advance_from" to clock()),
                        "id=?", arrayOf(id)) == 1)
                }
                true
            }
            return if (changed) prepare() else "changed"
        }
        val zone = ZoneId.of(old?.get("zone") as? String ?: args.optString("zone", ZoneId.systemDefault().id))
        val repeat = runCatching { recurrence(args, requested, zone) }.getOrNull() ?: return "invalid"
        val advances = repeat.advances(args, old)
        val now = clock()
        val at = if (repeat.rule == "once") {
            if (args.has("wallDate")) LocalDate.parse(args.getString("wallDate"))
                .atTime(repeat.time).atZone(zone).toInstant().toEpochMilli() else requested
        }
            else repeat.next(if (args.has("anchor")) maxOf(now, args.getLong("anchor") - 1) else now) ?: return "invalid"
        if (at <= now) return "past"
        db.atomic {
            if (old == null) {
                insert(id, title, note, "local", at, repeat, advances)
                if (ring == 1) db.update("reminders", values("ring" to 1), "id=?", arrayOf(id))
            } else {
                check(updateTask(id, old["version"] as Long, values("title" to title, "note" to note, "due_at" to at)))
                val reminder = db.rows("SELECT version FROM reminders WHERE id=?", id).single()
                val version = reminder["version"] as Long
                check(db.update("reminders", values("ring" to ring, "rule" to repeat.rule, "local_time" to repeat.time.toString(),
                    "zone" to zone.id, "rule_day" to repeat.day, "rule_month" to repeat.month,
                    "calendar" to repeat.calendar, "advance_days" to advances, "advance_from" to now,
                    "leap_march" to if (repeat.march) 1 else 0, "next_at" to at, "registration" to "pending",
                    "version" to version + 1), "id=? AND version=?", arrayOf(id, version.toString())) == 1)
                db.execSQL("""UPDATE occurrences SET status='cancelled', version=version+1
                    WHERE reminder_id=? AND status IN $ACTIVE_OCCURRENCE_STATUSES""", arrayOf(id))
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
        val done = db.atomic(commitIf = { it }) {
            if (action == "stop") return@atomic stop(row, "cancelled")
            val requested = if (args.has("occurrence")) args.getLong("occurrence") else null
            val selected = if (requested != null) occurrence(id, requested)
            else db.rows("""SELECT * FROM occurrences WHERE reminder_id=?
                AND status IN ('posted','pending','snoozed') ORDER BY scheduled_at DESC LIMIT 1""", id).firstOrNull()
            val minutes = args.optInt("minutes", 15)
            when {
                selected != null -> applyOccurrence(row, selected, action, minutes)
                action == "skip" -> false
                requested == null || requested == row["next_at"] -> applyUpcoming(row, action, minutes)
                else -> false
            }
        }
        if (done) prepare()
        return done
    }

    fun skipAllMissed(): Int {
        prepare()
        val skipped = db.atomic {
            val oneShots = db.rows("""$joined WHERE t.status='active' AND r.rule='once'
                AND EXISTS (SELECT 1 FROM occurrences WHERE reminder_id=r.id AND status='missed')""")
            val count = db.compileStatement("""UPDATE occurrences SET status='skipped', version=version+1
                WHERE status='missed'""").use { it.executeUpdateDelete() }
            for (row in oneShots) check(stop(row, "skipped"))
            count
        }
        if (skipped > 0) prepare()
        return skipped
    }

    private fun stop(row: Map<String, Any?>, status: String): Boolean {
        val id = row["id"] as String
        if (!updateTask(id, row["version"] as Long, values("status" to status))) return false
        db.execSQL("UPDATE reminders SET next_at=NULL, registration='inactive', version=version+1 WHERE id=?", arrayOf(id))
        db.execSQL("""UPDATE occurrences SET status='cancelled', version=version+1
            WHERE reminder_id=? AND status IN $ACTIVE_OCCURRENCE_STATUSES""", arrayOf(id))
        return true
    }

    private fun occurrence(id: String, at: Long) = db.rows(
        """SELECT * FROM occurrences WHERE reminder_id=? AND scheduled_at=?
            AND status IN $ACTIVE_OCCURRENCE_STATUSES""", id, at).singleOrNull()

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
        val missed = item["status"] == "missed"
        val oneShot = row["rule"] == "once"
        if (action == "skip" && !missed || action == "snooze" && missed && !oneShot) return false
        require(action == "done" || action == "skip" || (action == "snooze" && minutes > 0))
        val id = row["id"] as String
        val at = item["scheduled_at"] as Long
        val version = item["version"] as Long
        val previousFire = item["fire_at"] as Long
        val fire = if (action == "snooze") maxOf(clock(), previousFire) + minutes * 60_000L else previousFire
        val status = when (action) {
            "done" -> "done"
            "skip" -> "skipped"
            else -> "snoozed"
        }
        if (db.update("occurrences", values("status" to status, "fire_at" to fire, "ring_until" to null, "version" to version + 1),
                "id=? AND version=? AND status IN $ACTIVE_OCCURRENCE_STATUSES",
                arrayOf(item["id"].toString(), version.toString())) != 1) return false
        if (oneShot && action != "snooze") return stop(row, status)
        if (action == "skip") return true
        return updateTask(id, row["version"] as Long, values("due_at" to (activeDue(id) ?: at)))
    }

    fun notification(action: String, id: String, at: Long, version: Long) {
        prepare()
        val row = db.rows("$joined WHERE t.id=? AND t.status='active'", id).firstOrNull() ?: return
        val item = occurrence(id, at) ?: return
        if (item["status"] != "posted" || item["version"] != version) return
        db.atomic(commitIf = { it }) { applyOccurrence(row, item, action, 15) }
        prepare()
    }

    private fun advance(id: String, from: Long, next: Long?) {
        db.execSQL("UPDATE reminders SET next_at=?, version=version+1 WHERE id=? AND next_at=?", arrayOf<Any?>(next, id, from))
    }

    private fun activeDue(id: String): Long? =
        db.rows("SELECT MIN(at) AS at FROM ($activeSchedule) WHERE task_id=?", id).single()["at"] as? Long

    // Keep the newest occurrences, including a reminder still inside its delivery window.
    private fun Recurrence.catchUpStart(start: Long, now: Long): Long {
        if (rule == "once") return start
        if (calendar == "lunar") {
            if (rule == "yearly") return start // At most 300 years in the supported range.
            val future = next(now)
            val date = future?.let { Instant.ofEpochMilli(it).atZone(zone).toLocalDate() }
                ?: LocalDate.of(2199, 12, 31)
            val offset = if (future == null) 1 - MAX_OCCURRENCES else -MAX_OCCURRENCES
            val first = VietnameseCalendar.monthStart(date, offset) ?: return start
            val cutoff = first.atStartOfDay(zone).toInstant().toEpochMilli()
            return if (start >= cutoff) start else next(cutoff - 1) ?: start
        }
        // Count calendar periods back from the next scheduled date. A fixed offset
        // from today could discard February's last day for a rule on the 31st.
        val future = Instant.ofEpochMilli(requireNotNull(next(now))).atZone(zone).toLocalDate()
        val limit = MAX_OCCURRENCES.toLong()
        val firstPeriod = when (rule) {
            "daily" -> future.minusDays(limit)
            "weekly" -> future.minusWeeks(limit)
            "monthly" -> future.withDayOfMonth(1).minusMonths(limit)
            else -> future.withDayOfYear(1).minusYears(limit)
        }
        val cutoff = firstPeriod.atStartOfDay(zone).toInstant().toEpochMilli()
        return if (start >= cutoff) start else requireNotNull(next(cutoff - 1))
    }

    private fun collect() {
        val now = clock()
        db.atomic {
            for (row in db.rows("$joined WHERE t.status='active' AND r.next_at<=?", now)) {
                val id = row["id"] as String
                val start = row["next_at"] as Long
                val repeat = row.recurrence()
                var at: Long? = repeat.catchUpStart(start, now)
                val due = mutableListOf<Long>()
                while (at != null && at <= now && due.size < MAX_OCCURRENCES) {
                    due.add(at)
                    at = repeat.next(at)
                }
                // Bound SQLite calls too. Each batch stays below the 999-parameter limit.
                for (batch in due.chunked(128)) {
                    val placeholders = batch.joinToString(",") { "(?,?,?,?)" }
                    val args = batch.flatMap { listOf<Any>(id, it, it, deliveryState(it, now)) }
                    db.execSQL("""INSERT OR IGNORE INTO occurrences(reminder_id, scheduled_at, fire_at, status)
                        VALUES $placeholders""", args.toTypedArray())
                }
                if (at != null && at <= now) at = repeat.next(now)
                advance(id, start, at)
            }
            // Also reconcile stale occurrences already saved by earlier builds. A later
            // snooze fire time keeps that occurrence eligible through the newer reminder.
            db.execSQL("""UPDATE occurrences SET status='missed', version=version+1
                WHERE status IN ('posted','pending') AND EXISTS (
                    SELECT 1 FROM reminders r JOIN occurrences newer ON newer.reminder_id=r.id
                    WHERE r.id=occurrences.reminder_id AND r.rule!='once'
                        AND newer.scheduled_at>occurrences.scheduled_at
                        AND newer.scheduled_at>occurrences.fire_at AND newer.scheduled_at<=?
                        AND newer.status IN $ACTIVE_OCCURRENCE_STATUSES
                )""", arrayOf(now))
            db.execSQL("""UPDATE occurrences SET status=CASE WHEN fire_at<=? THEN 'missed' ELSE 'pending' END
                WHERE status IN ('snoozed','pending') AND fire_at<=? AND (status='snoozed' OR fire_at<=?)""",
                arrayOf(now - 30 * 60_000L, now, now - 30 * 60_000L))
            syncDueDates()
        }
    }

    private fun syncDueDates() {
        for (row in db.rows("""SELECT t.id, t.version, MIN(s.at) AS due_at FROM tasks t
            JOIN ($activeSchedule) s ON s.task_id=t.id WHERE t.status='active'
            GROUP BY t.id HAVING MIN(s.at)!=t.due_at""")) {
            updateTask(row["id"] as String, row["version"] as Long, values("due_at" to row["due_at"]))
        }
    }

    // A 30-day lead can fall before the preceding lunar deadline. Inspect the
    // following month too, without materialising any task occurrences.
    private fun advanceNotices(): Long? {
        val now = clock()
        var earliest: Long? = null
        val rows = db.rows("""SELECT $fields, r.advance_from, r.advance_sent
            FROM tasks t JOIN reminders r ON t.id=r.task_id
            WHERE t.status='active' AND r.next_at IS NOT NULL AND r.advance_days!=''""")
        for (row in rows) {
            val repeat = row.recurrence()
            val id = row["id"] as String
            val from = row["advance_from"] as Long
            val offsets = (row["advance_days"] as String).split(',').map(String::toInt)
            val sent = (row["advance_sent"] as String).split(',').filter { it.isNotEmpty() }.toMutableList()
            val next = row["next_at"] as Long
            val following = if (repeat.rule == "monthly" && offsets.first() >= 29) repeat.next(next) else null
            for (due in listOfNotNull(next, following)) {
                val date = Instant.ofEpochMilli(due).atZone(repeat.zone).toLocalDate()
                for (days in offsets) {
                    val fire = date.minusDays(days.toLong()).atTime(8, 0).atZone(repeat.zone).toInstant().toEpochMilli()
                    val key = "$date/$days"
                    if (fire <= from || fire >= due || key in sent) continue
                    if (fire > now) {
                        earliest = minOf(earliest ?: fire, fire)
                    } else if (now < due && allowed(ADVANCE_CHANNEL)) {
                        // Keep a bounded history across reboot, alarm retries and clock rollback.
                        sent.add(key)
                        db.update("reminders", values("advance_sent" to sent.takeLast(12).joinToString(",")),
                            "id=?", arrayOf(id))
                        val prefix = if (days == 0) "Hôm nay" else "Còn $days ngày"
                        val text = "$prefix: ${row["title"]} · ${date.dayOfMonth}/${date.monthValue}"
                        notices.notify("advance:$id:$key", NOTICE, builder(ADVANCE_CHANNEL)
                            .setContentTitle(text).setContentIntent(open(false)).build())
                    }
                }
            }
        }
        return earliest
    }

    private fun register(advance: Long?): String {
        val regular = db.rows("""SELECT MIN(at) AS at FROM (
            SELECT next_at AS at FROM reminders UNION ALL SELECT fire_at AS at FROM occurrences WHERE status='snoozed'
            )""").single()["at"] as? Long
        val next = listOfNotNull(regular, advance).minOrNull()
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

    private fun noticeTag(id: String, at: Long) = "task:$id:$at"

    private fun restorePosted(visible: Set<String>) {
        val now = clock()
        db.atomic {
            var missed = false
            for (row in db.rows("""SELECT o.id, o.reminder_id, o.scheduled_at, o.fire_at FROM occurrences o
                JOIN tasks t ON o.reminder_id=t.id WHERE o.status='posted' AND t.status='active'""")) {
                if (noticeTag(row["reminder_id"] as String, row["scheduled_at"] as Long) in visible) continue
                // Reuse normal pending delivery, including when notifications are still blocked.
                val state = deliveryState(row["fire_at"] as Long, now)
                db.execSQL("UPDATE occurrences SET status=? WHERE id=? AND status='posted'", arrayOf(state, row["id"]))
                if (state == "missed") missed = true
            }
            if (missed) syncDueDates()
        }
    }

    private val boot get() = Settings.Global.getInt(context.contentResolver, "boot_count", -1)

    private fun ordinary(row: Map<String, Any?>, silent: Boolean) {
        val id = row["reminder_id"] as String
        val at = row["scheduled_at"] as Long
        val version = row["version"] as Long
        val title = row["title"] as String
        val b = builder(if (silent) MISSED_CHANNEL else CHANNEL).setContentTitle("Z nhắc bạn")
            .setContentText(title).setStyle(Notification.BigTextStyle().bigText(title)).setContentIntent(open(false))
            .addAction(Notification.Action.Builder(null, "Hoãn", token("snooze", id, at, version)).build())
            .addAction(Notification.Action.Builder(null, "Xong", token("done", id, at, version)).build())
        notices.notify(noticeTag(id, at), NOTICE, b.build())
    }

    private val posted = """SELECT o.*,t.title,t.note FROM occurrences o JOIN tasks t ON o.reminder_id=t.id
        WHERE o.status='posted' AND t.status='active'"""

    // Called on worker after audio has already stopped, including stale button presses.
    fun finishRing(id: String, at: Long, version: Long, op: String) {
        db.execSQL("""UPDATE occurrences SET ring_until=NULL WHERE reminder_id=? AND scheduled_at=?
            AND status='posted' AND version=?""", arrayOf<Any>(id, at, version))
        try {
            if (op == "done" || op == "snooze") notification(op, id, at, version)
        } finally {
            // A queued reconciliation may have re-added this occurrence after the tap.
            RingService.removeTask(id, at, version)
            RingService.refresh(context)
            db.rows("$posted AND o.reminder_id=? AND o.scheduled_at=?", id, at).singleOrNull()?.let {
                if (it["ring_until"] == null && allowed(CHANNEL)) ordinary(it, true)
            }
        }
    }

    fun reconcileRinging(restore: Boolean = false) {
        val active = mutableListOf<RingItem>()
        val now = SystemClock.elapsedRealtime()
        for (row in db.rows("$posted AND o.ring_until IS NOT NULL ORDER BY o.fire_at,o.id")) {
            val until = row["ring_until"] as Long
            val id = row["reminder_id"] as String
            val at = row["scheduled_at"] as Long
            val version = row["version"] as Long
            if (restore || row["ring_boot"] != boot.toLong() || until <= now ||
                AlarmForegroundService.hasAlarm(AlarmScheduler(context))) {
                finishRing(id, at, version, "silence")
            } else {
                active.add(RingItem(id, until, "Z nhắc bạn", row["title"] as String,
                    row["fire_at"] as Long, null, at, version, row["note"] as String))
            }
        }
        RingService.syncTasks(context, active)
    }

    private fun publish(restore: Boolean) {
        val visible = if (restore) mutableSetOf<String>() else null
        for (notice in notices.activeNotifications) {
            val tag = notice.tag ?: continue
            if (notice.id != NOTICE || !tag.startsWith("task:")) continue
            visible?.add(tag)
            val id = tag.substringAfter("task:").substringBeforeLast(':')
            val at = tag.substringAfterLast(':').toLong()
            if (occurrence(id, at)?.get("status") !in listOf("posted", "pending")) notices.cancel(tag, NOTICE)
        }
        if (visible != null) restorePosted(visible)
        if (allowed(CHANNEL)) for (row in db.rows("""SELECT o.*,t.title,r.ring FROM occurrences o
            JOIN tasks t ON o.reminder_id=t.id JOIN reminders r ON r.id=o.reminder_id
            WHERE o.status='pending' AND t.status='active' ORDER BY o.fire_at,o.id""")) {
            val ring = !restore && row["ring"] == 1L && clock() - (row["fire_at"] as Long) <= 600_000 &&
                !AlarmForegroundService.hasAlarm(AlarmScheduler(context))
            if (!ring) ordinary(row, false)
            val fields = values("status" to "posted", "ring_until" to if (ring) SystemClock.elapsedRealtime() + 300_000 else null,
                "ring_boot" to if (ring) boot else null)
            db.update("occurrences", fields, "id=? AND version=? AND status='pending'",
                arrayOf(row["id"].toString(), row["version"].toString()))
        }
        reconcileRinging(restore)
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
}
