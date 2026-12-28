package com.trungtn87.petserve.voice

import java.io.DataInputStream
import java.io.DataOutputStream
import kotlin.math.*

/** Isolated 16 kHz phrase, segmented in 20 ms frames. No sample leaves this process. */
internal class WakeSegmenter {
    private val frames = ArrayDeque<ShortArray>()
    private var noise = 50.0
    private var initial = true
    private var voiced = 0
    private var quiet = 0
    private var dropping = false

    fun add(frame: ShortArray): WakePattern? {
        require(frame.size == FRAME)
        var sum = 0.0
        var squares = 0.0
        for (s in frame) {
            sum += s
            squares += s * s.toDouble()
        }
        val rms = sqrt(max(0.0, squares / FRAME - (sum / FRAME).pow(2)))
        if (initial) {
            // Seed from the first 20 ms. Bound it in case speech has already started.
            noise = rms.coerceIn(25.0, 320.0)
            initial = false
        }
        val loud = rms > max(105.0, noise * if (voiced > 0) 2.0 else 3.0)
        if (!loud || dropping) noise += 0.06 * (min(rms, 1800.0) - noise)
        quiet = if (loud) 0 else quiet + 1
        if (dropping) {
            if (quiet >= GAP) dropping = false
            return null
        }
        if (loud) voiced++
        if (voiced == 0 && frames.size >= 4) frames.removeFirst()
        frames.addLast(frame.copyOf())
        if (frames.size > 106) {
            frames.clear()
            voiced = 0
            dropping = true
            return null
        }
        if (voiced == 0 || quiet < GAP) return null
        val length = frames.size - quiet
        val phrase = if (voiced >= 9 && length in 15..95 && voiced >= length / 3) {
            WakePattern.extract(frames.take(length + 1), noise)
        } else null
        frames.clear()
        voiced = 0
        return phrase
    }

    companion object {
        const val FRAME = 320
        private const val GAP = 13
    }
}

/** Short-time mel cepstra. Keep the spectral shape, not the PCM or overall gain. */
internal class WakePattern private constructor(private val features: Array<FloatArray>) {
    val length get() = features.size

    fun write(out: DataOutputStream) {
        out.writeInt(length)
        for (row in features) for (v in row) out.writeFloat(v)
    }

    // Banded dynamic time warping. Weight both endpoints so the shared
    // Vietnamese suffix "ơi" cannot dominate the shorter first syllable.
    fun distance(other: WakePattern): Double {
        val n = length
        val m = other.length
        if (min(n, m) < max(n, m) * 0.57) return Double.POSITIVE_INFINITY
        var previous = DoubleArray(m + 1) { Double.POSITIVE_INFINITY }
        var current = previous.copyOf()
        previous[0] = 0.0
        val width = max(4, m / 5)
        for (i in 1..n) {
            current.fill(Double.POSITIVE_INFINITY)
            val center = (i * m.toDouble() / n).roundToInt()
            val left = features[i - 1]
            for (j in max(1, center - width)..min(m, center + width)) {
                val right = other.features[j - 1]
                var d = 0.0
                for (k in left.indices) {
                    val delta = left[k] - right[k]
                    d += delta * delta
                }
                val cost = 0.5 * d * if (i <= n * .45) 1.25 else 1.0
                current[j] = min(previous[j - 1] + 2 * cost,
                    min(current[j - 1], previous[j]) + cost + .025)
            }
            val swap = current
            current = previous
            previous = swap
        }
        return previous[m] / (n + m)
    }

