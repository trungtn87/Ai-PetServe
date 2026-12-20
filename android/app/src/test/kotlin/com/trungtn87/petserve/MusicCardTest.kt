package com.trungtn87.petserve

import android.app.Application
import android.app.NotificationManager
import android.content.Intent
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class MusicCardTest {
    private val app = RuntimeEnvironment.getApplication()
    private val manager = app.getSystemService(NotificationManager::class.java)
    private val card = MusicCard(app)

    private fun openSettings(): Intent {
        card.method(MethodCall("openSettings", null), object : MethodChannel.Result {
            override fun success(result: Any?) {}
            override fun error(code: String, message: String?, details: Any?) = fail(code)
            override fun notImplemented() = fail()
        })
        val intent = shadowOf(app).nextStartedActivity
        assertEquals(app.packageName, intent.getStringExtra(Settings.EXTRA_APP_PACKAGE))
        return intent
    }

    @Test fun appDisabledEvenWithMusicChannel() {
        card.ensureChannel()
        shadowOf(manager).setNotificationsEnabled(false)
        val intent = openSettings()
        assertEquals(Settings.ACTION_APP_NOTIFICATION_SETTINGS, intent.action)
        assertFalse(intent.hasExtra(Settings.EXTRA_CHANNEL_ID))
    }

    @Test fun enabledAppNeedsExistingChannel() {
        shadowOf(manager).setNotificationsEnabled(true)
        assertEquals(Settings.ACTION_APP_NOTIFICATION_SETTINGS, openSettings().action)
        card.ensureChannel()
        val intent = openSettings()
        assertEquals(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS, intent.action)
        assertEquals(MusicCard.CHANNEL_ID, intent.getStringExtra(Settings.EXTRA_CHANNEL_ID))
    }
}
