package com.trungtn87.petserve.alarm

import android.app.Activity
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.KeyEvent
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import com.trungtn87.petserve.MainActivity

/** Native prompt while credential-encrypted Flutter and vocabulary data are unavailable. */
class LockedAlarmActivity : Activity() {
    private val scheduler by lazy { AlarmScheduler(this) }
    private val alarmBack = AlarmBackGuard(this)
    private val unlockReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_USER_UNLOCKED) openMission()
        }
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
        setContentView(LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            addView(TextView(context).apply { text = "Báo thức với Z" })
            addView(Button(context).apply {
                text = "Mở khóa để làm nhiệm vụ"
                setOnClickListener {
                    if (Build.VERSION.SDK_INT >= 26) {
                        getSystemService(KeyguardManager::class.java).requestDismissKeyguard(
                            this@LockedAlarmActivity, object : KeyguardManager.KeyguardDismissCallback() {
                                override fun onDismissSucceeded() { openMission() }
                            })
                    } else {
                        @Suppress("DEPRECATION")
                        val unlock = getSystemService(KeyguardManager::class.java)
                            .createConfirmDeviceCredentialIntent("Báo thức với Z", "Mở khóa để làm nhiệm vụ")
                        if (unlock != null) startActivity(unlock) else openMission()
                    }
                }
            })
        })
    }

    override fun onStart() {
        super.onStart()
        val filter = IntentFilter(Intent.ACTION_USER_UNLOCKED)
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(unlockReceiver, filter, RECEIVER_NOT_EXPORTED)
        else registerReceiver(unlockReceiver, filter)
    }

    override fun onStop() {
        unregisterReceiver(unlockReceiver)
        alarmBack.update(false)
        super.onStop()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean =
        alarmBack.consumes(event) || super.dispatchKeyEvent(event)

    override fun onResume() {
        super.onResume()
        openMission()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) openMission()
    }

    private fun openMission() {
        if (isFinishing || isDestroyed) return
        if (!scheduler.unlocked) {
            alarmBack.update(AlarmForegroundService.hasAlarm(scheduler))
            return
        }
        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP))
        finish()
    }
}
