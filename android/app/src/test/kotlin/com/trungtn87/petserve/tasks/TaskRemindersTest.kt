package com.trungtn87.petserve.tasks

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import com.trungtn87.petserve.alarm.PersonalReminderReceiver
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.time.Instant
import java.time.LocalTime
import java.time.ZoneId
import java.util.TimeZone
import java.util.concurrent.TimeUnit

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = android.app.Application::class)
class TaskRemindersTest {
    private val context get() = RuntimeEnvironment.getApplication()
    private val notifications get() = context.getSystemService(NotificationManager::class.java)
    private var now = millis("2026-08-12T16:50:00Z")
    private lateinit var tasks: TaskReminders

    private fun millis(iso: String) = Instant.parse(iso).toEpochMilli()
    private fun schedule(id: String, at: Long, rule: String = "once") = JSONObject()
        .put("id", id).put("title", "Việc mẫu").put("at", at)
        .put("rule", rule).put("zone", "Asia/Ho_Chi_Minh")
    private fun occurrenceRows() = TaskDatabase(context).use {
        it.readableDatabase.rows("SELECT * FROM occurrences ORDER BY scheduled_at")
    }
    private fun tick() = tasks.prepare()

    @Before fun setup() {
        tasks = TaskReminders(context) { now }
    }

    @After fun close() {
        tasks.close()
    }

    @Test fun recurrenceUsesSavedZoneAcrossMidnightAndCalendarEdges() {
        val zone = ZoneId.of("Asia/Ho_Chi_Minh")
        val morning = LocalTime.of(8, 0)
        val daily = Recurrence("daily", morning, zone, 0, 0, false)
        val monthly = Recurrence("monthly", morning, zone, 31, 0, false)
        val yearly = Recurrence("yearly", morning, zone, 29, 2, false)
        val weekly = Recurrence("weekly", morning, zone, 1, 0, false)
        assertEquals(millis("2026-08-13T01:00:00Z"), daily.next(now))
        assertEquals(millis("2026-02-28T01:00:00Z"), monthly.next(millis("2026-02-01T00:00:00Z")))
        assertEquals(millis("2026-03-31T01:00:00Z"), monthly.next(millis("2026-02-28T01:00:00Z")))
        assertEquals(millis("2028-02-29T01:00:00Z"), yearly.next(millis("2028-01-01T00:00:00Z")))
        assertEquals(millis("2027-02-28T01:00:00Z"), yearly.next(millis("2027-01-01T00:00:00Z")))
        assertEquals(millis("2027-03-01T01:00:00Z"), yearly.copy(march = true).next(millis("2027-01-01T00:00:00Z")))
        assertEquals(millis("2026-08-17T01:00:00Z"), weekly.next(now))
        val original = TimeZone.getDefault()
        try {
            TimeZone.setDefault(TimeZone.getTimeZone("Pacific/Honolulu"))
            assertEquals(millis("2026-08-13T01:00:00Z"), daily.next(now))
        } finally {
            TimeZone.setDefault(original)
        }
    }

    @Test fun localClockSurvivesDstAndOverlapDoesNotRepeat() {
        val zone = ZoneId.of("America/New_York")
        val spring = Recurrence("daily", LocalTime.of(2, 30), zone, 0, 0, false)
        val gap = spring.next(millis("2026-03-08T00:00:00Z"))!!
        assertEquals(millis("2026-03-08T07:30:00Z"), gap)
        assertEquals(millis("2026-03-09T06:30:00Z"), spring.next(gap))
        val fall = spring.copy(time = LocalTime.of(1, 30))
        val overlap = fall.next(millis("2026-11-01T00:00:00Z"))!!
        assertEquals(millis("2026-11-01T05:30:00Z"), overlap)
        assertEquals(millis("2026-11-02T06:30:00Z"), fall.next(overlap))
    }

    @Test fun rebootRestoresFutureAndKeepsEveryMissedOccurrence() {
        val at = now + 60_000
        tasks.put(schedule("series", at, "daily"))
        tasks.put(schedule("future", now + 8 * 86_400_000L))
        tasks.close()
        now = at + 3 * 86_400_000L + 29 * 60_000
        tasks = TaskReminders(context) { now }
        tick()
        tick()
        assertEquals(listOf("missed", "missed", "missed", "posted"), occurrenceRows().map { it["status"] })
        assertEquals(2, notifications.activeNotifications.size)
        assertEquals(setOf("missed", "task:series:${at + 3 * 86_400_000L}"),
            notifications.activeNotifications.map { it.tag }.toSet())
        assertEquals("Bạn đã lỡ 3 nhắc", notifications.activeNotifications.single { it.tag == "missed" }
            .notification.extras.getCharSequence("android.title"))
        val future = tasks.list().single { it["id"] == "future" }
        assertTrue(future["registration"] in listOf("exact", "approx"))
    }

