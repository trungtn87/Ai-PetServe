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
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import android.media.AudioManager
import android.os.Looper
import android.os.VibratorManager
import org.robolectric.shadows.ShadowPowerManager
import org.robolectric.shadows.ShadowMediaPlayer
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
        assertEquals(mapOf("id" to id, "seconds" to 59L), timer.status()!!.filterKeys { it == "id" || it == "seconds" })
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
        assertEquals(mapOf("id" to id, "seconds" to 43L), restored.status()!!.filterKeys { it == "id" || it == "seconds" })
        assertEquals("z_countdown_running", notices.activeNotifications.single().notification.channelId)
    }

    @Test fun cancelRemovesWakeupAndIgnoresLateDeliveryAfterRestore() {
        val id = start()
        timer.cancel("stale")
        assertEquals(id, timer.status()!!["id"])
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
        assertEquals("z_countdown_running", notices.activeNotifications.single().notification.channelId)

        ShadowSystemClock.advanceBy(Duration.ofMillis(1))
        receiver.onReceive(app, intent)
        assertEquals(RingService::class.java.name, shadowOf(app).nextStartedService.component!!.className)
        assertEquals("ringing", timer.status()!!["state"])
        receiver.onReceive(app, intent)
        assertNull(shadowOf(app).nextStartedService)
        var player: android.media.MediaPlayer? = null
        ShadowMediaPlayer.setMediaInfoProvider { ShadowMediaPlayer.MediaInfo(60_000, 0) }
        ShadowMediaPlayer.setCreateListener { mp, _ -> player = mp }
        val service = Robolectric.buildService(RingService::class.java).create()
        service.get().onStartCommand(null, 0, 1)
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(100))
        assertTrue(requireNotNull(player).isLooping)
        assertTrue(requireNotNull(player).isPlaying)
        ShadowMediaPlayer.setCreateListener(null)
        val notice = notices.activeNotifications.single().notification
        assertNotNull(notice.fullScreenIntent)
        assertEquals("z_countdown_ring", notice.channelId)
        assertEquals(Notification.CATEGORY_ALARM, notice.category)
        val wake = ShadowPowerManager.getLatestWakeLock()
        assertTrue(wake.isHeld)
        val buzz = shadowOf(app.getSystemService(VibratorManager::class.java).defaultVibrator)
        assertTrue(buzz.isVibrating)
        receiver.onReceive(app, shadowOf(notice.actions.first().actionIntent).savedIntent)
        shadowOf(Looper.getMainLooper()).idle()
        assertFalse(wake.isHeld)
        assertFalse(buzz.isVibrating)
        assertNull(timer.status())
        assertTrue(notices.activeNotifications.isEmpty())
        service.destroy()
    }

    @Test fun pauseSurvivesBootAndOldButtonsCannotChangeReplacement() {
        val id = start()
        ShadowSystemClock.advanceBy(Duration.ofSeconds(15))
        timer.control(id, "pause")
        assertTrue(shadowOf(manager).scheduledAlarms.isEmpty())
        Settings.Global.putInt(app.contentResolver, "boot_count", 2)
        ShadowSystemClock.advanceBy(Duration.ofHours(1))
        timer.restore()
        timer.control(id, "extend")
        assertEquals(105L, timer.status()!!["seconds"])
        timer.control(id, "resume")
        timer.control(id, "extend")
        assertEquals(165L, timer.status()!!["seconds"])
        assertEquals(180L, timer.status()!!["totalSeconds"])
        ShadowSystemClock.advanceBy(Duration.ofSeconds(165))
        timer.finish(id)
        ShadowAlarmManager.setCanScheduleExactAlarms(false)
        assertThrows(IllegalStateException::class.java) { timer.control(id, "extend") }
        assertEquals("ringing", timer.status()!!["state"])
        ShadowAlarmManager.setCanScheduleExactAlarms(true)
        timer.control(id, "extend")
        timer.cancel(id)
        assertNotEquals(id, timer.status()!!["id"])
        assertEquals(60L, timer.status()!!["seconds"])
    }

    @Test fun oldRecordAndExpiredBoot() {
        notices.createNotificationChannel(android.app.NotificationChannel("z_countdown", "old", 3))
        val prefs = app.createDeviceProtectedStorageContext().getSharedPreferences("countdown", 0)
        prefs.edit().putString("id", "old").putInt("boot", 1)
            .putLong("elapsed", SystemClock.elapsedRealtime() + 4000).commit()
        timer.restore()
        assertNull(notices.getNotificationChannel("z_countdown"))
        assertEquals(4L, timer.status()!!["totalSeconds"])
        Settings.Global.putInt(app.contentResolver, "boot_count", 2)
        ShadowSystemClock.advanceBy(Duration.ofSeconds(5))
        timer.restore()
        assertNull(timer.status())
        assertNull(shadowOf(app).nextStartedService)
        assertTrue(notices.activeNotifications.single().notification.extras.getString(Notification.EXTRA_TEXT)!!.contains("máy đang tắt"))
    }

    @Test fun timeoutAndAlarmPriority() {
        val id = start()
        ShadowSystemClock.advanceBy(Duration.ofSeconds(60))
        timer.finish(id)
        ShadowSystemClock.advanceBy(Duration.ofSeconds(299))
        assertEquals("ringing", timer.status()!!["state"])
        ShadowSystemClock.advanceBy(Duration.ofSeconds(1))
        assertNull(timer.status())
        assertTrue(notices.activeNotifications.single().notification.extras.getString(Notification.EXTRA_TEXT)!!.contains("5 phút"))
        val next = start()
        AlarmScheduler(app).prefs.edit().putString("queue", """[{"id":"real"}]""").commit()
        ShadowSystemClock.advanceBy(Duration.ofSeconds(60))
        timer.finish(next)
        assertNull(timer.status())
    }

    @Test fun realAlarmPreemptsAndRestoresVolume() {
        val audio = app.getSystemService(AudioManager::class.java)
        audio.setStreamVolume(AudioManager.STREAM_ALARM, 1, 0)
        val id = start()
        ShadowSystemClock.advanceBy(Duration.ofSeconds(60))
        timer.finish(id)
        val controller = Robolectric.buildService(RingService::class.java).create()
        audio.mode = AudioManager.MODE_IN_CALL
        controller.get().onStartCommand(null, 0, 1)
        assertEquals(1, audio.getStreamVolume(AudioManager.STREAM_ALARM))
        audio.mode = AudioManager.MODE_NORMAL
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofSeconds(1))
        assertTrue(audio.getStreamVolume(AudioManager.STREAM_ALARM) > 1)
        RingService.yieldToAlarm(app)
        assertEquals(1, audio.getStreamVolume(AudioManager.STREAM_ALARM))
        assertNull(timer.status())
        controller.destroy()
    }

    @Test fun sixRoundsDoNotDrift() {
        val start = SystemClock.elapsedRealtime()
        val id = timer.start(1200, 6)["id"] as String
        for (round in 1..6) {
            assertEquals(start + round * 1_200_000L, scheduled.triggerAtMs)
            ShadowSystemClock.advanceBy(Duration.ofMillis(scheduled.triggerAtMs - SystemClock.elapsedRealtime() + 3000))
            timer.finish(id)
            if (round < 6) {
                assertEquals(round + 1, timer.status()!!["round"])
                assertEquals(1197L, timer.status()!!["seconds"])
                assertEquals(60_000L, timer.active()!!.until - SystemClock.elapsedRealtime())
                timer.control(id, "silence")
                assertEquals(false, timer.status()!!["chiming"])
            }
        }
        assertEquals("ringing", timer.status()!!["state"])
        assertTrue(shadowOf(manager).scheduledAlarms.isEmpty())
        timer.control(id, "extend")
        assertEquals(1, timer.status()!!["rounds"])
    }

    @Test fun restsClockAndFinalBoundary() {
        val start = SystemClock.elapsedRealtime()
        val id = timer.start(300, 3, 30)["id"] as String
        for ((i, seconds) in listOf(300,330,630,660,960).withIndex()) {
            assertEquals(start + seconds * 1000L, scheduled.triggerAtMs)
            ShadowSystemClock.advanceBy(Duration.ofMillis(scheduled.triggerAtMs - SystemClock.elapsedRealtime() + 3000))
            timer.finish(id)
            assertEquals(start + 960_000, timer.status()!!["allEndsAt"])
            val t = timer.active()!!
            assertEquals(when(i) { 4 -> 300_000L; 1,3 -> 3000L; else -> 15000L }, t.until - SystemClock.elapsedRealtime())
        }
        assertEquals("Xong cả 3 lượt", timer.active()!!.heading)
    }

    @Test fun pauseExtendAndPreemptDuringRest() {
        val id = timer.start(20, 4, 5)["id"] as String
        val end = timer.status()!!["allEndsAt"] as Long
        ShadowSystemClock.advanceBy(Duration.ofSeconds(20))
        timer.finish(id)
        assertEquals(2500L, timer.active()!!.until - SystemClock.elapsedRealtime())
        RingService.yieldToAlarm(app)
        assertEquals("rest", timer.status()!!["phase"])
        timer.control(id, "pause")
        ShadowSystemClock.advanceBy(Duration.ofSeconds(14))
        timer.control(id, "extend")
        timer.control(id, "resume")
        assertEquals(65L, timer.status()!!["seconds"])
        assertEquals(end + 74000, timer.status()!!["allEndsAt"])
        timer.cancel(id)
        assertNull(timer.status())
    }

    @Test fun clockChangeReschedulesShortRoundsFromElapsedTimeThenRebootUsesUpdatedWallTime() {
        val id = timer.start(30, 3, 10)["id"] as String
        ShadowSystemClock.advanceBy(Duration.ofSeconds(8))
        // Simulate a stale RTC alarm after a wall-clock change. Elapsed time is unaffected.
        val expected = scheduled.triggerAtMs
        val stale = expected + 3_600_000
        val prefs = app.createDeviceProtectedStorageContext().getSharedPreferences("countdown", 0)
        prefs.edit().putLong("wall", stale).commit()
        manager.setAlarmClock(AlarmManager.AlarmClockInfo(stale, null), Countdown.action(app, id, "tick"))
        assertEquals(stale, manager.nextAlarmClock.triggerTime)
        timer.restore()
        assertEquals(expected, manager.nextAlarmClock.triggerTime)
        assertEquals(expected, scheduled.triggerAtMs)
        assertEquals(expected, prefs.getLong("wall", 0))

        Settings.Global.putInt(app.contentResolver, "boot_count", 2)
        ShadowSystemClock.advanceBy(Duration.ofSeconds(5))
        timer.restore()
        assertEquals(17L, timer.status()!!["seconds"])
        assertEquals(expected, scheduled.triggerAtMs)
        ShadowSystemClock.advanceBy(Duration.ofSeconds(17))
        timer.finish(id)
        assertEquals(true, timer.status()!!["chiming"])
        timer.cancel(id)
        assertNull(timer.status())
        assertTrue(shadowOf(manager).scheduledAlarms.isEmpty())
        assertTrue(RingService.items(app).isEmpty())
    }

    @Test fun skipThreeBoundariesAndKeepOnlyOneAlarm() {
        val id = timer.start(30, 4, 10)["id"] as String
        ShadowSystemClock.advanceBy(Duration.ofSeconds(72))
        timer.finish(id)
        assertEquals(2, timer.status()!!["round"])
        assertEquals("rest", timer.status()!!["phase"])
        assertEquals(8L, timer.status()!!["seconds"])
        assertNotNull(shadowOf(app).nextStartedService)
        assertNull(shadowOf(app).nextStartedService)
        Settings.Global.putInt(app.contentResolver, "boot_count", 2)
        timer.restore()
        assertEquals(false, timer.status()!!["chiming"])
        assertEquals(SystemClock.elapsedRealtime() + 8000, scheduled.triggerAtMs)
        ShadowSystemClock.advanceBy(Duration.ofSeconds(9))
        timer.finish(id)
        timer.control(id, "pause")
        assertNull(timer.active())
        assertEquals(29L, timer.status()!!["seconds"])
    }

    @Test fun deniedForegroundServiceUsesInsistentAlarmFallback() {
        val blocked = object : android.content.ContextWrapper(app) {
            override fun startForegroundService(service: android.content.Intent): android.content.ComponentName {
                throw IllegalStateException("blocked")
            }
        }
        val id = start()
        ShadowSystemClock.advanceBy(Duration.ofSeconds(60))
        Countdown(blocked).finish(id)
        val notice = notices.activeNotifications.single().notification
        assertEquals("z_countdown_fallback", notice.channelId)
        assertTrue(notice.flags and Notification.FLAG_INSISTENT != 0)
        assertEquals(300_000L, notice.timeoutAfter)
        assertNotNull(notice.fullScreenIntent)
        assertEquals(2, notice.actions.size)
        assertEquals(android.media.AudioAttributes.USAGE_ALARM, notices.getNotificationChannel(notice.channelId).audioAttributes.usage)
        val originalDeadline = timer.active()!!.until
        ShadowSystemClock.advanceBy(Duration.ofSeconds(12))
        timer.restore()
        assertNull(shadowOf(app).nextStartedService)
        assertEquals(originalDeadline, timer.active()!!.until)
        assertEquals("z_countdown_fallback", notices.activeNotifications.single().notification.channelId)
        timer.cancel(id)
        shadowOf(Looper.getMainLooper()).idle()
        assertTrue(notices.activeNotifications.isEmpty())
    }

    @Test fun lockedScreenStopsWithoutChangingUserVolume() {
        val audio = app.getSystemService(AudioManager::class.java)
        audio.setStreamVolume(AudioManager.STREAM_ALARM, 1, 0)
        val id = start()
        ShadowSystemClock.advanceBy(Duration.ofSeconds(60))
        timer.finish(id)
        val service = Robolectric.buildService(RingService::class.java).create()
        service.get().onStartCommand(null, 0, 1)
        val screen = Robolectric.buildActivity(RingActivity::class.java).setup()
        val button = screen.get().window.decorView.findViewById<android.view.ViewGroup>(android.R.id.content)
        val views = arrayListOf<android.view.View>()
        button.findViewsWithText(views, "DỪNG CHUÔNG", android.view.View.FIND_VIEWS_WITH_TEXT)
        audio.setStreamVolume(AudioManager.STREAM_ALARM, 2, 0)
        views.single().performClick()
        shadowOf(Looper.getMainLooper()).idle()
        assertTrue(screen.get().isFinishing)
        assertNull(timer.status())
        assertEquals(2, audio.getStreamVolume(AudioManager.STREAM_ALARM))
        assertTrue(shadowOf(service.get()).isStoppedBySelf)
        screen.destroy()
        service.destroy()
    }
}
