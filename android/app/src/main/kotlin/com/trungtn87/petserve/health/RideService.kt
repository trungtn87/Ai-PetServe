package com.trungtn87.petserve.health

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import com.trungtn87.petserve.MainActivity
import java.util.Locale
import java.util.TimeZone

/** Ghi một chuyến đạp bằng GPS. Chỉ được khởi động khi Z đang mở trên màn hình. */
class RideService : Service(), LocationListener {
    companion object {
        const val OPEN = "com.trungtn87.petserve.HEALTH"
        const val FINISH = "com.trungtn87.petserve.RIDE_FINISH"
        const val ID = 40330
        const val SHORT_METERS = 200.0
        const val MAX_DURATION = 12 * 3600_000L
        private const val CHANNEL = "ride"
        private const val SAVE_MS = 15_000L
        private const val WAIT_MS = 15_000L
        internal var active: RideService? = null
            private set

        fun allowed(context: Context) =
            context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

        fun gpsOn(context: Context) = runCatching {
            context.getSystemService(LocationManager::class.java).isProviderEnabled(LocationManager.GPS_PROVIDER)
        }.getOrDefault(false)

        fun start(context: Context) { context.startForegroundService(Intent(context, RideService::class.java)) }

        /** Chuyến quá ngắn chờ Owner trả lời trong app, chuyến khác lưu luôn. */
        internal fun close(db: RideDatabase, ride: RideDatabase.Ride): String {
            val state = if (ride.distance < SHORT_METERS) "short" else "done"
            db.setState(ride.id, state)
            return state
        }

        fun duration(ms: Long): String {
            val s = ms / 1000
            return if (s < 3600) String.format(Locale.ROOT, "%d:%02d", s / 60, s % 60)
                else String.format(Locale.ROOT, "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
        }

        fun km(meters: Double) = String.format(Locale.ROOT, "%.2f", meters / 1000).replace('.', ',') + " km"
    }

    private val db by lazy { RideDatabase.getInstance(this) }
    private val handler = Handler(Looper.getMainLooper())
    private val pending = mutableListOf<RidePoint>()
    private var tracker = RideTracker()
    private var lock: PowerManager.WakeLock? = null
    private var ride = 0L
    private var base = 0L
    private var since = 0L
    private var savedAt = 0L

    val rideId get() = ride
    val distance get() = tracker.distance
    fun duration() = base + SystemClock.elapsedRealtime() - since
    fun waiting(): Boolean {
        val last = tracker.lastGood ?: return true
        return SystemClock.elapsedRealtime() - last > WAIT_MS
    }

    private val tick = object : Runnable {
        override fun run() {
            if (duration() >= MAX_DURATION) { finish(); return }
            if (SystemClock.elapsedRealtime() - savedAt >= SAVE_MS) save()
            notifications.notify(ID, notification())
            handler.postDelayed(this, 5000)
        }
    }

    private val notifications get() = getSystemService(NotificationManager::class.java)

    override fun onCreate() {
        super.onCreate()
        notifications.createNotificationChannel(
            NotificationChannel(CHANNEL, "Ghi chuyến đạp", NotificationManager.IMPORTANCE_LOW).apply { setShowBadge(false) })
    }

    override fun onBind(intent: Intent?) = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == FINISH) {
            // Nút trên thông báo cũ có thể tới sau khi dịch vụ đã dừng.
            if (active === this) finish() else stopSelf()
            return START_NOT_STICKY
        }
        if (active === this) return START_NOT_STICKY
        try {
            startForeground(ID, notification())
            begin()
        } catch (_: RuntimeException) {
            // Quyền vị trí bị thu ngay lúc bắt đầu, hoặc máy không có GPS.
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
        return START_NOT_STICKY
    }

    @SuppressLint("MissingPermission")
    private fun begin() {
        val left = db.rides("active").firstOrNull()
        since = SystemClock.elapsedRealtime()
        savedAt = since
        getSystemService(LocationManager::class.java)
            .requestLocationUpdates(LocationManager.GPS_PROVIDER, 3000L, 0f, this, Looper.getMainLooper())
        if (left == null) {
            val now = System.currentTimeMillis()
            ride = db.create(now, TimeZone.getDefault().getOffset(now))
        } else {
            // Ghi tiếp chuyến bị ngắt: phần ở giữa là đoạn thiếu, không tính km và thời gian.
            ride = left.id
            base = left.duration
            tracker = RideTracker(left.distance, left.segments - 1, gap = db.pointCount(ride) > 0)
        }
        active = this
        lock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PetServe:Ride").apply { acquire(MAX_DURATION) }
        handler.postDelayed(tick, 5000)
    }

    override fun onLocationChanged(location: Location) {
        // Bỏ vị trí cũ Android còn giữ từ trước khi bấm Bắt đầu.
        if (active !== this || location.elapsedRealtimeNanos / 1_000_000 < since) return
        tracker.add(RideFix(location.latitude, location.longitude,
            if (location.hasAccuracy()) location.accuracy else 0f, location.elapsedRealtimeNanos / 1_000_000,
            if (location.hasSpeed()) location.speed else null))?.let(pending::add)
    }

    // Android cũ gọi các hàm này và sẽ lỗi nếu thiếu.
    override fun onProviderEnabled(provider: String) = Unit
    override fun onProviderDisabled(provider: String) = Unit
    @Deprecated("Android cũ")
    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit

    private fun save() {
        if (active !== this) return
        savedAt = SystemClock.elapsedRealtime()
        db.save(ride, System.currentTimeMillis(), duration(), tracker.distance, pending)
        pending.clear()
    }

    /** Trả về "done" hoặc "short". */
    fun finish(): String? {
        if (active !== this) return null
        save()
        val state = db.rides("active").firstOrNull { it.id == ride }?.let { close(db, it) }
        release()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        return state
    }

    private fun release() {
        if (active === this) active = null
        handler.removeCallbacks(tick)
        runCatching { getSystemService(LocationManager::class.java).removeUpdates(this) }
        lock?.let { if (it.isHeld) it.release() }
        lock = null
    }

    internal fun notification(): Notification {
        val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        val open = Intent(this, MainActivity::class.java).setAction(OPEN).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val stop = Intent(this, RideService::class.java).setAction(FINISH)
        val recording = active === this
        val text = when {
            !recording || waiting() -> "Đang chờ GPS"
            else -> "Đang ghi chuyến đạp"
        }
        val title = if (recording) "${km(distance)} · ${duration(duration())}" else "Chuyến đạp"
        return Notification.Builder(this, CHANNEL).setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setContentTitle(title).setContentText(text).setOngoing(true).setOnlyAlertOnce(true).setShowWhen(false)
            .setVisibility(Notification.VISIBILITY_PUBLIC).setCategory(Notification.CATEGORY_WORKOUT)
            .setContentIntent(PendingIntent.getActivity(this, ID, open, flags))
            .addAction(Notification.Action.Builder(null, "Kết thúc",
                PendingIntent.getService(this, ID, stop, flags)).build())
            .build()
    }

    override fun onDestroy() {
        // Android dừng dịch vụ: giữ phần đã ghi, lần mở sau hỏi ghi tiếp hay kết thúc.
        save()
        release()
        super.onDestroy()
    }
}
