package com.trungtn87.petserve.tasks

import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.YearMonth
import java.time.ZoneId

internal data class Recurrence(
    val rule: String,
    val time: LocalTime,
    val zone: ZoneId,
    val day: Int,
    val month: Int,
    val march: Boolean,
    val calendar: String = "solar",
) {
    init {
        require(rule in listOf("once", "daily", "weekly", "monthly", "yearly"))
        if (rule == "weekly") require(day in 1..7)
        require(calendar == "solar" || calendar == "lunar")
        if (calendar == "lunar") {
            require(rule in listOf("monthly", "yearly") && day in 1..30)
            if (rule == "yearly") require(month in 1..12)
        } else {
            if (rule == "monthly") require(day in 1..31)
            if (rule == "yearly") LocalDate.of(2000, month, day)
        }
    }

    fun next(after: Long): Long? {
        if (rule == "once") return null
        val start = Instant.ofEpochMilli(after).atZone(zone).toLocalDate()
        fun at(date: LocalDate) = date.atTime(time).atZone(zone).toInstant().toEpochMilli()
        if (calendar == "lunar") {
            val current = VietnameseCalendar.toLunar(start) ?: return null
            if (rule == "yearly") {
                for (year in current.year..current.year + 1) {
                    val date = VietnameseCalendar.toSolar(day, month, year, clampDay = true) ?: return null
                    if (at(date) > after) return at(date)
                }
                return null
            }
            for (offset in 0..1) {
                val first = VietnameseCalendar.monthStart(start, offset) ?: return null
                val lunar = VietnameseCalendar.toLunar(first) ?: return null
                val date = first.plusDays(minOf(day, lunar.days) - 1L)
                if (date.year <= 2199 && at(date) > after) return at(date)
            }
            return null
        }
        fun inMonth(m: YearMonth) = m.atDay(minOf(day, m.lengthOfMonth()))
        fun inYear(year: Int): LocalDate {
            val target = YearMonth.of(year, month)
            return if (march && day > target.lengthOfMonth()) target.plusMonths(1).atDay(1)
            else inMonth(target)
        }
        return when (rule) {
            "daily" -> at(start).takeIf { it > after } ?: at(start.plusDays(1))
            "weekly" -> {
                val date = start.plusDays(((day - start.dayOfWeek.value + 7) % 7).toLong())
                at(date).takeIf { it > after } ?: at(date.plusWeeks(1))
            }
            "monthly" -> {
                val current = YearMonth.from(start)
                at(inMonth(current)).takeIf { it > after } ?: at(inMonth(current.plusMonths(1)))
            }
            else -> at(inYear(start.year)).takeIf { it > after } ?: at(inYear(start.year + 1))
        }
    }
}

internal fun deliveryState(at: Long, now: Long): String =
    if (now - at >= 30 * 60_000L) "missed" else "pending"
