package com.trungtn87.petserve.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import com.trungtn87.petserve.tasks.TaskReminders

class PersonalReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val wake = context.getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "PetServe:PersonalReminder")
        wake.setReferenceCounted(false)
        wake.acquire(10_000L)
        val pending = goAsync()
        fun finish() {
            try {
                if (wake.isHeld) wake.release()
            } finally {
                pending.finish()
            }
        }
        val ring = intent.data?.takeIf { it.scheme == "z-ring" }
        if (ring != null) {
            val (id, at, version) = ring.pathSegments
            RingService.removeTask(id, at.toLong(), version.toLong())
            RingService.refresh(context)
        }
        val work = Runnable {
            try {
                val tasks = TaskReminders(context.applicationContext)
                val data = intent.data
                if (ring != null) {
                    val (id, at, version) = ring.pathSegments
                    tasks.finishRing(id, at.toLong(), version.toLong(), requireNotNull(ring.authority))
                } else if (data?.authority in listOf("snooze", "done")) {
                    val (id, at, version) = requireNotNull(data).pathSegments
                    tasks.notification(requireNotNull(data.authority), id, at.toLong(), version.toLong())
                } else {
                    tasks.prepare(restore = intent.action in restoreActions)
                }
            } catch (failure: Exception) {
                android.util.Log.w("TaskReminders", "Unable to restore reminders (${failure.javaClass.simpleName})")
            } finally {
                finish()
            }
        }
        try {
            TaskReminders.worker.execute(work)
        } catch (error: java.util.concurrent.RejectedExecutionException) {
            finish()
            android.util.Log.w("TaskReminders", "Reminder worker unavailable", error)
        }
    }
}
