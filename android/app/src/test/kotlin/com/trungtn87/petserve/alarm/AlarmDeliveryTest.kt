package com.trungtn87.petserve.alarm

import android.app.AlarmManager
import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.ContextWrapper
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Looper
import android.os.UserManager
import com.trungtn87.petserve.MainActivity
import com.trungtn87.petserve.tasks.TaskDatabase
import com.trungtn87.petserve.tasks.TaskReminders
import org.json.JSONArray
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadow.api.Shadow
import org.robolectric.shadows.ShadowAlarmManager
import org.robolectric.shadows.ShadowPowerManager
import org.robolectric.shadows.ShadowSystemClock
import java.time.Duration
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class AlarmDeliveryTest {
    private val app = RuntimeEnvironment.getApplication()
    private val scheduler = AlarmScheduler(app)
    private val notices = app.getSystemService(NotificationManager::class.java)

    @After fun tearDown() {
        AlarmReceiver.finishHandoff()
        TaskDatabase.resetForTests()
    }

    @Test fun personalReminderHoldsWakeLockWhileQueuedAndReleasesAfterSuccessOrFailure() {
        for (data in listOf(null, Uri.parse("z-reminder://done/malformed"))) {
            // Keep the serial worker busy so we can inspect the lock before delivery.
            val gate = CountDownLatch(1)
            TaskReminders.worker.execute { gate.await(5, TimeUnit.SECONDS) }
            try {
                app.sendBroadcast(Intent(app, PersonalReminderReceiver::class.java).setData(data))
                shadowOf(Looper.getMainLooper()).idle()
                val wake = ShadowPowerManager.getLatestWakeLock()
                assertEquals("PetServe:PersonalReminder", shadowOf(wake).tag)
                assertTrue(wake.isHeld)
                gate.countDown()
                TaskReminders.worker.submit {}.get(5, TimeUnit.SECONDS)
                assertFalse(wake.isHeld)
            } finally {
                gate.countDown()
            }
        }
    }

    @Test fun handoffExpiresIfServiceNeverStarts() {
        scheduler.prefs.edit().putString("queue", """[{"id":"sample"}]""").commit()
        AlarmReceiver().onReceive(app, Intent("com.petserve.RECOVER_ALARM"))
        val wake = ShadowPowerManager.getLatestWakeLock()
        ShadowSystemClock.advanceBy(Duration.ofMillis(9_999))
        assertTrue(wake.isHeld)
        ShadowSystemClock.advanceBy(Duration.ofMillis(2))
        assertFalse(wake.isHeld)
    }

    private fun record(at: Long) {
        val alarm = JSONObject().put("id", "sample").put("enabled", true).put("triggerAtMillis", at)
        scheduler.prefs.edit().putString("alarms", JSONObject().put("sample", alarm).toString()).commit()
    }

    @Test fun blockedForegroundStartPostsAudibleFullScreenAlarmAndKeepsOccurrenceQueued() {
        val at = System.currentTimeMillis() - 1000
        record(at)
        val context = object : ContextWrapper(app) {
            override fun startForegroundService(service: Intent): ComponentName {
                assertTrue(ShadowPowerManager.getLatestWakeLock().isHeld)
                throw IllegalStateException("Background start denied")
            }
        }
        val intent = Intent(app, AlarmReceiver::class.java).putExtra("id", "sample").putExtra("occurrence", at)
        AlarmReceiver().onReceive(context, intent)
        assertFalse(ShadowPowerManager.getLatestWakeLock().isHeld)
        assertFalse(scheduler.alarms().single().getBoolean("enabled"))
        val queue = JSONArray(scheduler.prefs.getString("queue", "[]"))
        assertEquals("sample", queue.getJSONObject(0).getString("id"))
        val notice = notices.activeNotifications.single().notification
        assertEquals(Notification.CATEGORY_ALARM, notice.category)
        assertEquals(MainActivity::class.java.name, shadowOf(notice.fullScreenIntent).savedIntent.component?.className)
        assertEquals(notice.fullScreenIntent, notice.contentIntent)
        val channel = notices.getNotificationChannel(notice.channelId)
        assertEquals(NotificationManager.IMPORTANCE_HIGH, channel.importance)
        assertNotNull(channel.sound)
        assertEquals(AudioAttributes.USAGE_ALARM, channel.audioAttributes.usage)
    }

    @Test fun blockedRecoveryBeforeUnlockUsesDirectBootScreen() {
        shadowOf(app.getSystemService(UserManager::class.java)).setUserUnlocked(false)
        scheduler.prefs.edit().putString("queue", """[{"id":"sample"}]""").commit()
        val context = object : ContextWrapper(app) {
            override fun startForegroundService(service: Intent): ComponentName = throw SecurityException()
        }
        AlarmReceiver().onReceive(context, Intent("com.petserve.RECOVER_ALARM"))
        val screen = notices.activeNotifications.single().notification.fullScreenIntent
        assertEquals(LockedAlarmActivity::class.java.name, shadowOf(screen).savedIntent.component?.className)
    }

    @Implements(AlarmManager::class)
    class DeniedAlarmManager : ShadowAlarmManager() {
        var attempted = false
        @Implementation
        override fun setAlarmClock(info: AlarmManager.AlarmClockInfo, operation: PendingIntent) {
            attempted = true
            throw SecurityException("Exact alarm access revoked")
        }
    }

    @Test
    @Config(shadows = [DeniedAlarmManager::class])
    fun earlyDeliveryWithRevokedAccessPreservesScheduleWithoutQueuing() {
        val at = System.currentTimeMillis() + 60_000
        record(at)
        val before = scheduler.prefs.getString("alarms", null)
        assertFalse(scheduler.consume("sample", at))
        assertTrue(Shadow.extract<DeniedAlarmManager>(app.getSystemService(AlarmManager::class.java)).attempted)
        assertEquals(before, scheduler.prefs.getString("alarms", null))
        assertEquals("[]", scheduler.prefs.getString("queue", "[]"))
    }
}
