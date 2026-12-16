package com.trungtn87.zmini

import android.content.Context
import com.trungtn87.zmini.station.StationBridge
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor

/**
 * Một bộ máy Flutter dùng chung cho màn hình và dịch vụ trạm. Dịch vụ tạo nó khi máy vừa khởi động;
 * màn hình mở sau sẽ gắn vào đúng bộ máy đó, nên chỉ có một máy chủ trạm.
 */
object ZEngine {
    private const val ID = "zmini"

    @Synchronized
    fun ensure(context: Context): FlutterEngine {
        FlutterEngineCache.getInstance().get(ID)?.let { return it }
        val app = context.applicationContext
        val engine = FlutterEngine(app)
        StationBridge.register(engine.dartExecutor.binaryMessenger, app)
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ID, engine)
        return engine
    }
}
