package com.trungtn87.petserve.voice

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Bound only to the main activity. Training and arming always require a visible UI. */
internal class WakeBridge(private val activity: Activity) {
    private val store by lazy { WakeStore(activity) }
    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var visible = false
    private var pending: MethodChannel.Result? = null
    private var permissions: MethodChannel.Result? = null
    private val samples = mutableListOf<WakePattern>()
    private var trained = false
    private val deadline = Runnable { cancel("Chưa nghe rõ. Hãy nói lại ở nơi yên tĩnh.") }
    private val guard = object : Runnable {
        override fun run() {
            if (pending == null) return
            if (!visible || !WakeService.safe(activity)) cancel("Đã dừng mic.")
            else main.postDelayed(this, 300)
        }
    }

    companion object {
        const val REQUEST = 6429
        var current: WakeBridge? = null
            private set
    }

    val sampling get() = pending != null

    fun attach(messenger: BinaryMessenger) {
        current?.takeIf { it !== this }?.dispose()
        current = this
        channel = MethodChannel(messenger, "petserve/wake").also { it.setMethodCallHandler(::handle) }
    }

    fun resume() { visible = true }
    fun pause() {
        visible = false
        cancel("Đã dừng lấy mẫu khi rời màn hình.")
    }

    fun dispose() {
        if (current !== this) return
        pause()
        WakeService.stop()
        permissions?.success(null)
        permissions = null
        channel?.setMethodCallHandler(null)
        channel = null
        current = null
    }

    fun permissionResult(code: Int) {
        if (code != REQUEST) return
        val result = permissions
        permissions = null
        result?.success(null)
    }

    private fun state(): Map<String, Any?> {
        if (!trained) trained = store.read() != null
        return mapOf(
            "count" to if (trained) 3 else samples.size,
            "running" to WakeService.running,
            "sampling" to sampling,
            "microphone" to WakeService.micAllowed(activity),
            "notifications" to WakeService.canNotify(activity),
            "notice" to WakeService.notice
        )
    }

    fun detected(id: String, completed: (String?) -> Unit) {
        val bridge = channel ?: return completed(null)
        bridge.invokeMethod("detected", id, object : MethodChannel.Result {
            override fun success(result: Any?) = completed(result as? String)
            override fun error(code: String, message: String?, details: Any?) = completed(null)
            override fun notImplemented() = completed(null)
        })
    }

    fun cancel(reason: String = "Đã hủy lấy mẫu.") {
        val result = pending ?: return
        pending = null
        main.removeCallbacksAndMessages(null)
        WakeAudio.stop()
        result.error("WAKE", reason, null)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "status" -> return result.success(state())
                "cancel" -> { cancel(); return result.success(null) }
                "stop" -> { WakeService.stop(); return result.success(null) }
            }
            if (!visible || !activity.hasWindowFocus() || activity.isFinishing) {
                return result.error("WAKE", "Hãy mở Z trước khi thao tác.", null)
            }
            if (permissions != null || sampling) return result.error("WAKE", "Mic đang bận.", null)
            if (call.method == "permission") {
                val list = mutableListOf<String>()
                if (!WakeService.micAllowed(activity)) list.add(Manifest.permission.RECORD_AUDIO)
                if (call.argument<Boolean>("notify") == true && Build.VERSION.SDK_INT >= 33 &&
                    activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                    list.add(Manifest.permission.POST_NOTIFICATIONS)
                }
                if (list.isEmpty()) return result.success(null)
                permissions = result
                activity.requestPermissions(list.toTypedArray(), REQUEST)
                return
            }
            if (call.method == "delete") {
                WakeService.stop()
                samples.clear()
                store.delete()
                trained = false
                return result.success(null)
            }
            if (!WakeService.safe(activity) || !VoiceBridge.idle || WakeService.running) {
                return result.error("WAKE", "Hãy mở khóa, cấp quyền mic và kết thúc cuộc gọi hoặc báo thức.", null)
            }
            val profile = store.read()
            when (call.method) {
                "arm" -> {
                    if (profile == null) return result.error("WAKE", "Hãy đọc đủ ba mẫu.", null)
                    if (!WakeService.canNotify(activity)) {
                        return result.error("WAKE", "Bật thông báo Gọi Z để luôn có nút Dừng.", null)
                    }
                    WakeService.arm(activity)
                    result.success(null)
                }
                "learn", "test" -> {
                    val test = call.method == "test"
                    if (test != (profile != null)) return result.error("WAKE", "Hãy kiểm tra lại mẫu đã lưu.", null)
                    pending = result
                    main.postDelayed(deadline, 5500)
                    main.post(guard)
                    WakeAudio.start({ true }) { pattern ->
                        if (pending !== result) return@start
                        if (pattern == null || !visible || !WakeService.safe(activity)) {
                            return@start cancel("Mic đã dừng. Hãy thử lại.")
                        }
                        pending = null
                        main.removeCallbacksAndMessages(null)
                        if (test) result.success(profile!!.matches(pattern))
                        else save(pattern, result)
                    }
                }
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            if (permissions === result) permissions = null
            if (pending === result) cancel("Chưa mở được mic. Hãy kiểm tra quyền.")
            else result.error("WAKE", "Chưa thực hiện được. Hãy thử lại trong Z.", null)
        }
    }

    private fun save(pattern: WakePattern, result: MethodChannel.Result) {
        if (samples.any { it.distance(pattern) >= .29 } ||
            samples.size == 1 && samples.first().distance(pattern) >= .195) {
            result.error("WAKE", "Mẫu khác lần trước. Hãy đọc giống nhau hoặc xóa để học lại.", null)
            return
        }
        if (samples.size < 2) {
            samples.add(pattern)
        } else {
            try {
                store.save(WakeProfile(samples + pattern))
                trained = true
                samples.clear()
            } catch (_: IllegalArgumentException) {
                return result.error("WAKE", "Chưa khớp hai mẫu đầu. Đọc lại cùng nhịp và khoảng cách.", null)
            } catch (_: Exception) {
                return result.error("WAKE", "Chưa lưu được mẫu. Hãy thử lại.", null)
            }
        }
        result.success(true)
    }
}
