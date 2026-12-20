package com.trungtn87.petserve.alarm

import android.app.AlarmManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException

internal val restoreActions = setOf(
    Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
    "android.intent.action.QUICKBOOT_POWERON", "com.htc.intent.action.QUICKBOOT_POWERON"
)

class BootReceiver : BroadcastReceiver() {
    companion object {
        internal val worker = Executors.newSingleThreadExecutor()
    }

    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        val action = intent.action
        val pending = goAsync()
        try {
            worker.execute {
                try {
                    restore(app, action)
                } catch (error: Exception) {
                    Log.w("BootReceiver", "ALARM_RESTORE ${error.javaClass.simpleName}")
                } finally {
                    pending.finish()
                }
            }
        } catch (error: RejectedExecutionException) {
            pending.finish()
            Log.w("BootReceiver", "WORKER_REJECTED ${error.javaClass.simpleName}")
        }
    }

    private fun restore(app: Context, action: String?) {
        try {
            Countdown(app).restore()
        } catch (error: Exception) {
            Log.w("BootReceiver", "COUNTDOWN_RESTORE ${error.javaClass.simpleName}")
        }
        val scheduler = AlarmScheduler(app)
        scheduler.reconcileClock()
        scheduler.restore()
        if (action in restoreActions || action == Intent.ACTION_LOCKED_BOOT_COMPLETED ||
            action == AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED) {
            scheduler.recoverActiveAfterBoot()
        }
    }
}
