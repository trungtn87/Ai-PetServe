package com.trungtn87.petserve.health

import android.app.Activity
import android.os.Bundle
import android.widget.ScrollView
import android.widget.TextView

/** Health Connect mở màn này khi Owner hỏi vì sao Z cần đọc bước chân. */
class HealthPrivacyActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        title = "Z dùng dữ liệu sức khỏe thế nào"
        val pad = (20 * resources.displayMetrics.density).toInt()
        val text = TextView(this).apply {
            setPadding(pad, pad, pad, pad)
            textSize = 16f
            text = "PetServe Z đọc số bước chân theo ngày để hiện trong màn Sức khỏe.\n\n" +
                "Z lưu số liệu trên máy và tự lưu cả số liệu và đường đi lên Drive khi bạn đăng nhập Google trong Z. Khi bạn hỏi trong Chat, Z gửi số tổng cho Gemini, hoặc Claude khi Gemini lỗi.\n\n" +
                "Bạn có thể tắt quyền bất cứ lúc nào trong Health Connect. Các phần khác của Z vẫn chạy bình thường."
        }
        setContentView(ScrollView(this).apply { fitsSystemWindows = true; addView(text) })
    }
}
