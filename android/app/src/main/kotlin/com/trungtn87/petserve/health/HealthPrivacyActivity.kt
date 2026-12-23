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
                "Z chỉ đọc khi bạn mở màn này. Z không ghi vào Health Connect, không chép số bước ra nơi khác, " +
                "không gửi lên Drive và không gửi cho AI.\n\n" +
                "Bạn có thể tắt quyền bất cứ lúc nào trong Health Connect. Các phần khác của Z vẫn chạy bình thường."
        }
        setContentView(ScrollView(this).apply { fitsSystemWindows = true; addView(text) })
    }
}
