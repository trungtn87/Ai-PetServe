package com.trungtn87.petserve

import android.app.job.*
import android.content.*
import android.os.IBinder
import java.io.File
import org.json.JSONObject

class TransferBoot : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED || !TransferJob.paired(context)) return
        TransferJob.configure(context, true, false)
        if (TransferJob.hasWork(context)) TransferJob.retry(context)
    }
}

class TransferJob : JobService() {
    companion object {
        const val POLL = 40321
        const val RETRY = 40322
        private fun prefs(c: Context) = c.getSharedPreferences("desk-transfer", 0)
        fun paired(c: Context) = prefs(c).getBoolean("paired", false)
        private fun jobs(c: Context) = c.getSystemService(JobScheduler::class.java)
        private fun builder(c: Context, id: Int) =
            JobInfo.Builder(id, ComponentName(c, TransferJob::class.java))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setPersisted(true)

        fun configure(c: Context, paired: Boolean, startStaged: Boolean = true) {
            prefs(c).edit().putBoolean("paired", paired).apply()
            if (!paired) {
                jobs(c).cancel(POLL)
                jobs(c).cancel(RETRY)
                c.stopService(Intent(c, TransferService::class.java))
                c.getSystemService(android.app.NotificationManager::class.java).cancel(TransferService.ID + 1)
            } else {
                if (jobs(c).getPendingJob(POLL) == null)
                    jobs(c).schedule(builder(c, POLL).setPeriodic(900_000L).build())
                if (startStaged && staged(c)) TransferService.start(c)
            }
        }

        private fun staged(c: Context) = File(c.filesDir, "transfer-outbox").listFiles()?.any {
            it.isDirectory && !it.name.startsWith(".") && !File(c.filesDir,"desk-transfers/${it.name}/job.json").exists()
        } == true

        fun hasWork(c: Context) = staged(c) || File(c.filesDir, "desk-transfers").listFiles()?.any {
            val state = runCatching { JSONObject(File(it, "job.json").readText()).getString("state") }.getOrNull()
            state in listOf("request","receive","queued","ack","cancel","offered")
        } == true

        fun retry(c: Context) {
            if (paired(c) && jobs(c).getPendingJob(RETRY) == null)
                jobs(c).schedule(builder(c, RETRY)
                    .setBackoffCriteria(30_000L, JobInfo.BACKOFF_POLICY_EXPONENTIAL).build())
        }
    }

    private var scanner: TransferEngine? = null
    private var connection: ServiceConnection? = null
    private var bound: TransferService? = null

    override fun onStartJob(params: JobParameters): Boolean {
        if (!paired(this)) return false
        if (params.jobId == RETRY) {
            val listener = object : ServiceConnection {
                override fun onServiceConnected(name: ComponentName, binder: IBinder) {
                    val service = (binder as TransferService.LocalBinder).service
                    bound = service
                    service.finished = { retry ->
                        disconnect()
                        jobFinished(params, retry)
                    }
                    service.begin(false)
                }
                override fun onServiceDisconnected(name: ComponentName) {
                    disconnect()
                    jobFinished(params, true)
                }
            }
            connection = listener
            return bindService(Intent(this, TransferService::class.java), listener, BIND_AUTO_CREATE)
        }
        if (TransferService.running()) return false
        scanner = TransferEngine(this, true) { method, data, reply ->
            if (method == "pass") {
                reply.success(false)
                scanner?.destroy()
                scanner = null
                if (paired(this) && (data["remaining"] as Int) > 0) TransferService.start(this)
                jobFinished(params, false)
            } else reply.success(null)
        }
        return true
    }

    private fun disconnect() {
        bound?.finished = null
        bound = null
        connection?.let { unbindService(it) }
        connection = null
    }

    override fun onStopJob(params: JobParameters): Boolean {
        if (params.jobId == RETRY) {
            disconnect()
            return true
        }
        scanner?.destroy()
        scanner = null
        return false
    }
}
