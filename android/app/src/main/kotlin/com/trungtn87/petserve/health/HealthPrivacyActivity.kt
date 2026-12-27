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
                "Số liệu nằm trên máy. Z không ghi vào Health Connect hay gửi lên Drive. " +
                "Khi bạn bật “Hỏi về sức khỏe trong Chat” và hỏi trong Chat, Z chỉ gửi số tổng cho Gemini " +
                "hoặc cho Claude nếu Gemini lỗi và bạn đã bật dự phòng Claude.\n\n" +
                "Bạn có thể tắt quyền bất cứ lúc nào trong Health Connect. Các phần khác của Z vẫn chạy bình thường."
        }
        setContentView(ScrollView(this).apply { fitsSystemWindows = true; addView(text) })
    }
}
