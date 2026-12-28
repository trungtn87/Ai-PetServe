package com.trungtn87.petserve.alarm

import android.app.AlarmManager
import android.app.Application
import android.content.ContextWrapper
import android.content.SharedPreferences
import android.os.UserManager
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowSystem
import org.robolectric.shadows.ShadowSystemClock
import java.time.Duration
import java.util.Calendar

@RunWith(RobolectricTestRunner::class)
// Route System.currentTimeMillis() in the code under test through Robolectric's clock.
@Config(sdk = [34], application = Application::class, instrumentedPackages = ["com.trungtn87.petserve.alarm"])
class AlarmSchedulerTest {
    private val app = RuntimeEnvironment.getApplication()
    private val manager = app.getSystemService(AlarmManager::class.java)
    private val scheduler = AlarmScheduler(app)
    private val saved get() = scheduler.alarms().single()
    private val queue get() = JSONArray(scheduler.prefs.getString("queue", "[]"))

    private fun morning(days: Int, hour: Int = 8) = Calendar.getInstance().apply {
        timeInMillis = ShadowSystem.currentTimeMillis()
        add(Calendar.DAY_OF_YEAR, days)
        set(Calendar.HOUR_OF_DAY, hour)
        set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
    }.timeInMillis

    private fun alarm(at: Long) = JSONObject()
        .put("id", "sample").put("label", "A").put("time_hhmm", "08:00")
        .put("repeat_days", JSONArray()).put("triggerAtMillis", at)

    @Test fun missionSettingSurvivesRestoreAndEditsOnlyAffectFutureOccurrences() {
        val at = morning(2)
        scheduler.schedule(alarm(at))
        assertTrue(saved.getBoolean("englishMission"))
        scheduler.edit(alarm(morning(1)).put("englishMission", false).put("expectedRevision", 1))
        assertEquals(at, saved.getLong("triggerAtMillis"))
        scheduler.restore()
        assertFalse(AlarmScheduler(app).alarms().single().getBoolean("englishMission"))
        advanceTo(at)
        assertTrue(scheduler.consume("sample", at))
        scheduler.edit(alarm(morning(1)).put("englishMission", true)
            .put("expectedRevision", saved.getLong("revision")))
        assertFalse(saved.getBoolean("enabled"))
        assertTrue(saved.getBoolean("englishMission"))
        assertFalse(scheduler.hydrate(queue.getJSONObject(0)).getBoolean("englishMission"))
    }

    @Test fun editingEnabledAlarmReplacesTheOnlyAppointment() {
        scheduler.schedule(alarm(morning(1)))
        val next = morning(1, 9)
        scheduler.edit(alarm(next).put("time_hhmm", "09:00").put("expectedRevision", 1))

        assertTrue(saved.getBoolean("enabled"))
        assertEquals("09:00", saved.getString("time_hhmm"))
        assertEquals(next, shadowOf(manager).scheduledAlarms.single().triggerAtMs)
    }

    @Test fun editingDisabledAlarmPersistsChangesWithoutRearming() {
        scheduler.schedule(alarm(morning(1)))
        scheduler.cancel("sample")
        val next = morning(1, 9)
        scheduler.edit(alarm(next).put("time_hhmm", "09:00").put("label", "B")
            .put("repeat_days", JSONArray("[1,3]")).put("expectedRevision", 2))

        val reopened = AlarmScheduler(app)
        reopened.restore()
        val row = reopened.alarms().single()
        assertFalse(row.getBoolean("enabled"))
        assertEquals("B", row.getString("label"))
        assertEquals("09:00", row.getString("time_hhmm"))
        assertEquals("[1,3]", row.getJSONArray("repeat_days").toString())
        assertEquals(next, row.getLong("triggerAtMillis"))
        assertTrue(shadowOf(manager).scheduledAlarms.isEmpty())
    }

    @Test fun labelOnlyEditIgnoresRecomputedOneShotDateEvenAfterRestore() {
        val original = morning(3)
        scheduler.schedule(alarm(original))
        val date = saved.getString("targetDate")
        scheduler.edit(alarm(morning(1)).put("label", "B").put("expectedRevision", 1))

        assertEquals("B", saved.getString("label"))
        assertEquals(date, saved.getString("targetDate"))
        assertEquals(original, saved.getLong("triggerAtMillis"))
        scheduler.restore()
        assertEquals(original, manager.nextAlarmClock.triggerTime)
    }

