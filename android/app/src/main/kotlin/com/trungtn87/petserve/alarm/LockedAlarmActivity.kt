package com.trungtn87.petserve.alarm

import android.app.Activity
import android.app.KeyguardManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import com.trungtn87.petserve.MainActivity

/** Native prompt while credential-encrypted Flutter and vocabulary data are unavailable. */
class LockedAlarmActivity : Activity() {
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

    override fun onResume() {
        super.onResume()
        if (AlarmScheduler(this).unlocked) openMission()
    }

    private fun openMission() {
        if (isFinishing || !AlarmScheduler(this).unlocked) return
        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP))
        finish()
    }
}
