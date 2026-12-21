package com.trungtn87.petserve.tasks

import java.time.LocalDate
import kotlin.math.PI
import kotlin.math.floor
import kotlin.math.sin

internal data class LunarDate(val day: Int, val month: Int, val year: Int, val leap: Boolean, val days: Int) {
    val canChi: String get() {
        val stem = listOf("Giáp", "Ất", "Bính", "Đinh", "Mậu", "Kỷ", "Canh", "Tân", "Nhâm", "Quý")
        val branch = listOf("Tý", "Sửu", "Dần", "Mão", "Thìn", "Tỵ", "Ngọ", "Mùi", "Thân", "Dậu", "Tuất", "Hợi")
        return "${stem[(year + 6) % 10]} ${branch[(year + 8) % 12]}"
    }
}

// Hồ Ngọc Đức, thuật toán âm lịch Việt Nam. The astronomical day boundary
// is fixed at UTC+7, independent of the zone used for the reminder clock.
internal object VietnameseCalendar {
    private const val RAD = PI / 180
    private const val ZONE = 7.0 / 24
    private const val EPOCH = 2440588L

    private fun moon(k: Int): Long {
        val t = k / 1236.85
        val t2 = t*t
        val t3 = t2*t
        val mean = 2415020.75933 + 29.53058868*k + .0001178*t2 - .000000155*t3 +
            .00033*sin((166.56 + 132.87*t - .009173*t2)*RAD)
        val m = (359.2242 + 29.10535608*k - .0000333*t2 - .00000347*t3)*RAD
        val p = (306.0253 + 385.81691806*k + .0107306*t2 + .00001236*t3)*RAD
        val f = (21.2964 + 390.67050646*k - .0016528*t2 - .00000239*t3)*RAD
        val correction = (.1734 - .000393*t)*sin(m) + .0021*sin(2*m) -
            .4068*sin(p) + .0161*sin(2*p) - .0004*sin(3*p) +
            .0104*sin(2*f) - .0051*sin(m+p) - .0074*sin(m-p) +
            .0004*sin(2*f+m) - .0004*sin(2*f-m) - .0006*sin(2*f+p) +
            .001*sin(2*f-p) + .0005*sin(2*p+m)
        val delta = -.000278 + .000265*t + .000262*t2
        return floor(mean + correction - delta + .5 + ZONE).toLong() - EPOCH
    }

    private fun sector(epochDay: Long): Int {
        val t = (epochDay + EPOCH - 2451545.5 - ZONE)/36525
        val t2 = t*t
        val m = (357.52910 + 35999.05030*t - .0001559*t2 - .00000048*t2*t)*RAD
        val longitude = 280.46645 + 36000.76983*t + .0003032*t2 +
            (1.914600 - .004817*t - .000014*t2)*sin(m) +
            (.019993 - .000101*t)*sin(2*m) + .000290*sin(3*m)
        return Math.floorMod(floor(longitude/30).toInt(), 12)
    }

    private fun month11(year: Int): Int {
        val k = floor((LocalDate.of(year, 12, 31).toEpochDay() + EPOCH - 2415021)/29.530588853).toInt()
        return if (sector(moon(k)) >= 9) k - 1 else k
    }

    private data class Month(val k: Int, val start: Long, val end: Long, val date: LunarDate)
    private val cycles = mutableMapOf<Int, List<Month>>()

    @Synchronized
    private fun cycle(year: Int) = cycles.getOrPut(year) {
        val first = month11(year)
        val last = month11(year + 1)
        var extra = last - first == 13
        var number = 11
        (first until last).map { k ->
            val start = moon(k)
            val end = moon(k + 1)
            // The first month without a principal term repeats its predecessor.
            val leap = extra && k > first && sector(start) == sector(end)
            if (leap) extra = false else if (k > first) number = number % 12 + 1
            Month(k, start, end, LunarDate(1, number, if (number >= 11) year else year + 1,
                leap, (end - start).toInt()))
        }
    }

    private fun containing(date: LocalDate): Month? {
        if (date.year !in 1900..2199) return null
        val epoch = date.toEpochDay()
        for (year in date.year - 1..date.year) {
            cycle(year).firstOrNull { epoch in it.start until it.end && it.date.year >= 1900 }?.let { return it }
        }
        return null
    }

    fun toLunar(date: LocalDate): LunarDate? {
        val m = containing(date) ?: return null
        return m.date.copy(day = (date.toEpochDay() - m.start + 1).toInt())
    }

    fun toSolar(day: Int, month: Int, year: Int, leap: Boolean = false, clampDay: Boolean = false): LocalDate? {
        if (year !in 1900..2199 || month !in 1..12 || day !in 1..30) return null
        val m = cycle(if (month >= 11) year else year - 1).firstOrNull {
            it.date.month == month && it.date.leap == leap && it.date.year == year
        } ?: return null
        if (!clampDay && day > m.date.days) return null
        return LocalDate.ofEpochDay(m.start + minOf(day, m.date.days) - 1).takeIf { it.year <= 2199 }
    }

    fun monthStart(date: LocalDate, offset: Int): LocalDate? {
        val k = containing(date)?.k ?: return null
        return LocalDate.ofEpochDay(moon(k + offset))
    }
}
