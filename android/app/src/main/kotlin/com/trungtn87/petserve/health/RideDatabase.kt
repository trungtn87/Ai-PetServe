package com.trungtn87.petserve.health

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

/**
 * Chuyến đạp và đường đi trên máy. App chính sao lưu lên Drive khi đăng nhập Google. Không ghi nhật ký.
 *
 * state: active đang ghi (hoặc bị ngắt), short quá ngắn chờ Owner quyết định, done đã lưu.
 */
internal class RideDatabase private constructor(context: Context) : SQLiteOpenHelper(context, "rides.db", null, 1) {
    companion object {
        private var instance: RideDatabase? = null

        @Synchronized
        fun getInstance(context: Context): RideDatabase =
            instance ?: RideDatabase(context.applicationContext).also { instance = it }

        @Synchronized
        fun resetForTests() {
            instance?.close()
            instance = null
        }
    }

    data class Ride(
        val id: Long, val startedAt: Long, val endedAt: Long, val offset: Int,
        val duration: Long, val distance: Double, val segments: Int, val state: String,
    ) {
        fun toMap(): Map<String, Any> = mapOf(
            "id" to id, "startedAt" to startedAt, "endedAt" to endedAt, "offset" to offset,
            "duration" to duration, "distance" to distance, "segments" to segments, "state" to state,
        )
    }

    override fun onConfigure(db: SQLiteDatabase) = db.setForeignKeyConstraintsEnabled(true)

    override fun onCreate(db: SQLiteDatabase) {
        // offset: lệch giờ (ms) lúc bắt đầu, để giữ đúng giờ địa phương khi đổi múi giờ.
        db.execSQL("""CREATE TABLE rides (
            id INTEGER PRIMARY KEY AUTOINCREMENT, started_at INTEGER NOT NULL, ended_at INTEGER NOT NULL,
            zone_offset INTEGER NOT NULL, duration INTEGER NOT NULL DEFAULT 0, distance REAL NOT NULL DEFAULT 0,
            segments INTEGER NOT NULL DEFAULT 1, state TEXT NOT NULL DEFAULT 'active'
        )""")
        db.execSQL("""CREATE TABLE points (
            ride_id INTEGER NOT NULL REFERENCES rides(id) ON DELETE CASCADE,
            seq INTEGER NOT NULL, segment INTEGER NOT NULL, lat REAL NOT NULL, lon REAL NOT NULL,
            PRIMARY KEY (ride_id, seq)
        ) WITHOUT ROWID""")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit

    fun create(now: Long, offset: Int): Long = writableDatabase.insertOrThrow("rides", null, ContentValues().apply {
        put("started_at", now); put("ended_at", now); put("zone_offset", offset)
    })

    /** Ghi điểm mới và tổng trong cùng một lần, để khôi phục không lệch nhau. */
    fun save(id: Long, now: Long, duration: Long, distance: Double, points: List<RidePoint>) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            var seq = pointCount(id)
            for (p in points) db.insertOrThrow("points", null, ContentValues().apply {
                put("ride_id", id); put("seq", seq++); put("segment", p.segment); put("lat", p.lat); put("lon", p.lon)
            })
            val values = ContentValues().apply {
                put("ended_at", now); put("duration", duration); put("distance", distance)
                points.lastOrNull()?.let { put("segments", it.segment + 1) }
            }
            db.update("rides", values, "id = ? AND state = 'active'", arrayOf("$id"))
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    /** Chỉ chép đường vào đúng chuyến đã kết thúc và hoàn toàn chưa có điểm. */
    fun restoreTrip(ride: Ride, points: List<RidePoint>, deleted: () -> Boolean = { false }): String {
        val db = writableDatabase
        db.beginTransaction()
        try {
            if (deleted()) return "pending"
            if (points.isNotEmpty()) {
                require(points.first().segment == 0 && points.last().segment == ride.segments - 1)
                points.forEachIndexed { i, p ->
                    require(p.lat in -90.0..90.0 && p.lon in -180.0..180.0)
                    if (i > 0) require(p.segment - points[i - 1].segment in 0..1)
                }
            }
            val existing = db.rawQuery("SELECT * FROM rides WHERE started_at = ? LIMIT 2",
                arrayOf(ride.startedAt.toString())).use { c ->
                if (!c.moveToFirst()) null else {
                    fun long(key: String) = c.getLong(c.getColumnIndexOrThrow(key))
                    if (c.count != 1 || c.getString(c.getColumnIndexOrThrow("state")) != "done" ||
                        long("ended_at") != ride.endedAt || long("duration") != ride.duration ||
                        long("zone_offset") != ride.offset.toLong() || long("segments") != ride.segments.toLong() ||
                        kotlin.math.abs(c.getDouble(c.getColumnIndexOrThrow("distance")) - ride.distance) > 0.000001
                    ) return "conflict"
                    long("id")
                }
            }
            if (existing != null) {
                if (pointCount(existing) > 0 || points.isEmpty()) return "existing"
                for ((i, p) in points.withIndex()) db.insertOrThrow("points", null, ContentValues().apply {
                    put("ride_id", existing); put("seq", i); put("segment", p.segment); put("lat", p.lat); put("lon", p.lon)
                })
            } else {
                val id = create(ride.startedAt, ride.offset)
                save(id, ride.endedAt, ride.duration, ride.distance, points)
                db.update("rides", ContentValues().apply {
                    put("segments", ride.segments); put("state", "done")
                }, "id = ?", arrayOf("$id"))
            }
            if (deleted()) return "pending"
            db.setTransactionSuccessful()
            return if (existing == null) "inserted" else "filled"
        } finally {
            db.endTransaction()
        }
    }

    fun pointCount(id: Long): Int =
        readableDatabase.rawQuery("SELECT COALESCE(MAX(seq), -1) + 1 FROM points WHERE ride_id = ?", arrayOf("$id"))
            .use { it.moveToFirst(); it.getInt(0) }

    fun setState(id: Long, state: String) {
        writableDatabase.update("rides", ContentValues().apply { put("state", state) }, "id = ?", arrayOf("$id"))
    }

    fun delete(id: Long) { writableDatabase.delete("rides", "id = ?", arrayOf("$id")) }

    fun rides(state: String): List<Ride> = readableDatabase.rawQuery(
        "SELECT id, started_at, ended_at, zone_offset, duration, distance, segments, state FROM rides WHERE state = ? ORDER BY started_at DESC, id DESC",
        arrayOf(state),
    ).use { c ->
        buildList {
            while (c.moveToNext()) add(Ride(c.getLong(0), c.getLong(1), c.getLong(2), c.getInt(3),
                c.getLong(4), c.getDouble(5), c.getInt(6), c.getString(7)))
        }
    }

    fun points(id: Long): Map<String, Any> = readableDatabase.rawQuery(
        "SELECT lat, lon, segment FROM points WHERE ride_id = ? ORDER BY seq", arrayOf("$id"),
    ).use { c ->
        val place = DoubleArray(c.count * 2)
        val segment = IntArray(c.count)
        while (c.moveToNext()) {
            place[c.position * 2] = c.getDouble(0)
            place[c.position * 2 + 1] = c.getDouble(1)
            segment[c.position] = c.getInt(2)
        }
        mapOf("place" to place, "segment" to segment)
    }
}
