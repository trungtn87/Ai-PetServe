package com.trungtn87.petserve.tasks

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

internal const val ACTIVE_OCCURRENCE_STATUSES = "('pending','posted','snoozed','missed')"

// Native writes also work during boot, before either Flutter engine starts.
internal class TaskDatabase private constructor(context: Context) : SQLiteOpenHelper(context, "z_tasks.db", null, 4) {
    companion object {
        private var instance: TaskDatabase? = null

        @Synchronized
        fun getInstance(context: Context): TaskDatabase =
            instance ?: TaskDatabase(context.applicationContext).also { instance = it }

        @Synchronized
        fun resetForTests() {
            instance?.close()
            instance = null
        }
    }

    override fun onConfigure(db: SQLiteDatabase) {
        db.enableWriteAheadLogging()
        setBusyTimeout(db)
        db.setForeignKeyConstraintsEnabled(true)
    }

    override fun onOpen(db: SQLiteDatabase) {
        // Creating or upgrading tables discards the WAL reader configured above.
        setBusyTimeout(db)
    }

    private fun setBusyTimeout(db: SQLiteDatabase) {
        db.rawQuery("PRAGMA busy_timeout = 5000", null).use { it.moveToFirst() }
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
        createOccurrences(db)
        addCalendar(db)
        addRing(db)
    }

    private fun addRing(db: SQLiteDatabase) {
        db.execSQL("ALTER TABLE reminders ADD COLUMN ring INTEGER NOT NULL DEFAULT 0")
        // Persist only occurrence identity and a monotonic limit, never a copy of the text.
        db.execSQL("ALTER TABLE occurrences ADD COLUMN ring_until INTEGER")
        db.execSQL("ALTER TABLE occurrences ADD COLUMN ring_boot INTEGER")
    }

    private fun addCalendar(db: SQLiteDatabase) {
        db.execSQL("ALTER TABLE reminders ADD COLUMN calendar TEXT NOT NULL DEFAULT 'solar'")
        // NULL = untouched legacy rule. Empty string = explicitly switched off.
        db.execSQL("ALTER TABLE reminders ADD COLUMN advance_days TEXT")
        db.execSQL("ALTER TABLE reminders ADD COLUMN advance_from INTEGER")
        db.execSQL("ALTER TABLE reminders ADD COLUMN advance_sent TEXT NOT NULL DEFAULT ''")
    }

    private fun createOccurrences(db: SQLiteDatabase) {
        db.execSQL("""CREATE TABLE occurrences (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            reminder_id TEXT NOT NULL REFERENCES reminders(id), scheduled_at INTEGER NOT NULL,
            fire_at INTEGER NOT NULL, status TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 1
        )""")
        db.execSQL("""CREATE UNIQUE INDEX occurrences_active ON occurrences(reminder_id, scheduled_at)
            WHERE status IN $ACTIVE_OCCURRENCE_STATUSES""")
        db.execSQL("CREATE INDEX occurrences_fire ON occurrences(status, fire_at)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) {
            // SQLiteOpenHelper wraps the entire upgrade in a transaction.
            db.execSQL("ALTER TABLE occurrences RENAME TO occurrences_v1")
            db.execSQL("DROP INDEX IF EXISTS occurrences_fire")
            createOccurrences(db)
            db.execSQL("""INSERT INTO occurrences(reminder_id, scheduled_at, fire_at, status, version)
                SELECT reminder_id, scheduled_at, fire_at, status, version FROM occurrences_v1""")
            db.execSQL("DROP TABLE occurrences_v1")
        }
        if (oldVersion < 3) addCalendar(db)
        if (oldVersion < 4) addRing(db)
    }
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

internal inline fun <T> SQLiteDatabase.atomic(commitIf: (T) -> Boolean = { true }, block: () -> T): T {
    beginTransaction()
    return try {
        block().also { if (commitIf(it)) setTransactionSuccessful() }
    } finally {
        endTransaction()
    }
}
