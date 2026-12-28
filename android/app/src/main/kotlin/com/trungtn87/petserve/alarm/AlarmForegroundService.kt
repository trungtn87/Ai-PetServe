package com.trungtn87.petserve.alarm

import android.app.*
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.*
import com.trungtn87.petserve.MainActivity
import flutter.overlay.window.flutter_overlay_window.OverlayService
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID
import kotlin.math.ceil

class AlarmForegroundService : Service() {
    companion object {
        const val CHANNEL = "z_alarm_ringing"
        const val NOTIFICATION = 7201
        private const val FALLBACK_CHANNEL = "z_alarm_fallback"
        private const val WAKE_SLICE = 10 * 60_000L
        private const val WAKE_LIMIT = 30 * 60_000L
        const val ESCAPE = "TOI XAC NHAN TAT BAO THUC VA TU CHIU TRACH NHIEM"
        var instance: AlarmForegroundService? = null
        var activityVisible = false

        internal fun start(context: Context) {
            val intent = Intent(context, AlarmForegroundService::class.java)
            val component = if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                else context.startService(intent)
            checkNotNull(component) { "Alarm service unavailable" }
        }

        internal fun notifyFallback(context: Context, scheduler: AlarmScheduler) {
            if (!hasAlarm(scheduler)) return
            // The service channel is silent because MediaPlayer normally provides the sound.
            val manager = context.getSystemService(NotificationManager::class.java)
            val sound = Uri.parse("android.resource://${context.packageName}/raw/z_alarm")
            val attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build()
            if (Build.VERSION.SDK_INT >= 26) {
                manager.createNotificationChannel(NotificationChannel(
                    FALLBACK_CHANNEL, "Báo thức dự phòng", NotificationManager.IMPORTANCE_HIGH
                ).apply { setSound(sound, attributes) })
            }
            val builder = alarmBuilder(context, FALLBACK_CHANNEL, null)
            if (Build.VERSION.SDK_INT < 26) builder.setSound(sound, attributes)
            manager.notify(NOTIFICATION, fullScreen(context, builder))
        }

        internal fun hasAlarm(scheduler: AlarmScheduler) = scheduler.prefs.contains("active") ||
            JSONArray(scheduler.prefs.getString("queue", "[]")).optJSONObject(0) != null

        private fun alarmBuilder(context: Context, channel: String, label: String?): Notification.Builder {
            val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, channel) else Notification.Builder(context)
            return builder.setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentTitle(label?.ifBlank { "Báo thức với Z" } ?: "Báo thức với Z")
                .setCategory(Notification.CATEGORY_ALARM).setPriority(Notification.PRIORITY_MAX)
                .setVisibility(Notification.VISIBILITY_PUBLIC).setOngoing(true)
        }

        private fun fullScreen(context: Context, builder: Notification.Builder): Notification {
            val screen = screenIntent(context)
            return builder.setContentText("Chạm để mở báo thức")
                .setContentIntent(screen).setFullScreenIntent(screen, true).build()
        }

