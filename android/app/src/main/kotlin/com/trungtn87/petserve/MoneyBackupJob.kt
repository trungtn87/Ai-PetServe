package com.trungtn87.petserve

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

class MoneyBackupJob : JobService() {
    companion object {
        private const val ID = 40170
        private var running: Int? = null

        fun schedule(context: Context, enabled: Boolean, delayMillis: Long = 30_000L) {
            val jobs = context.getSystemService(JobScheduler::class.java)
            if (!enabled) {
                jobs.cancel(ID)
                jobs.cancel(ID + 1)
                return
            }
            // A write during an upload must queue another pass, not stop the current one.
            val id = if (running == ID) ID + 1 else ID
            val job = JobInfo.Builder(id, ComponentName(context, MoneyBackupJob::class.java))
                .setMinimumLatency(delayMillis)
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                .setPersisted(true)
                .setBackoffCriteria(60_000, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
                .build()
            check(jobs.schedule(job) == JobScheduler.RESULT_SUCCESS)
        }
    }

    private var engine: FlutterEngine? = null

    override fun onStartJob(params: JobParameters): Boolean {
        if (running != null) {
            jobFinished(params, true)
            return true
        }
        running = params.jobId
        try {
            val worker = FlutterEngine(applicationContext)
            engine = worker
            MethodChannel(worker.dartExecutor.binaryMessenger, "petserve/money-job")
                .setMethodCallHandler { call, result ->
                    if (call.method == "done" && engine === worker) {
                        val delay = (call.arguments as? Number)?.toLong()
                        // Queue the alternate ID before finishing. If Android
                        // refuses, its own backoff wakes us to recheck SQLite.
                        val retry = if (delay != null && delay > 0L) {
                            try {
                                schedule(applicationContext, true, delay)
                                false
                            } catch (_: RuntimeException) {
                                true
                            }
                        } else call.arguments == true
                        result.success(null)
                        jobFinished(params, retry)
                        release()
                    } else result.notImplemented()
                }
            val bundle = FlutterInjector.instance().flutterLoader().findAppBundlePath()
            worker.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(bundle, "moneyBackupMain"))
        } catch (_: RuntimeException) {
            release()
            jobFinished(params, true)
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        if (running == params.jobId) release()
        return true
    }

    private fun release() {
        running = null
        engine?.destroy()
        engine = null
    }
}
