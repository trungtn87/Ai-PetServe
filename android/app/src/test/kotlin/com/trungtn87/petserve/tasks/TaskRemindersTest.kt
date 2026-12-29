package com.trungtn87.petserve.tasks

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import com.trungtn87.petserve.alarm.PersonalReminderReceiver
import com.trungtn87.petserve.alarm.RingService
import com.trungtn87.petserve.alarm.Countdown
import org.robolectric.shadows.ShadowAlarmManager
import org.robolectric.shadows.ShadowSystemClock
import java.time.Duration
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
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
    private val helper get() = TaskDatabase.getInstance(context)
    private fun occurrenceRows() =
        helper.readableDatabase.rows("SELECT * FROM occurrences ORDER BY scheduled_at, rowid")
    private fun tick() = tasks.prepare()

    @Before fun setup() {
        tasks = TaskReminders(context) { now }
    }

    @After fun close() {
        TaskDatabase.resetForTests()
    }

    @Test fun loadTasksSnapshotReconcilesAndGroupsOccurrencesInDisplayOrder() {
        val at = now + 60_000
        tasks.put(schedule("future", at + 86_400_000))
        tasks.put(schedule("older", at))
        tasks.put(schedule("later", at + 60_000))
        tasks.put(schedule("finished", at))
        assertTrue(tasks.change(JSONObject().put("id", "finished").put("version", 1), "done"))
        now = at + 31 * 60_000

        val snapshot = tasks.loadTasksSnapshot()
        fun rows(key: String) = (snapshot.getValue(key) as List<*>).map { it as Map<*, *> }
        val active = rows("active")
        assertEquals(listOf("older", "later", "future"), active.map { it["id"] })
        assertEquals(listOf(at, at + 60_000, null), active.map { it["one_shot_missed_at"] })
        assertEquals(active.first()["registration"], snapshot["mode"])
        assertEquals("finished", rows("done").single()["id"])
        assertEquals("done", rows("done").single()["occurrence_status"])
        assertEquals(listOf("later", "older"), rows("missed").map { it["id"] })
        assertEquals(at, rows("missed").last()["scheduled_at"])
        assertEquals(at, rows("missed").last()["fire_at"])
        assertEquals("missed", rows("missed").last()["occurrence_status"])
    }

    @Test fun snapshotKeepsPostedAndSnoozedOccurrencesSeparateFromTheNextRepeat() {
        val today = now + 60_000
        val tomorrow = today + 86_400_000
        tasks.put(schedule("series", today, "daily"))
        now = today
        val args = JSONObject().put("id", "series").put("version", tasks.list().single()["version"])
        assertTrue(tasks.change(args.put("occurrence", tomorrow), "snooze"))

        val active = (tasks.loadTasksSnapshot()["active"] as List<*>).map { it as Map<*, *> }
        val next = tomorrow + 86_400_000
        assertEquals(listOf("posted", "snoozed", null), active.map { it["occurrence_status"] })
        assertEquals(listOf(today, tomorrow, next), active.map { it["scheduled_at"] })
        assertEquals(listOf(today, tomorrow + 900_000, next), active.map { it["fire_at"] })
        assertEquals(today, tasks.list().single()["due_at"])
        assertTrue(tasks.change(args.put("version", active.first()["version"])
            .put("occurrence", active.first()["scheduled_at"]), "done"))
        assertEquals(listOf("done", "snoozed"), occurrenceRows().map { it["status"] })
    }

    @Test fun snoozedDeadlineAndFutureCheckUseTheCreationZoneAcrossMidnight() {
        val original = TimeZone.getDefault()
        try {
            TimeZone.setDefault(TimeZone.getTimeZone("America/Los_Angeles"))
            val at = millis("2026-08-12T16:55:00Z") // 23:55 in the stored zone
            tasks.put(schedule("once", at))
            assertTrue(tasks.change(JSONObject().put("id", "once").put("version", 1), "snooze"))
            val row = (tasks.loadTasksSnapshot()["active"] as List<*>).single() as Map<*, *>
            assertEquals("23:55", row["local_time"])
            assertEquals("2026-08-13", row["wallDate"])
            assertEquals("00:10", row["wallTime"])
            val edit = schedule("once", at).put("version", row["version"])
                .put("zone", ZoneId.systemDefault().id).put("wallDate", "2026-08-12")
            assertEquals("past", tasks.put(edit.put("localTime", "23:45")))
            assertEquals(at + 900_000, tasks.list().single()["due_at"])
            // A device preview in Tokyo is already past, but 00:20 in Vietnam is still ahead.
            TimeZone.setDefault(TimeZone.getTimeZone("Asia/Tokyo"))
            edit.put("at", millis("2026-08-12T15:20:00Z")).put("zone", ZoneId.systemDefault().id)
            tasks.put(edit.put("wallDate", "2026-08-13").put("localTime", "00:20"))
            val saved = tasks.list().single()
            assertEquals("Asia/Ho_Chi_Minh", saved["zone"])
            assertEquals(millis("2026-08-12T17:20:00Z"), saved["due_at"])
        } finally {
            TimeZone.setDefault(original)
        }
    }

    @Test fun sharedDatabaseReadsCommittedDataDuringWrite() {
        tasks.put(schedule("sample", now + 60_000))
        val db = helper.writableDatabase
        assertTrue(db.isWriteAheadLoggingEnabled)
        assertEquals(5000L, db.rows("PRAGMA busy_timeout").single().values.single())
        assertEquals(1L, db.rows("PRAGMA foreign_keys").single().values.single())
        fun readTitle() = TaskReminders.worker.submit<String> {
            val reader = TaskDatabase.getInstance(android.content.ContextWrapper(context)).readableDatabase
            assertSame(db, reader)
            reader.rows("SELECT title FROM tasks WHERE id='sample'").single()["title"] as String
        }.get(5, TimeUnit.SECONDS)

        db.atomic {
            assertEquals(5000L, db.rows("PRAGMA busy_timeout").single().values.single())
            db.execSQL("UPDATE tasks SET title='Đã sửa' WHERE id='sample'")
            assertEquals("Việc mẫu", readTitle())
        }
        assertEquals("Đã sửa", readTitle())
    }

    @Test fun resumeBroadcastAndQueuedSnapshotKeepTheSameDatabaseOpen() {
        val db = helper.writableDatabase
        context.sendBroadcast(Intent(context, PersonalReminderReceiver::class.java))
        org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle()
        val snapshot = TaskReminders.worker.submit<Map<String, Any>> {
            assertNotNull(notifications.getNotificationChannel("z_tasks"))
            TaskReminders(context).loadTasksSnapshot()
        }.get(5, TimeUnit.SECONDS)
        assertSame(db, helper.writableDatabase)
        assertTrue((snapshot["active"] as List<*>).isEmpty())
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

    @Test fun tenYearClockJumpKeepsRecentDailyRemindersAndFinishesUnder200ms() {
        tasks.put(schedule("series", now + 60_000, "daily"))
        now = millis("2036-08-12T16:56:00Z")
        val elapsed = kotlin.system.measureNanoTime { tasks.prepare(restore = true) }
        println("Ten-year reminder recovery: ${elapsed / 1_000_000.0} ms")
        assertTrue("Restoration took ${elapsed / 1_000_000} ms", elapsed < 200_000_000L)
        val rows = occurrenceRows()
        assertEquals(366, rows.size)
        assertTrue(rows.dropLast(1).all { it["status"] == "missed" })
        assertEquals("posted", rows.last()["status"])
        assertEquals(millis("2036-08-12T16:51:00Z"), rows.last()["scheduled_at"])
        assertEquals(millis("2036-08-13T16:51:00Z"), tasks.list().single()["next_at"])
        assertEquals(rows, occurrenceRows())
    }

    @Test fun cappedMonthlyCatchUpKeepsTheCurrentShortMonth() {
        tasks.put(schedule("month", millis("2026-08-31T16:51:00Z"), "monthly"))
        now = millis("2057-02-28T16:56:00Z")
        tick()
        val rows = occurrenceRows()
        assertEquals(366, rows.size)
        assertEquals("posted", rows.last()["status"])
        assertEquals(millis("2057-02-28T16:51:00Z"), rows.last()["scheduled_at"])
        assertEquals(millis("2057-03-31T16:51:00Z"), tasks.list().single()["next_at"])
    }

    @Test fun rebootRestoresFutureAndKeepsEveryMissedOccurrence() {
        val at = now + 60_000
        tasks.put(schedule("series", at, "daily"))
        tasks.put(schedule("future", now + 8 * 86_400_000L))
        TaskDatabase.resetForTests()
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

    @Test fun restoreRepostsMissingNotificationAtFiveMinutesAndMarksItMissedAtThirtyFive() {
        val at = now + 60_000
        tasks.put(schedule("T", at))
        now = at
        tick()
        val posted = occurrenceRows().single()
        assertEquals("posted", posted["status"])
        val original = notifications.activeNotifications.single()
        notifications.cancelAll()
        now = at + 5 * 60_000
        tick() // Normal refresh must respect a dismissal.
        assertTrue(notifications.activeNotifications.isEmpty())

        tasks.prepare(restore = true)
        val restored = notifications.activeNotifications.single()
        assertEquals(original.tag, restored.tag)
        assertEquals(original.id, restored.id)
        assertEquals(posted, occurrenceRows().single())
        assertTrue(restored.notification.flags and Notification.FLAG_ONLY_ALERT_ONCE != 0)
        assertEquals(listOf("Hoãn", "Xong"), restored.notification.actions.map { it.title })
        assertEquals(original.notification.actions.map { it.actionIntent },
            restored.notification.actions.map { it.actionIntent })

        now = at + 35 * 60_000
        tasks.prepare(restore = true)
        assertEquals(posted, occurrenceRows().single()) // Still visible after an update.
        notifications.cancelAll()
        tasks.prepare(restore = true)
        assertEquals("missed", occurrenceRows().single()["status"])
        assertEquals("missed", notifications.activeNotifications.single().tag)
        assertEquals(at, tasks.list().single()["one_shot_missed_at"])
    }

    @Test fun restoreUsesSnoozedFireTimeAndIncludesTheThirtyMinuteBoundary() {
        val at = now + 60_000
        tasks.put(schedule("T", at, "daily"))
        now = at
        tick()
        tasks.notification("snooze", "T", at, 1)
        now += 15 * 60_000
        tick()
        notifications.cancelAll()
        now += 30 * 60_000 - 1
        tasks.prepare(restore = true)
        assertEquals("task:T:$at", notifications.activeNotifications.single().tag)
        notifications.cancelAll()
        now++
        tasks.prepare(restore = true)
        assertEquals("missed", occurrenceRows().single()["status"])
        assertEquals(at + 86_400_000L, helper.readableDatabase.rows("SELECT due_at FROM tasks").single()["due_at"])
    }

    @Test fun blockedCreationCanBeEditedAndCancelledWithoutLeavingAHiddenReminder() {
        shadowOf(notifications).setNotificationsEnabled(false)
        val at = now + 60_000
        val later = at + 60_000
        assertEquals("blocked", tasks.put(schedule("T", at)))
        val saved = tasks.list().single()
        assertEquals("blocked", saved["registration"])
        assertEquals("blocked", tasks.put(schedule("T", at)))
        assertEquals("changed", tasks.put(schedule("T", later)))
        assertEquals("changed", tasks.put(schedule("T", at, "daily")))
        assertEquals(saved, tasks.list().single())

        assertEquals("blocked", tasks.put(schedule("T", later).put("version", saved["version"])))
        val edited = tasks.list().single()
        assertEquals(later, edited["due_at"])
        assertEquals(later, edited["next_at"])
        assertTrue(tasks.change(JSONObject().put("id", "T").put("version", edited["version"]), "stop"))
        shadowOf(notifications).setNotificationsEnabled(true)
        now = later
        tasks.prepare(restore = true)
        assertTrue(tasks.list().isEmpty())
        assertTrue(occurrenceRows().isEmpty())
        assertTrue(notifications.activeNotifications.isEmpty())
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

    @Test fun ignoredDailyRemindersBecomeMissedAndAppDoneClosesLatest() {
        val first = now + 60_000
        val day = 86_400_000L
        tasks.put(schedule("series", first, "daily"))
        now = first
        tick()
        notifications.cancel("task:series:$first", 4020) // Swipe away the first notification.
        for (offset in 1..3) {
            now = first + offset * day
            tick()
        }
        assertEquals(listOf("missed", "missed", "missed", "posted"), occurrenceRows().map { it["status"] })
        assertEquals(setOf("missed", "task:series:$now"), notifications.activeNotifications.map { it.tag }.toSet())
        val row = tasks.list().single()
        assertEquals(now, row["due_at"])
        assertTrue(tasks.change(JSONObject().put("id", "series").put("version", row["version"]), "done"))
        assertEquals(listOf("missed", "missed", "missed", "done"), occurrenceRows().map { it["status"] })
        assertEquals(now + day, tasks.list().single()["due_at"])
        assertEquals(listOf("missed"), notifications.activeNotifications.map { it.tag })
    }

    @Test fun oldStoredDueDateIsRepairedBeforeTheNextReminder() {
        val first = now + 60_000
        val next = first + 86_400_000L
        tasks.put(schedule("series", first, "daily"))
        now = next
        tick()
        helper.writableDatabase.apply {
            execSQL("""UPDATE occurrences SET status='posted'
                WHERE reminder_id='series' AND scheduled_at=?""", arrayOf(first))
            execSQL("UPDATE tasks SET due_at=? WHERE id='series'", arrayOf(first))
        }
        TaskDatabase.resetForTests()
        tasks = TaskReminders(context) { now }
        assertEquals(next, tasks.list().single()["due_at"])
        assertEquals(listOf("missed", "posted"), occurrenceRows().map { it["status"] })
    }

    @Test fun dismissingMissedOccurrencesUpdatesSummaryAndKeepsSkippedHistory() {
        val first = now + 60_000
        tasks.put(schedule("series", first, "daily"))
        now = first + 3 * 86_400_000L
        tick()
        val row = tasks.list().single()
        val selection = JSONObject().put("id", "series").put("version", row["version"]).put("occurrence", first)
        assertTrue(tasks.change(selection, "skip"))
        assertFalse(tasks.change(selection, "skip"))
        assertEquals("Bạn đã lỡ 2 nhắc", notifications.activeNotifications.single { it.tag == "missed" }
            .notification.extras.getCharSequence("android.title"))
        assertEquals(2, tasks.skipAllMissed())
        val saved = occurrenceRows()
        assertEquals(listOf("skipped", "skipped", "skipped", "posted"), saved.map { it["status"] })
        assertEquals(listOf("task:series:$now"), notifications.activeNotifications.map { it.tag })
        assertEquals(now, tasks.list().single()["due_at"])
        assertEquals(0, tasks.skipAllMissed())
        assertEquals(saved, occurrenceRows())
    }

    @Test fun earlierSnoozeSurvivesNextOccurrenceAndStillFires() {
        val first = now + 60_000
        val next = first + 86_400_000L
        tasks.put(schedule("series", first, "daily"))
        now = first
        tick()
        val row = tasks.list().single()
        val snooze = JSONObject().put("id", "series").put("version", row["version"]).put("minutes", 1470)
        assertTrue(tasks.change(snooze, "snooze"))
        now = next
        tick()
        assertEquals(listOf("snoozed", "posted"), occurrenceRows().map { it["status"] })
        assertEquals(next, tasks.list().single()["due_at"])
        val latest = tasks.list().single()
        assertTrue(tasks.change(JSONObject().put("id", "series").put("version", latest["version"]), "done"))
        assertEquals(listOf("snoozed", "done"), occurrenceRows().map { it["status"] })
        now = next + 30 * 60_000
        tick()
        tick()
        assertEquals(listOf("posted", "done"), occurrenceRows().map { it["status"] })
        assertEquals(listOf("task:series:$first"), notifications.activeNotifications.map { it.tag })
    }

    @Test fun oneShotMissedCanStillBeCompletedOrDismissedIndividually() {
        val at = now + 60_000
        tasks.put(schedule("complete", at))
        tasks.put(schedule("dismiss", at))
        now = at + 30 * 60_000
        tick()
        val rows = tasks.list().associateBy { it["id"] }
        for ((id, action) in listOf("complete" to "done", "dismiss" to "skip")) {
            val row = rows.getValue(id)
            assertEquals(at, row["due_at"])
            assertEquals(at, row["one_shot_missed_at"])
            assertTrue(tasks.change(JSONObject().put("id", id).put("version", row["version"])
                .put("occurrence", at), action))
        }
        assertTrue(tasks.list().isEmpty())
        assertEquals(setOf("done", "skipped"), occurrenceRows().map { it["status"] }.toSet())
        assertTrue(notifications.activeNotifications.isEmpty())
    }

    @Test fun legacyNotificationChannelIsRemovedWithoutChangingCurrentChannels() {
        notifications.createNotificationChannel(android.app.NotificationChannel(
            "personal_reminders", "Nhắc việc cá nhân", NotificationManager.IMPORTANCE_DEFAULT))
        tick()
        tick()
        assertNull(notifications.getNotificationChannel("personal_reminders"))
        assertNotNull(notifications.getNotificationChannel("z_tasks"))
        assertNotNull(notifications.getNotificationChannel("z_tasks_missed"))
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

    @Test fun oneShotSnoozedTo0815CanBeRescheduledAndCompletedAt0800() {
        val at = millis("2026-08-13T01:00:00Z") // 08:00 in Asia/Ho_Chi_Minh
        val args = schedule("once", at)
        tasks.put(args)
        assertTrue(tasks.change(args.put("version", tasks.list().single()["version"]), "snooze"))
        assertEquals(at + 15 * 60_000, tasks.list().single()["at"])
        tasks.put(args.put("version", tasks.list().single()["version"]))
        val cancelled = occurrenceRows().single()
        assertEquals("cancelled", cancelled["status"])
        assertTrue(notifications.activeNotifications.isEmpty())

        now = at
        tick()
        assertEquals("task:once:$at", notifications.activeNotifications.single().tag)
        tasks.notification("done", "once", at, 1)
        assertEquals(listOf("cancelled", "done"), occurrenceRows().map { it["status"] })
        assertEquals(cancelled, occurrenceRows().first())
        assertTrue(tasks.list().isEmpty())
        now += 15 * 60_000
        tick()
        assertTrue(notifications.activeNotifications.isEmpty())
    }

    @Test fun dailyReminderCompletedEarlyCanFireAgainAtTheSame0800() {
        val at = millis("2026-08-13T01:00:00Z")
        val args = schedule("daily", at, "daily")
        tasks.put(args)
        assertTrue(tasks.change(args.put("version", tasks.list().single()["version"]), "done"))
        val completed = occurrenceRows().single()
        assertEquals("done", completed["status"])
        tasks.put(args.put("version", tasks.list().single()["version"]))
        assertEquals(at, tasks.list().single()["next_at"])
        assertTrue(notifications.activeNotifications.isEmpty())

        now = at
        tick()
        tick()
        assertEquals("task:daily:$at", notifications.activeNotifications.single().tag)
        assertEquals(listOf("done", "posted"), occurrenceRows().map { it["status"] })
        tasks.notification("done", "daily", at, 1)
        assertEquals(listOf("done", "done"), occurrenceRows().map { it["status"] })
        assertEquals(completed, occurrenceRows().first())
        assertEquals(at + 86_400_000L, tasks.list().single()["next_at"])
    }

    @Test fun reschedulingAfterClockRollbackKeepsSkippedHistoryThroughSnooze() {
        val at = now + 60_000
        val args = schedule("daily", at, "daily")
        tasks.put(args)
        now = at + 30 * 60_000
        assertEquals(1, tasks.skipAllMissed())
        val skipped = occurrenceRows().single()
        assertEquals("skipped", skipped["status"])

        now = at - 60_000
        tasks.put(args.put("version", tasks.list().single()["version"]))
        now = at
        tick()
        tasks.notification("snooze", "daily", at, 1)
        now += 15 * 60_000
        tick()
        // Both rows now have the same reminder, scheduled time and version.
        assertEquals(listOf("skipped", "posted"), occurrenceRows().map { it["status"] })
        tasks.notification("done", "daily", at, 2)
        assertEquals(listOf("skipped", "done"), occurrenceRows().map { it["status"] })
        assertEquals(skipped, occurrenceRows().first())
    }

    @Test fun failedUpcomingChangeRollsBackAdvanceAndOccurrence() {
        val at = now + 60_000
        val args = schedule("daily", at, "daily")
        tasks.put(args)
        val before = tasks.list().single()
        val db = helper.writableDatabase
        // Simulate a conditional task update matching no row after advance().
        db.execSQL("""CREATE TRIGGER reject_change BEFORE UPDATE OF due_at ON tasks
            BEGIN SELECT RAISE(IGNORE); END""")
        assertFalse(tasks.change(args.put("version", before["version"]), "done"))
        assertEquals(at, db.rows("SELECT next_at FROM reminders").single()["next_at"])
        assertTrue(occurrenceRows().isEmpty())
    }

    @Test fun ringIsOptInAndPreservedWhenRescheduledOrSnoozed() {
        val at = now + 60_000
        tasks.put(schedule("ring", at).put("ring", true))
        tasks.put(schedule("ring", at + 1000).put("version", tasks.list().single()["version"]))
        assertEquals(1L, tasks.list().single()["ring"])
        now = at + 1000
        tick()
        val first = RingService.items(context).single()
        assertEquals("ring", first.id)
        assertEquals(300_000L, first.until - android.os.SystemClock.elapsedRealtime())
        assertTrue(notifications.activeNotifications.isEmpty())
        assertNotNull(shadowOf(context).nextStartedService)
        tick()
        assertNull(shadowOf(context).nextStartedService)
        tasks.notification("snooze", first.id, first.occurrence, first.version)
        assertTrue(RingService.items(context).isEmpty())
        val before = tasks.list().single()
        tasks.put(schedule("ring", at).put("version", before["version"]).put("keepSchedule", true).put("ring", true))
        assertEquals(before["at"], tasks.list().single()["at"])
        now += 900_000
        tick()
        assertEquals(1, RingService.items(context).size)
        tasks.notification("done", first.id, first.occurrence, first.version)
        assertEquals("posted", occurrenceRows().single()["status"])
        tasks.change(JSONObject().put("id", first.id).put("version", tasks.list().single()["version"]), "done")
        assertTrue(RingService.items(context).isEmpty())
    }

    @Test fun queuedReconciliationCannotRestartSilencedTask() = silenceAfterReconciliation(false)
    @Test fun queuedReconciliationKeepsOtherTaskRinging() = silenceAfterReconciliation(true)

    private fun silenceAfterReconciliation(withOther: Boolean) {
        val at = now + 60_000
        tasks.put(schedule("a", at).put("ring", true))
        if (withOther) tasks.put(schedule("b", at).put("ring", true))
        now = at
        tick()
        val item = RingService.items(context).single { it.id == "a" }
        // Hold the worker until taskAction has removed the item and queued finishRing.
        val gate = java.util.concurrent.CountDownLatch(1)
        val pending = TaskReminders.worker.submit {
            check(gate.await(5, TimeUnit.SECONDS))
            tasks.reconcileRinging()
            assertTrue(item in RingService.items(context))
        }
        try {
            item.handle(context, "silence")
            assertFalse(item in RingService.items(context))
        } finally {
            gate.countDown()
        }
        pending.get(5, TimeUnit.SECONDS)
        TaskReminders.worker.submit {}.get(5, TimeUnit.SECONDS)
        assertEquals(if (withOther) listOf("b") else emptyList<String>(), RingService.items(context).map { it.id })
        val notice = notifications.activeNotifications.single()
        assertEquals("task:a:$at", notice.tag)
        assertEquals("z_tasks_missed", notice.notification.channelId)
        val channel = notifications.getNotificationChannel(notice.notification.channelId)
        assertNull(channel.sound)
        assertFalse(channel.shouldVibrate())
    }

    @Test fun deadlineRestoreAndLateCutoff() {
        val at = now + 60_000
        tasks.put(schedule("normal", at))
        tasks.put(schedule("nine", at + 120_000).put("ring", true))
        tasks.put(schedule("eleven", at).put("ring", true))
        now = at + 660_000
        tick()
        assertEquals("nine", RingService.items(context).single().id)
        assertEquals(2, notifications.activeNotifications.size)
        ShadowSystemClock.advanceBy(Duration.ofMinutes(5))
        tick()
        assertTrue(RingService.items(context).isEmpty())
        assertEquals(3, notifications.activeNotifications.size)
        assertEquals(3, tasks.list().size)
        notifications.cancelAll()
        tasks.prepare(restore = true)
        assertTrue(RingService.items(context).isEmpty())
        assertEquals(3, notifications.activeNotifications.size)
    }

    @Test fun simultaneousTasksAndTimerYieldToAlarm() {
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        val at = now + 60_000
        for (id in listOf("a","b")) tasks.put(schedule(id, at).put("ring", true))
        val timer = Countdown(context)
        val id = timer.start(60)["id"] as String
        now = at
        tick()
        ShadowSystemClock.advanceBy(Duration.ofMinutes(1))
        timer.finish(id)
        assertEquals(3, RingService.items(context).size)
        tasks.put(schedule("a", at).put("version", tasks.list().first { it["id"] == "a" }["version"])
            .put("keepSchedule", true).put("ring", false))
        assertEquals(2, RingService.items(context).size)
        RingService.yieldToAlarm(context)
        assertTrue(RingService.items(context).isEmpty())
        TaskReminders.worker.submit {}.get(5, TimeUnit.SECONDS)
        assertEquals(2, tasks.list().size)
    }

    @Test fun upgradeFromV3PreservesAllRows() = checkUpgrade(3)
    @Test fun upgradeFromV1KeepsAllTasksRemindersAndOccurrenceStates() = checkUpgrade(1)
    @Test fun upgradeFromV2PreservesAllThreeTablesWithoutEnablingAdvance() = checkUpgrade(2)

    private fun checkUpgrade(oldVersion: Int) {
        fun snapshot(db: SQLiteDatabase) = listOf(
            db.rows("SELECT * FROM tasks ORDER BY id"),
            db.rows("""SELECT id,task_id,rule,local_time,zone,rule_day,rule_month,leap_march,
                next_at,registration,version FROM reminders ORDER BY id"""),
            db.rows("""SELECT reminder_id, scheduled_at, fire_at, status, version
                FROM occurrences ORDER BY scheduled_at"""),
        )
        val original = context.openOrCreateDatabase("z_tasks.db", Context.MODE_PRIVATE, null).use { db ->
            db.execSQL("""CREATE TABLE tasks (
                id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL, note TEXT NOT NULL DEFAULT '',
                status TEXT NOT NULL DEFAULT 'active', due_at INTEGER NOT NULL, source TEXT NOT NULL,
                version INTEGER NOT NULL DEFAULT 1, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL)""")
            db.execSQL("""CREATE TABLE reminders (
                id TEXT PRIMARY KEY NOT NULL, task_id TEXT NOT NULL UNIQUE REFERENCES tasks(id),
                rule TEXT NOT NULL, local_time TEXT NOT NULL, zone TEXT NOT NULL,
                rule_day INTEGER NOT NULL, rule_month INTEGER NOT NULL, leap_march INTEGER NOT NULL,
                next_at INTEGER, registration TEXT NOT NULL DEFAULT 'pending', version INTEGER NOT NULL DEFAULT 1)""")
            db.execSQL("""CREATE TABLE occurrences (
                reminder_id TEXT NOT NULL REFERENCES reminders(id), scheduled_at INTEGER NOT NULL,
                fire_at INTEGER NOT NULL, status TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 1,
                PRIMARY KEY(reminder_id, scheduled_at))""")
            db.execSQL("CREATE INDEX occurrences_fire ON occurrences(status, fire_at)")
            db.execSQL("INSERT INTO tasks VALUES ('a','Mẫu','Ghi chú','active',900,'local',4,10,20)")
            db.execSQL("INSERT INTO reminders VALUES ('a','a','daily','08:00','UTC',1,1,0,900,'exact',5)")
            val states = listOf("done", "skipped", "cancelled", "pending", "posted", "snoozed", "missed")
            for ((i, status) in states.withIndex()) {
                db.execSQL("INSERT INTO occurrences VALUES ('a',?,?,?,?)", arrayOf<Any>(i, i + 20, status, i + 2))
            }
            if (oldVersion >= 2) {
                db.execSQL("ALTER TABLE occurrences RENAME TO old_occurrences")
                db.execSQL("DROP INDEX occurrences_fire")
                db.execSQL("""CREATE TABLE occurrences (
                    id INTEGER PRIMARY KEY AUTOINCREMENT, reminder_id TEXT NOT NULL REFERENCES reminders(id),
                    scheduled_at INTEGER NOT NULL, fire_at INTEGER NOT NULL, status TEXT NOT NULL,
                    version INTEGER NOT NULL DEFAULT 1)""")
                db.execSQL("INSERT INTO occurrences SELECT rowid,* FROM old_occurrences")
                db.execSQL("DROP TABLE old_occurrences")
                db.execSQL("""CREATE UNIQUE INDEX occurrences_active ON occurrences(reminder_id, scheduled_at)
                    WHERE status IN $ACTIVE_OCCURRENCE_STATUSES""")
                db.execSQL("CREATE INDEX occurrences_fire ON occurrences(status, fire_at)")
                db.execSQL("UPDATE reminders SET rule='yearly'")
            }
            if (oldVersion == 3) {
                db.execSQL("ALTER TABLE reminders ADD COLUMN calendar TEXT NOT NULL DEFAULT 'solar'")
                db.execSQL("ALTER TABLE reminders ADD COLUMN advance_days TEXT")
                db.execSQL("ALTER TABLE reminders ADD COLUMN advance_from INTEGER")
                db.execSQL("ALTER TABLE reminders ADD COLUMN advance_sent TEXT NOT NULL DEFAULT ''")
            }
            db.version = oldVersion
            snapshot(db)
        }
        helper.use {
            val db = it.writableDatabase
            assertEquals(4, db.version)
            val row = db.rows("SELECT * FROM reminders").single()
            assertEquals(0L, row["ring"])
            assertEquals("solar", row["calendar"])
            assertNull(row["advance_days"])
            if (oldVersion == 2) assertEquals((1L..7L).toList(), db.rows("SELECT id FROM occurrences ORDER BY id").map { it["id"] })
            assertEquals(original, snapshot(db))
            assertTrue(db.rows("PRAGMA foreign_key_check").isEmpty())
        }
        helper.use {
            val db = it.writableDatabase
            assertEquals(original, snapshot(db))
            // Only the three terminal states should allow another delivery at the same time.
            db.execSQL("""INSERT OR IGNORE INTO occurrences(reminder_id, scheduled_at, fire_at, status)
                SELECT reminder_id, scheduled_at, scheduled_at, 'pending' FROM occurrences""")
            val reused = db.rows("""SELECT scheduled_at FROM occurrences
                GROUP BY reminder_id, scheduled_at HAVING COUNT(*) > 1 ORDER BY scheduled_at""")
            assertEquals(listOf(0L, 1L, 2L), reused.map { it["scheduled_at"] })
        }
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
        val at = now + 624_517
        val fake = JSONObject().put("title", "Mẫu A").put("at", at).toString()
        assertTrue(legacy.edit().putString("original", fake).commit())
        tick()
        assertFalse(legacy.contains("original"))
        val migrated = tasks.list().single()
        assertEquals("legacy:original", migrated["id"])
        assertEquals("Mẫu A", migrated["title"])
        assertEquals(at, migrated["at"])
        val local = Instant.ofEpochMilli(at).atZone(ZoneId.systemDefault()).toLocalTime()
        assertEquals(local.withNano(0).toString(), migrated["local_time"])
        assertTrue(legacy.edit().putString("original", fake).commit())
        TaskDatabase.resetForTests()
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

    @Test fun advanceStaysSilentEvenWhenTheDueTimeWillRing() {
        val due = millis("2027-04-16T01:00:00Z")
        now = due - 8 * 86_400_000L
        tasks.put(schedule("sample", due, "yearly").put("ring", true))
        now = due - 7 * 86_400_000L
        tick()
        assertEquals("z_tasks_advance", notifications.activeNotifications.single().notification.channelId)
        assertTrue(RingService.items(context).isEmpty())
        assertNull(shadowOf(context).nextStartedService)
        now = due
        tick()
        assertEquals("sample", RingService.items(context).single().id)
        assertEquals(RingService::class.java.name, shadowOf(context).nextStartedService.component!!.className)
    }

    @Test fun advanceNoticesSurviveRebootAndZoneChangeWithoutOccurrencesOrDuplicates() {
        val original = TimeZone.getDefault()
        val alarms = shadowOf(context.getSystemService(android.app.AlarmManager::class.java))
        val due = millis("2027-04-16T01:00:00Z")
        try {
            now = millis("2026-12-21T00:00:00Z")
            tasks.put(schedule("sample", due, "yearly").put("ruleDay", 10).put("ruleMonth", 3)
                .put("calendar", "lunar").put("title", "Giỗ Mẫu A"))
            assertEquals(due, tasks.list().single()["next_at"])
            TimeZone.setDefault(TimeZone.getTimeZone("America/Los_Angeles"))
            for (days in listOf(7, 1)) {
                val fire = due - days * 86_400_000L
                now = fire - 8 * 3_600_000L - 1 // 23:59:59.999 in the creation zone
                context.getSystemService(android.app.AlarmManager::class.java)
                    .cancel(requireNotNull(alarms.scheduledAlarms.single().operation))
                TaskDatabase.resetForTests()
                tasks = TaskReminders(context) { now }
                tasks.prepare(restore = true)
                assertEquals(fire, alarms.scheduledAlarms.single().triggerAtMs)
                now = fire - 1
                tick()
                assertTrue(notifications.activeNotifications.isEmpty())
                now = fire
                tick()
                val notice = notifications.activeNotifications.single().notification
                assertEquals("z_tasks_advance", notice.channelId)
                assertEquals("Còn $days ngày: Giỗ Mẫu A · 16/4", notice.extras.getString(Notification.EXTRA_TITLE))
                assertTrue(notice.actions.isNullOrEmpty())
                notifications.cancelAll()
                tasks.prepare(restore = true)
                assertTrue(notifications.activeNotifications.isEmpty())
                assertTrue(occurrenceRows().isEmpty())
            }
            assertEquals(due, alarms.scheduledAlarms.single().triggerAtMs)
            now = due
            tick()
            assertEquals("z_tasks", notifications.activeNotifications.single().notification.channelId)
            assertEquals(1, occurrenceRows().size)
        } finally {
            TimeZone.setDefault(original)
        }
    }

    @Test fun rebootAtElevenDeliversTheEightAmAdvanceOnlyOnce() {
        tasks.put(schedule("sample", millis("2027-04-16T01:00:00Z"), "yearly"))
        now = millis("2027-04-09T04:00:00Z") // 11:00 in Vietnam
        TaskDatabase.resetForTests()
        tasks = TaskReminders(context) { now }
        tasks.prepare(restore = true)
        val notice = notifications.activeNotifications.single().notification
        assertEquals("z_tasks_advance", notice.channelId)
        assertEquals("Còn 7 ngày: Việc mẫu · 16/4", notice.extras.getString(Notification.EXTRA_TITLE))
        assertTrue(occurrenceRows().isEmpty())

        notifications.cancelAll()
        TaskDatabase.resetForTests()
        tasks = TaskReminders(context) { now }
        tasks.prepare(restore = true)
        tick()
        assertTrue(notifications.activeNotifications.isEmpty())
    }

    @Test fun rebootAfterDeadlineDoesNotDeliverExpiredAdvances() {
        tasks.put(schedule("sample", millis("2027-04-16T01:00:00Z"), "yearly"))
        now = millis("2027-04-17T04:00:00Z")
        TaskDatabase.resetForTests()
        tasks = TaskReminders(context) { now }
        tasks.prepare(restore = true)
        // Only the regular missed-reminder summary remains.
        assertEquals(listOf("missed"), notifications.activeNotifications.map { it.tag })
        assertEquals("missed", occurrenceRows().single()["status"])
    }

    @Test fun advanceDefaultsAndOptOutDoNotMoveTheDeadline() {
        val at = millis("2027-04-16T01:00:00Z")
        tasks.put(schedule("solar", at, "yearly"))
        val row = tasks.list().single()
        assertEquals("7,1", row["advance_days"])
        tasks.put(schedule("solar", at, "yearly").put("version", row["version"])
            .put("keepSchedule", true).put("advanceDays", org.json.JSONArray()))
        assertEquals("", tasks.list().single()["advance_days"])
        assertEquals(at, tasks.list().single()["next_at"])
    }

    @Test fun thirtyDayLeadCanPrecedeThePreviousLunarDeadline() {
        val alarms = shadowOf(context.getSystemService(android.app.AlarmManager::class.java))
        now = millis("2027-03-20T01:00:00Z")
        val deadline = millis("2027-04-07T01:00:00Z") // 1/3, month with only 29 days
        tasks.put(schedule("sample", deadline, "monthly").put("ruleDay", 1).put("calendar", "lunar")
            .put("advanceDays", org.json.JSONArray("[30]")))
        now = millis("2027-04-06T01:00:00Z") // 30 days before 1/4 (May 6)
        assertEquals(now, alarms.scheduledAlarms.single().triggerAtMs)
        tick()
        assertTrue(occurrenceRows().isEmpty())
        assertEquals(deadline, alarms.scheduledAlarms.single().triggerAtMs)
        assertEquals("Còn 30 ngày: Việc mẫu · 6/5", notifications.activeNotifications.single()
            .notification.extras.getString(Notification.EXTRA_TITLE))
        now = deadline
        tick()
        assertEquals(1, occurrenceRows().size)
        assertEquals(2, notifications.activeNotifications.size)
    }

    @Test fun lunarCatchUpKeepsOnlyLatest366IncludingLeapMonths() {
        now = millis("2026-12-21T00:00:00Z")
        tasks.put(schedule("sample", millis("2026-12-23T01:00:00Z"), "monthly")
            .put("ruleDay", 15).put("calendar", "lunar"))
        assertEquals("1", tasks.list().single()["advance_days"])
        now = millis("2060-12-21T00:00:00Z")
        tasks.prepare(restore = true)
        tick()
        val rows = occurrenceRows()
        assertEquals(366, rows.size)
        assertTrue(now - (rows.last()["scheduled_at"] as Long) < 31 * 86_400_000L)
        assertTrue((tasks.list().single()["next_at"] as Long) > now)
    }
}