        fun screenIntent(context: Context): PendingIntent {
            val locked = Build.VERSION.SDK_INT >= 24 && !context.getSystemService(UserManager::class.java).isUserUnlocked
            val intent = Intent(context, if (locked) LockedAlarmActivity::class.java else MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
                .putExtra("z_alarm", true)
            val options = if (Build.VERSION.SDK_INT >= 35) ActivityOptions.makeBasic().apply {
                setPendingIntentCreatorBackgroundActivityStartMode(ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED)
            }.toBundle() else null
            return PendingIntent.getActivity(context, 7201, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE, options)
        }
        fun snapshot(context: Context): Map<String, Any?>? {
            val scheduler = AlarmScheduler(context)
            val prefs = scheduler.prefs
            val raw = prefs.getString("active", null) ?: return null
            val alarm = scheduler.hydrate(JSONObject(raw))
            return mapOf("alarmId" to alarm.getString("id"), "label" to alarm.optString("label"),
                "sessionId" to alarm.getString("sessionId"), "stage" to prefs.getString("stage", "RINGING"),
                "englishMission" to alarm.getBoolean("englishMission"),
                "fallback" to prefs.getBoolean("fallback", false),
                "answerPaused" to (instance?.answerRemaining != null),
                "remainingMillis" to (instance?.answerRemaining ?: (prefs.getLong("deadline", 0) - SystemClock.elapsedRealtime()).coerceAtLeast(0)))
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private lateinit var scheduler: AlarmScheduler
    private lateinit var audio: AudioManager
    private var player: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private lateinit var wake: PowerManager.WakeLock
    private var wakeSession: String? = null
    private var wakeLimit = 0L
    private var wakeUntil = 0L
    private var active: JSONObject? = null
    private var answerRemaining: Long? = null
    private var backgroundSince = 0L
    private var priorVolume: Int? = null
    private var lastLaunch = 0L

    override fun onCreate() {
        super.onCreate(); instance = this
        scheduler = AlarmScheduler(this)
        audio = getSystemService(AudioManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, "Báo thức nhiệm vụ Z", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Chuông báo thức và màn hình nhiệm vụ"; setSound(null, null)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                })
        }
        wake = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PetServe:ZAlarm")
            .apply { setReferenceCounted(false) }
    }

    private fun maintainWakeLock(now: Long) {
        val session = active?.getString("sessionId") ?: return
        if (wakeSession != session) {
            wakeSession = session
            wakeLimit = now + WAKE_LIMIT
        }
        // Repeated starts for the same session must not reset the safety limit.
        if (now >= wakeLimit) {
            if (wake.isHeld) wake.release()
        } else if (!wake.isHeld || (wakeUntil < wakeLimit && now >= wakeUntil - 60_000L)) {
            wakeUntil = minOf(now + WAKE_SLICE, wakeLimit)
            wake.acquire(wakeUntil - now)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Even an empty recovery start must enter the foreground before stopping.
        startForeground(NOTIFICATION, notification())
        active = scheduler.prefs.getString("active", null)?.let { scheduler.hydrate(JSONObject(it)) }
        if (active == null) advanceQueue()
        maintainWakeLock(SystemClock.elapsedRealtime())
        AlarmReceiver.finishHandoff()
        if (active == null) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }
        RingService.yieldToAlarm(this)
        com.trungtn87.petserve.voice.VoiceBridge.interruptForAlarm()
        runCatching { OverlayService.setAlarmActive(true) }
        getSystemService(NotificationManager::class.java).notify(NOTIFICATION, notification())
        handler.removeCallbacks(tick); handler.post(tick)
        AlarmMethodHandler.emit("onAlarmTriggered", snapshot(this))
        return START_STICKY
    }

    private fun advanceQueue() {
        answerRemaining = null
        val queue = JSONArray(scheduler.prefs.getString("queue", "[]"))
        val next = queue.optJSONObject(0)
        val edit = scheduler.prefs.edit().remove("deadline").remove("wallDeadline").putBoolean("fallback", false)
        if (next == null) {
            edit.remove("active").remove("stage")
        } else {
            queue.remove(0)
            next.put("sessionId", UUID.randomUUID().toString())
            edit.putString("active", next.toString()).putString("stage", "RINGING").putString("queue", queue.toString())
        }
        check(edit.commit())
        active = next?.let { scheduler.hydrate(it) }
        lastLaunch = 0
    }

    private fun notification(): Notification {
        val builder = alarmBuilder(this, CHANNEL, active?.optString("label"))
        // Keep the first full-screen alert for queued alarms, never for an empty start.
        return if (hasAlarm(scheduler)) fullScreen(this, builder) else builder.build()
    }

    private val tick = object : Runnable {
        override fun run() {
            if (active == null) return
            val now = SystemClock.elapsedRealtime()
            maintainWakeLock(now)
            val stage = scheduler.prefs.getString("stage", "RINGING")
            if (!activityVisible && answerRemaining != null) setAnswerPaused(false)
            // Only an old process can leave a pending online evaluation.
            if (stage == "EVALUATING") {
                finishEvaluation(false, true)
            } else if ((stage == "GRACE_MUTE" || stage == "OFFLINE_FALLBACK") && answerRemaining == null && now >= scheduler.prefs.getLong("deadline", 0)) {
                resumeRingtone()
                AlarmMethodHandler.emit("onGraceMuteExpired", snapshot(this@AlarmForegroundService))
            }
            if (scheduler.prefs.getString("stage", "RINGING") in listOf("RINGING", "EMERGENCY_ESCAPE")) ring() else silence()
            if (!scheduler.unlocked || activityVisible) backgroundSince = 0 else {
                if (backgroundSince == 0L) backgroundSince = now
                if (now - backgroundSince >= 5000 && now - lastLaunch >= 5000) {
                    lastLaunch = now
                    getSystemService(NotificationManager::class.java).notify(NOTIFICATION, notification())
                    try {
                        val options = if (Build.VERSION.SDK_INT >= 34) ActivityOptions.makeBasic().apply {
                            setPendingIntentBackgroundActivityStartMode(ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED)
                        }.toBundle() else null
                        screenIntent(this@AlarmForegroundService).send(this@AlarmForegroundService, 0, null, null, null, null, options)
                    } catch (_: Exception) { /* System can require tapping the full-screen notification. */ }
                }
            }
            handler.postDelayed(this, 250)
        }
    }

    fun pause(seconds: Int) {
        check(active?.getBoolean("englishMission") == true)
        check(scheduler.prefs.getString("stage", "RINGING") == "RINGING")
        scheduler.prefs.edit().putString("stage", "OFFLINE_FALLBACK").putBoolean("fallback", true)
            .putLong("wallDeadline", System.currentTimeMillis() + seconds.coerceIn(1, 60) * 1000L).putLong("deadline", SystemClock.elapsedRealtime() + seconds.coerceIn(1, 60) * 1000L).commit()
        silence()
    }

    fun setAnswerPaused(paused: Boolean) {
        if (scheduler.prefs.getString("stage", "") !in listOf("GRACE_MUTE", "OFFLINE_FALLBACK")) return
        if (paused) {
            if (activityVisible && answerRemaining == null) {
                val left = scheduler.prefs.getLong("deadline", 0) - SystemClock.elapsedRealtime()
                if (left > 0) answerRemaining = left
            }
        } else {
            val left = answerRemaining ?: return
            scheduler.prefs.edit().putLong("deadline", SystemClock.elapsedRealtime() + left)
                .putLong("wallDeadline", System.currentTimeMillis() + left).commit()
            answerRemaining = null
        }
    }

    fun beginEvaluation() {
        check(scheduler.prefs.getString("stage", "") == "GRACE_MUTE")
        val remaining = answerRemaining ?: (scheduler.prefs.getLong("deadline", 0) - SystemClock.elapsedRealtime()).coerceAtLeast(0)
        check(remaining > 0)
        answerRemaining = null
        scheduler.prefs.edit().putString("stage", "EVALUATING").putLong("evaluationRemaining", remaining)
            .putLong("wallDeadline", System.currentTimeMillis() + 5000).putLong("deadline", SystemClock.elapsedRealtime() + 5000).commit()
    }

    fun finishEvaluation(passed: Boolean, fallback: Boolean): Boolean {
        // A late AI result cannot dismiss a session after the native timeout.
        if (scheduler.prefs.getString("stage", "") != "EVALUATING") return false
        if (passed && SystemClock.elapsedRealtime() >= scheduler.prefs.getLong("deadline", 0)) {
            finishEvaluation(false, true); return false
        }
        if (passed) return true
        var remaining = scheduler.prefs.getLong("evaluationRemaining", 0)
        if (!fallback && remaining < 20000) remaining += 30000
        scheduler.prefs.edit().putBoolean("fallback", fallback).putString("stage", if (fallback) "OFFLINE_FALLBACK" else "GRACE_MUTE")
            .putLong("wallDeadline", System.currentTimeMillis() + remaining).putLong("deadline", SystemClock.elapsedRealtime() + remaining).commit()
        return true
    }

    fun resumeRingtone() {
        answerRemaining = null
        scheduler.prefs.edit().putString("stage", "RINGING").remove("deadline").commit()
        ring()
    }

    fun emergency() {
        check(scheduler.prefs.getString("stage", "") == "RINGING")
        scheduler.prefs.edit().putString("stage", "EMERGENCY_ESCAPE").commit()
    }

    fun enforceVolume() {
        val min = ceil(audio.getStreamMaxVolume(AudioManager.STREAM_ALARM) *
            (active?.optInt("volumePercent", 80) ?: 80).coerceIn(1, 100) / 100.0).toInt()
        if (priorVolume == null) priorVolume = audio.getStreamVolume(AudioManager.STREAM_ALARM)
        try { if (audio.getStreamVolume(AudioManager.STREAM_ALARM) < min) audio.setStreamVolume(AudioManager.STREAM_ALARM, min, 0) } catch (_: SecurityException) { }
    }

    private fun ring() {
        enforceVolume()
        if (player != null) return
        val attrs = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        val requested = active?.optString("ringtoneUri", "")?.takeIf { it.isNotBlank() && it != "null" }
        val uris = if (!scheduler.unlocked) listOf(android.net.Uri.parse("android.resource://$packageName/raw/z_alarm")) else listOfNotNull(requested?.let { android.net.Uri.parse(it) }, RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM), RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION), android.net.Uri.parse("android.resource://$packageName/raw/z_alarm"))
        for (uri in uris) {
            val candidate = MediaPlayer()
            try {
                candidate.setAudioAttributes(attrs); candidate.setDataSource(this, uri)
                candidate.setOnErrorListener { failed, _, _ ->
                    if (player === failed) player = null
                    failed.release(); true
                }
                candidate.isLooping = true; candidate.prepare(); candidate.start(); player = candidate; break
            } catch (_: Exception) { candidate.release() }
        }
        if (vibrator == null) {
            vibrator = if (Build.VERSION.SDK_INT >= 31) getSystemService(VibratorManager::class.java).defaultVibrator else getSystemService(VIBRATOR_SERVICE) as Vibrator
            if (Build.VERSION.SDK_INT >= 26) vibrator?.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 600, 400), 0), attrs)
            else @Suppress("DEPRECATION") vibrator?.vibrate(longArrayOf(0, 600, 400), 0)
        }
    }

    private fun silence() { player?.release(); player = null; vibrator?.cancel(); vibrator = null }

    fun acceptsOfflineAnswer(): Boolean =
        active?.getBoolean("englishMission") == true &&
            scheduler.prefs.getString("stage", "") in listOf("GRACE_MUTE", "OFFLINE_FALLBACK") &&
            (answerRemaining != null || SystemClock.elapsedRealtime() < scheduler.prefs.getLong("deadline", 0))

    fun isSession(id: String) = active?.optString("sessionId") == id

    fun dismiss(id: String, direct: Boolean = false) {
        if (direct) check(active?.getBoolean("englishMission") == false)
        check(active?.getString("id") == id) { "Phiên báo thức đã thay đổi." }
        silence()
        priorVolume?.let { try { audio.setStreamVolume(AudioManager.STREAM_ALARM, it, 0) } catch (_: SecurityException) {} }
        priorVolume = null
        advanceQueue()
        if (active != null) {
            getSystemService(NotificationManager::class.java).notify(NOTIFICATION, notification())
            AlarmMethodHandler.emit("onAlarmTriggered", snapshot(this))
        } else {
            runCatching { OverlayService.setAlarmActive(false) }
            handler.removeCallbacks(tick); stopForeground(STOP_FOREGROUND_REMOVE); stopSelf()
        }
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        if (wake.isHeld) wake.release()
        silence()
        if (instance === this) {
            runCatching { OverlayService.setAlarmActive(false) }
            instance = null
        }
        super.onDestroy()
    }
    override fun onBind(intent: Intent?) = null
}
