package com.trungtn87.petserve.health

import android.Manifest
import android.app.Activity
import android.app.Application
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.provider.Settings
import androidx.health.connect.client.HealthConnectClient
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [33], application = Application::class)
class RecordingTest {
    private val app: Context get() = RuntimeEnvironment.getApplication()
    private val db by lazy { HealthDays.get(app) }
    private val day = LocalDate.of(2026, 12, 28)
    private val zone = ZoneOffset.UTC
    private val midnight = day.atStartOfDay(zone).toInstant().toEpochMilli()
    private val hour = 3600000L
    private var now = midnight + 18 * hour
    private val calls = mutableListOf<String>()
    private var samples = emptyList<StepHour>()
    private var failure: Exception? = null
    private var available = true
    private var start = 0L
    private val source = object : StepSource {
        override fun available(context: Context) = available
        override fun read(context: Context, from: Long, end: Long): List<StepHour> {
            calls.add("read")
            start = from
            failure?.let { throw it }
            return samples
        }
        override fun subscribe(context: Context) {
            calls.add("subscribe after " + db.history()[day.toString()])
        }
    }

    private fun sync(renew: Boolean = false, allowed: Boolean = true) =
        Recording.sync(app, source, renew, allowed, now, zone)

    private fun row(date: LocalDate, steps: Long) = mapOf("day" to date.toString(), "steps" to steps)
    private fun load(hc: String, steps: Long? = null, timeout: Long = 5000) = StepData.load(
        app, 30, day, timeout, { sync() },
    ) {
        if (hc == "error") error("sample 91234")
        if (hc == "timeout") kotlin.coroutines.suspendCoroutine<Unit> { }
        if (steps == null) mapOf("state" to hc)
        else mapOf("state" to hc, "days" to listOf(row(day, steps)))
    }

    @After fun close() = HealthDays.resetForTests()

    @Test @Config(sdk = [28])
    fun beforeRuntimePermission() {
        assertTrue(Recording.allowed(app))
        assertEquals("counting", Recording.sync(app, source).state)
    }

