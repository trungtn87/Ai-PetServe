package com.trungtn87.zmini

import android.content.Context
import android.os.Bundle
import com.trungtn87.zmini.station.StationBridge
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import java.lang.ref.WeakReference

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        StationBridge.activity = WeakReference(this)
        super.onCreate(savedInstanceState)
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine = ZEngine.ensure(context)

    // Đóng màn hình không dừng trạm: bộ máy Flutter ở lại cho dịch vụ trạm.
    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onDestroy() {
        if (StationBridge.activity.get() === this) StationBridge.activity = WeakReference(null)
        super.onDestroy()
    }
}
