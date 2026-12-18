package com.trungtn87.petserve

import android.content.Intent
import androidx.activity.OnBackPressedCallback
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MoneyActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null

    init {
        // Đăng ký trước FlutterFragment để các màn con và hộp thoại xử lý Quay lại trước.
        onBackPressedDispatcher.addCallback(object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (isTaskRoot) {
                    startActivity(Intent(this@MoneyActivity, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP))
                }
                finish()
            }
        })
    }

    override fun getDartEntrypointFunctionName() = "moneyMain"
    override fun getInitialRoute() = "/"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petserve/money")
        channel?.setMethodCallHandler { call, result ->
            if (call.method == "schedule" || call.method == "cancel") {
                MoneyBackupJob.schedule(this, call.method == "schedule")
                result.success(null)
            } else if (call.method != "take") {
                result.notImplemented()
            } else {
                val command = intent.getStringExtra("command")
                intent.removeExtra("command")
                result.success(command)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        channel?.invokeMethod("ready", null)
    }
}
