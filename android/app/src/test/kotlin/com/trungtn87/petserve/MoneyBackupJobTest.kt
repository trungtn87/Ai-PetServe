package com.trungtn87.petserve

import android.app.Application
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Intent
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class MoneyBackupJobTest {
    @Test fun schedulesAndCancelsPrivateBackupService() {
        val app = RuntimeEnvironment.getApplication()
        val scheduler = app.getSystemService(JobScheduler::class.java)
        val component = ComponentName(app, MoneyBackupJob::class.java)
        val service = app.packageManager.getServiceInfo(component, 0)
        assertFalse(service.exported)
        assertEquals(JobService.PERMISSION_BIND, service.permission)

        MoneyBackupJob.schedule(app, true)
        val job = scheduler.allPendingJobs.single { it.service == component }
        assertEquals(30_000L, job.minLatencyMillis)
        assertTrue(job.isPersisted)
        assertNotNull(job.requiredNetwork)
        val controller = Robolectric.buildService(MoneyBackupJob::class.java).create()
        assertNotNull(controller.get().onBind(Intent().setComponent(job.service)))
        controller.destroy()

        for (delay in listOf(60_000L, 120_000L, 240_000L, 480_000L)) {
            MoneyBackupJob.schedule(app, true, delay)
            val retry = scheduler.getPendingJob(job.id)!!
            assertEquals(delay, retry.minLatencyMillis)
            assertTrue(retry.isPersisted)
            assertNotNull(retry.requiredNetwork)
        }
        MoneyBackupJob.schedule(app, false)
        assertNull(scheduler.getPendingJob(job.id))
    }
}
