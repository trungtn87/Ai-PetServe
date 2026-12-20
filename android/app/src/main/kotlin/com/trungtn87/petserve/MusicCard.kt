package com.trungtn87.petserve

import android.app.ActivityManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Kiểm tra vì sao thẻ nhạc (thông báo của trình phát) không hiện ngoài màn hình
 * và màn hình khóa. Chỉ đọc cài đặt thông báo của chính PetServe; việc duy nhất
 * nó tự làm là tạo sẵn mục "Nhạc trên máy" và xóa mục cũ không còn dùng.
 */
class MusicCard(private val context: Context) {
    companion object {
        const val CHANNEL_ID = "com.trungtn87.petserve.music"
        // Số thông báo audio_service dùng cho thẻ nhạc.
        private const val NOTIFICATION_ID = 1124
        private const val SERVICE = "com.ryanheise.audioservice.AudioService"
        // Mục của chế độ trạm cũ, đã chuyển sang app Z mini.
        private val OLD_CHANNELS = listOf("petserve_station")
    }

    /**
     * audio_service chỉ tạo mục thông báo khi bắt đầu phát lần đầu. Tạo sẵn để mục
     * "Nhạc trên máy" luôn có trong cài đặt; audio_service sẽ dùng lại mục này.
     */
    fun ensureChannel() {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = manager
        OLD_CHANNELS.forEach { if (nm.getNotificationChannel(it) != null) nm.deleteNotificationChannel(it) }
        if (nm.getNotificationChannel(CHANNEL_ID) != null) return
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "Nhạc trên máy", NotificationManager.IMPORTANCE_LOW).apply {
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
        )
    }

    private val manager get() = context.getSystemService(NotificationManager::class.java)

    fun method(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(status())
            "openSettings" -> {
                openSettings()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun status(): Map<String, Any> {
        val nm = manager
        var channelAllowed = true
        var lockHidden = false
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = nm.getNotificationChannel(CHANNEL_ID)
            if (channel != null) {
                channelAllowed = channel.importance != NotificationManager.IMPORTANCE_NONE
                lockHidden = channel.lockscreenVisibility == Notification.VISIBILITY_SECRET
            }
        }
        val shown = Build.VERSION.SDK_INT < 23 ||
            nm.activeNotifications.any { it.id == NOTIFICATION_ID }
        val appAllowed = Build.VERSION.SDK_INT < 24 || nm.areNotificationsEnabled()
        // getRunningServices vẫn trả về dịch vụ của chính app này.
        @Suppress("DEPRECATION")
        val service = context.getSystemService(ActivityManager::class.java)
            .getRunningServices(Int.MAX_VALUE)
            .firstOrNull { it.service.packageName == context.packageName && it.service.className == SERVICE }
        return mapOf(
            "appAllowed" to appAllowed,
            "channelAllowed" to channelAllowed,
            "lockHidden" to lockHidden,
            "shown" to shown,
            "serviceRunning" to (service != null),
            "serviceForeground" to (service?.foreground == true),
        )
    }

    private fun openSettings() {
        val intent = if (Build.VERSION.SDK_INT >= 26) {
            val channelExists = manager.getNotificationChannel(CHANNEL_ID) != null
            val settings = if (manager.areNotificationsEnabled() && channelExists) {
                Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_CHANNEL_ID, CHANNEL_ID)
            } else {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            }
            settings.putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                .setData(android.net.Uri.fromParts("package", context.packageName, null))
        }
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}
