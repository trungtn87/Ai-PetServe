package com.trungtn87.petserve.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import android.util.Log

class AlarmReceiver : BroadcastReceiver() {
    companion object {
        // Receiver and service callbacks run on the main thread. One start covers the whole queue.
        private var handoff: PowerManager.WakeLock? = null

        internal fun finishHandoff() {
            handoff?.let { if (it.isHeld) it.release() }
            handoff = null
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val scheduler = AlarmScheduler(context)
        if (intent.action != "com.petserve.RECOVER_ALARM") {
            val id = intent.getStringExtra("id") ?: return
            if (!scheduler.consume(id, intent.getLongExtra("occurrence", 0))) return
        }
        if (handoff?.isHeld != true) {
            handoff = context.getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PetServe:AlarmHandoff")
                .apply { acquire(10_000L) }
        }
        try {
            AlarmForegroundService.start(context)
        } catch (error: RuntimeException) {
            Log.w("AlarmReceiver", "Alarm service unavailable", error)
            try {
                AlarmForegroundService.notifyFallback(context, scheduler)
            } catch (blocked: SecurityException) {
                Log.w("AlarmReceiver", "Alarm notification blocked", blocked)
            } finally {
                finishHandoff()
            }
        }
    }
}
