package com.trungtn87.petserve.station

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Kênh `petserve/station`: bật tắt dịch vụ giữ trạm thức và xin bỏ tiết kiệm pin. */
object StationBridge {
    fun register(messenger: BinaryMessenger, context: Context): MethodChannel {
        val app = context.applicationContext
        val channel = MethodChannel(messenger, "petserve/station")
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "start" -> { StationKeepAliveService.start(app); result.success(true) }
                    "stop" -> { StationKeepAliveService.stop(app); result.success(true) }
                    "isRunning" -> result.success(StationKeepAliveService.running)
                    "isIgnoringBatteryOptimizations" -> result.success(
                        app.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(app.packageName))
                    "requestIgnoreBatteryOptimizations" -> { requestBatteryExemption(app); result.success(true) }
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
