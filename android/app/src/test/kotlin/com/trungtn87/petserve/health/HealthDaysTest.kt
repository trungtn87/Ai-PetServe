package com.trungtn87.petserve.health

import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
@org.robolectric.annotation.Config(sdk = [34], application = android.app.Application::class)
class HealthDaysTest {
    @Test fun legacyImportDoesNotCreateOrUpgradeTheOldFile() {
        val app = RuntimeEnvironment.getApplication()
        val name = "health_days.db"
        assertTrue(legacyStepDays(app).isEmpty())
        assertFalse(app.getDatabasePath(name).exists())
        for (version in 1..2) {
            app.openOrCreateDatabase(name, 0, null).use {
                it.execSQL("CREATE TABLE IF NOT EXISTS days (day TEXT PRIMARY KEY, steps INTEGER NOT NULL, read_at INTEGER NOT NULL)")
                it.execSQL("INSERT OR IGNORE INTO days VALUES ('2024-02-29',8000,0)")
                if (version == 2) it.execSQL("CREATE TABLE hours (start_ms INTEGER PRIMARY KEY, day TEXT, steps INTEGER)")
                it.version = version
            }
            val before = app.getDatabasePath(name).readBytes()
            assertEquals(mapOf("2024-02-29" to 8000L), legacyStepDays(app))
            assertArrayEquals(before, app.getDatabasePath(name).readBytes())
        }
    }

    @Test fun missingDaysSurviveAndEverySourceKeepsTheLargerDay() {
        fun row(day: String, count: Long) = mapOf("day" to day, "steps" to count)
        StepSession.clear()
        StepSession.record(listOf(row("2024-02-29", 1), row("2024-03-01", 2)))
        StepSession.record(emptyList())
        StepSession.record(listOf(row("2024-03-01", 3)))
        StepSession.record(listOf(row("2024-02-29", 0), row("2024-03-01", 4), row("2024-03-02", 5)))
        assertEquals(mapOf("2024-02-29" to 1L, "2024-03-01" to 4L, "2024-03-02" to 5L), StepSession.history())
        StepSession.clear()
    }
}
