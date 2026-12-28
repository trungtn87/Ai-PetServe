package com.trungtn87.petserve.alarm

import android.app.Activity
import android.app.Application
import android.app.NotificationManager
import android.content.ComponentName
import android.content.ContextWrapper
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.StandardMethodCodec
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.lang.ref.WeakReference
import java.nio.ByteBuffer

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class AlarmMethodHandlerTest {
    private val app = RuntimeEnvironment.getApplication()
    private val context = object : ContextWrapper(app) {
        var attempts = 0
        override fun startForegroundService(service: Intent): ComponentName {
            attempts++
            throw IllegalStateException("Foreground service denied")
        }
    }
    private val messenger = object : BinaryMessenger {
        lateinit var handler: BinaryMessenger.BinaryMessageHandler
        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {
            if (handler != null) this.handler = handler
        }
        override fun send(channel: String, message: ByteBuffer?) = error("Unexpected send")
        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) =
            error("Unexpected send")
    }
    private val channel = AlarmMethodHandler.register(messenger, context)

    @After fun tearDown() {
        AlarmMethodHandler.unregister(channel)
        AlarmMethodHandler.activity = null
        AlarmForegroundService.activityVisible = false
    }

    private fun call(method: String): Map<*, *> = invoke(method) as Map<*, *>

    private fun invoke(method: String, args: Any? = null): Any? {
        val codec = StandardMethodCodec.INSTANCE
        val message = codec.encodeMethodCall(MethodCall(method, args))
        var reply: ByteBuffer? = null
        message.flip()
        messenger.handler.onMessage(message) { reply = it }
        return codec.decodeEnvelope(requireNotNull(reply).apply { flip() })
    }

    @Test fun countdownChannelValidatesIdAndStopsARingingTimer() {
        org.robolectric.shadows.ShadowAlarmManager.setCanScheduleExactAlarms(true)
        val id = (invoke("startCountdown", mapOf("seconds" to 60)) as Map<*, *>)["id"]
        val args = mapOf("id" to id)
        invoke("pauseCountdown", args)
        assertEquals("paused", call("getCountdown")["state"])
        invoke("resumeCountdown", args)
        org.robolectric.shadows.ShadowSystemClock.advanceBy(java.time.Duration.ofMinutes(1))
        assertEquals("ringing", call("getCountdown")["state"])
        invoke("cancelCountdown", mapOf("id" to "old"))
        assertEquals("ringing", call("getCountdown")["state"])
        invoke("cancelCountdown", args)
        assertNull(invoke("getCountdown"))
    }

    @Test fun pausedActivityDoesNotRestartServiceAndBlockedResumeStillReturnsSnapshot() {
        val activity = Activity()
        AlarmMethodHandler.activity = WeakReference(activity)
        AlarmScheduler(app).prefs.edit()
            .putString("active", """{"id":"sample","sessionId":"s1"}""").commit()
        AlarmForegroundService.activityVisible = false
        assertEquals("s1", call("getActiveAlarm")["sessionId"])
        assertSame(activity, AlarmMethodHandler.activity?.get())
        assertEquals(0, context.attempts)

        AlarmForegroundService.activityVisible = true
        assertEquals("s1", call("getActiveAlarm")["sessionId"])
        assertEquals(1, context.attempts)
    }

    @Test fun withoutPolicyAccessOnlyTotalSilenceIsReportedAsBlocked() {
        val notifications = app.getSystemService(NotificationManager::class.java)
        fun checkFilter(filter: Int, allowed: Boolean, priority: Boolean) {
            shadowOf(notifications).setNotificationPolicyAccessGranted(true)
            notifications.setInterruptionFilter(filter)
            shadowOf(notifications).setNotificationPolicyAccessGranted(false)
            val values = call("checkRequiredPermissions")
            assertEquals(allowed, values["dndAlarmAllowed"])
            assertEquals(priority, values["dndPriority"])
        }
        checkFilter(NotificationManager.INTERRUPTION_FILTER_PRIORITY, true, true)
        checkFilter(NotificationManager.INTERRUPTION_FILTER_NONE, false, false)
        checkFilter(NotificationManager.INTERRUPTION_FILTER_ALL, true, false)
    }
}
