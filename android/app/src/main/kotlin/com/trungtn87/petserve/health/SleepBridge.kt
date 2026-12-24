package com.trungtn87.petserve.health

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Thẻ Giờ ngủ gọi vào đây. Giờ ngủ chỉ đi từ máy lên màn hình. */
internal class SleepBridge(private val activity: Activity) {
    companion object {
        const val REQUEST = 40333
    }

    private val db by lazy { SleepDatabase.getInstance(activity) }
    private var asking: MethodChannel.Result? = null

    fun method(call: MethodCall, reply: MethodChannel.Result) {
        try {
            when (call.method) {
                "read" -> reply.success(mapOf("state" to state(), "sleeps" to db.sleeps()))
                "renew" -> SleepWatcher.renew(activity.applicationContext) { reply.success(it) }
                "enable" -> enable(reply)
                "disable" -> { SleepWatcher.disable(activity.applicationContext); reply.success(null) }
                "save" -> reply.success(db.save(
                    call.argument<Number>("id")?.toLong(), call.argument<Number>("startedAt")!!.toLong(),
                    call.argument<Number>("endedAt")!!.toLong(), call.argument<Number>("offset")!!.toInt(),
                ))
                "delete" -> { db.delete((call.arguments as Number).toLong()); reply.success(null) }
                "clear" -> { SleepWatcher.clear(activity.applicationContext); reply.success(null) }
                "settings" -> {
                    activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", activity.packageName, null)))
                    reply.success(null)
                }
                else -> reply.notImplemented()
            }
        } catch (_: RuntimeException) {
            // Không đưa nội dung lỗi lên vì có thể kèm giờ ngủ.
            reply.error("sleep", "Không mở được dữ liệu giờ ngủ.", null)
        }
    }

    private fun state() = when {
        !SleepWatcher.supported(activity) -> "unsupported"
        !SleepWatcher.enabled(activity) -> "off"
        !SleepWatcher.allowed(activity) -> "denied"
        else -> "on"
    }

    private fun enable(reply: MethodChannel.Result) {
        if (asking != null) { reply.success("busy"); return }
        when {
            !SleepWatcher.supported(activity) -> reply.success("unsupported")
            SleepWatcher.allowed(activity) -> turnOn(reply)
            else -> {
                asking = reply
                activity.requestPermissions(arrayOf(Manifest.permission.ACTIVITY_RECOGNITION), REQUEST)
            }
        }
    }

    private fun turnOn(reply: MethodChannel.Result) =
        SleepWatcher.enable(activity.applicationContext) { reply.success(if (it) "on" else "error") }

    fun permissionResult(code: Int) {
        if (code != REQUEST) return
        val reply = asking ?: return
        asking = null
        if (SleepWatcher.allowed(activity)) turnOn(reply) else reply.success("denied")
    }
}
