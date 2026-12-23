package com.trungtn87.petserve.health

import org.junit.Assert.*
import org.junit.Test

class RideTrackerTest {
    // Tọa độ giả giữa biển. 1 độ kinh ở xích đạo dài khoảng 111,195 km.
    private val step = 15.0 / 111_194.93
    private fun fix(n: Double, second: Int, accuracy: Float = 5f, speed: Float? = 5f) =
        RideFix(0.0, n * step, accuracy, second * 1000L, speed)

    @Test fun straightRideMeasuresKnownDistance() {
        val t = RideTracker()
        val points = (0..200).mapNotNull { t.add(fix(it.toDouble(), it * 3)) }
        assertEquals(3000.0, t.distance, 1.0)
        assertEquals(201, points.size)
        assertTrue(points.all { it.segment == 0 })
    }

    @Test fun standingStillAddsNothing() {
        val t = RideTracker()
        t.add(fix(0.0, 0))
        // Dao động vài mét, và trôi xa hơn nhưng GPS báo đứng yên.
        for (i in 1..400) t.add(fix(if (i % 2 == 0) 0.4 else -0.4, i * 3, accuracy = 8f, speed = null))
        for (i in 401..500) t.add(fix(1.0, i * 3, speed = 0.1f))
        assertEquals(0.0, t.distance, 0.0)
        // Đứng đèn đỏ 25 phút không phải mất GPS.
        assertEquals(0, t.add(fix(2.0, 501 * 3))!!.segment)
        assertEquals(30.0, t.distance, 0.5)
    }

    @Test fun slowMovementStillAccumulates() {
        val t = RideTracker()
        for (i in 0..300) t.add(fix(i * 0.2, i * 3, speed = 1f))
        assertEquals(900.0, t.distance, 15.0)
    }

    @Test fun badAndFarFixesAreIgnored() {
        val t = RideTracker()
        t.add(fix(0.0, 0))
        assertNull(t.add(fix(1.0, 3, accuracy = 31f)))
        assertNull(t.add(fix(1.0, 3, accuracy = 0f)))
        assertNull(t.add(fix(1000.0, 3)))
        assertNull(t.add(RideFix(Double.NaN, 0.0, 5f, 3000)))
        assertNull(t.add(RideFix(91.0, 0.0, 5f, 3000)))
        assertEquals(0, t.add(fix(2.0, 6))!!.segment)
        assertEquals(30.0, t.distance, 0.1)
    }

    @Test fun wrongFirstFixDoesNotBlockTheRide() {
        val t = RideTracker()
        t.add(fix(5000.0, 0))
        val points = (1..10).mapNotNull { t.add(fix(it.toDouble(), it * 3)) }
        assertEquals(1, points.first().segment)
        assertEquals(75.0, t.distance, 0.1)
    }

    @Test fun lostGpsStartsANewSegmentWithoutGuessing() {
        val t = RideTracker()
        for (i in 0..10) t.add(fix(i.toDouble(), i * 3))
        val after = t.add(fix(60.0, 120))!!
        assertEquals(1, after.segment)
        assertEquals(150.0, t.distance, 0.1)
        t.add(fix(61.0, 123))
        assertEquals(165.0, t.distance, 0.1)
    }

    @Test fun resumedRideKeepsTotalAndMarksTheGap() {
        val t = RideTracker(1200.0, 2, gap = true)
        assertEquals(3, t.add(fix(0.0, 0))!!.segment)
        assertEquals(3, t.add(fix(1.0, 3))!!.segment)
        assertEquals(1215.0, t.distance, 0.1)
    }

    @Test fun oldFixIsIgnored() {
        val t = RideTracker()
        t.add(fix(0.0, 10))
        assertNull(t.add(fix(1.0, 10)))
        assertNull(t.add(fix(1.0, 7)))
    }
}
