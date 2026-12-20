package com.trungtn87.zmini.station

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.accessibilityservice.GestureDescription
import android.app.KeyguardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Path
import android.graphics.Rect
import android.graphics.Region
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.Display
import android.view.WindowInsets
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo
import androidx.annotation.RequiresApi
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException

/**
 * R2: dịch vụ Trợ năng trên trạm. Không tự làm gì: chỉ chạy khi kênh petserve/station gọi,
 * tức là sau khi trạm đã kiểm chữ ký lệnh của điện thoại chính. Chỉ xem và chạm khi
 * app đang theo dõi ở trên cùng. Không gõ chữ, không lưu ảnh.
 */
class ScreenControlService : AccessibilityService() {
    private val imageExecutor = Executors.newSingleThreadExecutor()

    override fun onServiceConnected() {
        super.onServiceConnected()
        if (Build.VERSION.SDK_INT >= 33) setCacheEnabled(false)
        instance = this
        // Khi chưa có lệnh nào, chỉ nhận sự kiện của Z mini.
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
        imageExecutor.shutdown()
        super.onDestroy()
    }

    /** packageNames chỉ lọc AccessibilityEvent. Phải tự kiểm tra cửa sổ trước khi chụp hoặc chạm. */
    fun scopeTo(pkg: String) {
        val info = serviceInfo ?: AccessibilityServiceInfo()
        if (info.packageNames?.singleOrNull() == pkg) return
        info.packageNames = arrayOf(pkg)
        serviceInfo = info
    }

    internal data class Area(
        val pkg: String,
        val id: Int,
        val display: ScreenBounds,
        val window: ScreenBounds,
        val bounds: ScreenBounds,
    )

    internal class Target(val area: Area, val root: AccessibilityNodeInfo)

    private fun Rect.toBounds() = ScreenBounds(left, top, right, bottom)

    @RequiresApi(30)
    private fun appWindow(pkg: String, current: List<AccessibilityWindowInfo>): Pair<AccessibilityWindowInfo, AccessibilityNodeInfo>? {
        if (instance !== this || serviceInfo?.packageNames?.singleOrNull() != pkg) return null
        val app = current.singleOrNull { it.type == AccessibilityWindowInfo.TYPE_APPLICATION } ?: return null
        if (app.displayId != Display.DEFAULT_DISPLAY || app.isInPictureInPictureMode) return null
        val root = app.root ?: return null
        if (root.windowId != app.id || !root.refresh() || root.packageName?.toString() != pkg) return null
        return app to root
    }

    /** Chỉ đọc cây của cửa sổ đích. Danh sách thiếu hoặc vùng không chắc chắn thì từ chối. */
    internal fun target(pkg: String): Target? {
        if (Build.VERSION.SDK_INT < 30 || instance !== this) return null
        if (getSystemService(KeyguardManager::class.java).isKeyguardLocked) return null
        val metrics = getSystemService(WindowManager::class.java).maximumWindowMetrics
        val display = metrics.bounds.toBounds()
        val insets = metrics.windowInsets.getInsetsIgnoringVisibility(
            WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout(),
        )
        val content = ScreenBounds(
            display.left + insets.left, display.top + insets.top,
            display.right - insets.right, display.bottom - insets.bottom,
        )
        val current = windows
        val (app, root) = appWindow(pkg, current) ?: return null
        if (!app.isActive || !app.isFocused) return null
        val views = current.map { window ->
            val kind = when (window.type) {
                AccessibilityWindowInfo.TYPE_APPLICATION -> WindowKind.APPLICATION
                AccessibilityWindowInfo.TYPE_INPUT_METHOD -> WindowKind.INPUT_METHOD
                AccessibilityWindowInfo.TYPE_ACCESSIBILITY_OVERLAY -> WindowKind.ACCESSIBILITY_OVERLAY
                else -> WindowKind.OTHER
            }
            ScreenWindow(
                kind, window.layer, Rect().also { window.getBoundsInScreen(it) }.toBounds(),
                if (window === app) root.packageName?.toString() else null, window.isInPictureInPictureMode,
            )
        }
        val bounds = targetBounds(pkg, views, content) ?: return null
        // Khung chữ nhật bao quanh có thể chứa lỗ mà app không nhận được chạm.
        val region = Region().also { app.getRegionInScreen(it) }
        val outside = Region(bounds.left, bounds.top, bounds.right, bounds.bottom)
        if (outside.op(region, Region.Op.DIFFERENCE)) return null
        val window = Rect().also { app.getBoundsInScreen(it) }.toBounds()
        return Target(Area(pkg, app.id, display, window, bounds), root)
    }

    internal fun stillCurrent(area: Area) = try {
        target(area.pkg)?.area == area
    } catch (_: RuntimeException) {
        // Trợ năng có thể bị ngắt khi Android đang trả ảnh.
        false
    }

