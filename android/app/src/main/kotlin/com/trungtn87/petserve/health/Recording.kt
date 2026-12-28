package com.trungtn87.petserve.health

import android.Manifest
import android.annotation.SuppressLint
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.fitness.FitnessLocal
import com.google.android.gms.fitness.LocalRecordingClient
import com.google.android.gms.fitness.data.LocalDataType
import com.google.android.gms.fitness.data.LocalField
import com.google.android.gms.fitness.request.LocalDataReadRequest
import com.google.android.gms.tasks.Tasks
import java.time.Instant
import java.time.ZoneId
import java.util.concurrent.ExecutionException
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

internal data class StepHour(val start: Long, val steps: Long)
internal class NoStepSubscription : Exception()

internal interface StepSource {
    fun available(context: Context): Boolean
    fun read(context: Context, from: Long, end: Long): List<StepHour>
    fun subscribe(context: Context)
}

@SuppressLint("MissingPermission") // Recording kiểm tra quyền trước khi gọi.
private object GoogleSteps : StepSource {
    override fun available(context: Context) = GoogleApiAvailability.getInstance()
        .isGooglePlayServicesAvailable(context, LocalRecordingClient.LOCAL_RECORDING_CLIENT_MIN_VERSION_CODE) ==
        ConnectionResult.SUCCESS

    override fun subscribe(context: Context) {
        Tasks.await(FitnessLocal.getLocalRecordingClient(context)
            .subscribe(LocalDataType.TYPE_STEP_COUNT_DELTA), 2, TimeUnit.SECONDS)
    }

    override fun read(context: Context, from: Long, end: Long): List<StepHour> {
        val request = LocalDataReadRequest.Builder()
            .aggregate(LocalDataType.TYPE_STEP_COUNT_DELTA)
            .bucketByTime(1, TimeUnit.HOURS)
            .setTimeRange(from, end, TimeUnit.MILLISECONDS)
            .build()
        val response = try {
            Tasks.await(FitnessLocal.getLocalRecordingClient(context).readData(request), 2, TimeUnit.SECONDS)
        } catch (error: ExecutionException) {
            // 21.2.0 không công bố mã riêng cho mất đăng ký. Không coi mọi lỗi là mất.
            val message = (error.cause as? ApiException)?.status?.statusMessage.orEmpty().lowercase()
            if ("not subscribed" in message || "no active subscription" in message ||
                "no subscription" in message || "must subscribe" in message) throw NoStepSubscription()
            throw error
        }
        return response.buckets.mapNotNull { bucket ->
            val start = bucket.getStartTime(TimeUnit.MILLISECONDS)
            if (start !in from until end) return@mapNotNull null
            val points = bucket.dataSets.flatMap { it.dataPoints }
            if (points.isEmpty()) return@mapNotNull null
            val counts = points.map { it.getValue(LocalField.FIELD_STEPS).asInt() }
            if (counts.any { it < 0 }) return@mapNotNull null
            StepHour(start, counts.sumOf { it.toLong() })
        }
    }
}

internal data class RecordingState(val state: String, val firstDay: Boolean = false)

internal object Recording {
    private val worker = Executors.newSingleThreadExecutor()
    val local get() = Build.VERSION.SDK_INT < 34

    fun allowed(app: Context) = Build.VERSION.SDK_INT < 29 ||
        app.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED

    private fun prefs(app: Context) = app.getSharedPreferences("step_recording", Context.MODE_PRIVATE)

    fun permissionResult(app: Context, blocked: Boolean) {
        prefs(app).edit().putBoolean("blocked", blocked).apply()
    }

    fun refresh(context: Context, renew: Boolean = false, done: () -> Unit = {}) {
        if (!local) { done(); return }
        val app = context.applicationContext
        val main = Handler(Looper.getMainLooper())
        // Giới hạn cả thời gian xếp hàng khi app và receiver cùng chạy.
        var finished = false
        val once = Runnable {
            if (!finished) {
                finished = true
                done()
            }
        }
        main.postDelayed(once, 5000)
        worker.execute {
            try {
                runCatching { sync(app, renew = renew) }
            } finally {
                main.removeCallbacks(once)
                main.post(once)
            }
        }
    }

    /** Đọc và lưu xong mới được đăng ký lại, kể cả khi hai engine cùng mở. */
    @Synchronized
    fun sync(
        app: Context,
        source: StepSource = GoogleSteps,
        renew: Boolean = false,
        allowed: Boolean = allowed(app),
        now: Long = System.currentTimeMillis(),
        zone: ZoneId = ZoneId.systemDefault(),
    ): RecordingState {
        if (!local) return RecordingState("unsupported")
        val prefs = prefs(app)
        if ((renew || !allowed) && prefs.contains("registered")) prefs.edit().remove("registered").apply()
        if (allowed && prefs.getBoolean("blocked", false)) permissionResult(app, false)
        if (!source.available(app)) return RecordingState("playServices")
        if (!allowed) return RecordingState(if (prefs.getBoolean("blocked", false)) "blocked" else "activity")
        val today = Instant.ofEpochMilli(now).atZone(zone).toLocalDate()
        val midnight = today.minusDays(9).atStartOfDay(zone).toInstant().toEpochMilli()
        val registered = prefs.getLong("registered", 0)
        var latest = prefs.getLong("latest", 0)
        var missing = false
        val db = HealthDays.get(app)
        val from = try {
            db.recordingStart(midnight, now)
        } catch (_: Exception) {
            return RecordingState("error")
        }
        val rows = try {
            source.read(app, from, now)
        } catch (_: NoStepSubscription) {
            missing = true
            null
        } catch (_: Exception) {
            null
        }
        if (rows != null) {
            val changed = try {
                db.recordHours(rows, now, zone)
            } catch (_: Exception) {
                // Đã đọc được nhưng chưa lưu xong. Giữ lượt đăng ký cũ để đọc lại.
                return RecordingState("error")
            }
            if (changed != null) {
                latest = maxOf(latest, minOf(now, changed + TimeUnit.HOURS.toMillis(1)))
                prefs.edit().putLong("latest", latest).apply()
            }
        }
        if (registered == 0L || missing || now - maxOf(latest, registered) >= TimeUnit.DAYS.toMillis(1)) {
            prefs.edit().remove("registered").apply()
            try {
                source.subscribe(app)
            } catch (_: Exception) {
                return RecordingState("error")
            }
            prefs.edit().putLong("registered", now)
                .putString("first", prefs.getString("first", today.toString())).apply()
        } else if (rows == null) return RecordingState("error")
        return RecordingState("counting", prefs.getString("first", null) == today.toString())
    }
}

class StepReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!Recording.local) return
        val pending = goAsync()
        Recording.refresh(context, renew = true) { pending?.finish() }
    }
}
