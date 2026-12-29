package com.trungtn87.petserve.alarm

import android.app.*
import android.content.*
import android.media.*
import android.net.Uri
import android.os.*
import com.trungtn87.petserve.R
import com.trungtn87.petserve.tasks.TaskReminders
import com.trungtn87.petserve.voice.VoiceBridge

internal data class RingItem(
    val id: String, val until: Long, val title: String, val detail: String, val at: Long, val timer: TimerState?,
    val occurrence: Long = 0, val version: Long = 0, val note: String = ""
) {
    fun buttons() = if (timer == null) listOf("Xong" to "done", "Hoãn 15 phút" to "snooze")
        else if (!timer.ringing) listOf("Dừng chuông" to "silence", "Hủy hết" to "cancel")
        else listOf("Dừng chuông" to "silence", "Thêm 1 phút" to "extend")
    fun action(c: Context, op: String): PendingIntent {
        if (timer != null) return Countdown.action(c, id, op)
        val uri = Uri.Builder().scheme("z-ring").authority(op).appendPath(id)
            .appendPath(occurrence.toString()).appendPath(version.toString()).build()
        return PendingIntent.getBroadcast(c, 0, Intent(c, PersonalReminderReceiver::class.java).setData(uri),
            PendingIntent.FLAG_IMMUTABLE)
    }
    fun handle(c: Context, op: String) {
        if (timer != null) Countdown(c).control(id, op)
        else RingService.taskAction(c, id, occurrence, version, op)
    }
}

