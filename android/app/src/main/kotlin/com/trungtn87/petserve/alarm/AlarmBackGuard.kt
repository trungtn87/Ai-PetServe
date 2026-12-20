package com.trungtn87.petserve.alarm

import android.app.Activity
import android.os.Build
import android.view.KeyEvent
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher

/** Leave Flutter's normal navigation callback in place underneath the ringing alarm. */
internal class AlarmBackGuard(private val activity: Activity) {
    private var blocking = false
    private var unregister: (() -> Unit)? = null

    fun update(active: Boolean) {
        if (blocking == active) return
        blocking = active
        if (!active) {
            unregister?.invoke()
            unregister = null
        } else if (Build.VERSION.SDK_INT >= 33) {
            val dispatcher = activity.onBackInvokedDispatcher
            val callback = OnBackInvokedCallback { /* Only the mission can dismiss the alarm. */ }
            dispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_OVERLAY, callback)
            unregister = { dispatcher.unregisterOnBackInvokedCallback(callback) }
        }
    }

    fun consumes(event: KeyEvent) = blocking && event.keyCode == KeyEvent.KEYCODE_BACK
}
