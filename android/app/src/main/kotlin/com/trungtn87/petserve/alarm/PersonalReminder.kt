package com.trungtn87.petserve.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.trungtn87.petserve.tasks.TaskReminders

class PersonalReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        TaskReminders.worker.execute {
            try {
                val tasks = TaskReminders(context.applicationContext)
                try {
                    val data = intent.data
                    if (data?.authority in listOf("snooze", "done")) {
                        val (id, at, version) = requireNotNull(data).pathSegments
                        tasks.notification(requireNotNull(data.authority), id, at.toLong(), version.toLong())
                    } else {
                        tasks.prepare(restore = intent.action in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED))
                    }
                } finally {
                    tasks.close()
                }
            } catch (failure: Exception) {
                android.util.Log.w("TaskReminders", "Unable to restore reminders (${failure.javaClass.simpleName})")
            } finally {
                pending.finish()
            }
        }
    }
}
