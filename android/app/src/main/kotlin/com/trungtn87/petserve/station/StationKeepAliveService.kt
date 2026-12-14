package com.trungtn87.petserve.station

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import com.trungtn87.petserve.MainActivity

/**
 * Giữ điện thoại phụ thức khi làm "Trạm ở nhà": thông báo cố định, khóa Wi-Fi và khóa
 * CPU, để máy chủ trạm trong app vẫn nghe lệnh bật máy khi tắt màn hình.
 */
class StationKeepAliveService : Service() {
    companion object {
        private const val CHANNEL = "petserve_station"
        private const val NOTIFICATION = 4721
        @Volatile var running = false
            private set

        fun start(context: Context) {
            val intent = Intent(context, StationKeepAliveService::class.java)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, StationKeepAliveService::class.java))
        }
    }

    private var wake: PowerManager.WakeLock? = null
    private var wifi: WifiManager.WifiLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, "Trạm ở nhà", NotificationManager.IMPORTANCE_LOW).apply {
                    description = "Giữ điện thoại phụ sẵn sàng bật máy tính"
                    setSound(null, null)
                })
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notification = notification()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(NOTIFICATION, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIFICATION, notification)
        }
        if (wake == null) {
            wake = (getSystemService(POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PetServe:Station")
                .apply { setReferenceCounted(false); acquire() }
        }
        if (wifi == null) {
            @Suppress("DEPRECATION")
            val mode = if (Build.VERSION.SDK_INT >= 29) WifiManager.WIFI_MODE_FULL_LOW_LATENCY else WifiManager.WIFI_MODE_FULL_HIGH_PERF
            wifi = (applicationContext.getSystemService(WIFI_SERVICE) as WifiManager)
                .createWifiLock(mode, "PetServe:Station")
                .apply { setReferenceCounted(false); acquire() }
        }
        running = true
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        runCatching { wifi?.release() }
        runCatching { wake?.release() }
        wifi = null
        wake = null
        super.onDestroy()
    }

    private fun notification(): Notification {
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        return builder
            .setSmallIcon(applicationInfo.icon)
            .setContentTitle("Trạm ở nhà đang chạy")
            .setContentText("Giữ app mở để nhận lệnh bật máy tính.")
            .setOngoing(true)
            .setContentIntent(open)
            .build()
    }
}
