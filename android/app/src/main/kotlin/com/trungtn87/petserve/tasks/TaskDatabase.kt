package com.trungtn87.petserve.tasks

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

// Native writes also work during boot, before either Flutter engine starts.
internal class TaskDatabase(context: Context) : SQLiteOpenHelper(context, "z_tasks.db", null, 1) {
    override fun onConfigure(db: SQLiteDatabase) {
        db.setForeignKeyConstraintsEnabled(true)
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("""CREATE TABLE tasks (
            id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL, note TEXT NOT NULL DEFAULT '',
            status TEXT NOT NULL DEFAULT 'active', due_at INTEGER NOT NULL, source TEXT NOT NULL,
            version INTEGER NOT NULL DEFAULT 1, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL
        )""")
        db.execSQL("""CREATE TABLE reminders (
            id TEXT PRIMARY KEY NOT NULL, task_id TEXT NOT NULL UNIQUE REFERENCES tasks(id),
            rule TEXT NOT NULL, local_time TEXT NOT NULL, zone TEXT NOT NULL,
            rule_day INTEGER NOT NULL, rule_month INTEGER NOT NULL, leap_march INTEGER NOT NULL,
            next_at INTEGER, registration TEXT NOT NULL DEFAULT 'pending', version INTEGER NOT NULL DEFAULT 1
        )""")
        db.execSQL("""CREATE TABLE occurrences (
            reminder_id TEXT NOT NULL REFERENCES reminders(id), scheduled_at INTEGER NOT NULL,
            fire_at INTEGER NOT NULL, status TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 1,
            PRIMARY KEY(reminder_id, scheduled_at)
        )""")
        db.execSQL("CREATE INDEX occurrences_fire ON occurrences(status, fire_at)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit
}

internal fun values(vararg properties: Pair<String, Any?>) = ContentValues().apply {
    for ((key, value) in properties) when (value) {
        null -> putNull(key)
        is String -> put(key, value)
        is Long -> put(key, value)
        is Int -> put(key, value)
        else -> error("Unsupported task field")
    }
}

internal fun SQLiteDatabase.rows(sql: String, vararg args: Any): List<Map<String, Any?>> =
    rawQuery(sql, args.map { it.toString() }.toTypedArray()).use { cursor ->
        buildList {
            while (cursor.moveToNext()) add(cursor.columnNames.associateWith { column ->
                val index = cursor.getColumnIndexOrThrow(column)
                when (cursor.getType(index)) {
                    Cursor.FIELD_TYPE_NULL -> null
                    Cursor.FIELD_TYPE_INTEGER -> cursor.getLong(index)
                    else -> cursor.getString(index)
                }
            })
        }
    }

internal inline fun <T> SQLiteDatabase.atomic(block: () -> T): T {
    beginTransaction()
    return try {
        block().also { setTransactionSuccessful() }
    } finally {
        endTransaction()
    }
}