    @Test fun staleEditorCannotOverwriteNewerDetailsOrReenableCancelledAlarm() {
        scheduler.schedule(alarm(morning(1)))
        val stale = alarm(morning(2)).put("expectedRevision", 1)
        val other = AlarmScheduler(app)
        other.edit(alarm(morning(1)).put("label", "B").put("expectedRevision", 1))
        assertThrows(IllegalStateException::class.java) { scheduler.edit(stale) }
        assertEquals("B", saved.getString("label"))
        assertEquals(2L, saved.getLong("revision"))

        other.cancel("sample", expectedRevision = 2)
        assertThrows(IllegalStateException::class.java) { scheduler.schedule(stale) }
        assertFalse(saved.getBoolean("enabled"))
        assertEquals(3L, saved.getLong("revision"))
        assertNull(manager.nextAlarmClock)
    }

    private fun advanceTo(time: Long) {
        ShadowSystemClock.advanceBy(Duration.ofMillis(time - ShadowSystem.currentTimeMillis()))
    }

    @Test fun duplicateBroadcastFiveMinutesLateStartsOnlyOneRingingService() {
        val at = morning(1)
        scheduler.schedule(alarm(at))
        advanceTo(at + 300_000)
        @Suppress("DEPRECATION") // ScheduledAlarm has no accessor for the pending intent.
        val intent = shadowOf(shadowOf(manager).scheduledAlarms.single().operation).savedIntent
        assertEquals("sample", intent.getStringExtra("id"))
        assertEquals(at, intent.getLongExtra("occurrence", -1))
        try {
            repeat(2) { AlarmReceiver().onReceive(app, intent) }
            assertEquals(1, queue.length())
            assertEquals(AlarmForegroundService::class.java.name, shadowOf(app).nextStartedService.component?.className)
            assertNull(shadowOf(app).nextStartedService)
        } finally {
            AlarmReceiver.finishHandoff()
        }
    }

    @Test fun restoredOneShotExactlyTenMinutesLateQueuesOnlyOnce() {
        val at = morning(1)
        scheduler.schedule(alarm(at))
        manager.cancelAll()
        advanceTo(at + 600_000)
        scheduler.restore()
        assertEquals(at, manager.nextAlarmClock.triggerTime)
        assertTrue(scheduler.consume("sample", at))
        scheduler.restore()
        assertFalse(scheduler.consume("sample", at))
        assertFalse(saved.getBoolean("enabled"))
        assertFalse(saved.getBoolean("missed"))
        assertEquals(1, queue.length())
        assertEquals("sample", queue.getJSONObject(0).getString("id"))
        assertEquals(at, queue.getJSONObject(0).getLong("triggerAtMillis"))
    }

    @Test fun restoreMarksOneShotOneMillisecondBeyondGraceAsMissed() {
        val at = morning(1)
        scheduler.schedule(alarm(at))
        manager.cancelAll()
        advanceTo(at + 600_001)
        scheduler.restore()
        assertTrue(saved.getBoolean("missed"))
        assertFalse(saved.getBoolean("enabled"))
        assertNull(manager.nextAlarmClock)
        assertFalse(scheduler.consume("sample", at))
        assertEquals(0, queue.length())
    }

    @Test fun lateDeliveryWithoutRestoreAlsoHonorsGraceLimit() {
        val at = morning(1)
        scheduler.schedule(alarm(at))
        advanceTo(at + 600_001)
        assertFalse(scheduler.consume("sample", at))
        assertTrue(saved.getBoolean("missed"))
        assertFalse(saved.getBoolean("enabled"))
        assertEquals(0, queue.length())
    }

    @Test fun directBootRestoresFromDeviceStorageWithoutOpeningPrivatePreferences() {
        val at = morning(1)
        scheduler.schedule(alarm(at))
        manager.cancelAll()
        shadowOf(app.getSystemService(UserManager::class.java)).setUserUnlocked(false)
        val locked = object : ContextWrapper(app) {
            override fun getSharedPreferences(name: String, mode: Int): SharedPreferences {
                assertNotEquals("z_alarm", name)
                return super.getSharedPreferences(name, mode)
            }
        }
        val boot = AlarmScheduler(locked)
        assertFalse(boot.unlocked)
        boot.restore()
        assertEquals(at, manager.nextAlarmClock.triggerTime)
        assertFalse(boot.alarms().single().has("label"))
    }
}
