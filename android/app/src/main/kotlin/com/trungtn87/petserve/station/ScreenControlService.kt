package com.trungtn87.petserve.station

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.accessibilityservice.GestureDescription
import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Path
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.Display
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import androidx.annotation.RequiresApi
import java.io.ByteArrayOutputStream

/**
 * R2: dịch vụ Trợ năng trên trạm. Không tự làm gì: chỉ chạy khi kênh petserve/station gọi,
 * tức là sau khi trạm đã kiểm chữ ký lệnh của điện thoại chính. Mọi thao tác đều đòi app
 * đang hiện trên màn hình đúng là app đang theo dõi. Không gõ chữ, không lưu ảnh.
 */
class ScreenControlService : AccessibilityService() {

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        // Khi chưa có lệnh nào, chỉ nhìn chính PetServe Z.
        scopeTo(packageName)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}

    override fun onInterrupt() {}

    override fun onUnbind(intent: Intent?): Boolean {
        if (instance === this) instance = null
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        super.onDestroy()
    }

    /** Thu phạm vi của dịch vụ về đúng một app. */
    fun scopeTo(pkg: String) {
        val info = serviceInfo ?: AccessibilityServiceInfo()
        if (info.packageNames?.singleOrNull() == pkg) return
        info.packageNames = arrayOf(pkg)
        serviceInfo = info
    }

    fun foregroundPackage(): String? = rootInActiveWindow?.packageName?.toString()

    @SuppressLint("WakelockTimeout")
    private fun wakeScreen(): Boolean {
        val power = getSystemService(PowerManager::class.java)
        if (power.isInteractive) return false
        @Suppress("DEPRECATION")
        val lock = power.newWakeLock(
            PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
            "petserve:screen-control",
        )
        lock.acquire(WAKE_MS)
        return true
    }

    /** Bật màn hình và mở khóa vuốt. Trả về mã lỗi, hoặc null nếu sẵn sàng. */
    fun prepare(done: (String?) -> Unit) {
        // Màn hình vừa sáng thì chờ một chút cho hình hiện ra rồi mới làm tiếp.
        if (wakeScreen()) main.postDelayed({ unlock(done) }, 700) else unlock(done)
    }

    private fun unlock(done: (String?) -> Unit) {
        val keyguard = getSystemService(KeyguardManager::class.java)
        if (!keyguard.isKeyguardLocked) { done(null); return }
        if (keyguard.isDeviceSecure) { done("LOCKED"); return }
        val size = screenSize()
        val path = Path().apply {
            moveTo(size.width() / 2f, size.height() * 0.85f)
            lineTo(size.width() / 2f, size.height() * 0.25f)
        }
        gesture(path, 250) {
            main.postDelayed({ done(if (keyguard.isKeyguardLocked) "LOCKED" else null) }, 600)
        }
    }

    fun openApp(pkg: String): String? {
        val launch = packageManager.getLaunchIntentForPackage(pkg) ?: return "NOT_INSTALLED"
        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
        startActivity(launch)
        return null
    }

    private fun screenSize(): Rect {
        val wm = getSystemService(WindowManager::class.java)
        if (Build.VERSION.SDK_INT >= 30) return wm.maximumWindowMetrics.bounds
        val point = android.graphics.Point()
        @Suppress("DEPRECATION")
        wm.defaultDisplay.getRealSize(point)
        return Rect(0, 0, point.x, point.y)
    }

    private fun gesture(path: Path, durationMs: Long, done: (Boolean) -> Unit) {
        val stroke = GestureDescription.StrokeDescription(path, 0, durationMs)
        val ok = dispatchGesture(
            GestureDescription.Builder().addStroke(stroke).build(),
            object : AccessibilityService.GestureResultCallback() {
                override fun onCompleted(gestureDescription: GestureDescription?) = done(true)
                override fun onCancelled(gestureDescription: GestureDescription?) = done(false)
            },
            main,
        )
        if (!ok) done(false)
    }

    /** Chạm tại điểm (x, y) tính theo tỉ lệ 0..1 của cả màn hình. */
    fun tap(x: Double, y: Double, done: (Boolean) -> Unit) {
        val size = screenSize()
        val px = (x * size.width()).toFloat().coerceIn(0f, size.width() - 1f)
        val py = (y * size.height()).toFloat().coerceIn(0f, size.height() - 1f)
        gesture(Path().apply { moveTo(px, py) }, 60, done)
    }

    /** Các nút bấm được trên màn hình app, kèm tâm nút theo tỉ lệ 0..1. Bỏ ô nhập chữ. */
    fun buttons(): List<Map<String, Any>> {
        val root = rootInActiveWindow ?: return emptyList()
        val size = screenSize()
        val out = ArrayList<Map<String, Any>>()
        val seen = HashSet<String>()
        walk(root) { node ->
            if (out.size >= MAX_BUTTONS) return@walk
            if (!node.isClickable || !node.isEnabled || !node.isVisibleToUser || node.isEditable || node.isPassword) return@walk
            val label = labelOf(node) ?: return@walk
            val bounds = Rect().also { node.getBoundsInScreen(it) }
            if (bounds.isEmpty) return@walk
            val key = "$label@${bounds.centerX()}:${bounds.centerY()}"
            if (!seen.add(key)) return@walk
            out.add(mapOf(
                "text" to label,
                "x" to bounds.exactCenterX().toDouble() / size.width(),
                "y" to bounds.exactCenterY().toDouble() / size.height(),
            ))
        }
        return out
    }

    /** Bấm nút có đúng chữ này. Trả về false nếu không thấy nút. */
    fun press(text: String, done: (Boolean) -> Unit) {
        val root = rootInActiveWindow ?: return done(false)
        var target: AccessibilityNodeInfo? = null
        walk(root) { node ->
            if (target == null && node.isClickable && node.isEnabled && node.isVisibleToUser &&
                !node.isEditable && !node.isPassword && labelOf(node) == text) target = node
        }
        val node = target ?: return done(false)
        if (node.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return done(true)
        val bounds = Rect().also { node.getBoundsInScreen(it) }
        gesture(Path().apply { moveTo(bounds.exactCenterX(), bounds.exactCenterY()) }, 60, done)
    }

    @RequiresApi(30)
    fun screenshot(maxWidth: Int, quality: Int, done: (ByteArray?, Int, Int, String?) -> Unit) {
        takeScreenshot(Display.DEFAULT_DISPLAY, { it.run() }, object : AccessibilityService.TakeScreenshotCallback {
            override fun onSuccess(screenshot: AccessibilityService.ScreenshotResult) {
                val buffer = screenshot.hardwareBuffer
                try {
                    val hw = Bitmap.wrapHardwareBuffer(buffer, screenshot.colorSpace)
                        ?: return done(null, 0, 0, "FAILED")
                    val soft = hw.copy(Bitmap.Config.ARGB_8888, false)
                    hw.recycle()
                    val scale = minOf(1.0, maxWidth.toDouble() / soft.width)
                    val w = (soft.width * scale).toInt().coerceAtLeast(1)
                    val h = (soft.height * scale).toInt().coerceAtLeast(1)
                    val small = if (scale < 1.0) Bitmap.createScaledBitmap(soft, w, h, true) else soft
                    val out = ByteArrayOutputStream()
                    small.compress(Bitmap.CompressFormat.JPEG, quality, out)
                    if (small !== soft) small.recycle()
                    soft.recycle()
                    done(out.toByteArray(), w, h, null)
                } finally {
                    buffer.close()
                }
            }

            override fun onFailure(errorCode: Int) {
                done(null, 0, 0, if (errorCode == AccessibilityService.ERROR_TAKE_SCREENSHOT_INTERVAL_TIME_SHORT) "BUSY" else "FAILED")
            }
        })
    }

    private fun labelOf(node: AccessibilityNodeInfo): String? {
        val own = (node.text ?: node.contentDescription)?.toString()?.trim()
        if (!own.isNullOrEmpty()) return own.take(MAX_LABEL)
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            if (child.isEditable || child.isPassword) continue
            val text = (child.text ?: child.contentDescription)?.toString()?.trim()
            if (!text.isNullOrEmpty()) return text.take(MAX_LABEL)
        }
        return null
    }

    private fun walk(node: AccessibilityNodeInfo, depth: Int = 0, visit: (AccessibilityNodeInfo) -> Unit) {
        if (depth > MAX_DEPTH) return
        visit(node)
        for (i in 0 until node.childCount) {
            val child = node.getChild(i) ?: continue
            walk(child, depth + 1, visit)
        }
    }

    companion object {
        private const val WAKE_MS = 60_000L
        private const val MAX_BUTTONS = 40
        private const val MAX_LABEL = 80
        private const val MAX_DEPTH = 40
        private val main = Handler(Looper.getMainLooper())

        @Volatile
        var instance: ScreenControlService? = null
            private set

        /** Owner đã bật Trợ năng cho Z trong Cài đặt chưa. */
        fun isEnabled(context: Context): Boolean {
            val wanted = ComponentName(context, ScreenControlService::class.java)
            val list = Settings.Secure.getString(context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
            return list.split(':').any { ComponentName.unflattenFromString(it) == wanted }
        }

        fun openSettings(context: Context) {
            context.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
}
