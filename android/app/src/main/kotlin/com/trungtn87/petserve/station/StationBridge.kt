package com.trungtn87.petserve.station

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Kênh `petserve/station` của điện thoại chính: chỉ còn báo tình trạng app tự gửi SMS ở nhà.
 * Phần trạm (giữ trạm thức, đọc SMS, dữ liệu sử dụng, Trợ năng) đã chuyển sang app Z mini.
 */
object StationBridge {
    fun register(messenger: BinaryMessenger, context: Context): MethodChannel {
        val app = context.applicationContext
        val channel = MethodChannel(messenger, "petserve/station")
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "notifyWatch" -> {
                        WatchAlert.notify(app, call.argument<String>("title") ?: "", call.argument<String>("body") ?: "")
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("STATION", error.message, null)
            }
        }
        return channel
    }
}
