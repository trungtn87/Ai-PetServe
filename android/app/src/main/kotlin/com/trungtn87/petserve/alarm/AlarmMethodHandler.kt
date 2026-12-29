package com.trungtn87.petserve.alarm

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import com.trungtn87.petserve.tasks.TaskReminders
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import androidx.annotation.Keep
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.lang.ref.WeakReference

@Keep
class AlarmMethodHandler {
    companion object {
        private val channels = mutableSetOf<MethodChannel>()
        var activity: WeakReference<Activity>? = null
        @JvmStatic fun register(messenger: BinaryMessenger, context: Context): MethodChannel {
            val channel = MethodChannel(messenger, "com.petserve/alarm")
            channels.add(channel)
            val scheduler = AlarmScheduler(context)
            channel.setMethodCallHandler { call, result ->
                try {
                    fun args() = JSONObject(call.arguments as? Map<*, *> ?: emptyMap<String, Any>())
                    fun service(): AlarmForegroundService {
                        val service = checkNotNull(AlarmForegroundService.instance) { "Không có báo thức đang chạy." }
                        call.argument<String>("sessionId")?.let { expected ->
                            check(service.isSession(expected)) { "Phiên báo thức đã thay đổi." }
                        }
                        return service
                    }
                    when (call.method) {
                        "taskZone" -> result.success(java.time.ZoneId.systemDefault().id)
                        "readMemoryTasks", "restoreMemoryTasks", "readMemoryAlarms", "restoreMemoryAlarms",
                        "putReminder", "cancelReminder", "listReminders", "prepareTasks",
                        "loadTasksSnapshot", "changeTask", "skipAllMissedTasks" -> {
                            val input = args()
                            TaskReminders.worker.execute {
                                val outcome = runCatching {
                                    val tasks = TaskReminders(context.applicationContext)
                                    when (call.method) {
                                        "readMemoryAlarms" -> scheduler.portableAlarms().map { jsonMap(it) }
                                        "restoreMemoryAlarms" -> {
                                            scheduler.importDisabled(input.getJSONArray("alarms"))
                                            "disabled"
                                        }
                                        "readMemoryTasks" -> {
                                            check(scheduler.unlocked)
                                            tasks.memorySnapshot()
                                        }
                                        "restoreMemoryTasks" -> {
                                            check(scheduler.unlocked)
                                            tasks.restoreMemory(requireNotNull(call.argument<Map<*, *>>("data")))
                                        }
                                        "putReminder" -> tasks.put(input)
                                        "cancelReminder" -> tasks.change(input, "stop")
                                        "changeTask" -> tasks.change(input, input.getString("action"))
                                        "prepareTasks" -> tasks.prepare()
                                        "loadTasksSnapshot" -> tasks.loadTasksSnapshot()
                                        "skipAllMissedTasks" -> tasks.skipAllMissed()
                                        else -> tasks.list()
                                    }
                                }
                                Handler(Looper.getMainLooper()).post {
                                    outcome.fold(result::success) { error ->
                                        Log.w("AlarmMethodHandler", "TASK_ERROR ${error.javaClass.simpleName}")
                                        result.error("TASK_ERROR", null, null)
                                    }
                                }
                            }
                        }
                        "reminderSettings" -> { TaskReminders.openSettings(context); result.success(null) }
                        "takeTasksRoute" -> result.success((activity?.get() as? com.trungtn87.petserve.MainActivity)?.takeTasksRoute())
                        "moneyChanged" -> {
                            com.trungtn87.petserve.MoneyBackupJob.schedule(context, true)
                            result.success(null)
                        }
                        "startCountdown" -> result.success(Countdown(context).start(
                            call.argument<Number>("seconds")!!.toLong(),
                            call.argument<Number>("rounds")?.toInt() ?: 1,
                            call.argument<Number>("restSeconds")?.toLong() ?: 0))
                        "getCountdown" -> result.success(Countdown(context).status())
                        "openCountdown" -> {
                            if (!AlarmForegroundService.hasAlarm(scheduler)) context.startActivity(Countdown.open(context))
                            result.success(null)
                        }
                        "silenceCountdown", "pauseCountdown", "resumeCountdown", "extendCountdown", "cancelCountdown" -> {
                            Countdown(context).control(call.argument<String>("id")!!, call.method.removeSuffix("Countdown"))
                            result.success(null)
                        }
                        "editAlarm" -> { scheduler.edit(args()); result.success(null) }
                        "scheduleAlarm" -> { scheduler.schedule(args()); result.success(null) }
                        "cancelAlarm" -> {
                            scheduler.cancel(call.argument<String>("id")!!, call.argument<Boolean>("delete") ?: false,
                                call.argument<Number>("expectedRevision")?.toLong())
                            result.success(null)
                        }
                        "listAlarms" -> result.success(scheduler.alarms().map { jsonMap(it) })
                        "getActiveAlarm" -> {
                            val snapshot = AlarmForegroundService.snapshot(context)
                            val queued = scheduler.prefs.getString("queue", "[]") != "[]"
                            if ((snapshot != null || queued) && AlarmForegroundService.instance == null && AlarmForegroundService.activityVisible) {
                                runCatching { AlarmForegroundService.start(context) }
                            }
                            result.success(snapshot)
                        }
                        "pauseRingtoneForMission" -> { service().pause(call.argument<Int>("durationSec") ?: 60); result.success(AlarmForegroundService.snapshot(context)) }
                        "resumeRingtoneImmediately" -> { service().resumeRingtone(); result.success(null) }
                        "setAnswerPaused" -> { service().setAnswerPaused(call.argument<Boolean>("paused") == true); result.success(null) }
                        "beginEvaluation" -> { service().beginEvaluation(); result.success(AlarmForegroundService.snapshot(context)) }
                        "finishEvaluation" -> result.success(service().finishEvaluation(call.argument<Boolean>("passed") ?: false, call.argument<Boolean>("fallback") ?: false))
                        "acceptOfflineAnswer" -> result.success(service().acceptsOfflineAnswer())
                        "beginEmergencyEscape" -> { service().emergency(); result.success(null) }
                        "dismissAlarmPermanently" -> {
                            val confirmation = call.argument<String>("emergencyConfirmation")
                            if (confirmation != null) check(confirmation == AlarmForegroundService.ESCAPE)
                            val direct = call.argument<Boolean>("direct") == true
                            if (direct) requireNotNull(call.argument<String>("sessionId"))
                            service().dismiss(call.argument<String>("id")!!, direct)
                            (activity?.get() as? com.trungtn87.petserve.MainActivity)?.updateAlarmWindow()
                            result.success(if (direct) AlarmForegroundService.snapshot(context) else null)
                        }
                        "checkRequiredPermissions" -> result.success(permissions(context))
                        "openBatteryAndAutostartSettings" -> { openSettings(context, "batteryOptimization"); result.success(null) }
                        "requestPermission" -> { openSettings(context, call.argument<String>("permission")!!); result.success(null) }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    Log.w("AlarmMethodHandler", "ALARM_ERROR ${e.javaClass.simpleName}")
                    result.error("ALARM_ERROR", e.message, null)
                }
            }
            return channel
        }
        @JvmStatic fun unregister(channel: MethodChannel) { channels.remove(channel); channel.setMethodCallHandler(null) }
        fun emit(method: String, args: Any?) {
            (activity?.get() as? com.trungtn87.petserve.MainActivity)?.updateAlarmWindow()
            channels.toList().forEach { it.invokeMethod(method, args) }
        }
        private fun jsonMap(json: JSONObject): Map<String, Any?> = json.keys().asSequence().associateWith { key ->
            when (val value = json.get(key)) {
                JSONObject.NULL -> null
                is JSONArray -> (0 until value.length()).map { value.get(it) }
                else -> value
            }
        }
        private fun permissions(context: Context): Map<String, Boolean> {
            val notification = context.getSystemService(NotificationManager::class.java)
            // Priority mode alone cannot tell us whether the user's rules allow alarms.
            val filter = notification.currentInterruptionFilter
            return mapOf(
                "exactAlarm" to (Build.VERSION.SDK_INT < 31 || context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()),
                "notification" to notification.areNotificationsEnabled(),
                "fullScreenIntent" to (Build.VERSION.SDK_INT < 34 || notification.canUseFullScreenIntent()),
                "batteryOptimization" to context.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(context.packageName),
                "dndAlarmAllowed" to (filter != NotificationManager.INTERRUPTION_FILTER_NONE),
                "dndPriority" to (filter == NotificationManager.INTERRUPTION_FILTER_PRIORITY)
            )
        }
        private fun openSettings(context: Context, key: String) {
            val foreground = activity?.get()
            if (key == "notification" && Build.VERSION.SDK_INT >= 33 && foreground != null &&
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                foreground.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7201); return
            }
            val uri = Uri.parse("package:${context.packageName}")
            val intent = when (key) {
                "exactAlarm" -> if (Build.VERSION.SDK_INT >= 31) Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, uri) else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, uri)
                "fullScreenIntent" -> if (Build.VERSION.SDK_INT >= 34) Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, uri) else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, uri)
                "notification" -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                "dndAlarmAllowed" -> Intent(Settings.ACTION_ZEN_MODE_PRIORITY_SETTINGS)
                "autostart" -> Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, uri)
                else -> Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            }
            try { context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
            catch (_: ActivityNotFoundException) { context.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        }
    }
}
