package com.trungtn87.petserve.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        AlarmScheduler(context).restore()
        // Recover through a new exact alarm instead of starting mediaPlayback from boot.
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {
            val prefs = AlarmScheduler(context).prefs
            prefs.edit().remove("deadline").putString("stage", "RINGING").apply()
            AlarmScheduler(context).recoverActiveAfterBoot()
        }
    }
}
