package com.trungtn87.petserve.health

import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
@org.robolectric.annotation.Config(sdk = [34], application = android.app.Application::class)
class HealthDaysTest {
    @Test fun missingDaysSurviveAndEverySourceKeepsTheLargerDay() {
        val context = RuntimeEnvironment.getApplication()
        fun row(day: String, count: Long) = mapOf("day" to day, "steps" to count)
        HealthDays(context).use {
            it.record(listOf(row("2024-02-29", 1), row("2024-03-01", 2)))
            it.record(emptyList())
            it.record(listOf(row("2024-03-01", 3)))
        }
        HealthDays(context).use {
            it.record(listOf(row("2024-02-29", 0), row("2024-03-01", 4), row("2024-03-02", 5)))
            assertEquals(mapOf("2024-02-29" to 1L, "2024-03-01" to 4L, "2024-03-02" to 5L), it.history())
        }
    }
}
