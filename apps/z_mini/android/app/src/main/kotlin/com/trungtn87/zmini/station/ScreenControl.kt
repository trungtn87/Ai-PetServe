package com.trungtn87.zmini.station

import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall

/**
 * R2: các lệnh màn hình cho trạm. Trả về map {ok, code?, ...}. Lệnh nào cũng đòi:
 * Trợ năng đã bật, màn hình không khóa bằng mã, và (trừ lệnh mở app) app đang hiện
 * trên màn hình đúng là app đang theo dõi.
 */
object ScreenControl {
    private val main = Handler(Looper.getMainLooper())

    private fun fail(code: String) = mapOf("ok" to false, "code" to code)

    fun handle(method: String, pkg: String, call: MethodCall, reply: (Map<String, Any?>) -> Unit) {
        val done: (Map<String, Any?>) -> Unit = { value -> main.post { reply(value) } }
        if (pkg.isEmpty()) return done(fail("NO_APP"))
        val service = ScreenControlService.instance ?: return done(fail("OFF"))
        service.scopeTo(pkg)
        service.prepare { problem ->
            if (problem != null) return@prepare done(fail(problem))
            if (method == "screenOpen") {
                val code = service.openApp(pkg)
                return@prepare done(if (code == null) mapOf("ok" to true) else fail(code))
            }
            if (Build.VERSION.SDK_INT < 30) return@prepare done(fail("OLD_ANDROID"))
            val target = service.target(pkg) ?: return@prepare done(fail("OTHER_APP"))
            when (method) {
                "screenShot" -> {
                    val maxWidth = (call.argument<Number>("maxWidth") ?: 720).toInt().coerceIn(240, 1080)
                    val quality = (call.argument<Number>("quality") ?: 60).toInt().coerceIn(30, 90)
                    service.screenshot(target.area, maxWidth, quality) { bytes, w, h, code ->
                        // Ảnh chỉ trả về nếu app theo dõi vẫn còn ở trên cùng.
                        if (bytes == null) done(fail(code ?: "FAILED"))
                        else main.post {
                            if (!service.stillCurrent(target.area)) reply(fail("OTHER_APP"))
                            else reply(mapOf("ok" to true, "jpeg" to bytes, "width" to w, "height" to h))
                        }
                    }
                }
                "screenButtons" -> {
                    val buttons = service.buttons(target)
                    if (!service.stillCurrent(target.area)) done(fail("OTHER_APP"))
                    else done(mapOf("ok" to true, "buttons" to buttons))
                }
                "screenTap" -> {
                    val x = call.argument<Number>("x")?.toDouble()
                    val y = call.argument<Number>("y")?.toDouble()
                    if (x == null || y == null || x !in 0.0..1.0 || y !in 0.0..1.0) return@prepare done(fail("BAD_POINT"))
                    service.tap(target, x, y) { ok -> done(if (ok) mapOf("ok" to true) else fail("FAILED")) }
                }
                "screenPress" -> {
                    val text = call.argument<String>("text") ?: ""
                    if (text.isEmpty()) return@prepare done(fail("NO_BUTTON"))
                    service.press(target, text) { ok -> done(if (ok) mapOf("ok" to true) else fail("NO_BUTTON")) }
                }
                else -> done(fail("FAILED"))
            }
        }
    }
}
