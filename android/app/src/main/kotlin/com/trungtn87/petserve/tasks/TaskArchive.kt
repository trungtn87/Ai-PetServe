package com.trungtn87.petserve.tasks

import android.content.ContentValues
import android.database.sqlite.SQLiteDatabase
import java.time.LocalTime
import java.time.ZoneId

/** Portable rows only. PendingIntents, registration modes and ring sessions belong to this phone. */
internal object TaskArchive {
    private val columns = linkedMapOf(
        "tasks" to "id,title,note,status,due_at,source,version,created_at,updated_at",
        "reminders" to "id,task_id,rule,local_time,zone,rule_day,rule_month,leap_march,next_at,version,calendar,advance_days,advance_from,advance_sent,ring",
        "occurrences" to "id,reminder_id,scheduled_at,fire_at,status,version",
    )
    private val strings = setOf("title", "note", "status", "source", "rule", "local_time", "zone",
        "calendar", "advance_days", "advance_sent", "task_id", "reminder_id")

    fun read(db: SQLiteDatabase) = db.atomic {
        columns.mapValues { (table, fields) ->
            val visible = "SELECT id FROM tasks WHERE status!='cancelled'"
            val where = if (table == "occurrences") "reminder_id IN ($visible) AND status!='cancelled'" else "id IN ($visible)"
            db.rows("SELECT $fields FROM $table WHERE $where ORDER BY id")
        }
    }

    fun restore(db: SQLiteDatabase, data: Map<*, *>) = db.atomic {
        require(data.keys == columns.keys)
        check(columns.keys.all { db.rows("SELECT 1 FROM $it LIMIT 1").isEmpty() })
        for ((table, fields) in columns) {
            val keys = fields.split(",").toSet()
            for (item in data[table] as List<*>) {
                val row = item as Map<*, *>
                require(row.keys == keys)
                val record = ContentValues()
                for (key in keys) {
                    val v = row[key]
                    if (v == null && key in listOf("next_at", "advance_days", "advance_from")) {
                        record.putNull(key)
                    } else if (key in strings || (key == "id" && table != "occurrences")) {
                        require(v is String && v.length <= 50000)
                        record.put(key, v)
                    } else {
                        require(v is Int || v is Long)
                        record.put(key, (v as Number).toLong())
                    }
                }
                require(record.getAsLong("version") > 0)
                when (table) {
                    "tasks" -> {
                        require(record.getAsString("id").isNotBlank() && record.getAsString("title").isNotBlank())
                        require(record.getAsString("status") in setOf("active", "done", "skipped"))
                    }
                    "reminders" -> {
                        require(row["id"] == row["task_id"])
                        Recurrence(row["rule"] as String, LocalTime.parse(row["local_time"] as String),
                            ZoneId.of(row["zone"] as String), record.getAsInteger("rule_day"),
                            record.getAsInteger("rule_month"), record.getAsInteger("leap_march") == 1, row["calendar"] as String)
                        require(record.getAsInteger("ring") in 0..1)
                        record.getAsString("advance_days")?.takeIf { it.isNotBlank() }?.let { days ->
                            require(days.split(",").all { it.toInt() in 0..30 })
                        }
                        if (db.rows("SELECT id FROM tasks WHERE id=? AND status='active'", row["id"]!!).isEmpty()) {
                            require(row["next_at"] == null)
                            record.put("registration", "inactive")
                        }
                    }
                    "occurrences" -> {
                        require(record.getAsString("status") in setOf("done", "skipped", "snoozed", "posted", "pending", "missed"))
                        // Never replay an old notification as an immediately ringing reminder.
                        if (row["status"] in listOf("posted", "pending")) record.put("status", "missed")
                    }
                }
                db.insertOrThrow(table, null, record)
            }
        }
        check(db.rows("SELECT id FROM tasks WHERE id NOT IN (SELECT id FROM reminders) LIMIT 1").isEmpty())
    }
}
