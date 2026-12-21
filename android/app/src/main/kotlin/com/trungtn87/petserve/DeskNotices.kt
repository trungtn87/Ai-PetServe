package com.trungtn87.petserve

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build

/** Thông báo từ máy tính. Dùng lại quyền POST_NOTIFICATIONS; không thêm quyền, không mở link theo nội dung tin. */
object DeskNotices {
    const val OPEN = "com.trungtn87.petserve.DESK_NOTICES"
    const val NORMAL = "desk-notices"
    const val URGENT = "desk-notices-urgent"
    private const val TAG = "desk-notice"
    private const val REQUEST = 40330

    @JvmStatic fun post(context: Context, key: String, title: String, body: String, urgent: Boolean) {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(NORMAL, "Thông báo từ máy tính", NotificationManager.IMPORTANCE_DEFAULT))
            manager.createNotificationChannel(NotificationChannel(URGENT, "Thông báo gấp từ máy tính", NotificationManager.IMPORTANCE_HIGH))
        }
        val open = Intent(context, MainActivity::class.java).setAction(OPEN)
        val tap = PendingIntent.getActivity(context, REQUEST, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, if (urgent) URGENT else NORMAL)
        else @Suppress("DEPRECATION") Notification.Builder(context)
        builder.setSmallIcon(android.R.drawable.stat_notify_chat)
            .setContentTitle(title.take(60))
            .setContentText(body.take(300))
            .setStyle(Notification.BigTextStyle().bigText(body.take(300)))
            .setContentIntent(tap)
            .setAutoCancel(true)
        @Suppress("DEPRECATION")
        if (Build.VERSION.SDK_INT < 26 && urgent) builder.setPriority(Notification.PRIORITY_HIGH)
        manager.notify(TAG, key.hashCode(), builder.build())
    }
}
