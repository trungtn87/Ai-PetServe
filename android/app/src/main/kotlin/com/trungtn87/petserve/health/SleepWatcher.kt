package com.trungtn87.petserve.health

import android.Manifest
import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.location.ActivityRecognition
import com.google.android.gms.location.SleepSegmentEvent
import com.google.android.gms.location.SleepSegmentRequest
import java.util.TimeZone
import java.util.concurrent.Executors

/** Dịch vụ đoán giấc ngủ. Tách riêng để test không cần Google Play services. */
internal interface SleepSource {
    fun supported(context: Context): Boolean
    fun subscribe(context: Context, done: (Boolean) -> Unit)
    fun unsubscribe(context: Context)
}

internal object GoogleSleep : SleepSource {
    override fun supported(context: Context) =
        GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(context) == ConnectionResult.SUCCESS

    // SleepWatcher đã kiểm tra quyền trước khi gọi.
    @SuppressLint("MissingPermission")
    override fun subscribe(context: Context, done: (Boolean) -> Unit) {
        // Chỉ nhận kết quả từng giấc, không nhận mẫu mỗi 10 phút.
        ActivityRecognition.getClient(context)
            .requestSleepSegmentUpdates(target(context), SleepSegmentRequest(SleepSegmentRequest.SEGMENT_EVENTS_ONLY))
            .addOnCompleteListener { done(it.isSuccessful) }
    }

    @SuppressLint("MissingPermission")
    override fun unsubscribe(context: Context) {
        ActivityRecognition.getClient(context).removeSleepSegmentUpdates(target(context))
    }

    /** Google điền kết quả vào intent này nên phải cho sửa. Đích là receiver của Z, app khác không gọi được. */
    private fun target(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context, 0, Intent(context, SleepReceiver::class.java).setAction(SleepReceiver.SLEEP),
        PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0,
    )
}

/** Công tắc ghi giờ ngủ. Mặc định tắt. */
internal object SleepWatcher {
    var source: SleepSource = GoogleSleep
    private const val ON = "on"
    private const val SINCE = "since"

    private fun prefs(context: Context) = context.getSharedPreferences("sleep", Context.MODE_PRIVATE)

    fun supported(context: Context) = Build.VERSION.SDK_INT >= 29 &&
        runCatching { source.supported(context) }.getOrDefault(false)

    fun allowed(context: Context) = Build.VERSION.SDK_INT >= 29 &&
        context.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED

    fun enabled(context: Context) = prefs(context).getBoolean(ON, false)

    /** Bật và đăng ký với Google. Chỉ ghi là đang bật khi Google đã nhận. */
    fun enable(context: Context, done: (Boolean) -> Unit) = subscribe(context) { ok ->
        if (ok) prefs(context).edit().putBoolean(ON, true).putLong(SINCE, System.currentTimeMillis()).apply()
        done(ok)
    }

    fun disable(context: Context) {
        prefs(context).edit().putBoolean(ON, false).apply()
        runCatching { source.unsubscribe(context) }
    }

    fun clear(context: Context) {
        // Giấc kết thúc trước lúc xóa có gửi lại cũng không ghi nữa.
        prefs(context).edit().putLong(SINCE, System.currentTimeMillis()).apply()
        SleepDatabase.getInstance(context).clear()
    }

    /** Đăng ký lại nếu đang bật. Gọi nhiều lần vẫn chỉ có một đăng ký vì cùng PendingIntent. */
    fun renew(context: Context, done: (Boolean) -> Unit) =
        if (enabled(context)) subscribe(context, done) else done(false)

    private fun subscribe(context: Context, done: (Boolean) -> Unit) {
        if (!supported(context) || !allowed(context)) { done(false); return }
        try {
            source.subscribe(context, done)
        } catch (_: RuntimeException) {
            done(false)
        }
    }

    fun record(context: Context, guesses: List<SleepGuess>, now: Long = System.currentTimeMillis()) {
        val prefs = prefs(context)
        val since = prefs.getLong(SINCE, 0)
        for (guess in guesses) {
            // Có thể vừa tắt trong lúc đang ghi.
            if (!prefs.getBoolean(ON, false)) return
            if (guess.end <= since) continue
            SleepDatabase.getInstance(context).record(guess, TimeZone.getDefault().getOffset(guess.end), now)
        }
    }
}

/** Nhận giấc ngủ từ Google và đăng ký lại sau khi khởi động máy hoặc cập nhật app. */
class SleepReceiver : BroadcastReceiver() {
    companion object {
        const val SLEEP = "com.trungtn87.petserve.health.SLEEP"
        internal val worker = Executors.newSingleThreadExecutor()
    }

    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        if (!SleepWatcher.enabled(app)) return
        // Null khi test gọi thẳng receiver.
        val pending: PendingResult? = goAsync()
        if (intent.action == SLEEP) {
            worker.execute {
                // Không ghi nội dung lỗi vì có thể kèm giờ ngủ.
                runCatching { SleepWatcher.record(app, guesses(intent)) }
                    .onFailure { Log.w("SleepReceiver", "SLEEP_RECORD ${it.javaClass.simpleName}") }
                pending?.finish()
            }
        } else SleepWatcher.renew(app) { pending?.finish() }
    }

    private fun guesses(intent: Intent): List<SleepGuess> =
        if (!SleepSegmentEvent.hasEvents(intent)) emptyList()
        else SleepSegmentEvent.extractEvents(intent).filter { it.status != SleepSegmentEvent.STATUS_NOT_DETECTED }.map {
            SleepGuess(it.startTimeMillis, it.endTimeMillis, it.status == SleepSegmentEvent.STATUS_MISSING_DATA)
        }
}
