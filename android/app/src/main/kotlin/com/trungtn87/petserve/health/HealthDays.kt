package com.trungtn87.petserve.health

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

/** Chung cho app và Z nổi. Ngày vắng trong kết quả Health Connect vẫn giữ nguyên. */
internal class HealthDays(context: Context) : SQLiteOpenHelper(context.applicationContext, "health_days.db", null, 1) {
    companion object {
        @Volatile private var instance: HealthDays? = null
        fun get(context: Context): HealthDays = instance ?: synchronized(this) {
            instance ?: HealthDays(context).also { instance = it }
        }
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE days (day TEXT PRIMARY KEY, steps INTEGER NOT NULL, read_at INTEGER NOT NULL)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit

    fun record(rows: List<Map<String, Any>>, restore: Boolean = false) {
        if (rows.isEmpty()) return
        val now = System.currentTimeMillis()
        val db = writableDatabase
        db.beginTransaction()
        try {
            for (row in rows) {
                val values = ContentValues().apply {
                    put("day", row["day"] as String)
                    put("steps", (row["steps"] as Number).toLong())
                    put("read_at", now)
                }
                db.insertWithOnConflict("days", null, values,
                    if (restore) SQLiteDatabase.CONFLICT_IGNORE else SQLiteDatabase.CONFLICT_REPLACE)
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    fun history() = readableDatabase.rawQuery("SELECT day, steps FROM days ORDER BY day", null).use { c ->
        buildMap { while (c.moveToNext()) put(c.getString(0), c.getLong(1)) }
    }
}
