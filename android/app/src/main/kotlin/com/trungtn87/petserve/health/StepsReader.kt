package com.trungtn87.petserve.health

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.request.AggregateGroupByPeriodRequest
import androidx.health.connect.client.time.TimeRangeFilter
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.time.LocalDate
import java.time.Period
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/** Đọc bước chân theo ngày từ Health Connect. Chỉ đọc, không ghi, không đọc nền, không chép lại. */
internal class StepsReader(private val activity: Activity) {
    companion object {
        const val REQUEST = 40332
        const val DAYS = 30
        private const val PROVIDER = "com.google.android.apps.healthdata"
        val PERMISSION = HealthPermission.getReadPermission(StepsRecord::class)
    }

    private val main = Handler(Looper.getMainLooper())
    private var asking: MethodChannel.Result? = null

    fun method(call: MethodCall, reply: MethodChannel.Result) {
        when (call.method) {
            "read" -> read(reply)
            "request" -> request(reply)
            "settings" -> reply.success(open(Intent(HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS)))
            "install" -> reply.success(open(Intent(Intent.ACTION_VIEW,
                Uri.parse("market://details?id=$PROVIDER")).setPackage("com.android.vending")))
            else -> reply.notImplemented()
        }
    }

    private fun open(intent: Intent) = runCatching { activity.startActivity(intent) }.isSuccess

    private fun read(reply: MethodChannel.Result) {
        val state = when (runCatching { HealthConnectClient.getSdkStatus(activity) }.getOrNull()) {
            HealthConnectClient.SDK_AVAILABLE -> null
            HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> "install"
            else -> "unsupported"
        }
        if (state != null) { reply.success(mapOf("state" to state)); return }
        suspend {
            val client = HealthConnectClient.getOrCreate(activity)
            if (PERMISSION !in client.permissionController.getGrantedPermissions()) mapOf("state" to "denied")
            else {
                val today = LocalDate.now()
                val from = today.minusDays(DAYS - 1L)
                // Health Connect tự gộp khi nhiều app cùng đếm, nên không cộng đôi.
                val rows = client.aggregateGroupByPeriod(AggregateGroupByPeriodRequest(
                    metrics = setOf(StepsRecord.COUNT_TOTAL),
                    timeRangeFilter = TimeRangeFilter.between(from.atStartOfDay(), today.plusDays(1).atStartOfDay()),
                    timeRangeSlicer = Period.ofDays(1),
                ))
                mapOf("state" to "ok", "days" to rows.mapNotNull { row ->
                    row.result[StepsRecord.COUNT_TOTAL]?.let { mapOf("day" to row.startTime.toLocalDate().toString(), "steps" to it) }
                })
            }
        }.startCoroutine(Continuation(EmptyCoroutineContext) { result ->
            main.post {
                reply.success(result.getOrElse {
                    // Quyền có thể bị thu ngay giữa lúc đọc.
                    mapOf("state" to if (it is SecurityException) "denied" else "error")
                })
            }
        })
    }

    private fun request(reply: MethodChannel.Result) {
        if (asking != null) { reply.success(false); return }
        asking = reply
        try {
            // Từ Android 14 đây là quyền hệ thống. Trước đó app Health Connect tự hỏi.
            if (Build.VERSION.SDK_INT >= 34) activity.requestPermissions(arrayOf(PERMISSION), REQUEST)
            else activity.startActivityForResult(PermissionController.createRequestPermissionResultContract()
                .createIntent(activity, setOf(PERMISSION)), REQUEST)
        } catch (_: RuntimeException) {
            asking = null
            reply.success(false)
        }
    }

    fun permissionResult(code: Int) {
        if (code != REQUEST) return
        asking?.success(true)
        asking = null
    }
}
