package com.trungtn87.petserve

import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.app.job.JobInfo
import android.app.job.JobScheduler
import android.content.Intent
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.io.File

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class TransferJobTest {
    class FixtureService : TransferService() {
        var launches = 0
        override fun launchWorker() { launches++ }
    }

    @Test fun foregroundProgressAndEmptyQueue() {
        val service = Robolectric.buildService(FixtureService::class.java).create().get()
        service.onStartCommand(null, 0, 1)
        assertEquals(1, service.launches)
        assertEquals(TransferService.ID, shadowOf(service).lastForegroundNotificationId)
        val data = mapOf("id" to "fixture", "name" to "fixture.bin", "state" to "receive",
            "offset" to 25, "size" to 100, "remaining" to 2)
        val note = service.notification(data)
        assertEquals(25, note.extras.getInt(Notification.EXTRA_PROGRESS))
        assertEquals("Hủy", note.actions.single().title)
        assertEquals("fixture", shadowOf(note.actions.single().actionIntent).savedIntent.getStringExtra("cancel"))
        assertEquals(TransferService.OPEN, shadowOf(note.contentIntent).savedIntent.action)
        service.handle("pass", mapOf("remaining" to 0), object : MethodChannel.Result {
            override fun success(result: Any?) = assertEquals(false, result)
            override fun error(code: String, message: String?, details: Any?) = fail()
            override fun notImplemented() = fail()
        })
        assertTrue(shadowOf(service).isStoppedBySelf)
        assertTrue(service.getSystemService(NotificationManager::class.java).activeNotifications.isEmpty())
    }

    @Test fun persistedNetworkJobsRestoredAndCancelled() {
        val app = RuntimeEnvironment.getApplication()
        val jobs = app.getSystemService(JobScheduler::class.java)
        val meta = File(app.filesDir, "desk-transfers/fixture/job.json")
        meta.parentFile!!.mkdirs()
        meta.writeText("""{"state":"receive"}""")
        TransferJob.configure(app, true)
        val service = Robolectric.buildService(FixtureService::class.java).create().get()
        service.onStartCommand(null, 0, 1)
        service.finishWork(true)
        assertEquals("Chờ mạng", app.getSystemService(NotificationManager::class.java)
            .activeNotifications.single().notification.extras.getCharSequence(Notification.EXTRA_TITLE))
        assertNotNull(jobs.getPendingJob(TransferJob.RETRY))
        jobs.cancelAll()
        TransferBoot().onReceive(app, Intent(Intent.ACTION_BOOT_COMPLETED))
        for (id in listOf(TransferJob.POLL, TransferJob.RETRY)) {
            val job = requireNotNull(jobs.getPendingJob(id))
            assertTrue(job.isPersisted)
            assertEquals(JobInfo.NETWORK_TYPE_ANY, job.networkType)
        }
        assertEquals(900_000L, jobs.getPendingJob(TransferJob.POLL)!!.intervalMillis)
        TransferJob.configure(app, false)
        assertNull(jobs.getPendingJob(TransferJob.POLL))
        assertNull(jobs.getPendingJob(TransferJob.RETRY))
    }
}
