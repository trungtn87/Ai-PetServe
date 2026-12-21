package com.trungtn87.petserve.tasks

import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

class VietnameseCalendarTest {
    @Test fun sharedMonthStartsAndAllNewYears() {
        val fixture = generateSequence(File("").absoluteFile) { it.parentFile }
            .map { File(it, "test/fixtures/lunar.csv") }.first { it.isFile }
        val tet = mutableSetOf<Int>()
        var expected = LocalDate.of(1900, 1, 31)
        fixture.forEachLine { line ->
            val (iso, year, month, leap, days) = line.split(',')
            val lunar = LunarDate(1, month.toInt(), year.toInt(), leap == "1", days.toInt())
            assertEquals(line, expected, LocalDate.parse(iso))
            assertEquals(line, lunar, VietnameseCalendar.toLunar(expected))
            assertEquals(line, expected, VietnameseCalendar.toSolar(1, lunar.month, lunar.year, lunar.leap))
            if (lunar.month == 1 && !lunar.leap) tet.add(lunar.year)
            expected = expected.plusDays(days.toLong())
        }
        assertEquals(2200, expected.year)
        assertEquals(300, tet.size)
    }

    @Test fun vietnameseCalendarAnchorsAndInvalidDates() {
        val today = VietnameseCalendar.toLunar(LocalDate.parse("2026-12-21"))!!
        assertEquals(LunarDate(13, 11, 2026, false, 30), today)
        assertEquals("Bính Ngọ", today.canChi)
        for ((year, month) in mapOf(2025 to 6, 2028 to 5, 2031 to 3, 2033 to 11)) {
            assertNotNull(VietnameseCalendar.toSolar(1, month, year, true))
        }
        for ((date, day, month) in listOf(
            Triple("1985-01-21", 1, 1), Triple("2007-02-17", 1, 1), Triple("2027-02-06", 1, 1),
            Triple("2027-04-16", 10, 3), Triple("2027-02-20", 15, 1),
            Triple("2027-08-16", 15, 7), Triple("2027-09-15", 15, 8)
        )) {
            val solar = LocalDate.parse(date)
            assertEquals(solar, VietnameseCalendar.toSolar(day, month, solar.year))
        }
        assertNull(VietnameseCalendar.toSolar(30, 3, 2027))
        assertNull(VietnameseCalendar.toSolar(1, 1, 2200))
        assertNull(VietnameseCalendar.toLunar(LocalDate.of(1899, 12, 31)))
    }

    @Test fun monthlyIncludesLeapAndYearlyOnlyUsesRegularMonth() {
        val zone = ZoneId.of("Asia/Ho_Chi_Minh")
        val time = LocalTime.of(8, 0)
        fun at(iso: String) = LocalDate.parse(iso).atTime(time).atZone(zone).toInstant().toEpochMilli()
        val yearly = Recurrence("yearly", time, zone, 15, 5, false, "lunar")
        val monthly = yearly.copy(rule = "monthly")
        assertEquals(at("2028-06-07"), yearly.next(at("2028-01-01")))
        assertTrue(yearly.next(at("2028-06-07"))!! > at("2029-01-01"))
        assertEquals(yearly.next(at("2028-06-07")), yearly.next(at("2028-07-01")))
        assertEquals(at("2028-06-07"), monthly.next(at("2028-06-01")))
        assertEquals(at("2028-07-07"), monthly.next(at("2028-06-07")))
        assertEquals(at("2027-05-05"), yearly.copy(day = 30, month = 3).next(at("2027-01-01")))
        assertNull(monthly.next(at("2199-12-31")))
    }
}
