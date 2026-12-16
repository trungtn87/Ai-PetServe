package com.trungtn87.zmini

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.trungtn87.zmini.station.StationKeepAliveService

/** Máy trạm vừa khởi động hoặc Z mini vừa cập nhật: nếu Owner đang bật trạm thì chạy lại. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                if (StationKeepAliveService.autostart(context)) {
                    runCatching { StationKeepAliveService.launch(context) }
                }
            }
        }
    }
}
