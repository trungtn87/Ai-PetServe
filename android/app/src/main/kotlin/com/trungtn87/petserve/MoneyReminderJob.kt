package com.trungtn87.petserve

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.TimeUnit

class MoneyReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            MoneyReminderJob.schedule(context)
        }
    }
}

class MoneyReminderJob : JobService() {
    companion object {
        private const val ID = 40172

        fun schedule(context: Context) {
            val jobs = context.getSystemService(JobScheduler::class.java)
            // Replacing the periodic job on every launch would reset its clock.
            if (jobs.getPendingJob(ID) != null) return
            val job = JobInfo.Builder(ID, ComponentName(context, MoneyReminderJob::class.java))
                .setPeriodic(TimeUnit.DAYS.toMillis(1))
                .setPersisted(true)
                .build()
            jobs.schedule(job)
        }
    }

    private var engine: FlutterEngine? = null

    override fun onStartJob(params: JobParameters): Boolean {
        try {
            val worker = FlutterEngine(applicationContext)
            engine = worker
            MethodChannel(worker.dartExecutor.binaryMessenger, "petserve/money-reminder-job")
                .setMethodCallHandler { call, result ->
                    if (call.method == "done" && engine === worker) {
                        result.success(null)
                        jobFinished(params, call.arguments == true)
                        release()
                    } else result.notImplemented()
                }
            val bundle = FlutterInjector.instance().flutterLoader().findAppBundlePath()
            worker.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(bundle, "moneyReminderMain"))
        } catch (_: RuntimeException) {
            release()
            jobFinished(params, true)
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        release()
        return true
    }

    private fun release() {
        engine?.destroy()
        engine = null
    }
}
