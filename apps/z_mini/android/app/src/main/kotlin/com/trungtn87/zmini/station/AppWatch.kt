package com.trungtn87.zmini.station

import android.Manifest
import android.app.Activity
import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings

/**
 * Theo dõi app tự gửi SMS trên trạm: app còn chạy không (Usage access) và số tin đã gửi
 * gần đây (READ_SMS). Chỉ đọc giờ gửi và app tạo tin, không đọc nội dung hay số nhận.
 */
object AppWatch {
    private const val DAY_MS = 24L * 60 * 60 * 1000
    private const val SMS_REQUEST = 4731

    /** App mở được từ màn hình chính, xếp theo tên. */
    fun installedApps(context: Context): List<Map<String, String>> {
        val pm = context.packageManager
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        @Suppress("DEPRECATION")
        val found = pm.queryIntentActivities(launcher, 0)
        return found
            .map { it.activityInfo.packageName to it.loadLabel(pm).toString() }
            .filter { it.first != context.packageName }
            .distinctBy { it.first }
            .sortedBy { it.second.lowercase() }
            .map { mapOf("package" to it.first, "label" to it.second) }
    }

    fun hasUsageAccess(context: Context): Boolean {
        val ops = context.getSystemService(AppOpsManager::class.java)
        @Suppress("DEPRECATION")
        val mode = if (Build.VERSION.SDK_INT >= 29) {
            ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
        } else {
            ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
        }
        return if (mode == AppOpsManager.MODE_DEFAULT) {
            context.checkCallingOrSelfPermission(Manifest.permission.PACKAGE_USAGE_STATS) == PackageManager.PERMISSION_GRANTED
        } else {
            mode == AppOpsManager.MODE_ALLOWED
        }
    }

    fun openUsageAccessSettings(context: Context) {
        val forApp = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, Uri.parse("package:${context.packageName}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(forApp)
        } catch (_: Exception) {
            context.startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    fun hasSmsAccess(context: Context): Boolean =
        context.checkSelfPermission(Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED

    /** Hỏi quyền READ_SMS. Kết quả đọc lại bằng hasSmsAccess khi app quay lại. */
    fun requestSmsAccess(activity: Activity?) {
        activity?.requestPermissions(arrayOf(Manifest.permission.READ_SMS), SMS_REQUEST)
    }

    fun appActivity(context: Context, pkg: String): Map<String, Any?> {
        val info = try {
            context.packageManager.getApplicationInfo(pkg, 0)
        } catch (_: PackageManager.NameNotFoundException) {
            return mapOf("installed" to false)
        }
        val result = mutableMapOf<String, Any?>(
            "installed" to true,
            "stopped" to ((info.flags and ApplicationInfo.FLAG_STOPPED) != 0),
        )
        if (!hasUsageAccess(context)) return result
        val usage = context.getSystemService(UsageStatsManager::class.java)
        val now = System.currentTimeMillis()
        var last = 0L
        var serviceRunning: Boolean? = null
        val events = usage.queryEvents(now - DAY_MS, now)
        val event = UsageEvents.Event()
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            if (event.packageName != pkg) continue
            last = maxOf(last, event.timeStamp)
            if (Build.VERSION.SDK_INT >= 29) {
                when (event.eventType) {
                    UsageEvents.Event.FOREGROUND_SERVICE_START -> serviceRunning = true
                    UsageEvents.Event.FOREGROUND_SERVICE_STOP -> serviceRunning = false
                }
            }
        }
        for (stats in usage.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, now - DAY_MS, now)) {
            if (stats.packageName != pkg) continue
            last = maxOf(last, stats.lastTimeUsed)
            if (Build.VERSION.SDK_INT >= 29) {
                last = maxOf(last, stats.lastTimeForegroundServiceUsed, stats.lastTimeVisible)
            }
        }
        if (last > 0) result["lastActiveAt"] = last
        if (serviceRunning != null) result["serviceRunning"] = serviceRunning
        return result
    }

    /**
     * Đếm tin đã gửi từ `since`. Chỉ đọc cột date và creator (app tạo tin). Máy không có
     * cột creator thì đếm mọi tin đã gửi và báo fromAppOnly = false.
     */
    fun sentSms(context: Context, pkg: String, since: Long): Map<String, Any?> {
        val uri = Uri.parse("content://sms/sent")
        val resolver = context.contentResolver
        val args = arrayOf(since.toString())
        try {
            resolver.query(uri, arrayOf("date", "creator"), "date > ?", args, "date DESC")?.use { cursor ->
                val dateCol = cursor.getColumnIndexOrThrow("date")
                val creatorCol = cursor.getColumnIndexOrThrow("creator")
                var count = 0
                var last: Long? = null
                var sawCreator = false
                var all = 0
                var lastAll: Long? = null
                while (cursor.moveToNext()) {
                    val date = cursor.getLong(dateCol)
                    val creator = cursor.getString(creatorCol)
                    all++
                    if (lastAll == null) lastAll = date
                    if (creator != null) sawCreator = true
                    if (creator == pkg) {
                        count++
                        if (last == null) last = date
                    }
                }
                return if (sawCreator || all == 0) {
                    mapOf("count" to count, "lastSentAt" to last, "fromAppOnly" to true)
                } else {
                    mapOf("count" to all, "lastSentAt" to lastAll, "fromAppOnly" to false)
                }
            }
        } catch (_: IllegalArgumentException) {
            // Máy không có cột creator: đếm mọi tin đã gửi bên dưới.
        }
        resolver.query(uri, arrayOf("date"), "date > ?", args, "date DESC")?.use { cursor ->
            val dateCol = cursor.getColumnIndexOrThrow("date")
            val last = if (cursor.moveToFirst()) cursor.getLong(dateCol) else null
            return mapOf("count" to cursor.count, "lastSentAt" to last, "fromAppOnly" to false)
        }
        return mapOf("count" to 0, "lastSentAt" to null, "fromAppOnly" to false)
    }
}
