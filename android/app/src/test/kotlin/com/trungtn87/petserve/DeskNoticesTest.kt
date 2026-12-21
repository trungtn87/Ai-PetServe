package com.trungtn87.petserve

import android.Manifest
import android.app.Application
import android.app.NotificationManager
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class DeskNoticesTest {
    private val app = RuntimeEnvironment.getApplication()
    private val manager = app.getSystemService(NotificationManager::class.java)

    @Test fun normalAndUrgentUseSeparateChannelsAndOpenTheInbox() {
        shadowOf(app).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
        DeskNotices.post(app, "a", "Tin thường", "Thử", false)
        DeskNotices.post(app, "b", "Tin gấp", "Thử", true)
        val notifications = manager.activeNotifications.map { it.notification }
        assertEquals(2, notifications.size)
        assertEquals(setOf(DeskNotices.NORMAL, DeskNotices.URGENT), notifications.map { it.channelId }.toSet())
        assertEquals(NotificationManager.IMPORTANCE_DEFAULT, manager.getNotificationChannel(DeskNotices.NORMAL).importance)
        assertEquals(NotificationManager.IMPORTANCE_HIGH, manager.getNotificationChannel(DeskNotices.URGENT).importance)
        for (notification in notifications) {
            val intent = shadowOf(notification.contentIntent).savedIntent
            assertEquals(MainActivity::class.java.name, intent.component?.className)
            assertEquals(DeskNotices.OPEN, intent.action)
            assertNull(intent.data)
        }
    }

    @Test fun permissionDeniedDoesNotPost() {
        shadowOf(app).denyPermissions(Manifest.permission.POST_NOTIFICATIONS)
        DeskNotices.post(app, "c", "Tin thử", "", true)
        assertTrue(manager.activeNotifications.isEmpty())
    }
}
