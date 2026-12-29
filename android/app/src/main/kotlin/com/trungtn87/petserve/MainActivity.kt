package com.trungtn87.petserve

import android.app.ActivityManager
import android.content.ComponentName
import com.ryanheise.audioservice.AudioServiceActivity
import com.trungtn87.petserve_android.PetserveAndroidPlugin
import com.trungtn87.petserve.alarm.AlarmBackGuard
import com.trungtn87.petserve.alarm.AlarmForegroundService
import com.trungtn87.petserve.alarm.Countdown
import com.trungtn87.petserve.alarm.AlarmMethodHandler
import com.trungtn87.petserve.alarm.PersonalReminderReceiver
import com.trungtn87.petserve.health.HealthBridge
import com.trungtn87.petserve.health.Recording
import com.trungtn87.petserve.health.RideService
import com.trungtn87.petserve.tasks.TaskReminders
import android.view.KeyEvent
import android.view.WindowManager
import android.os.Build
import java.lang.ref.WeakReference
import io.flutter.embedding.engine.FlutterEngine
import com.trungtn87.petserve.station.StationBridge

class MainActivity : AudioServiceActivity() {
    private val musicFolder by lazy { MusicFolder(this) }
    private val transfers by lazy { TransferFiles(this) }
    private val privateShares by lazy { MemoryShares(this, transfers) }
    private val wake by lazy { com.trungtn87.petserve.voice.WakeBridge(this) }
    private val health by lazy { HealthBridge(this) }
    private var transferChannel: io.flutter.plugin.common.MethodChannel? = null
    private var flutterHandlesBack = false
    private val alarmBack = AlarmBackGuard(this)
    private var tasksRoute: String? = null
    private var tasksRouteChannel: io.flutter.plugin.common.MethodChannel? = null

    fun takeTasksRoute(): String? {
        val route = tasksRoute ?: return null
        tasksRoute = null
        // A notification tap must leave the alarm mission on top.
        return route.takeIf { AlarmForegroundService.snapshot(this) == null }
    }

    private fun receiveTasksRoute(intent: android.content.Intent?) {
        if (intent?.action == TransferService.OPEN) { tasksRoute = "transfers"; return }
        if (intent?.action == "com.trungtn87.petserve.Z_DEF") { tasksRoute = "z_def"; return }
        if (intent?.action == Countdown.OPEN) { tasksRoute = "countdown"; return }
        if (intent?.action == RideService.OPEN) { tasksRoute = "health"; return }
        if (intent?.action == DeskNotices.OPEN) { tasksRoute = "notices"; return }
        if (intent?.action != TaskReminders.OPEN_TASKS) return
        tasksRoute = if (intent.getBooleanExtra("missed", false)) "missed" else "tasks"
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        receiveTasksRoute(intent)
        if (tasksRoute != null) tasksRouteChannel?.invokeMethod("open", null)
        privateShares.receive(intent)
    }
    @Deprecated("Uses platform document picker")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        super.onActivityResult(requestCode,resultCode,data)
        musicFolder.result(requestCode, resultCode, data)
        transfers.result(requestCode,resultCode,data)
        health.activityResult(requestCode)
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        health.permissionResult(requestCode)
        wake.permissionResult(requestCode)
    }
    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        MoneyReminderJob.schedule(this)
        Countdown(this).restore()
        if (savedInstanceState == null) receiveTasksRoute(intent)
        if (savedInstanceState == null) privateShares.receive(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        privateShares.bind(flutterEngine.dartExecutor.binaryMessenger)
        tasksRouteChannel = io.flutter.plugin.common.MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petserve/tasks-route")
        io.flutter.plugin.common.MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petserve/music-folder")
            .setMethodCallHandler(musicFolder::method)
        io.flutter.plugin.common.MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petserve/public-music")
            .setMethodCallHandler(PublicMusic(this)::method)
        val musicCard = MusicCard(this)
        runCatching { musicCard.ensureChannel() }
        io.flutter.plugin.common.MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petserve/music-card")
            .setMethodCallHandler(musicCard::method)
        StationBridge.register(flutterEngine.dartExecutor.binaryMessenger, this)
        wake.attach(flutterEngine.dartExecutor.binaryMessenger)
        health.register(flutterEngine.dartExecutor.binaryMessenger)
        io.flutter.plugin.common.MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petserve/transfers")
            .also { transferChannel = it; TransferService.ui = java.lang.ref.WeakReference(it) }
            .setMethodCallHandler { call, result -> transfers.method(call,result) }
    }

    override fun onResume() {
        super.onResume()
        wake.resume()
        // Khi được đưa lên trên MoneyFlow, Trang chủ cũng cần nhận cử chỉ Quay lại.
        setFrameworkHandlesBack(flutterHandlesBack)
        PetserveAndroidPlugin.setAppResumed(true)
        Recording.refresh(applicationContext)
        AlarmMethodHandler.activity = WeakReference(this)
        AlarmForegroundService.activityVisible = true
        updateAlarmWindow()
        // Reconcile committed writes if Android interrupted registration or permissions changed.
        sendBroadcast(android.content.Intent(this, PersonalReminderReceiver::class.java))
    }

    override fun onPause() {
        PetserveAndroidPlugin.setAppResumed(false)
        AlarmForegroundService.activityVisible = false
        wake.pause()
        super.onPause()
    }

    fun updateAlarmWindow() {
        if (isDestroyed) return
        val active = AlarmForegroundService.snapshot(this) != null
        if (active) privateShares.interrupt()
        alarmBack.update(active)
        if (Build.VERSION.SDK_INT >= 27) { setShowWhenLocked(active); setTurnScreenOn(active) }
        if (active) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) updateAlarmWindow()
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        val volumeKey = keyCode == KeyEvent.KEYCODE_VOLUME_DOWN || keyCode == KeyEvent.KEYCODE_VOLUME_UP ||
            keyCode == KeyEvent.KEYCODE_VOLUME_MUTE
        if (volumeKey && AlarmForegroundService.snapshot(this) != null) {
            AlarmForegroundService.instance?.enforceVolume(); return true
        }
        return super.onKeyDown(keyCode, event)
    }

    private fun aboveMoneyFlow(): Boolean {
        // Khi nhận chia sẻ, MainActivity cũng có thể nằm trong task của app khác.
        if (isTaskRoot) return false
        val money = ComponentName(this, MoneyActivity::class.java)
        val currentTask = taskId
        return getSystemService(ActivityManager::class.java).appTasks.any { task ->
            val info = try {
                task.taskInfo ?: return@any false
            } catch (_: IllegalArgumentException) {
                return@any false // Task vừa bị xóa.
            }
            @Suppress("DEPRECATION")
            val id = if (Build.VERSION.SDK_INT >= 29) info.taskId else info.id
            id == currentTask && info.baseActivity == money
        }
    }

    override fun setFrameworkHandlesBack(frameworkHandlesBack: Boolean) {
        flutterHandlesBack = frameworkHandlesBack
        super.setFrameworkHandlesBack(frameworkHandlesBack || aboveMoneyFlow())
    }

    // Flutter chỉ trả Quay lại cho Android sau khi đã xử lý các màn con và Cài đặt.
    override fun popSystemNavigator(): Boolean {
        if (AlarmForegroundService.snapshot(this) != null) return true
        if (aboveMoneyFlow()) return moveTaskToBack(true)
        return super.popSystemNavigator()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean =
        alarmBack.consumes(event) || super.dispatchKeyEvent(event)

    override fun onDestroy() {
        wake.dispose()
        privateShares.dispose()
        alarmBack.update(false)
        super.onDestroy()
    }
}
