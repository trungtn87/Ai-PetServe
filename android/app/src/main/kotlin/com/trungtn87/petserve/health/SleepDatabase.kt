package com.trungtn87.petserve.health

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

/** Một giấc Google đoán được. partial: có đoạn thiếu số liệu, ví dụ máy bị tắt. */
internal data class SleepGuess(val start: Long, val end: Long, val partial: Boolean = false)

/**
 * Giờ ngủ trên máy. App chính sao lưu lên Drive khi đăng nhập Google. Không ghi nhật ký.
 *
 * guess_start và guess_end giữ khoảng máy đã đoán, để giấc Owner đã sửa hoặc xóa không bị ghi lại
 * khi Google gửi lần nữa. Giấc đã xóa chỉ giữ [KEEP_DELETED] rồi bỏ hẳn.
 */
internal class SleepDatabase private constructor(context: Context) : SQLiteOpenHelper(context, "sleep.db", null, 1) {
    companion object {
        const val DAY = 24 * 3_600_000L
        const val KEEP_DELETED = 7 * DAY
        /** Giấc máy đoán dài hơn mức này là đoán sai. Dart có cùng mức ở maxGuess (sleep.dart). */
        const val MAX_GUESS = 14 * 3_600_000L
        private var instance: SleepDatabase? = null

        @Synchronized
        fun getInstance(context: Context): SleepDatabase =
            instance ?: SleepDatabase(context.applicationContext).also { instance = it }

        @Synchronized
        fun resetForTests() {
            instance?.close()
            instance = null
        }
    }

