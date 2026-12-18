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
import org.robolectric.shadows.ShadowService

@RunWith(RobolectricTestRunner::class)
@Config(
    sdk = [34], application = Application::class,
    shadows = [AlarmForegroundServiceTest.RecordingService::class, AlarmForegroundServiceTest.RecordingVoice::class],
    instrumentedPackages = ["com.trungtn87.petserve.voice"]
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

    private val controller = Robolectric.buildService(AlarmForegroundService::class.java).create()
    private val service = controller.get()
    private val prefs = AlarmScheduler(service).prefs
    private val notifications = service.getSystemService(NotificationManager::class.java)
    private val voice = Shadow.extract<RecordingVoice>(VoiceBridge)

    @After fun tearDown() {
        ShadowMediaPlayer.setCreateListener(null)
        controller.destroy()
        voice.interrupted = false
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
