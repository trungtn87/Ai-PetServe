package com.trungtn87.petserve.alarm

import android.app.AlarmManager
import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.os.SystemClock
import android.provider.Settings
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowAlarmManager
import org.robolectric.shadows.ShadowSystemClock
import java.time.Duration

@RunWith(RobolectricTestRunner::class)
// Route System.currentTimeMillis() in the code under test through Robolectric's clock.
@Config(sdk = [34], application = Application::class, instrumentedPackages = ["com.trungtn87.petserve.alarm"])
class CountdownTest {
    private val app = RuntimeEnvironment.getApplication()
    private val manager = app.getSystemService(AlarmManager::class.java)
    private val notices = app.getSystemService(NotificationManager::class.java)
    private val timer = Countdown(app)
    private val scheduled get() = shadowOf(manager).scheduledAlarms.single()
    @Suppress("DEPRECATION") // ScheduledAlarm has no accessor for the pending intent.
    private val delivery get() = shadowOf(scheduled.operation).savedIntent

    @Before fun setup() {
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        Settings.Global.putInt(app.contentResolver, "boot_count", 1)
    }

    private fun start(): String {
        timer.start(60)
        return timer.status()!!.getValue("id") as String
    }

    @Test fun startSchedulesOneExactWakeupAndRejectsASecondTimer() {
        val deadline = SystemClock.elapsedRealtime() + 60_000
        val id = start()
        assertThrows(IllegalStateException::class.java) { timer.start(30) }
        assertEquals(AlarmManager.ELAPSED_REALTIME_WAKEUP, scheduled.getType())
        assertEquals(deadline, scheduled.triggerAtMs)
        assertEquals(0L, scheduled.windowLengthMs)
        assertTrue(scheduled.isAllowWhileIdle)
        assertEquals(id, delivery.data?.lastPathSegment)
        ShadowSystemClock.advanceBy(Duration.ofMillis(1500))
        assertEquals(mapOf("id" to id, "seconds" to 59L), timer.status())
    }

    @Test fun differentBootRestoresFromWallTimeThenUsesNewElapsedDeadline() {
        val id = start()
        manager.cancelAll()
        ShadowSystemClock.advanceBy(Duration.ofSeconds(17))
        Settings.Global.putInt(app.contentResolver, "boot_count", 2)
        // Robolectric advances both clocks together. Make the old uptime invalid on this boot.
        val prefs = app.createDeviceProtectedStorageContext()
            .getSharedPreferences("countdown", Context.MODE_PRIVATE)
        prefs.edit().putLong("elapsed", 0).commit()

        val restored = Countdown(app)
        restored.restore()
        assertEquals(SystemClock.elapsedRealtime() + 43_000, scheduled.triggerAtMs)
        assertEquals(id, delivery.data?.lastPathSegment)
        assertEquals(2, prefs.getInt("boot", -1))
        prefs.edit().putLong("wall", 0).commit()
        assertEquals(mapOf("id" to id, "seconds" to 43L), restored.status())
        assertTrue(notices.activeNotifications.isEmpty())
    }

    @Test fun cancelRemovesWakeupAndIgnoresLateDeliveryAfterRestore() {
        val id = start()
        assertThrows(IllegalStateException::class.java) { timer.cancel("stale") }
        timer.cancel(id)
        Countdown(app).restore()
        assertTrue(shadowOf(manager).scheduledAlarms.isEmpty())
        ShadowSystemClock.advanceBy(Duration.ofMinutes(1))
        timer.finish(id)
        assertNull(timer.status())
        assertTrue(notices.activeNotifications.isEmpty())
    }

    @Test fun receiverFinishesOnlyAtDeadlineAndDoesNotNotifyTwice() {
        val id = start()
        val intent = delivery
        val receiver = CountdownReceiver()
        ShadowSystemClock.advanceBy(Duration.ofMillis(59_999))
        receiver.onReceive(app, intent)
        assertEquals(1L, timer.status()!!["seconds"])
        assertTrue(notices.activeNotifications.isEmpty())

        ShadowSystemClock.advanceBy(Duration.ofMillis(1))
        receiver.onReceive(app, intent)
        val notice = notices.activeNotifications.single()
        assertEquals(id, notice.tag)
        assertEquals(Notification.CATEGORY_ALARM, notice.notification.category)
        notices.cancelAll()
        receiver.onReceive(app, intent)
        assertNull(timer.status())
        assertTrue(notices.activeNotifications.isEmpty())
    }
}