    private fun wakeScreen(): PowerManager.WakeLock? {
        val power = getSystemService(PowerManager::class.java)
        if (power.isInteractive) return null
        @Suppress("DEPRECATION")
        val lock = power.newWakeLock(
            PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
            "petserve:screen-control",
        )
        lock.setReferenceCounted(false)
        lock.acquire(WAKE_MS)
        return lock
    }

    /** Lệnh trả WakeLock khi phản hồi. Giới hạn thời gian phòng khi Android không gọi lại. */
    fun prepare(pkg: String, done: (String?, PowerManager.WakeLock?) -> Unit) {
        val keyguard = getSystemService(KeyguardManager::class.java)
        if (keyguard.isKeyguardLocked && keyguard.isDeviceSecure) return done("LOCKED", null)
        val lock = wakeScreen()
        val ready = { unlock { code -> done(code, lock) } }
        if (lock != null) main.postDelayed(ready, 700) else ready()
    }

    private fun unlock(done: (String?) -> Unit) {
        val keyguard = getSystemService(KeyguardManager::class.java)
        if (!keyguard.isKeyguardLocked) { done(null); return }
        if (keyguard.isDeviceSecure) { done("LOCKED"); return }
        if (Build.VERSION.SDK_INT < 30) return done("OLD_ANDROID")
        val size = getSystemService(WindowManager::class.java).maximumWindowMetrics.bounds
        val path = Path().apply {
            moveTo(size.width() / 2f, size.height() * 0.85f)
            lineTo(size.width() / 2f, size.height() * 0.25f)
        }
        // Android thường ẩn cửa sổ app phía sau màn hình khóa, nên không thể đòi thấy app trước khi vuốt.
        // Chỉ vuốt khi máy vẫn khóa bằng vuốt. Sau đó ScreenControl kiểm lại app trên cùng trước khi
        // chụp, chạm hay bấm, nên ảnh hay thao tác trên app khác vẫn bị từ chối.
        gesture(path, 250, allowed = { swipeUnlockAllowed(keyguard.isKeyguardLocked, keyguard.isDeviceSecure) }) { error ->
            if (error != null) return@gesture done(unlockResult(error, keyguard.isKeyguardLocked))
            main.postDelayed({ done(unlockResult(null, keyguard.isKeyguardLocked)) }, 600)
        }
    }

    fun openApp(pkg: String): String? {
        val launch = packageManager.getLaunchIntentForPackage(pkg) ?: return "NOT_INSTALLED"
        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
        startActivity(launch)
        return null
    }

    private fun gesture(path: Path, durationMs: Long, allowed: () -> Boolean, done: (String?) -> Unit) {
        val stroke = GestureDescription.StrokeDescription(path, 0, durationMs)
        val gesture = GestureDescription.Builder().addStroke(stroke).build()
        val callback = object : GestureResultCallback() {
            override fun onCompleted(gestureDescription: GestureDescription?) = done(null)
            override fun onCancelled(gestureDescription: GestureDescription?) = done("FAILED")
        }
        if (!allowed()) return done("OTHER_APP")
        if (!dispatchGesture(gesture, callback, main)) done("FAILED")
    }

    /** Không bỏ qua nhánh thiếu, quá sâu hay thuộc cửa sổ khác khi kiểm tra ô nhập. */
    private fun tree(target: Target): ScreenNode<AccessibilityNodeInfo>? {
        var remaining = MAX_NODES
        fun read(node: AccessibilityNodeInfo, depth: Int): ScreenNode<AccessibilityNodeInfo>? {
            if (depth > MAX_DEPTH || --remaining < 0 || node.windowId != target.area.id ||
                node.packageName?.toString() != target.area.pkg) return null
            val children = ArrayList<ScreenNode<AccessibilityNodeInfo>>()
            for (i in 0 until node.childCount) {
                children.add(read(node.getChild(i) ?: return null, depth + 1) ?: return null)
            }
            return ScreenNode(
                node, Rect().also { node.getBoundsInScreen(it) }.toBounds(),
                isInput(node.isEditable, node.isPassword, node.className?.toString()),
                node.isVisibleToUser, children,
            )
        }
        return read(target.root, 0)
    }

    internal fun tap(target: Target, x: Double, y: Double, done: (String?) -> Unit) {
        val bounds = target.area.bounds
        val (px, py) = bounds.point(x, y) ?: return done("BAD_POINT")
        if (tree(target)?.allowsTap(bounds, px, py) != true) return done("FAILED")
        val path = Path().apply { moveTo(px.toFloat(), py.toFloat()) }
        gesture(path, 60, { stillCurrent(target.area) }, done)
    }

    private data class Button(val node: AccessibilityNodeInfo, val label: String, val x: Double, val y: Double)

