package com.trungtn87.petserve.health

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.TreeMap
import java.util.concurrent.TimeUnit

/** Chỉ trong RAM của tiến trình, dùng chung cho app và Z nổi. Lịch sử ở Google Sheets. */
internal object StepSession {
    private const val HOUR = 3_600_000L
    private data class Count(val day: String, val steps: Long)
    private val hours = TreeMap<Long, Count>()
    private val days = sortedMapOf<String, Long>()

    @Synchronized fun clear() {
        hours.clear()
        days.clear()
    }

    @Synchronized fun history() = days.toMap()

    @Synchronized fun record(rows: List<Map<String, Any>>) {
        for (row in rows) keep(row["day"] as String, (row["steps"] as Number).toLong())
    }

    private fun keep(day: String, n: Long) {
        if (n > (days[day] ?: -1L)) days[day] = n
    }

    // Khi lệch 15/30/45 phút, tránh chia lại cùng lượt đi thành hai khoảng chồng nhau.
    @Synchronized fun recordingStart(midnight: Long, now: Long): Long {
        val anchor = hours.lowerKey(now) ?: return midnight
        if (anchor <= midnight - HOUR) return midnight
        return midnight - Math.floorMod(midnight - anchor, HOUR)
    }

    @Synchronized fun recordHours(rows: List<StepHour>, now: Long, zone: ZoneId): Long? {
        val cutoff = now - TimeUnit.DAYS.toMillis(15)
        hours.headMap(cutoff).clear()
        var latest: Long? = null
        for ((start, n) in rows) {
            if (start !in cutoff until now || n !in 1L..30000L) continue
            val old = hours[start]
            if (old != null && old.steps >= n) continue
            if (old == null && hours.subMap(start - HOUR + 1, start + HOUR).isNotEmpty()) continue
            val day = old?.day ?: Instant.ofEpochMilli(start).atZone(zone).toLocalDate().toString()
            hours[start] = Count(day, n)
            latest = maxOf(latest ?: start, start)
        }
        if (latest != null) {
            for ((day, values) in hours.values.groupBy { it.day }) keep(day, values.sumOf { it.steps })
        }
        return latest
    }

    @Synchronized fun range(from: LocalDate, to: LocalDate) =
        days.subMap(from.toString(), to.plusDays(1).toString()).map { (day, steps) ->
            mapOf("day" to day, "steps" to steps)
        }
}