    override fun onCreate(db: SQLiteDatabase) {
        // offset: lệch giờ (ms) khi thức dậy, để giữ đúng giờ địa phương khi đổi múi giờ.
        db.execSQL("""CREATE TABLE sleeps (
            id INTEGER PRIMARY KEY AUTOINCREMENT, start_at INTEGER NOT NULL, end_at INTEGER NOT NULL,
            zone_offset INTEGER NOT NULL, manual INTEGER NOT NULL DEFAULT 0, partial INTEGER NOT NULL DEFAULT 0,
            deleted INTEGER NOT NULL DEFAULT 0, guess_start INTEGER, guess_end INTEGER
        )""")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit

    private fun <T> change(block: (SQLiteDatabase) -> T): T {
        val db = writableDatabase
        db.beginTransaction()
        try {
            return block(db).also { db.setTransactionSuccessful() }
        } finally {
            db.endTransaction()
        }
    }

    /**
     * Ghi giấc máy đoán. Trùng giấc cũ của máy thì gộp, trùng giấc Owner đã sửa hoặc xóa thì bỏ qua.
     * Gộp không được vượt [MAX_GUESS], nếu vượt thì giữ giấc cũ. Giấc cũ do máy đoán đã quá dài
     * (bản trước ghi) thì thay bằng giấc mới.
     */
    fun record(guess: SleepGuess, offset: Int, now: Long) = change<Unit> { db ->
        // Tham số "?" là chữ, so với kết quả của MAX sẽ luôn nhỏ hơn. Ghép thẳng số vào câu lệnh.
        db.delete("sleeps", "deleted = 1 AND MAX(end_at, COALESCE(guess_end, end_at)) < ${now - KEEP_DELETED}", null)
        val length = guess.end - guess.start
        if (length <= 0 || length > MAX_GUESS || guess.end > now || guess.end <= now - KEEP_DELETED) return@change
        var start = guess.start
        var end = guess.end
        var partial = guess.partial
        val replaced = mutableListOf<Long>()
        db.rawQuery("""SELECT id, start_at, end_at, manual, partial, deleted FROM sleeps
            WHERE (start_at < ? AND end_at > ?)
                OR (guess_start < ? AND guess_end > ? AND guess_end - guess_start <= $MAX_GUESS)""",
            arrayOf("$end", "$start", "$end", "$start")).use { c ->
            while (c.moveToNext()) {
                val manual = c.getInt(3) == 1
                val deleted = c.getInt(5) == 1
                if (!manual && c.getLong(2) - c.getLong(1) > MAX_GUESS) {
                    // Đã xóa thì giữ dấu xóa, không chặn giấc hợp lệ gửi sau.
                    if (!deleted) replaced += c.getLong(0)
                    continue
                }
                if (manual || deleted) return@change
                replaced += c.getLong(0)
                start = minOf(start, c.getLong(1))
                end = maxOf(end, c.getLong(2))
                partial = partial || c.getInt(4) == 1
            }
        }
        if (end - start > MAX_GUESS) return@change
        val values = ContentValues().apply {
            put("start_at", start); put("end_at", end); put("zone_offset", offset); put("partial", if (partial) 1 else 0)
            put("guess_start", start); put("guess_end", end)
        }
        if (replaced.isEmpty()) db.insertOrThrow("sleeps", null, values)
        else {
            db.update("sleeps", values, "id = ?", arrayOf("${replaced.first()}"))
            for (id in replaced.drop(1)) db.delete("sleeps", "id = ?", arrayOf("$id"))
        }
    }

    /** Owner sửa giấc [id] hoặc thêm giấc mới. Trả false nếu trùng một giấc khác đang có. */
    fun save(id: Long?, start: Long, end: Long, offset: Int): Boolean = change { db ->
        val taken = db.rawQuery("SELECT 1 FROM sleeps WHERE deleted = 0 AND id <> ? AND start_at < ? AND end_at > ? LIMIT 1",
            arrayOf("${id ?: -1}", "$end", "$start")).use { it.moveToFirst() }
        if (taken) return@change false
        val values = ContentValues().apply {
            put("start_at", start); put("end_at", end); put("zone_offset", offset); put("manual", 1); put("partial", 0)
        }
        if (id == null) db.insertOrThrow("sleeps", null, values) >= 0
        else db.update("sleeps", values, "id = ? AND deleted = 0", arrayOf("$id")) == 1
    }

    /** Chỉ điền khoảng trống. Giữ nguồn để máy vẫn có thể gộp một giấc ước đoán. */
    fun restore(start: Long, end: Long, offset: Int, manual: Boolean, partial: Boolean) = change { db ->
        val overlaps = db.rawQuery("SELECT 1 FROM sleeps WHERE deleted = 0 AND start_at < ? AND end_at > ? LIMIT 1",
            arrayOf("$end", "$start")).use { it.moveToFirst() }
        if (overlaps) return@change false
        db.insertOrThrow("sleeps", null, ContentValues().apply {
            put("start_at", start); put("end_at", end); put("zone_offset", offset)
            put("manual", manual); put("partial", partial)
            if (!manual) { put("guess_start", start); put("guess_end", end) }
        })
        true
    }

    fun delete(id: Long) = change<Unit> { db ->
        val row = arrayOf("$id")
        // Giấc Owner tự thêm thì máy không gửi lại, bỏ hẳn được ngay.
        db.delete("sleeps", "id = ? AND guess_start IS NULL", row)
        db.update("sleeps", ContentValues().apply { put("deleted", 1) }, "id = ?", row)
    }

    fun clear() { writableDatabase.delete("sleeps", null, null) }

    fun sleeps(): List<Map<String, Any>> = readableDatabase.rawQuery(
        "SELECT id, start_at, end_at, zone_offset, manual, partial FROM sleeps WHERE deleted = 0 ORDER BY end_at DESC, id DESC", null,
    ).use { c ->
        buildList {
            while (c.moveToNext()) add(mapOf("id" to c.getLong(0), "startedAt" to c.getLong(1), "endedAt" to c.getLong(2),
                "offset" to c.getInt(3), "manual" to (c.getInt(4) == 1), "partial" to (c.getInt(5) == 1)))
        }
    }
}
