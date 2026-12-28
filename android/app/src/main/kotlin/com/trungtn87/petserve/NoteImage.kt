package com.trungtn87.petserve

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Canvas
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import com.googlecode.tesseract.android.TessBaseAPI
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import kotlin.math.ceil
import kotlin.math.floor

/** Work on bounded, upright pixels. The content URI and its bytes never enter a file queue. */
internal object NoteImage {
    const val LIMIT = 12 * 1024 * 1024
    private const val LONG_EDGE = 2400

    fun bounded(input: InputStream): ByteArray {
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(32 * 1024)
        while (true) {
            val read = input.read(buffer)
            if (read < 0) break
            require(out.size() + read <= LIMIT)
            out.write(buffer, 0, read)
        }
        require(out.size() > 0)
        return out.toByteArray()
    }

    fun read(context: Context, uri: Uri): Bitmap {
        require(uri.scheme == "content")
        val resolver = context.contentResolver
        val mime = resolver.getType(uri)
        require(mime == null || mime.startsWith("image/"))
        return decode(requireNotNull(resolver.openInputStream(uri)).use { bounded(it) })
    }

    fun decode(bytes: ByteArray): Bitmap {
        val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true; inSampleSize = 1 }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)
        require(opts.outWidth > 0 && opts.outHeight > 0 &&
            opts.outWidth.toLong() * opts.outHeight <= 80_000_000L)
        val longer = maxOf(opts.outWidth, opts.outHeight)
        while (longer / opts.inSampleSize > LONG_EDGE) opts.inSampleSize *= 2
        opts.inJustDecodeBounds = false
        val bitmap = requireNotNull(BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts))
        val orientation = runCatching {
            bytes.inputStream().use {
                ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1)
            }
        }.getOrDefault(1)
        val matrix = Matrix().apply {
            when (orientation) {
                2 -> setScale(-1f, 1f)
                3 -> setRotate(180f)
                4 -> setScale(1f, -1f)
                5 -> { setRotate(90f); postScale(-1f, 1f) }
                6 -> setRotate(90f)
                7 -> { setRotate(-90f); postScale(-1f, 1f) }
                8 -> setRotate(-90f)
            }
        }
        val result = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
        if (result !== bitmap) bitmap.recycle()
        return result
    }

    fun crop(original: Bitmap, fractions: List<Double>): Bitmap {
        require(fractions.size == 4 && fractions.all { it.isFinite() && it in 0.0..1.0 })
        // Round inwards. The OCR engine sees no pixels outside the chosen rectangle.
        val left = ceil(original.width * fractions[0]).toInt()
        val top = ceil(original.height * fractions[1]).toInt()
        val width = floor(original.width * fractions[2]).toInt() - left
        val height = floor(original.height * fractions[3]).toInt() - top
        require(width > 0 && height > 0)
        val selected = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        Canvas(selected).apply {
            drawColor(Color.WHITE)
            drawBitmap(original, -left.toFloat(), -top.toFloat(), null)
        }
        return selected
    }

    /** Only the packaged language model is written. It can be recreated after cache cleanup. */
    private fun modelRoot(context: Context): String {
        val root = File(context.noBackupFilesDir, "tess-fast-4.1.0")
        val dir = File(root, "tessdata")
        dir.mkdirs()
        val model = File(dir, "vie.traineddata")
        if (model.length() != 531275L) {
            val temp = File(dir, "vie.part")
            try {
                context.assets.open("personal_memory/tessdata/vie.traineddata").use { input ->
                    temp.outputStream().use { output -> input.copyTo(output) }
                }
                check(temp.length() == 531275L && temp.renameTo(model))
            } finally {
                temp.delete()
            }
        }
        return root.absolutePath
    }

    fun recognize(context: Context, bitmap: Bitmap): Map<String, Any> {
        val api = TessBaseAPI()
        try {
            check(api.init(modelRoot(context), "vie"))
            api.setPageSegMode(TessBaseAPI.PageSegMode.PSM_SINGLE_BLOCK)
            api.setImage(bitmap)
            val text = api.getUTF8Text().orEmpty().trim()
            require(text.length <= 50000)
            return mapOf("text" to text, "confidence" to api.meanConfidence())
        } finally {
            api.recycle()
        }
    }
}
