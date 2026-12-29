package com.trungtn87.petserve.health

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.request.AggregateGroupByPeriodRequest
import androidx.health.connect.client.time.TimeRangeFilter
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.time.LocalDate
import java.time.Period
import java.util.concurrent.CompletableFuture
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/** Kênh bước chân của màn Sức khỏe. Không ghi vào Health Connect hay đọc nền. */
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
            "legacyDays" -> StepData.legacy(activity.applicationContext, reply)
            "request" -> request(reply)
            "settings" -> {
                val intent = if (Recording.local) {
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null))
                } else Intent(HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS)
                reply.success(open(intent))
            }
            "install" -> {
                val provider = if (Recording.local) "com.google.android.gms" else PROVIDER
                reply.success(open(Intent(Intent.ACTION_VIEW,
                    Uri.parse("market://details?id=$provider")).setPackage("com.android.vending")))
            }
            else -> reply.notImplemented()
        }
    }

    private fun open(intent: Intent) = runCatching { activity.startActivity(intent) }.isSuccess

    private fun request(reply: MethodChannel.Result) {
        if (asking != null) { reply.success(false); return }
        asking = reply
        try {
            if (!Recording.local) activity.requestPermissions(arrayOf(PERMISSION), REQUEST)
            else if (Recording.allowed(activity)) permissionResult(REQUEST)
            else activity.requestPermissions(arrayOf(Manifest.permission.ACTIVITY_RECOGNITION), REQUEST)
        } catch (_: RuntimeException) {
            asking = null
            reply.success(false)
        }
    }

    fun permissionResult(code: Int) {
        if (code != REQUEST) return
        val reply = asking ?: return
        asking = null
        if (Recording.local) {
            val granted = Recording.allowed(activity)
            Recording.permissionResult(activity, !granted &&
                !activity.shouldShowRequestPermissionRationale(Manifest.permission.ACTIVITY_RECOGNITION))
            if (granted) {
                Recording.refresh(activity) { reply.success(true) }
                return
            }
        }
        reply.success(true)
    }
}

internal object StepData {
    private val io = Executors.newCachedThreadPool()

    fun legacy(app: Context, reply: MethodChannel.Result) {
        io.execute {
            val rows = runCatching { legacyStepDays(app) }.getOrNull()
            Handler(Looper.getMainLooper()).post {
                if (rows != null) reply.success(rows)
                else reply.error("history", "Chưa đọc được số bước của bản cũ.", null)
            }
        }
    }

    fun read(context: Context, reply: MethodChannel.Result, days: Int = StepsReader.DAYS) {
        val app = context.applicationContext
        val today = LocalDate.now()
        io.execute {
            val result = runCatching {
                load(app, days, today, 5000, { Recording.sync(app) }) { healthConnect(app, days, today) }
            }.getOrElse { mapOf("state" to "error") }
            Handler(Looper.getMainLooper()).post { reply.success(result) }
        }
    }

    /** Hai nguồn chạy độc lập, cùng hạn trả lời cho app và Z nổi. */
    internal fun load(
        app: Context, days: Int, today: LocalDate, timeoutMs: Long,
        recording: () -> RecordingState,
        connect: suspend () -> Map<String, Any>,
    ): Map<String, Any> {
        val error = mapOf("state" to "error")
        val google = if (Recording.local) CompletableFuture.supplyAsync({
            runCatching(recording).getOrDefault(RecordingState("error"))
        }, io) else null
        val health = CompletableFuture<Map<String, Any>>()
        io.execute {
            connect.startCoroutine(Continuation(EmptyCoroutineContext) { result ->
                health.complete(result.getOrElse {
                    if (it is SecurityException) mapOf("state" to "denied") else error
                })
            })
        }
        try {
            CompletableFuture.allOf(*listOfNotNull(google, health).toTypedArray()).get(timeoutMs, TimeUnit.MILLISECONDS)
        } catch (_: TimeoutException) {
            // Dùng nguồn đã xong và số của phiên này. Không đợi thêm nguồn nào.
        }
        val hc = health.getNow(error)
        if (google == null && hc["state"] !in listOf("ok", "error", "foreground")) return hc
        @Suppress("UNCHECKED_CAST")
        val rows = hc["days"] as? List<Map<String, Any>> ?: emptyList()
        StepSession.record(rows)
        val saved = StepSession.range(today.minusDays(days - 1L), today)
        if (google == null) {
            if (saved.isEmpty()) return hc
            return mapOf("state" to "ok", "days" to saved)
        }
        val local = google.getNow(RecordingState("error"))
        return buildMap {
            put("local", true)
            put("firstDay", local.firstDay)
            put("state", if (saved.isEmpty()) local.state else "ok")
            put("days", saved)
            if (local.state in listOf("activity", "blocked", "playServices")) {
                put("action", local.state)
            }
        }
    }

    private suspend fun healthConnect(context: Context, days: Int, today: LocalDate): Map<String, Any> {
        val state = when (runCatching { HealthConnectClient.getSdkStatus(context) }.getOrNull()) {
            HealthConnectClient.SDK_AVAILABLE -> null
            HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> "install"
            else -> "unsupported"
        }
        if (state != null) return mapOf("state" to state)
        val client = HealthConnectClient.getOrCreate(context)
        return readGranted(
            allowed = { StepsReader.PERMISSION in client.permissionController.getGrantedPermissions() },
            aggregate = {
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
                }
            },
        )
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
