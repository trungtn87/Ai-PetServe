package com.trungtn87.petserve.health

import android.content.Context
import androidx.annotation.Keep
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** App và Z nổi chỉ đọc từng phần được hỏi, không cần Activity. */
@Keep
object HealthChatHandler {
    @JvmStatic fun register(messenger: BinaryMessenger, context: Context): MethodChannel {
        val app = context.applicationContext
        val channel = MethodChannel(messenger, "petserve/health_chat")
        channel.setMethodCallHandler { call, reply ->
            try {
                when (call.method) {
                    // Hôm nay đứng riêng ngoài 30 ngày trọn vẹn.
                    "steps" -> StepData.read(app, reply, days = 31)
                    "sleep" -> {
                        val state = sleepState(app)
                        val sleeps = if (state == "on") SleepDatabase.getInstance(app).sleeps() else emptyList()
                        reply.success(mapOf("state" to state, "sleeps" to sleeps))
                    }
                    "rides" -> reply.success(mapOf(
                        "state" to "ok",
                        "rides" to RideDatabase.getInstance(app).rides("done").map {
                            mapOf("startedAt" to it.startedAt, "offset" to it.offset,
                                "duration" to it.duration, "km" to it.distance / 1000)
                        },
                    ))
                    else -> reply.notImplemented()
                }
            } catch (_: RuntimeException) {
                reply.success(mapOf("state" to "error"))
            }
        }
        return channel
    }
}
