package com.trungtn87.petserve

import android.app.Application
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Intent
import android.os.Looper
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.util.concurrent.TimeUnit

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class MoneyReminderJobTest {
    @Test fun persistedOfflineJobIsRestoredAfterBoot() {
        val app = RuntimeEnvironment.getApplication()
        val scheduler = app.getSystemService(JobScheduler::class.java)
        val component = ComponentName(app, MoneyReminderJob::class.java)
        val service = app.packageManager.getServiceInfo(component, 0)
        assertFalse(service.exported)
        assertEquals(JobService.PERMISSION_BIND, service.permission)
        MoneyReminderJob.schedule(app)
        MoneyReminderJob.schedule(app)
        val job = scheduler.allPendingJobs.single { it.service == component }
        assertTrue(job.isPersisted)
        assertTrue(job.isPeriodic)
        assertEquals(TimeUnit.DAYS.toMillis(1), job.intervalMillis)
        assertNull(job.requiredNetwork)

        scheduler.cancel(job.id)
        app.sendBroadcast(Intent(Intent.ACTION_BOOT_COMPLETED).setPackage(app.packageName))
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(component, scheduler.getPendingJob(job.id)?.service)
    }
}
