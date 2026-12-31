package com.trungtn87.petserve.health

import android.Manifest
import android.app.Activity
import android.app.Application
import android.content.ContentValues
import android.content.Context
import android.content.Intent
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
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class SleepTest {
    private class FakeSource : SleepSource {
        var available = true
        var accepts = true
        var throws = false
        var subscribed = 0
        var removed = 0
        override fun supported(context: Context) = available
        override fun subscribe(context: Context, done: (Boolean) -> Unit) {
            if (throws) throw IllegalStateException("Play services")
            subscribed++
            done(accepts)
        }
        override fun unsubscribe(context: Context) { removed++ }
    }

    private class Reply : MethodChannel.Result {
        var value: Any? = null
        var count = 0
        override fun success(result: Any?) { value = result; count++ }
        override fun error(code: String, message: String?, details: Any?) = fail(message)
        override fun notImplemented() = fail()
    }

    private val hour = 3_600_000L
    private val app get() = RuntimeEnvironment.getApplication()
    private val db get() = SleepDatabase.getInstance(app)
    private val source = FakeSource()
    private val now = System.currentTimeMillis() + 48 * hour

    @Before fun setUp() { SleepWatcher.source = source }

    @After fun tearDown() {
        SleepWatcher.source = GoogleSleep
        SleepDatabase.resetForTests()
    }

    private fun allow() = shadowOf(app).grantPermissions(Manifest.permission.ACTIVITY_RECOGNITION)

    private fun turnOn() {
        allow()
        SleepWatcher.enable(app) { assertTrue(it) }
    }

    private fun bridge() = SleepBridge(Robolectric.buildActivity(Activity::class.java).get())
    private fun SleepBridge.call(method: String, argument: Any? = null) =
        Reply().also { method(MethodCall(method, argument), it) }
    private fun SleepBridge.state() = (call("read").value as Map<*, *>)["state"]

    /** Giấc kết thúc [ago] giờ trước, dài [length] giờ. */
    private fun guess(ago: Long, length: Long, partial: Boolean = false) =
        SleepGuess(now - (ago + length) * hour, now - ago * hour, partial)

    private fun spans() = db.sleeps().map { ((now - it["startedAt"] as Long) / hour) to ((now - it["endedAt"] as Long) / hour) }

    @Test fun repeatedAndOverlappingGuessesMakeOneSleep() {
        turnOn()
        SleepWatcher.record(app, listOf(guess(2, 7), guess(2, 7)), now)
        SleepWatcher.record(app, listOf(guess(1, 3, partial = true)), now)
        assertEquals(listOf(9L to 1L), spans())
        assertEquals(true, db.sleeps().single()["partial"])
        // Ngủ trưa tách riêng.
        SleepWatcher.record(app, listOf(guess(20, 1)), now)
        assertEquals(listOf(9L to 1L, 21L to 20L), spans())
    }

    @Test fun badGuessesAreDropped() {
        turnOn()
        val bad = listOf(SleepGuess(now, now - hour), SleepGuess(now - hour, now - hour), guess(1, 25), guess(1, 15), guess(-1, 5),
            guess(8 * 24, 6))
        SleepWatcher.record(app, bad, now)
        assertTrue(db.sleeps().isEmpty())
    }

    /** Giấc do bản cũ ghi, khi máy đoán chưa có giới hạn. */
    private fun oldRow(ago: Long, length: Long) = db.writableDatabase.insertOrThrow("sleeps", null, ContentValues().apply {
        val g = guess(ago, length)
        put("start_at", g.start); put("end_at", g.end); put("zone_offset", 0)
        put("guess_start", g.start); put("guess_end", g.end)
    })

    @Test fun overlappingGuessesNeverGrowPastTheLimit() {
        turnOn()
        // Gộp hết sẽ thành 20 giờ.
        val chain = listOf(guess(20, 8), guess(14, 8), guess(8, 8))
        for (order in listOf(chain, chain.reversed(), listOf(chain[1], chain[0], chain[2]))) {
            db.clear()
            for (guess in order + order) SleepWatcher.record(app, listOf(guess), now)
            val rows = db.sleeps().map { it["startedAt"] as Long to it["endedAt"] as Long }.sortedBy { it.first }
            assertTrue(rows.isNotEmpty())
            assertTrue(rows.all { (start, end) -> end - start <= SleepDatabase.MAX_GUESS })
            assertTrue(rows.zipWithNext().all { (a, b) -> a.second <= b.first })
        }
        db.clear()
        SleepWatcher.record(app, listOf(guess(1, 13)), now)
        assertEquals(listOf(14L to 1L), spans())
        // Quá mức thì giữ giấc cũ.
        SleepWatcher.record(app, listOf(guess(13, 8)), now)
        assertEquals(listOf(14L to 1L), spans())
    }

    @Test fun newGuessReplacesTooLongOldGuess() {
        turnOn()
        oldRow(1, 23)
        SleepWatcher.record(app, listOf(guess(2, 7)), now)
        assertEquals(listOf(9L to 2L), spans())
        // Owner đã xóa giấc quá dài thì giấc hợp lệ vẫn vào được.
        db.clear()
        db.delete(oldRow(1, 23))
        SleepWatcher.record(app, listOf(guess(2, 7)), now)
        assertEquals(listOf(9L to 2L), spans())
        // Owner đã sửa thì chỉ giữ chỗ của giấc đã sửa, không chặn đêm sau.
        db.clear()
        assertTrue(db.save(oldRow(1, 23), now - 24 * hour, now - 8 * hour, 0))
        SleepWatcher.record(app, listOf(guess(9, 3), guess(2, 5)), now)
        assertEquals(listOf(7L to 2L, 24L to 8L), spans())
        assertEquals(listOf(false, true), db.sleeps().map { it["manual"] })
    }

    @Test fun ownerEditsAndDeletesWinOverNewGuesses() {
        turnOn()
        SleepWatcher.record(app, listOf(guess(2, 7), guess(26, 7)), now)
        val (last, before) = db.sleeps().map { it["id"] as Long }
        // Sửa thành khoảng không còn chạm giấc máy đoán.
        assertTrue(db.save(last, now - 14 * hour, now - 10 * hour, 0))
        db.delete(before)
        SleepWatcher.record(app, listOf(guess(2, 7), guess(1, 8), guess(26, 7)), now)
        assertEquals(listOf(14L to 10L), spans())
        assertEquals(true, db.sleeps().single()["manual"])
        // Tự thêm vào đêm đã xóa thì được, trùng giấc đang có thì không.
        assertTrue(db.save(null, now - 32 * hour, now - 27 * hour, 0))
        assertFalse(db.save(null, now - 11 * hour, now - 5 * hour, 0))
        assertFalse(db.save(before, now - 80 * hour, now - 75 * hour, 0))
    }

    @Test fun deletedSleepIsForgottenAfterAWeek() {
        turnOn()
        SleepWatcher.record(app, listOf(guess(2, 7)), now)
        db.delete(db.sleeps().single()["id"] as Long)
        SleepWatcher.record(app, emptyList(), now)
        val rows = { db.readableDatabase.rawQuery("SELECT COUNT(*) FROM sleeps", null).use { it.moveToFirst(); it.getInt(0) } }
        assertEquals(1, rows())
        val later = now + 8 * SleepDatabase.DAY
        SleepWatcher.record(app, listOf(SleepGuess(later - 9 * hour, later - 2 * hour)), later)
        assertEquals(1, rows())
        assertEquals(1, db.sleeps().size)
        // Giấc tự thêm xóa là mất hẳn.
        db.clear()
        db.save(null, now - 9 * hour, now - 2 * hour, 0)
        db.delete(db.sleeps().single()["id"] as Long)
        assertEquals(0, rows())
    }

    @Test fun turningOnAsksThenSubscribes() {
        val bridge = bridge()
        assertEquals("off", bridge.state())
        val refused = bridge.call("enable")
        assertEquals(0, refused.count)
        assertEquals("busy", bridge.call("enable").value)
        bridge.permissionResult(SleepBridge.REQUEST)
        assertEquals("denied", refused.value)
        assertEquals("off", bridge.state())
        val accepted = bridge.call("enable")
        allow()
        bridge.permissionResult(SleepBridge.REQUEST)
        assertEquals("on", accepted.value)
        assertEquals("on", bridge.state())
        assertEquals(1, source.subscribed)
        assertEquals(true, bridge.call("renew").value)
    }

    @Test fun switchNeverPretendsToWork() {
        allow()
        val bridge = bridge()
        source.accepts = false
        assertEquals("error", bridge.call("enable").value)
        assertEquals("off", bridge.state())
        source.throws = true
        assertEquals("error", bridge.call("enable").value)
        source.throws = false
        source.accepts = true
        assertEquals("on", bridge.call("enable").value)
        shadowOf(app).denyPermissions(Manifest.permission.ACTIVITY_RECOGNITION)
        assertEquals("denied", bridge.state())
        assertEquals(false, bridge.call("renew").value)
        source.available = false
        assertEquals("unsupported", bridge.state())
        assertEquals("unsupported", bridge.call("enable").value)
    }

    @Test @Config(sdk = [28]) fun oldAndroidIsUnsupported() = assertEquals("unsupported", bridge().state())

    @Test fun healthChatReadsBothEnginesAndStopsReturningRowsWhenPermissionChanges() {
        val engines = List(2) { HealthChatRegistrationTest.Engine() }
        engines.forEach { it.plugin.onAttachedToEngine(it.binding) }
        fun checkBoth(state: String, count: Int) {
            for (engine in engines) {
                val data = engine.read("sleep") as Map<*, *>
                assertEquals(state, data["state"])
                assertEquals(count, (data["sleeps"] as List<*>).size)
            }
        }
        try {
            checkBoth("off", 0)
            turnOn()
            SleepWatcher.record(app, listOf(guess(2, 7)), now)
            checkBoth("on", 1)
            shadowOf(app).denyPermissions(Manifest.permission.ACTIVITY_RECOGNITION)
            checkBoth("denied", 0)
            source.available = false
            checkBoth("unsupported", 0)
            assertEquals(1, db.sleeps().size)
        } finally {
            engines.forEach { it.plugin.onDetachedFromEngine(it.binding) }
        }
    }

    @Test fun turningOffStopsRecordingAndKeepsNights() {
        turnOn()
        SleepWatcher.record(app, listOf(guess(2, 7)), now)
        bridge().call("disable")
        assertEquals(1, source.removed)
        SleepWatcher.record(app, listOf(guess(12, 3)), now)
        assertEquals(1, db.sleeps().size)
        // Giấc kết thúc trước khi bật lại hoặc trước khi xóa hết thì không ghi.
        turnOn()
        val today = System.currentTimeMillis()
        SleepWatcher.record(app, listOf(SleepGuess(today - 9 * hour, today - 2 * hour)), now)
        assertEquals(1, db.sleeps().size)
        bridge().call("clear")
        assertTrue(db.sleeps().isEmpty())
        SleepWatcher.record(app, listOf(SleepGuess(today - 9 * hour, today - 2 * hour)), now)
        assertTrue(db.sleeps().isEmpty())
    }

    @Test fun restartAndUpdateSubscribeAgainOnlyWhenOn() {
        for (action in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED)) {
            SleepReceiver().onReceive(app, Intent(action))
        }
        assertEquals(0, source.subscribed)
        turnOn()
        for (action in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED)) {
            SleepReceiver().onReceive(app, Intent(action))
        }
        assertEquals(3, source.subscribed)
        // Intent không có kết quả của Google thì bỏ qua.
        SleepReceiver().onReceive(app, Intent(SleepReceiver.SLEEP))
        SleepReceiver.worker.submit {}.get()
        assertTrue(db.sleeps().isEmpty())
    }
}
