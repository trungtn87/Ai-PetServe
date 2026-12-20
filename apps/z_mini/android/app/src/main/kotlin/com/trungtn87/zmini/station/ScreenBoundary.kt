package com.trungtn87.zmini.station

/** Vùng chạm và vùng ảnh dùng chung tọa độ pixel, không gồm cạnh phải và cạnh dưới. */
internal data class ScreenBounds(val left: Int, val top: Int, val right: Int, val bottom: Int) {
    val width get() = right - left
    val height get() = bottom - top
    val empty get() = left >= right || top >= bottom

    fun contains(x: Int, y: Int) = x in left until right && y in top until bottom

    fun intersect(other: ScreenBounds) = ScreenBounds(
        maxOf(left, other.left), maxOf(top, other.top),
        minOf(right, other.right), minOf(bottom, other.bottom),
    ).takeUnless { it.empty }

    fun relativeTo(frame: ScreenBounds): ScreenBounds? {
        if (intersect(frame) != this) return null
        return ScreenBounds(left - frame.left, top - frame.top, right - frame.left, bottom - frame.top)
    }

    fun point(x: Double, y: Double): Pair<Int, Int>? {
        if (empty || x !in 0.0..1.0 || y !in 0.0..1.0) return null
        return (left + minOf((x * width).toInt(), width - 1)) to
            (top + minOf((y * height).toInt(), height - 1))
    }
}

internal enum class WindowKind { APPLICATION, INPUT_METHOD, ACCESSIBILITY_OVERLAY, OTHER }

internal data class ScreenWindow(
    val kind: WindowKind,
    val layer: Int,
    val bounds: ScreenBounds,
    val packageName: String? = null,
    val pictureInPicture: Boolean = false,
)

internal fun targetBounds(pkg: String, windows: List<ScreenWindow>, content: ScreenBounds): ScreenBounds? {
    val app = windows.singleOrNull { it.kind == WindowKind.APPLICATION } ?: return null
    if (pkg.isBlank() || app.packageName != pkg || app.pictureInPicture) return null
    val target = app.bounds.intersect(content) ?: return null
    for (window in windows) {
        if (window === app) continue
        if (window.kind == WindowKind.INPUT_METHOD || window.kind == WindowKind.ACCESSIBILITY_OVERLAY) return null
        if (window.layer >= app.layer && (window.bounds.empty || window.bounds.intersect(target) != null)) return null
    }
    return target
}

internal fun isInput(editable: Boolean, password: Boolean, className: String?) =
    editable || password || className?.endsWith("EditText") == true

internal class ScreenNode<T>(
    val source: T,
    val bounds: ScreenBounds,
    val input: Boolean,
    val visible: Boolean,
    val children: List<ScreenNode<T>>,
) {
    val containsInput: Boolean = input || children.any { it.containsInput }

    // Kiểm tra cả nhánh chồng nhau, kể cả con vẽ vượt khung cha.
    private fun hitsInput(x: Int, y: Int, inputParent: Boolean = false): Boolean {
        if (!containsInput && !inputParent) return false
        val blocked = input || inputParent
        if (blocked && (bounds.empty || bounds.contains(x, y))) return true
        return children.any { it.hitsInput(x, y, blocked) }
    }

    fun allowsTap(target: ScreenBounds, x: Int, y: Int): Boolean =
        target.contains(x, y) && visible && bounds.contains(x, y) && !hitsInput(x, y)

    /** Không đọc cả nhãn riêng của nút nếu bất kỳ con cháu nào là ô nhập. */
    fun labelOf(read: (T) -> String?): String? {
        if (containsInput || !visible) return null
        return read(source) ?: children.firstNotNullOfOrNull { it.labelOf(read) }
    }

    fun visitNonInput(visit: (ScreenNode<T>) -> Unit) {
        if (input) return
        if (!containsInput && visible) visit(this)
        children.forEach { it.visitNonInput(visit) }
    }
}

/** Chỉ vuốt khi màn hình đang khóa và không có mã, mật khẩu hay vân tay. */
internal fun swipeUnlockAllowed(locked: Boolean, secure: Boolean) = locked && !secure

/** Kết quả sau khi vuốt: còn khóa hoặc vuốt hỏng thì nhờ Owner mở trực tiếp. */
internal fun unlockResult(gestureError: String?, stillLocked: Boolean): String? =
    if (gestureError != null || stillLocked) "UNVERIFIED_LOCK" else null