    companion object {
        private const val FFT = 512
        private const val BANDS = 26
        private const val DIM = 13
        private const val FRAME = WakeSegmenter.FRAME
        private val window = DoubleArray(FRAME) { .54 - .46 * cos(2 * PI * it / (FRAME - 1)) }
        private val sine = DoubleArray(FFT / 2) { sin(-2 * PI * it / FFT) }
        private val cosine = DoubleArray(FFT / 2) { cos(-2 * PI * it / FFT) }
        private val bins = IntArray(BANDS + 2) {
            val mel = ln(1 + 100.0 / 700) + it * ln((700.0 + 7400) / (700.0 + 100)) / (BANDS + 1)
            (700 * (exp(mel) - 1) * FFT / 16000).roundToInt()
        }
        private val dct = Array(DIM) { k ->
            DoubleArray(BANDS) { b -> cos(PI * (k + 1) * (b + .5) / BANDS) }
        }

        fun read(input: DataInputStream): WakePattern {
            val n = input.readInt()
            require(n in 16..96)
            return WakePattern(Array(n) {
                FloatArray(DIM) { input.readFloat().also { v -> require(v.isFinite() && abs(v) <= 1.01f) } }
            })
        }

        fun extract(frames: List<ShortArray>, noise: Double): WakePattern? {
            val re = DoubleArray(FFT)
            val im = DoubleArray(FFT)
            val mel = DoubleArray(BANDS)
            if (frames.sumOf { frame -> frame.count { abs(it.toInt()) >= 32760 } } > frames.size * FRAME / 20) return null
            val energies = frames.map { frame -> frame.sumOf { it * it.toDouble() } / FRAME }
            val gate = max(max(105.0, noise * 1.8).pow(2), energies.max() * .0009)
            // Estimate the spectrum of the room from unvoiced pre-roll frames.
            val floorPower = DoubleArray(BANDS)
            var background = 0
            val rows = Array(frames.size) { index ->
                val quiet = energies[index] < gate
                if (quiet && index >= 4) return@Array FloatArray(DIM)
                val frame = frames[index]
                re.fill(0.0)
                im.fill(0.0)
                for (i in frame.indices) {
                    val prev = if (i == 0) frame[i] else frame[i - 1]
                    re[Integer.reverse(i) ushr 23] = (frame[i] - .96 * prev) * window[i]
                }
                var size = 2
                while (size <= FFT) {
                    val half = size / 2
                    for (start in 0 until FFT step size) for (i in 0 until half) {
                        val a = start + i
                        val b = a + half
                        val k = i * FFT / size
                        val r = cosine[k] * re[b] - sine[k] * im[b]
                        val s = cosine[k] * im[b] + sine[k] * re[b]
                        re[b] = re[a] - r
                        im[b] = im[a] - s
                        re[a] += r
                        im[a] += s
                    }
                    size *= 2
                }
                for (i in 0..FFT / 2) re[i] = re[i] * re[i] + im[i] * im[i]
                for (b in mel.indices) {
                    var power = 0.0
                    val low = bins[b]
                    val mid = bins[b + 1]
                    val high = bins[b + 2]
                    for (j in low until mid) power += re[j] * (j - low) / (mid - low)
                    for (j in mid until high) power += re[j] * (high - j) / (high - mid)
                    mel[b] = power
                }
                if (quiet) {
                    for (b in mel.indices) floorPower[b] += mel[b]
                    background++
                    return@Array FloatArray(DIM)
                }
                if (background > 0) for (b in mel.indices) {
                    mel[b] = max(0.0, mel[b] - floorPower[b] / background)
                }
                // Bound the dynamic range. Quiet bins otherwise encode the noise
                // floor of the room/mic more strongly than the spoken phrase.
                val floor = 1.0 + mel.max() * .0005
                for (b in mel.indices) mel[b] = ln(floor + mel[b])
                val row = FloatArray(DIM)
                var norm = 0.0
                for (k in row.indices) {
                    var value = 0.0
                    for (b in mel.indices) value += dct[k][b] * mel[b]
                    row[k] = value.toFloat()
                    norm += value * value
                }
                val scale = max(1.0, sqrt(norm))
                for (k in row.indices) row[k] = (row[k] / scale).toFloat()
                row
            }
            // Reject constant tones and featureless or clipped input.
            val signal = rows.filterIndexed { index, _ -> energies[index] >= gate }
            if (signal.size < 9) return null
            val mean = DoubleArray(DIM) { k -> signal.sumOf { it[k].toDouble() } / signal.size }
            if (mean.sumOf { it * it } > .93) return null
            return WakePattern(rows)
        }
    }
}

internal class WakeProfile(val samples: List<WakePattern>) {
    private val threshold: Double
    init {
        require(samples.size == 3)
        val pairs = listOf(samples[0].distance(samples[1]), samples[1].distance(samples[2]),
            samples[2].distance(samples[0])).sorted()
        require(pairs[1] < .195 && pairs[2] < .29)
        threshold = (pairs[1] * 1.32 + .025).coerceIn(.060, .195)
    }

    fun matches(candidate: WakePattern): Boolean =
        samples.count { it.distance(candidate) < threshold } >= 2
}