@Suppress("DEPRECATION")
class RingService : Service() {
    companion object {
        const val CHANNEL = "z_countdown_ring"
        private const val FALLBACK = "z_countdown_fallback"
        private const val NOTICE = 7211
        private const val BACKUP = 7212
        private val attributes = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build()
        private val pattern = longArrayOf(0, 600, 400)
        @Volatile private var instance: RingService? = null
        internal val ringing get() = instance?.shown?.isNotEmpty() == true
        @Volatile private var handoff: PowerManager.WakeLock? = null
        private val main = Handler(Looper.getMainLooper())

        private fun raw(c: Context) = Uri.parse("android.resource://${c.packageName}/${R.raw.z_alarm}")
        private fun manager(c: Context) = c.getSystemService(NotificationManager::class.java)
        internal fun channels(c: Context) {
            manager(c).createNotificationChannel(NotificationChannel(CHANNEL, "Chuông hẹn giờ", NotificationManager.IMPORTANCE_HIGH)
                .apply { setSound(null, null); enableVibration(false) })
            manager(c).createNotificationChannel(NotificationChannel(FALLBACK, "Chuông dự phòng", NotificationManager.IMPORTANCE_HIGH)
                .apply { setSound(raw(c), attributes); vibrationPattern = pattern; enableVibration(true) })
        }

        @Volatile private var tasks = emptyList<RingItem>()

        internal fun syncTasks(c: Context, active: List<RingItem>) {
            val old = synchronized(this) {
                val previous = tasks
                tasks = active
                previous
            }
            if (active == old) return
            if (active.any { it !in old }) start(c) else refresh(c)
        }

        internal fun removeTask(id: String, at: Long, version: Long) {
            synchronized(this) {
                tasks = tasks.filterNot { it.id == id && it.occurrence == at && it.version == version }
            }
        }

        internal fun taskAction(c: Context, id: String, at: Long, version: Long, op: String) {
            val app = c.applicationContext
            removeTask(id, at, version)
            refresh(app)
            TaskReminders.worker.execute { TaskReminders(app).finishRing(id, at, version, op) }
        }

        internal fun items(c: Context): List<RingItem> = (tasks + listOfNotNull(Countdown(c).active()?.let {
            RingItem(it.id, it.until, it.heading, it.title,
                if (it.chiming) it.wall - (it.end - it.chimeAt) else it.wall, it)
        })).sortedBy { it.at }

        private fun notification(c: Context, list: List<RingItem>, fallback: Boolean): Notification {
            val b = Notification.Builder(c, if (fallback) FALLBACK else CHANNEL)
                .setSmallIcon(android.R.drawable.ic_lock_idle_alarm).setCategory(Notification.CATEGORY_ALARM)
                .setVisibility(Notification.VISIBILITY_PRIVATE).setOngoing(true)
            val item = list.firstOrNull() ?: return b.setContentTitle("Chuông").build()
            val options = if (Build.VERSION.SDK_INT >= 35) ActivityOptions.makeBasic()
                .setPendingIntentCreatorBackgroundActivityStartMode(ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED)
                .toBundle() else null
            val open = PendingIntent.getActivity(c, 0, Intent(c, RingActivity::class.java),
                PendingIntent.FLAG_IMMUTABLE, options)
            b.setContentTitle(item.title).setContentText(item.detail)
                .setFullScreenIntent(open, true).setContentIntent(open).setDeleteIntent(item.action(c, "silence"))
            if (list.size > 1) b.setSubText("Còn ${list.size - 1} mục nữa")
            for ((label, op) in item.buttons()) b.addAction(Notification.Action.Builder(null, label, item.action(c, op)).build())
            if (fallback) b.setTimeoutAfter((item.until - SystemClock.elapsedRealtime()).coerceAtLeast(1))
            return b.build().apply { if (fallback) flags = flags or Notification.FLAG_INSISTENT }
        }

        @Synchronized private fun releaseHandoff() {
            handoff?.let { if (it.isHeld) it.release() }
            handoff = null
        }

        // Reopening the app must not restart a live ring, a pending start or its fallback.
        internal fun restore(c: Context) {
            if (instance != null || handoff?.isHeld == true) return
            if (manager(c).activeNotifications.none { it.id == BACKUP }) start(c)
        }

        fun start(c: Context) {
            channels(c)
            synchronized(this) {
                if (handoff?.isHeld != true) handoff = c.getSystemService(PowerManager::class.java)
                    .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PetServe:RingHandoff").apply { acquire(10_000) }
            }
            try {
                c.startForegroundService(Intent(c, RingService::class.java))
            } catch (_: RuntimeException) {
                releaseHandoff()
                fallback(c.applicationContext)
            }
        }

        internal fun fallback(c: Context) {
            val list = items(c)
            val first = list.firstOrNull() ?: return
            runCatching { manager(c).notify(BACKUP, notification(c, list, true)) }
            main.postDelayed({
                if (instance == null && items(c).firstOrNull()?.until == first.until) {
                    expire(c)
                    fallback(c)
                }
            }, (list.minOf { it.until } - SystemClock.elapsedRealtime()).coerceAtLeast(1))
        }

        private fun expire(c: Context) {
            tasks.filter { it.until <= SystemClock.elapsedRealtime() }.forEach { it.handle(c, "silence") }
            val t = Countdown(c)
            if ((t.active()?.until ?: Long.MAX_VALUE) <= SystemClock.elapsedRealtime()) t.stopSound(true)
        }

        fun refresh(c: Context) {
            val app = c.applicationContext
            main.post {
                instance?.update() ?: run {
                    manager(app).cancel(BACKUP)
                    if (handoff?.isHeld != true && items(app).isNotEmpty()) fallback(app)
                }
                RingActivity.refresh()
            }
        }

        fun yieldToAlarm(c: Context) {
            instance?.stopRing()
            manager(c).cancel(BACKUP)
            tasks.forEach { it.handle(c, "silence") }
            Countdown(c).stopSound(false)
            RingActivity.close()
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private val audio by lazy { getSystemService(AudioManager::class.java) }
    private val vibrator by lazy { getSystemService(Vibrator::class.java) }
    private val lock by lazy { getSystemService(PowerManager::class.java)
        .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PetServe:Ring").apply { setReferenceCounted(false) } }
    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
        .setAudioAttributes(attributes).build()
    private var player: MediaPlayer? = null
    private var playing = false
    private val volumePrefs by lazy { createDeviceProtectedStorageContext().getSharedPreferences("ring_volume", 0) }
    private var original: Int? = null
    private var raised = 0
    private var shown: List<RingItem> = emptyList()
    private val tick = Runnable { update() }

    override fun onBind(intent: Intent?) = null
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        channels(this)
        instance = this
        if (original == null && volumePrefs.contains("before")) {
            original = volumePrefs.getInt("before", 0)
            raised = volumePrefs.getInt("raised", 0)
        }
        try {
            startForeground(NOTICE, notification(this, items(this), false))
        } catch (_: RuntimeException) {
            instance = null
            fallback(applicationContext)
            stopSelf()
            return START_NOT_STICKY
        } finally {
            releaseHandoff()
        }
        manager(this).cancel(BACKUP)
        if (intent == null && tasks.isEmpty() && getSystemService(UserManager::class.java).isUserUnlocked &&
            getDatabasePath("z_tasks.db").exists()) {
            val app = applicationContext
            TaskReminders.worker.execute {
                try { TaskReminders(app).reconcileRinging() }
                finally { main.post { if (instance === this) update() } }
            }
        } else update()
        return START_STICKY
    }

    private fun update() {
        handler.removeCallbacks(tick)
        if (AlarmForegroundService.hasAlarm(AlarmScheduler(this))) {
            yieldToAlarm(this)
            return
        }
        expire(this)
        val list = items(this)
        if (list.isEmpty()) { stopRing(); return }
        if (shown.map { it.id to it.until } != list.map { it.id to it.until }) {
            if (shown.isEmpty()) VoiceBridge.interruptForAlarm()
            shown = list
            manager(this).notify(NOTICE, notification(this, list, false))
            lock.acquire((list.maxOf { it.until } - SystemClock.elapsedRealtime()).coerceAtLeast(1) + 1000)
            val timer = list.first().timer
            val short = timer?.chiming == true && !timer.resting && timer.rest > 0
            val effect = if (short) VibrationEffect.createWaveform(longArrayOf(0, 200, 150, 200), -1)
                else VibrationEffect.createWaveform(pattern, 0)
            runCatching { vibrator.vibrate(effect, attributes) }
            RingActivity.refresh()
        }
        if (audio.mode != AudioManager.MODE_NORMAL) {
            releaseAudio()
        } else if (!playing) {
            playing = true
            runCatching { audio.requestAudioFocus(focus) }
            if (original == null) runCatching {
                val stream = AudioManager.STREAM_ALARM
                original = audio.getStreamVolume(stream)
                raised = (audio.getStreamMaxVolume(stream) + 1) / 2
                volumePrefs.edit().putInt("before", original!!).putInt("raised", raised).commit()
                if (original!! < raised) audio.setStreamVolume(stream, raised, 0)
            }
            play(getSystemService(UserManager::class.java).isUserUnlocked)
        }
        handler.postDelayed(tick, (list.minOf { it.until } - SystemClock.elapsedRealtime()).coerceIn(1, 500))
    }

    private fun play(system: Boolean) {
        fun failed() {
            player?.release()
            player = null
            if (system) play(false)
        }
        try {
            val p = MediaPlayer()
            player = p
            p.setAudioAttributes(attributes)
            p.setDataSource(this, if (system) RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM) else raw(this))
            p.isLooping = true
            p.setOnErrorListener { mp, _, _ -> if (player === mp) failed(); true }
            p.setOnPreparedListener { mp -> if (player === mp) runCatching { mp.start() }.onFailure { failed() } }
            p.prepareAsync()
        } catch (_: Exception) { failed() }
    }

    private fun releaseAudio() {
        player?.release()
        player = null
        if (playing) runCatching { audio.abandonAudioFocusRequest(focus) }
        playing = false
    }

    private fun cleanup() {
        handler.removeCallbacks(tick)
        releaseAudio()
        if (lock.isHeld) lock.release()
        if (shown.isNotEmpty()) runCatching { vibrator.cancel() }
        shown = emptyList()
        original?.let {
            runCatching {
                if (it < raised && audio.getStreamVolume(AudioManager.STREAM_ALARM) == raised)
                    audio.setStreamVolume(AudioManager.STREAM_ALARM, it, 0)
            }
            volumePrefs.edit().clear().commit()
        }
        original = null
        if (instance === this) instance = null
    }

    private fun stopRing() {
        cleanup()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        cleanup()
        super.onDestroy()
    }
}
