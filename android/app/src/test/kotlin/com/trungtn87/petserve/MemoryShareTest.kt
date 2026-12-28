package com.trungtn87.petserve

import android.app.Activity
import android.app.Application
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.media.ExifInterface
import android.net.Uri
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.shadows.ShadowAlertDialog
import java.io.File

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class MemoryShareTest {
    private val app get() = RuntimeEnvironment.getApplication()

    private fun MemoryShares.take(): Map<*, *>? {
        var answer: Map<*, *>? = null
        method(MethodCall("take", null), object : MethodChannel.Result {
            override fun success(result: Any?) { answer = result as Map<*, *>? }
            override fun error(code: String, message: String?, details: Any?) = fail(code)
            override fun notImplemented() = fail()
        })
        return answer
    }

    @Test fun claimOnceCancelAndPreserveDesk() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        val shares = MemoryShares(activity, TransferFiles(activity))
        fun send(text: String) = Intent(Intent.ACTION_SEND).setType("text/plain")
            .putExtra(Intent.EXTRA_TEXT, text)
        val first = send("ghi chú riêng MẪU")
        shares.receive(first)
        shares.receive(first)
        assertFalse(first.hasExtra(Intent.EXTRA_TEXT))
        val claimed = shares.take()!!
        assertEquals("ghi chú riêng MẪU", claimed["text"])
        assertEquals(false, claimed["desk"])
        assertNull(shares.take())
        shares.interrupt()
        assertNull(shares.take())
        for (text in listOf(" ", "x".repeat(50001))) {
            shares.receive(send(text))
            assertNull(shares.take())
        }
        for ((link, desk) in mapOf(
            "https://example.org/" to false,
            "https://www.youtube.com/watch?v=fixture" to true,
            "https://example.org/ https://youtu.be/fixture" to false,
            "https://youtu.be/fixture" to true
        )) {
            shares.receive(send(link))
            assertEquals(desk, shares.take()!!["desk"])
            shares.interrupt()
        }
        shares.receive(Intent(Intent.ACTION_SEND).setType("image/png")
            .putExtra(Intent.EXTRA_STREAM, Uri.parse("content://demo/img")))
        val image = shares.take()!!
        assertNull(image["text"])
        assertTrue(image["desk"] as Boolean)
        shares.interrupt()
        shares.receive(Intent(Intent.ACTION_SEND_MULTIPLE).setType("image/png"))
        assertTrue(ShadowAlertDialog.getLatestAlertDialog().isShowing)
        assertNull(shares.take())
        assertTrue(File(app.filesDir, "transfer-outbox").list().isNullOrEmpty())
        shares.dispose()
    }

    @Test fun refuseOversizedEmptyCorruptAndUnreadableContent() {
        assertThrows(IllegalArgumentException::class.java) { NoteImage.bounded(byteArrayOf().inputStream()) }
        assertThrows(IllegalArgumentException::class.java) {
            NoteImage.bounded(ByteArray(NoteImage.LIMIT + 1).inputStream())
        }
        assertThrows(Exception::class.java) { NoteImage.read(app, Uri.parse("content://example.invalid/revoked")) }
        assertThrows(IllegalArgumentException::class.java) { NoteImage.read(app, Uri.parse("file:///not-a-share")) }
        assertEquals(531275, app.assets.open("personal_memory/tessdata/vie.traineddata").use { it.readBytes().size })
    }

    @Test @GraphicsMode(GraphicsMode.Mode.NATIVE)
    fun uprightCropContainsNoOutsideMarker() {
        assertThrows(IllegalArgumentException::class.java) { NoteImage.decode(byteArrayOf(3, 2, 1)) }
        val pixels = Bitmap.createBitmap(80, 40, Bitmap.Config.ARGB_8888)
        pixels.eraseColor(Color.WHITE)
        for (i in 0 until 20) for (j in 0 until 40) pixels.setPixel(i, j, Color.BLACK)
        val file = File(app.cacheDir, "sample.jpg")
        file.outputStream().use { pixels.compress(Bitmap.CompressFormat.JPEG, 100, it) }
        val exif = ExifInterface(file.absolutePath)
        exif.setAttribute(ExifInterface.TAG_ORIENTATION, "6")
        exif.saveAttributes()
        val original = file.readBytes()
        val rotated = NoteImage.decode(original)
        assertEquals(40, rotated.width)
        assertEquals(80, rotated.height)
        assertTrue(Color.red(rotated.getPixel(20, 5)) < 10)
        val selected = NoteImage.crop(rotated, listOf(0.0, .301, 1.0, 1.0))
        assertEquals(55, selected.height)
        for (x in 0 until selected.width) for (y in 0 until selected.height) {
            assertTrue(Color.red(selected.getPixel(x, y)) > 245)
        }
        assertThrows(IllegalArgumentException::class.java) {
            NoteImage.crop(rotated, listOf(-.1, 0.0, 1.0, 1.0))
        }
        assertThrows(IllegalArgumentException::class.java) {
            NoteImage.crop(rotated, listOf(.5, .5, .5, .5))
        }
        assertArrayEquals(original, file.readBytes())
        selected.recycle()
        rotated.recycle()
        pixels.recycle()
    }
}
