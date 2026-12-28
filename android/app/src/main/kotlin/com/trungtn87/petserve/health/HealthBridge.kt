package com.trungtn87.petserve.health

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Màn Sức khỏe gọi vào đây. */
class HealthBridge(private val activity: Activity) {
    companion object {
        const val RIDE_REQUEST = 40331
    }

    private val db by lazy { RideDatabase.getInstance(activity) }
    private val steps = StepsReader(activity)
    private val sleep = SleepBridge(activity)
    private var starting: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "petserve/health_restore", io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()).setMethodCallHandler(HealthRestore(activity.applicationContext))
        MethodChannel(messenger, "petserve/rides").setMethodCallHandler(::rides)
        MethodChannel(messenger, "petserve/steps").setMethodCallHandler(steps::method)
        MethodChannel(messenger, "petserve/sleep").setMethodCallHandler(sleep::method)
    }

    internal fun rides(call: MethodCall, reply: MethodChannel.Result) {
        val id = (call.arguments as? Number)?.toLong() ?: 0L
        try {
            when (call.method) {
                "status" -> reply.success(status())
                "sheet" -> {
                    val sheet = call.arguments as String
                    require(Regex("[a-zA-Z0-9_-]{1,200}").matches(sheet))
                    activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://docs.google.com/spreadsheets/d/$sheet/edit")))
                    reply.success(null)
                }
                "start" -> start(reply)
                "finish" -> reply.success(finish())
                "keep" -> { db.setState(id, "done"); reply.success(null) }
                "delete" -> {
                    // Không xóa chuyến đang ghi ngay dưới dịch vụ.
                    if (RideService.active?.rideId == id) reply.error("active", "Chuyến này đang ghi.", null)
                    else { db.delete(id); reply.success(null) }
                }
                "list" -> reply.success(db.rides("done").map { it.toMap() })
                "points" -> reply.success(db.points(id))
                "settings" -> { settings(call.arguments as? String); reply.success(null) }
                else -> reply.notImplemented()
            }
        } catch (error: RuntimeException) {
            // Không đưa nội dung lỗi lên vì có thể kèm dữ liệu chuyến đạp.
            reply.error("rides", "Không mở được dữ liệu chuyến đạp.", null)
        }
    }

    private fun status(): Map<String, Any?> {
        val service = RideService.active
        val left = db.rides("active").firstOrNull()
        return mapOf(
            "state" to when { service != null -> "recording"; left != null -> "interrupted"; else -> "idle" },
            "distance" to (service?.distance ?: left?.distance ?: 0.0),
            "duration" to (service?.duration() ?: left?.duration ?: 0L),
            "waiting" to (service?.waiting() ?: false),
            "short" to db.rides("short").firstOrNull()?.toMap(),
        )
    }

    private fun finish(): String? = RideService.active?.finish()
        ?: db.rides("active").firstOrNull()?.let { RideService.close(db, it) }

    private fun start(reply: MethodChannel.Result) {
        if (RideService.active != null) { reply.success("recording"); return }
        if (starting != null) { reply.success("busy"); return }
        if (RideService.allowed(activity)) { launch(reply); return }
        val wanted = mutableListOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
        // Không có thông báo vẫn ghi được, nhưng Owner không thấy km khi khóa máy.
        if (Build.VERSION.SDK_INT >= 33 &&
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            wanted += Manifest.permission.POST_NOTIFICATIONS
        }
        starting = reply
        activity.requestPermissions(wanted.toTypedArray(), RIDE_REQUEST)
    }

    private fun launch(reply: MethodChannel.Result) {
        if (!RideService.gpsOn(activity)) { reply.success("gps"); return }
        RideService.start(activity)
        reply.success("recording")
    }

    fun permissionResult(code: Int) {
        if (code == RIDE_REQUEST) {
            val reply = starting ?: return
            starting = null
            when {
                RideService.allowed(activity) -> runCatching { launch(reply) }
                    .onFailure { reply.error("rides", "Chưa bắt đầu được chuyến đạp.", null) }
                activity.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ==
                    PackageManager.PERMISSION_GRANTED -> reply.success("coarse")
                else -> reply.success("denied")
            }
        } else {
            steps.permissionResult(code)
            sleep.permissionResult(code)
        }
    }

    fun activityResult(code: Int) = steps.permissionResult(code)

    private fun settings(kind: String?) {
        val intent = if (kind == "gps") Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)
            else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null))
        activity.startActivity(intent)
    }
}
