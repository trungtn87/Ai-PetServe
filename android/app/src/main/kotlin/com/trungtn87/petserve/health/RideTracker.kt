package com.trungtn87.petserve.health

import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.sin
import kotlin.math.sqrt

/** Một lần đo GPS. [elapsed] là đồng hồ chạy liên tục, không đổi khi chỉnh giờ máy. */
internal data class RideFix(
    val lat: Double, val lon: Double, val accuracy: Float, val elapsed: Long, val speed: Float? = null,
)

/** [segment] tăng khi có đoạn mất GPS hoặc phiên ghi bị ngắt. */
internal data class RidePoint(val lat: Double, val lon: Double, val segment: Int)

/** Lọc GPS và cộng quãng đường. Không dùng Android để kiểm tra được bằng dữ liệu giả. */
internal class RideTracker(
    var distance: Double = 0.0, private var segment: Int = 0, private var gap: Boolean = false,
) {
    companion object {
        const val MAX_ACCURACY = 30f
        const val GAP_MS = 30_000L
        private const val MIN_MOVE = 8.0
        private const val MAX_SPEED = 25.0
        private const val STILL_SPEED = 0.7f
        private const val MAX_JUMPS = 5

        fun meters(aLat: Double, aLon: Double, bLat: Double, bLon: Double): Double {
            val dLat = Math.toRadians(bLat - aLat) / 2
            val dLon = Math.toRadians(bLon - aLon) / 2
            val h = sin(dLat) * sin(dLat) +
                cos(Math.toRadians(aLat)) * cos(Math.toRadians(bLat)) * sin(dLon) * sin(dLon)
            return 2 * 6_371_000.0 * asin(sqrt(h.coerceAtMost(1.0)))
        }
    }

    private var anchor: RideFix? = null
    private var jumps = 0

    /** Lần đo dùng được gần nhất, kể cả khi đứng yên. */
    var lastGood: Long? = null
        private set

    /** Trả về điểm cần lưu, hoặc null khi bỏ qua. */
    fun add(fix: RideFix): RidePoint? {
        if (!fix.lat.isFinite() || !fix.lon.isFinite() || fix.lat !in -90.0..90.0 || fix.lon !in -180.0..180.0) return null
        if (!(fix.accuracy > 0f && fix.accuracy <= MAX_ACCURACY)) return null
        val from = anchor
        val seen = lastGood
        if (from == null || seen == null) return restart(fix, gap)
        if (fix.elapsed <= seen) return null
        // Mất GPS lâu: không đoán đoạn đã đi, bắt đầu đoạn mới.
        if (fix.elapsed - seen > GAP_MS) return restart(fix, true)
        val moved = meters(from.lat, from.lon, fix.lat, fix.lon)
        // Trừ sai số hai đầu để dao động GPS không bị coi là điểm nhảy.
        val sure = moved - from.accuracy - fix.accuracy
        if (sure / ((fix.elapsed - from.elapsed) / 1000.0) > MAX_SPEED) {
            // Nhảy xa nhiều lần liền nghĩa là điểm cũ mới là điểm sai.
            return if (++jumps >= MAX_JUMPS) restart(fix, true) else null
        }
        jumps = 0
        lastGood = fix.elapsed
        if (fix.speed != null && fix.speed < STILL_SPEED) return null
        if (moved < max(MIN_MOVE, fix.accuracy.toDouble())) return null
        distance += moved
        anchor = fix
        return RidePoint(fix.lat, fix.lon, segment)
    }

    private fun restart(fix: RideFix, newSegment: Boolean): RidePoint {
        if (newSegment) segment++
        gap = false
        jumps = 0
        anchor = fix
        lastGood = fix.elapsed
        return RidePoint(fix.lat, fix.lon, segment)
    }
}
