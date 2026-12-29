package com.trungtn87.petserve.health

import android.content.Context
import android.database.sqlite.SQLiteDatabase

/** Chỉ chuyển số ngày của bản cũ lên Sheets. Không tạo, nâng cấp, sửa hoặc xóa tệp. */
internal fun legacyStepDays(context: Context): Map<String, Long> {
    val file = context.getDatabasePath("health_days.db")
    if (!file.isFile) return emptyMap()
    // Không dùng trình xử lý mặc định vì nó có thể xóa tệp khi phát hiện lỗi.
    return SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READONLY) { }.use { db ->
        db.query("days", arrayOf("day", "steps"), null, null, null, null, "day").use { rows ->
            buildMap { while (rows.moveToNext()) put(rows.getString(0), rows.getLong(1)) }
        }
    }
}
