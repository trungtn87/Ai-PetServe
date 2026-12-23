package com.trungtn87.petserve.health

import android.Manifest
import android.app.Activity
import android.app.Application
import android.app.Notification
import android.content.Intent
import android.location.Location
import android.location.LocationManager
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.android.controller.ServiceController
import org.robolectric.annotation.Config
import java.time.Duration

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class RideServiceTest {
    private val app get() = RuntimeEnvironment.getApplication()
    private val db get() = RideDatabase.getInstance(app)
    private var controller: ServiceController<RideService>? = null

    @Before fun setUp() {
        shadowOf(app).grantPermissions(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
        shadowOf(app.getSystemService(LocationManager::class.java)).setProviderEnabled(LocationManager.GPS_PROVIDER, true)
    }

    @After fun tearDown() {
        if (RideService.active != null) controller?.destroy()
        RideDatabase.resetForTests()
    }

    private fun launch(): RideService {
        val c = Robolectric.buildService(RideService::class.java).create()
        controller = c
        c.get().onStartCommand(null, 0, 1)
        return c.get()
    }

    /** Đi thẳng [count] bước, mỗi bước 15 m trong 3 giây. */
    private fun RideService.ride(count: Int, from: Int = 0) {
        for (i in from until from + count) {
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofSeconds(3))
            onLocationChanged(Location(LocationManager.GPS_PROVIDER).apply {
                latitude = 0.0
                longitude = i * 15.0 / 111_194.93
                accuracy = 5f
                speed = 5f
                elapsedRealtimeNanos = SystemClock.elapsedRealtimeNanos()
            })
        }
    }

    private class Reply : MethodChannel.Result {
        var value: Any? = null
        var failed = false
        override fun success(result: Any?) { value = result }
        override fun error(code: String, message: String?, details: Any?) { failed = true }
        override fun notImplemented() = fail()
    }

    private fun HealthBridge.call(method: String, argument: Any? = null) =
        Reply().also { rides(MethodCall(method, argument), it) }

    @Test fun recordsAndSavesARide() {
        val service = launch()
        assertEquals(RideService.ID, shadowOf(service).lastForegroundNotificationId)
        assertTrue(service.waiting())
        service.ride(41)
        assertFalse(service.waiting())
        val note = service.notification()
        assertTrue(note.extras.getString(Notification.EXTRA_TITLE)!!.startsWith("0,60 km"))
        assertEquals("Kết thúc", note.actions.single().title)
        assertEquals(RideService.OPEN, shadowOf(note.contentIntent).savedIntent.action)
        service.onStartCommand(Intent(RideService.FINISH), 0, 2)
        assertTrue(shadowOf(service).isStoppedBySelf)
        assertNull(RideService.active)
        val ride = db.rides("done").single()
        assertEquals(600.0, ride.distance, 0.5)
        assertEquals(123_000.0, ride.duration.toDouble(), 1000.0)
        assertEquals(1, ride.segments)
        assertEquals(41, (db.points(ride.id)["segment"] as IntArray).size)
    }

    @Test fun startingTwiceKeepsOneRide() {
        val service = launch()
        service.ride(3)
        service.onStartCommand(null, 0, 2)
        service.ride(3, 3)
        assertEquals(1, db.rides("active").size)
        assertEquals(75.0, service.distance, 0.1)
    }

    @Test fun shortRideWaitsForTheOwner() {
        val service = launch()
        service.ride(5)
        assertEquals("short", service.finish())
        assertTrue(db.rides("done").isEmpty())
        val bridge = HealthBridge(Robolectric.buildActivity(Activity::class.java).get())
        @Suppress("UNCHECKED_CAST")
        val short = (bridge.call("status").value as Map<String, Any?>)["short"] as Map<String, Any?>
        bridge.call("keep", (short["id"] as Long).toInt())
        assertEquals(1, db.rides("done").size)
    }

    @Test fun stoppedServiceKeepsDataAndResumesWithAGap() {
        launch().ride(41)
        controller!!.destroy()
        assertNull(RideService.active)
        val left = db.rides("active").single()
        assertEquals(600.0, left.distance, 0.5)
        val bridge = HealthBridge(Robolectric.buildActivity(Activity::class.java).get())
        assertEquals("interrupted", (bridge.call("status").value as Map<*, *>)["state"])
        // Hai giờ sau mới ghi tiếp: không tính thời gian bị ngắt.
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofHours(2))
        val service = launch()
        service.ride(11, 100)
        assertEquals("done", service.finish())
        val ride = db.rides("done").single()
        assertEquals(left.id, ride.id)
        assertEquals(750.0, ride.distance, 0.5)
        assertEquals(2, ride.segments)
        assertTrue(ride.duration < 200_000)
        assertEquals(52, (db.points(ride.id)["segment"] as IntArray).size)
    }

    @Test fun interruptedRideCanBeFinishedAndDeletedWithItsPoints() {
        launch().ride(41)
        controller!!.destroy()
        val bridge = HealthBridge(Robolectric.buildActivity(Activity::class.java).get())
        assertEquals("done", bridge.call("finish").value)
        val id = db.rides("done").single().id
        bridge.call("delete", id.toInt())
        assertTrue(db.rides("done").isEmpty())
        assertEquals(0, (db.points(id)["segment"] as IntArray).size)
    }

    @Test fun rideBeingRecordedCannotBeDeleted() {
        val service = launch()
        val bridge = HealthBridge(Robolectric.buildActivity(Activity::class.java).get())
        assertTrue(bridge.call("delete", service.rideId.toInt()).failed)
        assertEquals(1, db.rides("active").size)
    }

    @Test fun recordingStopsByItselfAfterTwelveHours() {
        launch()
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofHours(12).plusSeconds(10))
        assertNull(RideService.active)
        assertTrue(db.rides("active").isEmpty())
    }

    @Test fun startAsksForPermissionAndReportsTheAnswer() {
        shadowOf(app).denyPermissions(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
        val activity = Robolectric.buildActivity(Activity::class.java).get()
        val bridge = HealthBridge(activity)
        val denied = bridge.call("start")
        assertNull(denied.value)
        assertEquals("busy", bridge.call("start").value)
        assertTrue(Manifest.permission.ACCESS_FINE_LOCATION in shadowOf(activity).lastRequestedPermission.requestedPermissions)
        bridge.permissionResult(HealthBridge.RIDE_REQUEST)
        assertEquals("denied", denied.value)
        val coarse = bridge.call("start")
        shadowOf(app).grantPermissions(Manifest.permission.ACCESS_COARSE_LOCATION)
        bridge.permissionResult(HealthBridge.RIDE_REQUEST)
        assertEquals("coarse", coarse.value)
        val fine = bridge.call("start")
        shadowOf(app).grantPermissions(Manifest.permission.ACCESS_FINE_LOCATION)
        shadowOf(app.getSystemService(LocationManager::class.java)).setProviderEnabled(LocationManager.GPS_PROVIDER, false)
        bridge.permissionResult(HealthBridge.RIDE_REQUEST)
        assertEquals("gps", fine.value)
        shadowOf(app.getSystemService(LocationManager::class.java)).setProviderEnabled(LocationManager.GPS_PROVIDER, true)
        assertEquals("recording", bridge.call("start").value)
        assertEquals(RideService::class.java.name, shadowOf(activity).nextStartedService.component!!.className)
    }

    @Test fun manifestKeepsBackgroundLocationOut() {
        val info = app.packageManager.getPackageInfo(app.packageName, android.content.pm.PackageManager.GET_PERMISSIONS)
        val asked = info.requestedPermissions!!.toSet()
        assertTrue("android.permission.health.READ_STEPS" in asked)
        assertFalse(Manifest.permission.ACCESS_BACKGROUND_LOCATION in asked)
        assertEquals(setOf("android.permission.health.READ_STEPS"), asked.filter { it.startsWith("android.permission.health") }.toSet())
    }
}