    @Test fun thresholdIsThirtyMinutesAndRecoveryDoesNotDuplicate() {
        val at = now + 60_000
        tasks.put(schedule("older", at))
        tasks.put(schedule("recent", at + 60_000))
        now = at + 30 * 60_000
        tick()
        tick()
        assertEquals(listOf("missed", "posted"), occurrenceRows().map { it["status"] })
        assertEquals(2, notifications.activeNotifications.size)
    }

    @Test fun snoozeThenDoneRejectsOldAndRepeatedActions() {
        val at = now + 60_000
        tasks.put(schedule("series", at, "daily"))
        now = at
        tick()
        tasks.notification("snooze", "series", at, 1)
        tasks.notification("done", "series", at, 1)
        assertEquals("snoozed", occurrenceRows().single()["status"])
        assertEquals(at + 15 * 60_000, occurrenceRows().single()["fire_at"])
        assertEquals(0, notifications.activeNotifications.size)
        now += 15 * 60_000
        tick()
        tasks.notification("done", "series", at, 2)
        tasks.notification("done", "series", at, 2)
        assertEquals("done", occurrenceRows().single()["status"])
        assertEquals(at + 86_400_000L, tasks.list().single()["next_at"])
        assertEquals(0, notifications.activeNotifications.size)
    }

    @Test fun snoozingAnUpcomingTaskMovesItLater() {
        val at = now + 86_400_000L
        tasks.put(schedule("tomorrow", at))
        val row = tasks.list().single()
        val args = JSONObject().put("id", "tomorrow").put("version", row["version"]).put("minutes", 30)
        assertTrue(tasks.change(args, "snooze"))
        assertEquals(at + 30 * 60_000L, occurrenceRows().single()["fire_at"])
        assertEquals(at + 30 * 60_000L, tasks.list().single()["at"])
        assertEquals(0, notifications.activeNotifications.size)
    }

    @Test fun oneShotDoneAndSeriesStopUseConditionalVersions() {
        val at = now + 60_000
        tasks.put(schedule("first", at))
        tasks.put(schedule("second", at, "daily"))
        val series = tasks.list().first { it["id"] == "second" }
        val stop = JSONObject().put("id", "second").put("version", series["version"])
        assertTrue(tasks.change(stop, "stop"))
        assertFalse(tasks.change(stop, "stop"))
        now = at
        tick()
        tasks.notification("done", "first", at, 1)
        tasks.notification("done", "first", at, 1)
        assertEquals("done", occurrenceRows().single()["status"])
        assertTrue(tasks.list().isEmpty())
        assertEquals(0, notifications.activeNotifications.size)
    }

    @Test fun interruptedMigrationIsIdempotentAndKeepsLegacyDataUntilCopyExists() {
        val legacy = context.getSharedPreferences("personal_reminders", Context.MODE_PRIVATE)
        val fake = JSONObject().put("title", "Mẫu A").put("at", now + 600_000).toString()
        assertTrue(legacy.edit().putString("original", fake).commit())
        tick()
        assertFalse(legacy.contains("original"))
        val migrated = tasks.list().single()
        assertEquals("legacy:original", migrated["id"])
        assertEquals("Mẫu A", migrated["title"])
        assertEquals(now + 600_000, migrated["at"])
        assertTrue(legacy.edit().putString("original", fake).commit())
        tasks.close()
        tasks = TaskReminders(context) { now }
        tick()
        assertFalse(legacy.contains("original"))
        assertEquals(listOf(migrated), tasks.list())
    }

    @Test fun bootAndPackageReplacementUsePersonalReceiver() {
        for (action in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED)) {
            val intent = Intent(context, PersonalReminderReceiver::class.java).setAction(action)
            context.sendBroadcast(intent)
            org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle()
            TaskReminders.worker.submit {}.get(5, TimeUnit.SECONDS)
        }
        assertTrue(context.getDatabasePath("z_tasks.db").exists())
    }
}
