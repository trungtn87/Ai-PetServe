package com.trungtn87.zmini.station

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
import com.trungtn87.zmini.MainActivity
import com.trungtn87.zmini.ZEngine

/**
 * Z mini: dịch vụ này giữ luôn bộ máy Flutter (ZEngine), nên máy chủ trạm vẫn chạy khi đã vuốt
 * tắt màn hình app, khi hệ thống khởi động lại dịch vụ, và sau khi máy trạm khởi động lại.
 * Giữ điện thoại phụ thức khi làm "Trạm ở nhà": thông báo cố định, khóa Wi-Fi và khóa
 * CPU, để máy chủ trạm trong app vẫn nghe lệnh bật máy khi tắt màn hình.
 */
class StationKeepAliveService : Service() {
    companion object {
        private const val CHANNEL = "petserve_station"
        private const val NOTIFICATION = 4721
        private const val PREFS = "zmini_station"
        private const val AUTOSTART = "autostart"
        @Volatile var running = false
            private set

        /** Owner đã bật trạm và chưa tắt: tự chạy lại khi máy khởi động hoặc app được cập nhật. */
        fun autostart(context: Context): Boolean =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(AUTOSTART, false)

        private fun setAutostart(context: Context, on: Boolean) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(AUTOSTART, on).apply()
        }

        fun start(context: Context) {
            setAutostart(context, true)
            launch(context)
        }

        /** Chạy dịch vụ mà không đổi lựa chọn của Owner (dùng khi máy vừa khởi động). */
        fun launch(context: Context) {
            val intent = Intent(context, StationKeepAliveService::class.java)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
        }

        fun stop(context: Context) {
            setAutostart(context, false)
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
                NotificationChannel(CHANNEL, "Z mini", NotificationManager.IMPORTANCE_LOW).apply {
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
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ZMini:Station")
                .apply { setReferenceCounted(false); acquire() }
        }
        if (wifi == null) {
            @Suppress("DEPRECATION")
            val mode = if (Build.VERSION.SDK_INT >= 29) WifiManager.WIFI_MODE_FULL_LOW_LATENCY else WifiManager.WIFI_MODE_FULL_HIGH_PERF
            wifi = (applicationContext.getSystemService(WIFI_SERVICE) as WifiManager)
                .createWifiLock(mode, "ZMini:Station")
                .apply { setReferenceCounted(false); acquire() }
        }
        running = true
        // Máy chủ trạm nằm trong phần Dart: bảo đảm bộ máy Flutter đang chạy dù chưa mở màn hình.
        ZEngine.ensure(this)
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
            .setContentTitle("Z mini đang chạy")
            .setContentText("Trạm ở nhà sẵn sàng nhận lệnh từ điện thoại chính.")
            .setOngoing(true)
            .setContentIntent(open)
            .build()
    }
}
