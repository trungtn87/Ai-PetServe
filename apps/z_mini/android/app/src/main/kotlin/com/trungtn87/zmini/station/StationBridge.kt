package com.trungtn87.zmini.station

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Kênh `petserve/station`: bật tắt dịch vụ giữ trạm thức, xin bỏ tiết kiệm pin, và theo dõi
 * app tự gửi SMS (xem AppWatch), và R2: điều khiển app đó qua Trợ năng (xem ScreenControl).
 */
object StationBridge {
    /** Màn hình đang mở (nếu có), để xin quyền đọc SMS. Bộ máy Flutter có thể chạy khi chưa mở màn hình. */
    var activity: java.lang.ref.WeakReference<Activity> = java.lang.ref.WeakReference(null)

    fun register(messenger: BinaryMessenger, context: Context): MethodChannel {
        val app = context.applicationContext
        val channel = MethodChannel(messenger, "petserve/station")
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> { StationKeepAliveService.start(app); result.success(true) }
                    "stop" -> { StationKeepAliveService.stop(app); result.success(true) }
                    "isRunning" -> result.success(StationKeepAliveService.running)
                    "autostart" -> result.success(StationKeepAliveService.autostart(app))
                    "isIgnoringBatteryOptimizations" -> result.success(
                        app.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(app.packageName))
                    "requestIgnoreBatteryOptimizations" -> { requestBatteryExemption(app); result.success(true) }
                    "installedApps" -> result.success(AppWatch.installedApps(app))
                    "hasUsageAccess" -> result.success(AppWatch.hasUsageAccess(app))
                    "openUsageAccessSettings" -> { AppWatch.openUsageAccessSettings(app); result.success(true) }
                    "hasSmsAccess" -> result.success(AppWatch.hasSmsAccess(app))
                    "requestSmsAccess" -> { AppWatch.requestSmsAccess(activity.get()); result.success(true) }
                    "appActivity" -> result.success(AppWatch.appActivity(app, call.argument<String>("package") ?: ""))
                    "sentSms" -> result.success(AppWatch.sentSms(
                        app, call.argument<String>("package") ?: "", (call.argument<Number>("since") ?: 0).toLong()))
                    "notifyWatch" -> {
                        AppWatch.notifyWatch(app, call.argument<String>("title") ?: "", call.argument<String>("body") ?: "")
                        result.success(true)
                    }
                    "screenEnabled" -> result.success(ScreenControlService.isEnabled(app))
                    "openScreenSettings" -> { ScreenControlService.openSettings(app); result.success(true) }
                    "screenOpen", "screenShot", "screenButtons", "screenTap", "screenPress" ->
                        ScreenControl.handle(call.method, call.argument<String>("package") ?: "", call) { result.success(it) }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("STATION", error.message, null)
            }
        }
        return channel
    }

    @SuppressLint("BatteryLife")
    private fun requestBatteryExemption(context: Context) {
        val direct = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:${context.packageName}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(direct)
        } catch (_: Exception) {
            context.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
}
