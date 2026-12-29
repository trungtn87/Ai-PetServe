package com.trungtn87.petserve.alarm

import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.os.Looper
import android.os.VibratorManager
import com.trungtn87.petserve.MainActivity
import com.trungtn87.petserve.voice.VoiceBridge
import flutter.overlay.window.flutter_overlay_window.OverlayService
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadow.api.Shadow
import org.robolectric.shadows.ShadowMediaPlayer
import org.robolectric.shadows.ShadowPowerManager
import org.robolectric.shadows.ShadowService
import org.robolectric.shadows.ShadowSystemClock
import java.time.Duration

@RunWith(RobolectricTestRunner::class)
@Config(
    sdk = [34], application = Application::class,
    shadows = [AlarmForegroundServiceTest.RecordingService::class, AlarmForegroundServiceTest.RecordingVoice::class,
        AlarmForegroundServiceTest.RecordingOverlay::class],
    instrumentedPackages = ["com.trungtn87.petserve.voice", "flutter.overlay.window.flutter_overlay_window"]
)
class AlarmForegroundServiceTest {
    @Implements(Service::class)
    class RecordingService : ShadowService() {
        val calls = mutableListOf<String>()
        lateinit var initialNotification: Notification

        @Implementation
        override fun startForeground(id: Int, notification: Notification) {
            calls.add("startForeground")
            initialNotification = notification
            super.startForeground(id, notification)
        }

        @Implementation
        override fun stopForeground(flags: Int) {
            calls.add("stopForeground")
            super.stopForeground(flags)
        }

        @Implementation
        override fun stopSelf() {
            calls.add("stopSelf")
            super.stopSelf()
        }
    }

    @Implements(VoiceBridge::class, isInAndroidSdk = false)
    class RecordingVoice {
        var interrupted = false

        @Implementation
        fun interrupt() { interrupted = true }
    }

    @Implements(OverlayService::class, isInAndroidSdk = false)
    class RecordingOverlay {
        companion object {
            val calls = mutableListOf<Boolean>()
            @JvmStatic @Implementation
            fun setAlarmActive(active: Boolean) { calls.add(active) }
        }
    }

    private val controller = Robolectric.buildService(AlarmForegroundService::class.java).create()
    private val service = controller.get()
    private val prefs = AlarmScheduler(service).prefs
    private val notifications = service.getSystemService(NotificationManager::class.java)
    private val voice = Shadow.extract<RecordingVoice>(VoiceBridge)

    @After fun tearDown() {
        ShadowMediaPlayer.setCreateListener(null)
        if (AlarmForegroundService.instance === service) controller.destroy()
        AlarmForegroundService.activityVisible = false
        AlarmReceiver.finishHandoff()
        voice.interrupted = false
        RecordingOverlay.calls.clear()
    }

    @Test fun emptyStartEntersForegroundBeforeStoppingSilently() {
        prefs.edit().remove("active").putString("queue", "[]").commit()
        val lifecycle = Shadow.extract<RecordingService>(service)
        var playerCreated = false
        ShadowMediaPlayer.setCreateListener { _, _ -> playerCreated = true }

        assertEquals(Service.START_NOT_STICKY, service.onStartCommand(null, 0, 1))
        shadowOf(Looper.getMainLooper()).idle()

        assertEquals(listOf("startForeground", "stopForeground", "stopSelf"), lifecycle.calls)
        assertEquals(AlarmForegroundService.NOTIFICATION, lifecycle.lastForegroundNotificationId)
        val initial = lifecycle.initialNotification
        assertEquals("Báo thức với Z", initial.extras.getCharSequence(Notification.EXTRA_TITLE))
        assertNull(initial.fullScreenIntent)
        val channel = notifications.getNotificationChannel(initial.channelId)
        assertNull(channel.sound)
        assertFalse(channel.shouldVibrate())
        assertTrue(lifecycle.notificationShouldRemoved)
        assertTrue(lifecycle.isStoppedBySelf)
        assertTrue(notifications.activeNotifications.isEmpty())
        assertFalse(playerCreated)
        assertFalse(shadowOf(service.getSystemService(VibratorManager::class.java).defaultVibrator).isVibrating)
        assertFalse(voice.interrupted)
        assertTrue(RecordingOverlay.calls.isEmpty())
    }

    @Test fun missionStartsOfflineKeepsPauseAndRingsAgainAtDeadline() {
        AlarmForegroundService.activityVisible = true
        prefs.edit().putString("queue", """[{"id":"demo","englishMission":true}]""").commit()
        service.onStartCommand(null, 0, 1)
        val session = AlarmForegroundService.snapshot(service)?.get("sessionId")
        assertFalse(service.acceptsOfflineAnswer())
        service.pause(90)
        val start = AlarmForegroundService.snapshot(service)!!
        assertEquals("OFFLINE_FALLBACK", start["stage"])
        assertTrue(start["remainingMillis"] as Long in 59000L..60000L)
        assertTrue(service.acceptsOfflineAnswer())
        assertThrows(IllegalStateException::class.java) { service.beginEvaluation() }
        service.setAnswerPaused(true)
        ShadowSystemClock.advanceBy(Duration.ofSeconds(61))
        shadowOf(Looper.getMainLooper()).idle()
        assertTrue(service.acceptsOfflineAnswer())
        service.setAnswerPaused(false)
        ShadowSystemClock.advanceBy(Duration.ofSeconds(61))
        assertFalse(service.acceptsOfflineAnswer())
        shadowOf(Looper.getMainLooper()).idle()
        val expired = AlarmForegroundService.snapshot(service)!!
        assertEquals("RINGING", expired["stage"])
        assertEquals(session, expired["sessionId"])
        service.pause(60)
        assertTrue(service.acceptsOfflineAnswer())
    }

