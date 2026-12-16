package com.trungtn87.petserve.station

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import com.trungtn87.petserve.MainActivity

/** Điện thoại chính báo khi app tự gửi SMS trên trạm im lặng quá lâu hoặc trạm không trả lời. */
object WatchAlert {
    private const val WATCH_CHANNEL = "petserve_watch"
    private const val WATCH_NOTIFICATION = 4732

    fun notify(context: Context, title: String, body: String) {
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(WATCH_CHANNEL, "App gửi SMS ở nhà", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Báo khi app tự gửi SMS trên trạm im lặng quá lâu"
                })
        }
        val open = PendingIntent.getActivity(
            context, WATCH_NOTIFICATION,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) android.app.Notification.Builder(context, WATCH_CHANNEL)
        else android.app.Notification.Builder(context)
        val notification = builder
            .setSmallIcon(android.R.drawable.stat_notify_error)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(android.app.Notification.BigTextStyle().bigText(body))
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        manager.notify(WATCH_NOTIFICATION, notification)
    }
}
