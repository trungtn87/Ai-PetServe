package com.trungtn87.petserve.health

import android.content.Context
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Chỉ Activity chính đăng ký kênh này. Không nối vào health_chat. */
internal class HealthRestore(private val context: Context) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            fun number(key: String) = requireNotNull(call.argument<Number>(key))
            when (call.method) {
                "steps" -> {
                    HealthDays.get(context).record(requireNotNull(call.argument("days")), restore = true)
                    result.success(null)
                }
                "sleep" -> result.success(SleepDatabase.getInstance(context).restore(
                    number("start").toLong(), number("end").toLong(), number("offset").toInt(),
                    requireNotNull(call.argument("manual")), requireNotNull(call.argument("partial")),
                ))
                "ride" -> {
                    val place = requireNotNull(call.argument<DoubleArray>("place"))
                    val segments = requireNotNull(call.argument<IntArray>("segments"))
                    val ride = RideDatabase.Ride(0, number("start").toLong(), number("end").toLong(),
                        number("offset").toInt(), number("duration").toLong(), number("distance").toDouble(),
                        number("count").toInt(), "done")
                    val points = segments.indices.map { i ->
                        RidePoint(place[i * 2], place[i * 2 + 1], segments[i])
                    }
                    val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                    result.success(RideDatabase.getInstance(context).restoreTrip(ride, points) {
                        prefs.contains("flutter.health.drive.pending.z-${ride.startedAt}")
                    })
                }
                else -> result.notImplemented()
            }
        } catch (_: RuntimeException) {
            result.error("restore", "Chưa chép được dữ liệu về máy.", null)
        }
    }
}