    @Test fun recoversLegacyMissionWithoutPassingItOrResettingGrace() {
        AlarmForegroundService.activityVisible = true
        prefs.edit().putString("active", """{"id":"demo","sessionId":"s1","englishMission":true}""")
            .putString("stage", "EVALUATING").putLong("deadline", Long.MAX_VALUE)
            .putLong("evaluationRemaining", 12345L).commit()
        service.onStartCommand(null, 0, 1)
        shadowOf(Looper.getMainLooper()).idle()
        val restored = AlarmForegroundService.snapshot(service)!!
        assertEquals("OFFLINE_FALLBACK", restored["stage"])
        assertEquals("s1", restored["sessionId"])
        assertTrue(restored["remainingMillis"] as Long in 12000L..12345L)
        assertFalse(service.finishEvaluation(true, false))
        prefs.edit().putString("stage", "GRACE_MUTE").commit()
        assertTrue(service.acceptsOfflineAnswer())
    }

    @Test fun directDismissOnlyAppliesToThePlainOccurrence() {
        prefs.edit().putString("queue", """[{"id":"first","englishMission":false},{"id":"second"}]""").commit()
        service.onStartCommand(null, 0, 1)
        assertEquals(false, AlarmForegroundService.snapshot(service)?.get("englishMission"))
        assertThrows(IllegalStateException::class.java) { service.pause(60) }
        service.dismiss("first", direct = true)
        assertEquals(true, AlarmForegroundService.snapshot(service)?.get("englishMission"))
        assertThrows(IllegalStateException::class.java) { service.dismiss("second", direct = true) }
        assertEquals("second", AlarmForegroundService.snapshot(service)?.get("alarmId"))
    }

    @Test fun overlayStaysHiddenUntilLastAlarmIsDismissed() {
        prefs.edit().putString("queue", """[{"id":"first"},{"id":"second"}]""").commit()
        service.onStartCommand(null, 0, 1)
        assertEquals(listOf(true), RecordingOverlay.calls)
        service.dismiss("first")
        assertEquals(listOf(true), RecordingOverlay.calls)
        service.dismiss("second")
        assertEquals(listOf(true, false), RecordingOverlay.calls)
    }

    @Test fun wakeLockTimesOutIfTicksStop() {
        prefs.edit().putString("queue", """[{"id":"sample"}]""").commit()
        service.onStartCommand(null, 0, 1)
        val wake = ShadowPowerManager.getLatestWakeLock()
        ShadowSystemClock.advanceBy(Duration.ofMinutes(9))
        assertTrue(wake.isHeld)
        ShadowSystemClock.advanceBy(Duration.ofMinutes(1).plusMillis(1))
        assertFalse(wake.isHeld)
    }

    @Test fun activeSessionRenewsWakeLockButRepeatedStartsCannotExtendTheLimit() {
        AlarmForegroundService.activityVisible = true
        prefs.edit().putString("active", """{"id":"sample","sessionId":"s1"}""")
            .putString("stage", "GRACE_MUTE").putLong("deadline", Long.MAX_VALUE).commit()
        service.onStartCommand(null, 0, 1)
        val wake = ShadowPowerManager.getLatestWakeLock()
        assertTrue(wake.isHeld)
        assertFalse(shadowOf(wake).isReferenceCounted)
        ShadowSystemClock.advanceBy(Duration.ofMinutes(9))
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(2, shadowOf(wake).timesHeld)
        ShadowSystemClock.advanceBy(Duration.ofMinutes(2))
        assertTrue(wake.isHeld)
        service.onStartCommand(null, 0, 2)
        ShadowSystemClock.advanceBy(Duration.ofMinutes(20))
        shadowOf(Looper.getMainLooper()).idle()
        assertFalse(wake.isHeld)
        assertTrue(service.isSession("s1"))
    }

    @Test fun serviceTakesOverReceiverLockAndReleasesOnDestroy() {
        val wake = ShadowPowerManager.getLatestWakeLock()
        prefs.edit().putString("queue", """[{"id":"sample"}]""").commit()
        AlarmReceiver().onReceive(service, Intent("com.petserve.RECOVER_ALARM"))
        val handoff = ShadowPowerManager.getLatestWakeLock()
        assertTrue(handoff.isHeld)
        service.onStartCommand(null, 0, 1)
        assertFalse(handoff.isHeld)
        assertTrue(wake.isHeld)
        controller.destroy()
        assertFalse(wake.isHeld)
        assertEquals(listOf(true, false), RecordingOverlay.calls)
    }

    @Test fun queuedAlarmKeepsItsLabelAndFullScreenIntent() {
        prefs.edit().remove("active").putString("queue", """[{"id":"sample","label":"Báo thức mẫu"}]""").commit()

        assertEquals(Service.START_STICKY, service.onStartCommand(null, 0, 1))

        assertNotNull(Shadow.extract<RecordingService>(service).initialNotification.fullScreenIntent)
        val notification = notifications.activeNotifications.single().notification
        assertEquals("Báo thức mẫu", notification.extras.getCharSequence(Notification.EXTRA_TITLE))
        val screen = shadowOf(notification.fullScreenIntent).savedIntent
        assertEquals(MainActivity::class.java.name, screen.component?.className)
        assertTrue(screen.getBooleanExtra("z_alarm", false))
        assertEquals(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or
            Intent.FLAG_ACTIVITY_REORDER_TO_FRONT, screen.flags)
        assertTrue(voice.interrupted)
    }
}
