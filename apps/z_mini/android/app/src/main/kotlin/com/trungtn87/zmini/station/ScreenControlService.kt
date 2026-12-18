package com.trungtn87.zmini.station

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

/**
 * R2: dịch vụ Trợ năng trên trạm. Không tự làm gì: chỉ chạy khi kênh petserve/station gọi,
 * tức là sau khi trạm đã kiểm chữ ký lệnh của điện thoại chính. Mọi thao tác đều đòi app
 * đang hiện trên màn hình đúng là app đang theo dõi. Không gõ chữ, không lưu ảnh.
 */
class ScreenControlService : AccessibilityService() {

    override fun onServiceConnected() {
        super.onServiceConnected()
        if (Build.VERSION.SDK_INT >= 33) setCacheEnabled(false)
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

    internal data class Area(
        val pkg: String,
        val id: Int,
        val display: ScreenBounds,
        val window: ScreenBounds,
        val bounds: ScreenBounds,
    )

    internal class Target(val area: Area, val root: AccessibilityNodeInfo)

    private fun Rect.toBounds() = ScreenBounds(left, top, right, bottom)

    /** Chỉ đọc cây của cửa sổ đích. Danh sách thiếu hoặc vùng không chắc chắn thì từ chối. */
    internal fun target(pkg: String): Target? {
        if (Build.VERSION.SDK_INT < 30 || instance !== this || serviceInfo?.packageNames?.singleOrNull() != pkg) return null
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
        val app = current.singleOrNull { it.type == AccessibilityWindowInfo.TYPE_APPLICATION } ?: return null
        if (!app.isActive || !app.isFocused || app.displayId != Display.DEFAULT_DISPLAY) return null
        val root = app.root ?: return null
        if (root.windowId != app.id || !root.refresh() || root.packageName?.toString() != pkg) return null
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

    internal fun stillCurrent(area: Area) = target(area.pkg)?.area == area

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

    internal fun tap(target: Target, x: Double, y: Double, done: (Boolean) -> Unit) {
        val bounds = target.area.bounds
        val (px, py) = bounds.point(x, y) ?: return done(false)
        if (tree(target)?.allowsTap(bounds, px, py) != true || !stillCurrent(target.area)) return done(false)
        gesture(Path().apply { moveTo(px.toFloat(), py.toFloat()) }, 60, done)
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

    internal fun press(target: Target, text: String, done: (Boolean) -> Unit) {
        val button = safeButtons(target).firstOrNull { it.label == text } ?: return done(false)
        if (!stillCurrent(target.area)) return done(false)
        if (button.node.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return done(true)
        val fresh = this.target(target.area.pkg) ?: return done(false)
        if (fresh.area != target.area) return done(false)
        tap(fresh, button.x, button.y, done)
    }

    @RequiresApi(30)
    internal fun screenshot(area: Area, maxWidth: Int, quality: Int, done: (ByteArray?, Int, Int, String?) -> Unit) {
        val byWindow = Build.VERSION.SDK_INT >= 34
        val callback = object : TakeScreenshotCallback {
            override fun onSuccess(screenshot: ScreenshotResult) {
                val buffer = screenshot.hardwareBuffer
                try {
                    val frame = if (byWindow) area.window else area.display
                    if (buffer.width != frame.width || buffer.height != frame.height || !stillCurrent(area)) {
                        return done(null, 0, 0, "OTHER_APP")
                    }
                    val b = area.bounds.relativeTo(frame) ?: return done(null, 0, 0, "OTHER_APP")
                    val hw = Bitmap.wrapHardwareBuffer(buffer, screenshot.colorSpace)
                        ?: return done(null, 0, 0, "FAILED")
                    val soft = try { hw.copy(Bitmap.Config.ARGB_8888, false) } finally { hw.recycle() }
                        ?: return done(null, 0, 0, "FAILED")
                    // Cắt trước khi thu nhỏ để bộ lọc không trộn pixel ngoài vùng vào mép ảnh.
                    val crop = Bitmap.createBitmap(soft, b.left, b.top, b.width, b.height)
                    if (crop !== soft) soft.recycle()
                    val w = minOf(maxWidth, b.width)
                    val h = (b.height * w.toDouble() / b.width).toInt().coerceAtLeast(1)
                    val small = Bitmap.createScaledBitmap(crop, w, h, true)
                    if (small !== crop) crop.recycle()
                    val out = ByteArrayOutputStream()
                    val ok = try { small.compress(Bitmap.CompressFormat.JPEG, quality, out) } finally { small.recycle() }
                    if (!ok) return done(null, 0, 0, "FAILED")
                    done(out.toByteArray(), w, h, null)
                } finally {
                    buffer.close()
                }
            }

            override fun onFailure(errorCode: Int) {
                done(null, 0, 0, if (errorCode == ERROR_TAKE_SCREENSHOT_INTERVAL_TIME_SHORT) "BUSY" else "FAILED")
            }
        }
        if (Build.VERSION.SDK_INT >= 34) {
            takeScreenshotOfWindow(area.id, { it.run() }, callback)
        } else {
            takeScreenshot(Display.DEFAULT_DISPLAY, { it.run() }, callback)
        }
    }

    companion object {
        private const val WAKE_MS = 60_000L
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