    /** Cùng một bộ lọc cho danh sách nút và lệnh bấm theo tên. */
    private fun safeButtons(target: Target): List<Button> {
        val root = tree(target) ?: return emptyList()
        val bounds = target.area.bounds
        val out = ArrayList<Button>()
        val seen = HashSet<String>()
        root.visitNonInput { item ->
            val node = item.source
            if (!node.isClickable || !node.isEnabled) return@visitNonInput
            val button = item.bounds.intersect(bounds) ?: return@visitNonInput
            val cx = button.left + button.width / 2.0
            val cy = button.top + button.height / 2.0
            if (!root.allowsTap(bounds, cx.toInt(), cy.toInt())) return@visitNonInput
            val label = item.labelOf {
                (it.text ?: it.contentDescription)?.toString()?.trim()?.takeIf(String::isNotEmpty)?.take(MAX_LABEL)
            } ?: return@visitNonInput
            if (!seen.add("$label@$cx:$cy")) return@visitNonInput
            out.add(Button(node, label, (cx - bounds.left) / bounds.width, (cy - bounds.top) / bounds.height))
        }
        return out
    }

    internal fun buttons(target: Target): List<Map<String, Any>> =
        safeButtons(target).take(MAX_BUTTONS).map { mapOf("text" to it.label, "x" to it.x, "y" to it.y) }

    internal fun press(target: Target, text: String, done: (String?) -> Unit) {
        val button = safeButtons(target).firstOrNull { it.label == text } ?: return done("NO_BUTTON")
        if (!stillCurrent(target.area)) return done("OTHER_APP")
        if (button.node.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return done(null)
        val fresh = this.target(target.area.pkg) ?: return done("OTHER_APP")
        if (fresh.area != target.area) return done("OTHER_APP")
        tap(fresh, button.x, button.y, done)
    }

    private data class Jpeg(val bytes: ByteArray, val width: Int, val height: Int)

    @RequiresApi(30)
    private fun encode(screenshot: ScreenshotResult, b: ScreenBounds, maxWidth: Int, quality: Int): Jpeg? {
        val hw = Bitmap.wrapHardwareBuffer(screenshot.hardwareBuffer, screenshot.colorSpace) ?: return null
        var bitmap = try { hw.copy(Bitmap.Config.ARGB_8888, false) } finally { hw.recycle() } ?: return null
        try {
            // Cắt trước khi thu nhỏ để bộ lọc không trộn pixel ngoài vùng vào mép ảnh.
            val crop = Bitmap.createBitmap(bitmap, b.left, b.top, b.width, b.height)
            if (crop !== bitmap) bitmap.recycle()
            bitmap = crop
            val w = minOf(maxWidth, b.width)
            val h = (b.height * w.toDouble() / b.width).toInt().coerceAtLeast(1)
            val small = Bitmap.createScaledBitmap(bitmap, w, h, true)
            if (small !== bitmap) bitmap.recycle()
            bitmap = small
            val out = ByteArrayOutputStream()
            if (!bitmap.compress(Bitmap.CompressFormat.JPEG, quality, out)) return null
            return Jpeg(out.toByteArray(), w, h)
        } finally {
            bitmap.recycle()
        }
    }

    @RequiresApi(30)
    internal fun screenshot(area: Area, maxWidth: Int, quality: Int, done: (ByteArray?, Int, Int, String?) -> Unit) {
        val frame = if (Build.VERSION.SDK_INT >= 34) area.window else area.display
        val bounds = area.bounds.relativeTo(frame) ?: return done(null, 0, 0, "OTHER_APP")
        val callback = object : TakeScreenshotCallback {
            override fun onSuccess(screenshot: ScreenshotResult) {
                val buffer = screenshot.hardwareBuffer
                if (!stillCurrent(area) || buffer.width != frame.width || buffer.height != frame.height) {
                    buffer.close()
                    return done(null, 0, 0, "OTHER_APP")
                }
                try {
                    imageExecutor.execute {
                        val jpeg = try {
                            buffer.use { encode(screenshot, bounds, maxWidth, quality) }
                        } catch (_: RuntimeException) {
                            null
                        }
                        main.post {
                            if (jpeg == null) done(null, 0, 0, "FAILED")
                            else done(jpeg.bytes, jpeg.width, jpeg.height, null)
                        }
                    }
                } catch (_: RejectedExecutionException) {
                    buffer.close()
                    done(null, 0, 0, "OFF")
                }
            }

            override fun onFailure(errorCode: Int) {
                done(null, 0, 0, if (errorCode == ERROR_TAKE_SCREENSHOT_INTERVAL_TIME_SHORT) "BUSY" else "FAILED")
            }
        }
        if (Build.VERSION.SDK_INT >= 34) {
            takeScreenshotOfWindow(area.id, mainExecutor, callback)
        } else {
            takeScreenshot(Display.DEFAULT_DISPLAY, mainExecutor, callback)
        }
    }

    companion object {
        private const val WAKE_MS = 5_000L
        private const val MAX_BUTTONS = 40
        private const val MAX_LABEL = 80
        private const val MAX_DEPTH = 40
        private const val MAX_NODES = 4096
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
