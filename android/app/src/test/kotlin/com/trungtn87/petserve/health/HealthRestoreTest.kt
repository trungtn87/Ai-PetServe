package com.trungtn87.petserve.health

import android.app.Application
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class HealthRestoreTest {
    private val app get() = RuntimeEnvironment.getApplication()

    @After fun clean() {
        SleepDatabase.resetForTests()
        RideDatabase.resetForTests()
    }

    @Test fun restoreNeverCopiesSheetStepsToThePhone() {
        var refused = false
        val call = MethodCall("steps", mapOf("days" to listOf(mapOf("day" to "2026-12-28", "steps" to 8000))))
        HealthRestore(app).onMethodCall(call, object : MethodChannel.Result {
            override fun success(result: Any?) = fail("steps")
            override fun error(code: String, message: String?, details: Any?) = fail(message)
            override fun notImplemented() { refused = true }
        })
        assertTrue(refused)
        assertFalse(app.getDatabasePath("health_days.db").exists())
    }

    @Test fun overlapAndGuessedSource() {
        val sleep = SleepDatabase.getInstance(app)
        val now = System.currentTimeMillis()
        assertTrue(sleep.restore(now - 5000, now - 1000, 0, false, true))
        assertFalse(sleep.restore(now - 2000, now, 0, true, false))
        sleep.record(SleepGuess(now - 2000, now), 0, now)
        val row = sleep.sleeps().single()
        assertEquals(false, row["manual"])
        assertEquals(true, row["partial"])
        assertEquals(now, row["endedAt"])
    }

    @Test fun fillOnlyOnceAndRollback() {
        val db = RideDatabase.getInstance(app)
        val ride = RideDatabase.Ride(0, 1000, 5000, 0, 3000, 15.0, 2, "done")
        val points = listOf(RidePoint(1.0, 2.0, 0), RidePoint(2.0, 3.0, 1))
        assertEquals("inserted", db.restoreTrip(ride, emptyList()))
        val old = db.rides("done").single()
        assertEquals("conflict", db.restoreTrip(ride.copy(distance = 15.1), points))
        db.setState(old.id, "active")
        assertEquals("conflict", db.restoreTrip(ride, points))
        db.setState(old.id, "done")
        var checks = 0
        assertEquals("pending", db.restoreTrip(ride, points) { ++checks == 2 })
        assertEquals(0, db.pointCount(old.id))
        db.writableDatabase.execSQL("""CREATE TRIGGER fail_fill BEFORE INSERT ON points
            WHEN NEW.seq = 1 BEGIN SELECT RAISE(ABORT, 'stop'); END""")
        assertTrue(runCatching { db.restoreTrip(ride, points) }.isFailure)
        assertEquals(0, db.pointCount(old.id))
        db.writableDatabase.execSQL("DROP TRIGGER fail_fill")
        assertEquals("filled", db.restoreTrip(ride.copy(distance = 15.0000000001), points))
        assertEquals("existing", db.restoreTrip(ride, points))
        assertEquals(2, db.pointCount(old.id))
        assertEquals(old, db.rides("done").single())
    }

    @Test fun noDuplicateAndAtomicPoints() {
        val rides = RideDatabase.getInstance(app)
        val ride = RideDatabase.Ride(0, 1000, 5000, 0, 3000, 15.0, 2, "done")
        val points = listOf(RidePoint(1.0, 2.0, 0), RidePoint(2.0, 3.0, 1))
        rides.writableDatabase.execSQL("""CREATE TRIGGER fail_point BEFORE INSERT ON points
            WHEN NEW.seq = 1 BEGIN SELECT RAISE(ABORT, 'stop'); END""")
        assertTrue(runCatching { rides.restoreTrip(ride, points) }.isFailure)
        assertTrue(rides.rides("done").isEmpty() && rides.rides("active").isEmpty())
        rides.writableDatabase.execSQL("DROP TRIGGER fail_point")
        assertEquals("inserted", rides.restoreTrip(ride, points))
        assertEquals("existing", rides.restoreTrip(ride, points))
        val id = rides.rides("done").single().id
        assertEquals(ride.copy(id = id), rides.rides("done").single())
        assertArrayEquals(intArrayOf(0, 1), rides.points(id)["segment"] as IntArray)
    }
}
