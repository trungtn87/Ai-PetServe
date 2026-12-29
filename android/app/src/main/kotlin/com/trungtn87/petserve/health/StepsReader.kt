package com.trungtn87.petserve.health

import android.app.Activity
import android.content.Context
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

/** Đọc bước chân theo ngày từ Health Connect. Không ghi vào Health Connect hay đọc nền. */
internal class StepsReader(private val activity: Activity) {
    companion object {
        const val REQUEST = 40332
        const val DAYS = 30
        private const val PROVIDER = "com.google.android.apps.healthdata"
        val PERMISSION = HealthPermission.getReadPermission(StepsRecord::class)
    }

    private var asking: MethodChannel.Result? = null

    fun method(call: MethodCall, reply: MethodChannel.Result) {
        when (call.method) {
            "read" -> StepData.read(activity, reply)
            "history" -> try {
                reply.success(HealthDays.get(activity).history())
            } catch (_: RuntimeException) {
                reply.error("history", "Chưa đọc được lịch sử bước chân.", null)
            }
            "request" -> request(reply)
            "settings" -> reply.success(open(Intent(HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS)))
            "install" -> reply.success(open(Intent(Intent.ACTION_VIEW,
                Uri.parse("market://details?id=$PROVIDER")).setPackage("com.android.vending")))
            else -> reply.notImplemented()
        }
    }

    private fun open(intent: Intent) = runCatching { activity.startActivity(intent) }.isSuccess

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

internal object StepData {
    fun read(context: Context, reply: MethodChannel.Result, days: Int = StepsReader.DAYS) {
        val state = when (runCatching { HealthConnectClient.getSdkStatus(context) }.getOrNull()) {
            HealthConnectClient.SDK_AVAILABLE -> null
            HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> "install"
            else -> "unsupported"
        }
        if (state != null) { reply.success(mapOf("state" to state)); return }
        suspend {
            val client = HealthConnectClient.getOrCreate(context)
            readGranted(
                allowed = { StepsReader.PERMISSION in client.permissionController.getGrantedPermissions() },
                aggregate = {
                    val today = LocalDate.now()
                    val from = today.minusDays(days - 1L)
                    // Health Connect tự gộp khi nhiều app cùng đếm, nên không cộng đôi.
                    val rows = client.aggregateGroupByPeriod(AggregateGroupByPeriodRequest(
                        metrics = setOf(StepsRecord.COUNT_TOTAL),
                        timeRangeFilter = TimeRangeFilter.between(from.atStartOfDay(), today.plusDays(1).atStartOfDay()),
                        timeRangeSlicer = Period.ofDays(1),
                    ))
                    rows.mapNotNull { row ->
                        row.result[StepsRecord.COUNT_TOTAL]?.let {
                            mapOf("day" to row.startTime.toLocalDate().toString(), "steps" to it)
                        }
                    }.also { daysRead ->
                        // Lỗi lưu trên máy không thay đổi kết quả cho Chat.
                        runCatching { HealthDays.get(context).record(daysRead) }
                    }
                },
            )
        }.startCoroutine(Continuation(EmptyCoroutineContext) { result ->
            Handler(Looper.getMainLooper()).post {
                reply.success(result.getOrElse {
                    mapOf("state" to if (it is SecurityException) "denied" else "error")
                })
            }
        })
    }

    internal suspend fun readGranted(
        allowed: suspend () -> Boolean,
        aggregate: suspend () -> List<Map<String, Any>>,
    ): Map<String, Any> {
        if (!allowed()) return mapOf("state" to "denied")
        return try {
            mapOf("state" to "ok", "days" to aggregate())
        } catch (_: SecurityException) {
            // Phân biệt thu quyền giữa lúc đọc và bị chặn khi chạy nền.
            mapOf("state" to if (allowed()) "foreground" else "denied")
        }
    }
}
