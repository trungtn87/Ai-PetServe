package com.trungtn87.petserve.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val scheduler = AlarmScheduler(context)
        val service = Intent(context, AlarmForegroundService::class.java)
        if (intent.action != "com.petserve.RECOVER_ALARM") {
            val id = intent.getStringExtra("id") ?: return
            if (!scheduler.consume(id, intent.getLongExtra("occurrence", 0))) return
        }
        if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(service) else context.startService(service)
    }
}