    @Test @Config(sdk = [33, 34])
    fun commandsFollowAndroidVersion() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val reader = StepsReader(activity)
        val reply = object : MethodChannel.Result {
            override fun success(result: Any?) { assertEquals(true, result) }
            override fun error(code: String, message: String?, details: Any?) = fail(message)
            override fun notImplemented() = fail()
        }
        val local = android.os.Build.VERSION.SDK_INT < 34
        reader.method(MethodCall("install", null), reply)
        assertEquals(if (local) "com.google.android.gms" else "com.google.android.apps.healthdata",
            shadowOf(activity).nextStartedActivity.data?.getQueryParameter("id"))
        reader.method(MethodCall("settings", null), reply)
        assertEquals(if (local) Settings.ACTION_APPLICATION_DETAILS_SETTINGS
            else HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS, shadowOf(activity).nextStartedActivity.action)
        reader.method(MethodCall("request", null), reply)
        val wanted = if (local) Manifest.permission.ACTIVITY_RECOGNITION else StepsReader.PERMISSION
        assertEquals(listOf(wanted), shadowOf(activity).lastRequestedPermission.requestedPermissions.toList())
        reader.permissionResult(StepsReader.REQUEST)
        if (local) assertEquals("blocked", sync(allowed = false).state)
    }

    @Test fun failedReadStillRenewsAndFallsBackWithoutLeakingDetails() {
        sync()
        failure = IllegalStateException("sample 91234")
        calls.clear()
        sync(renew = true)
        assertEquals(listOf("read", "subscribe after null"), calls)
        assertFalse(load("error").toString().contains("91234"))
        db.record(listOf(row(day, 8200)))
        assertEquals(listOf(row(day, 8200)), load("ok", 11)["days"])
    }

    @Test fun failedCommitDefersRenewalUntilHoursAndDayAreDurable() {
        samples = listOf(StepHour(midnight + hour, 1000))
        sync()
        calls.clear()
        // Hỏng sau khi đã ghi giờ nhưng trước khi cập nhật tổng ngày.
        db.writableDatabase.execSQL("""CREATE TRIGGER fail_day BEFORE INSERT ON days
            BEGIN SELECT RAISE(ABORT, 'stop'); END""")
        samples = listOf(StepHour(midnight + 7 * hour, 2000))
        val result = sync(renew = true)
        assertEquals(listOf("read"), calls)
        assertEquals("error", result.state)
        assertEquals(1000L, db.history()[day.toString()])
        assertEquals(1L, db.readableDatabase.compileStatement("SELECT COUNT(*) FROM hours").simpleQueryForLong())
        db.writableDatabase.execSQL("DROP TRIGGER fail_day")
        calls.clear()
        sync()
        assertEquals(listOf("read", "subscribe after 3000"), calls)
        samples = listOf(StepHour(midnight + 16 * hour, 2000))
        sync()
        assertEquals(5000L, db.history()[day.toString()])
    }

    @Test fun sameWalkAcrossFractionalZonesAndNewStepsInAdjacentHours() {
        // Nguồn giả thực sự chia lại theo mốc bắt đầu mà Z yêu cầu.
        val walk = midnight + 4 * hour + 45 * 60000L
        val events = mutableListOf(walk to 1000L)
        val grouped = object : StepSource by source {
            override fun read(context: Context, from: Long, end: Long) =
                events.filter { it.first in from until end }
                    .groupBy { from + (it.first - from) / hour * hour }
                    .map { (start, points) -> StepHour(start, points.sumOf { it.second }) }
        }
        fun read(id: String) {
            Recording.sync(app, grouped, allowed = true, now = now, zone = ZoneId.of(id))
        }
        read("Asia/Ho_Chi_Minh")
        read("Asia/Kolkata")
        assertEquals(mapOf(day.toString() to 1000L), db.history())
        events.add(walk + 5 * 60000L to 200L)
        events.add(walk + 30 * 60000L to 300L)
        read("Asia/Kathmandu")
        read("Asia/Ho_Chi_Minh")
        assertEquals(mapOf(day.toString() to 1500L), db.history())
    }

    @Test fun shiftedOverlappingBucketsNeverIncreaseAnExistingTotal() {
        val start = midnight + 4 * hour
        db.recordHours(listOf(StepHour(start, 1000)), now, zone)
        db.recordHours(listOf(StepHour(start - hour / 2, 400), StepHour(start + hour / 2, 600)),
            now, ZoneId.of("Asia/Kolkata"))
        assertEquals(mapOf(day.toString() to 1000L), db.history())
    }

    @Test fun opensBootUpdateAndPermissionReturn() {
        repeat(20) { sync() }
        assertEquals(1, calls.count { it.startsWith("subscribe") })
        assertEquals(midnight - 9 * 24 * hour, start)
        repeat(3) { i ->
            calls.clear()
            samples = listOf(StepHour(midnight, 3000L + i))
            if (i == 2) {
                assertEquals("activity", sync(allowed = false).state)
                sync()
            } else sync(renew = true)
            assertEquals(listOf("read", "subscribe after ${3000 + i}"), calls)
        }
        assertFalse(SleepWatcher.enabled(app))
    }

    @Test fun renewalAndPartialHoursNeverEraseOrDoubleCount() {
        samples = listOf(StepHour(midnight + 7 * hour, 3000))
        sync()
        sync(renew = true)
        samples = listOf(StepHour(midnight + 16 * hour, 2000))
        sync()
        assertEquals(5000L, db.history()[day.toString()])
        sync(renew = true)
        samples = listOf(StepHour(midnight + 16 * hour, 500))
        sync()
        assertEquals(5000L, db.history()[day.toString()])
        now += 16 * 24 * hour
        samples = emptyList()
        sync()
        assertEquals(5000L, db.history()[day.toString()])
        assertEquals(0L, db.readableDatabase.compileStatement("SELECT count(*) FROM hours").simpleQueryForLong())
    }

    @Test fun emptyInvalidLostSubscriptionAndStaleData() {
        // Nạp SQLite của Robolectric trước khi tính 5 giây. Kho của Z vẫn mở lần đầu trong load.
        SQLiteDatabase.create(null).close()
        assertEquals("counting", load("install")["state"])
        samples = listOf(StepHour(midnight, -1), StepHour(midnight + hour, 30001))
        sync()
        assertTrue(db.history().isEmpty())
        calls.clear()
        failure = IllegalStateException("sample 91234")
        assertEquals("error", load("error")["state"])
        assertEquals(listOf("read"), calls)
        failure = NoStepSubscription()
        sync()
        assertTrue(calls.last().startsWith("subscribe"))
        failure = null
        samples = listOf(StepHour(now - hour, 100))
        sync()
        calls.clear()
        now += 24 * hour
        sync()
        sync()
        assertEquals(listOf("read", "subscribe after 100", "read"), calls)
        available = false
        assertEquals("playServices", sync().state)
    }

    @Test fun simultaneousOverlayAndAppUseMaxAndFallBackToSavedDays() {
        samples = listOf(StepHour(midnight, 3000))
        val reads = listOf("install", "denied").map { state ->
            CompletableFuture.supplyAsync { load(state) }
        }
        reads.forEach {
            val result = it.get(6, TimeUnit.SECONDS)
            assertEquals("ok", result["state"])
            assertEquals(listOf(row(day, 3000)), result["days"])
            assertEquals(true, result["firstDay"])
        }
        assertEquals(1, calls.count { it.startsWith("subscribe") })
        assertEquals(listOf(row(day, 3000)), load("ok", 2000)["days"])
        assertEquals(listOf(row(day, 4000)), load("ok", 4000)["days"])
        failure = IllegalStateException()
        for (state in listOf("error", "timeout", "install")) {
            assertEquals(listOf(row(day, 4000)), load(state, timeout = 100)["days"])
        }
    }

    @Test @Config(sdk = [34])
    fun android14DoesNotTouchRecordingAndKeepsDriveAndOlderDays() {
        assertEquals(mapOf("state" to "denied"), load("denied"))
        assertEquals(mapOf("state" to "ok", "days" to listOf(row(day, 10))), load("ok", 10))
        db.record((1L..365L).map { row(day.minusDays(it), 8000) })
        val expected = (29L downTo 1L).map { row(day.minusDays(it), 8000) } + row(day, 10)
        assertEquals(expected, load("ok", 5)["days"])
        assertEquals("denied", load("denied")["state"])
        assertEquals(366, db.history().size)
        assertTrue(calls.isEmpty())
    }

    @Test fun upgradeAndTenDayWindow() {
        app.openOrCreateDatabase("health_days.db", 0, null).use {
            it.execSQL("CREATE TABLE days (day TEXT PRIMARY KEY, steps INTEGER NOT NULL, read_at INTEGER NOT NULL)")
            it.execSQL("INSERT INTO days VALUES (?,?,?)", arrayOf<Any>(day.minusDays(9).toString(), 8000, 100))
            it.version = 1
        }
        db.record((1L..365L).map { row(day.minusDays(it), 1000) })
        samples = listOf(StepHour(midnight - 9 * 24 * hour, 100), StepHour(midnight, 200))
        assertEquals(30, (load("install")["days"] as List<*>).size)
        assertEquals(2, db.readableDatabase.version)
        assertEquals(8000L, db.history()[day.minusDays(9).toString()])
        assertEquals(366, db.history().size)
    }

    @Test fun midnightZoneChangesAndBothClockChanges() {
        val berlin = ZoneId.of("Europe/Berlin")
        for ((date, length) in listOf(LocalDate.of(2026, 3, 29) to 23, LocalDate.of(2026, 10, 25) to 25)) {
            val first = date.atStartOfDay(berlin).toInstant().toEpochMilli()
            val end = date.plusDays(1).atStartOfDay(berlin).toInstant().toEpochMilli()
            val hours = (first - hour until end step hour).map { StepHour(it, 100) }
            db.recordHours(hours, end, berlin)
            db.recordHours(hours, end, ZoneId.of("Pacific/Honolulu"))
            assertEquals(length * 100L, db.history()[date.toString()])
            assertEquals(100L, db.history()[date.minusDays(1).toString()])
        }
    }
}
