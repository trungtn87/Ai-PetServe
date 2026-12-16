package com.trungtn87.petserve

import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MoneyActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null

    override fun getDartEntrypointFunctionName() = "moneyMain"
    override fun getInitialRoute() = "/"

    override fun onCreate(savedInstanceState: Bundle?) {
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petserve/money")
        channel?.setMethodCallHandler { call, result ->
            if (call.method != "take") {
                result.notImplemented()
            } else {
                val command = intent.getStringExtra("command") ?: intent.data?.getQueryParameter("type")
                intent.removeExtra("command")
                intent.data = null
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
