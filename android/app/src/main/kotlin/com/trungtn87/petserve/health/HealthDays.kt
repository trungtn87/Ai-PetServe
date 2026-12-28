package com.trungtn87.petserve.health

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.concurrent.TimeUnit

/** Chung cho app và Z nổi. Mỗi lần đọc chỉ bổ sung hoặc tăng số đã biết. */
internal class HealthDays(context: Context) : SQLiteOpenHelper(context.applicationContext, "health_days.db", null, 2) {
    companion object {
        private const val HOUR_MS = 3_600_000L
        @Volatile private var instance: HealthDays? = null
        fun get(context: Context): HealthDays = instance ?: synchronized(this) {
            instance ?: HealthDays(context).also { instance = it }
        }
        @Synchronized fun resetForTests() {
            instance?.close()
            instance = null
        }
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE days (day TEXT PRIMARY KEY, steps INTEGER NOT NULL, read_at INTEGER NOT NULL)")
        createHours(db)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) createHours(db)
    }

    override fun onOpen(db: SQLiteDatabase) {
        super.onOpen(db)
        // Sau khi lên Android 14 hoặc mất quyền, không còn lượt ghi giờ để dọn kho.
        if (!db.isReadOnly) pruneHours(db, System.currentTimeMillis())
    }

    private fun pruneHours(db: SQLiteDatabase, now: Long): Long {
        val cutoff = now - TimeUnit.DAYS.toMillis(15)
        db.delete("hours", "start_ms < ?", arrayOf(cutoff.toString()))
        return cutoff
    }

    private fun createHours(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE IF NOT EXISTS hours (start_ms INTEGER PRIMARY KEY, day TEXT NOT NULL, steps INTEGER NOT NULL)")
    }

    private fun <T> write(block: (SQLiteDatabase) -> T): T {
        val db = writableDatabase
        db.beginTransaction()
        try {
            return block(db).also { db.setTransactionSuccessful() }
        } finally {
            db.endTransaction()
        }
    }

    fun record(rows: List<Map<String, Any>>) {
        if (rows.isEmpty()) return
        val now = System.currentTimeMillis()
        write { db ->
            for (row in rows) {
                val day = row["day"] as String
                val steps = (row["steps"] as Number).toLong()
                db.execSQL("INSERT OR IGNORE INTO days VALUES (?,?,?)", arrayOf<Any>(day, steps, now))
                // Health Connect và Drive có thể về theo bất kỳ thứ tự nào.
                db.execSQL("UPDATE days SET steps=?, read_at=? WHERE day=? AND steps<?",
                    arrayOf<Any>(steps, now, day, steps))
            }
        }
    }

    /** Khi đổi múi giờ lệch 15/30/45 phút, đọc trọn giờ cũ chứa nửa đêm.
     * Lấy mốc từ kho để cả khi khởi động lại vẫn chia đúng các khoảng đã lưu. */
    fun recordingStart(midnight: Long, now: Long): Long = readableDatabase.rawQuery(
        "SELECT start_ms FROM hours WHERE start_ms > ? AND start_ms < ? ORDER BY start_ms DESC LIMIT 1",
        arrayOf((midnight - HOUR_MS).toString(), now.toString()),
    ).use { cursor ->
        if (cursor.moveToFirst()) midnight - Math.floorMod(midnight - cursor.getLong(0), HOUR_MS)
        else midnight
    }

    /** Mốc tuyệt đối phân biệt hai giờ trùng tên. Không đổi ngày của giờ cũ khi đổi múi giờ. */
    fun recordHours(rows: List<StepHour>, now: Long, zone: ZoneId): Long? = write { db ->
        val cutoff = pruneHours(db, now)
        var latest: Long? = null
        // Android 8 chưa có UPSERT. Chỉ thay hàng khi số tăng, giữ nguyên ngày đã gán.
        db.compileStatement("""
            INSERT OR REPLACE INTO hours (start_ms, day, steps)
            SELECT ?1, COALESCE((SELECT day FROM hours WHERE start_ms=?1), ?2), ?3
            WHERE NOT EXISTS (
                SELECT 1 FROM hours
                WHERE start_ms > ?1 - $HOUR_MS AND start_ms < ?1 + $HOUR_MS
                    AND (start_ms <> ?1 OR steps >= ?3)
            )
        """.trimIndent()).use { insert ->
            for ((start, steps) in rows) {
                if (start !in cutoff until now || steps !in 1L..30000L) continue
                insert.bindLong(1, start)
                insert.bindString(2, Instant.ofEpochMilli(start).atZone(zone).toLocalDate().toString())
                insert.bindLong(3, steps)
                if (insert.executeInsert() != -1L) latest = maxOf(latest ?: start, start)
            }
        }
        if (latest != null) db.execSQL("""
            INSERT OR REPLACE INTO days (day, steps, read_at)
            SELECT h.day, SUM(h.steps), ? FROM hours h LEFT JOIN days d ON d.day=h.day
            GROUP BY h.day HAVING SUM(h.steps) > COALESCE(MAX(d.steps), 0)
        """.trimIndent(), arrayOf(now))
        latest
    }

    fun history() = query("SELECT day, steps FROM days ORDER BY day", null)

    fun range(from: LocalDate, to: LocalDate) = query(
        "SELECT day, steps FROM days WHERE day BETWEEN ? AND ? ORDER BY day",
        arrayOf(from.toString(), to.toString()),
    ).map { (day, steps) -> mapOf("day" to day, "steps" to steps) }

    private fun query(sql: String, args: Array<String>?) = readableDatabase.rawQuery(sql, args).use { c ->
        buildMap { while (c.moveToNext()) put(c.getString(0), c.getLong(1)) }
    }
}
