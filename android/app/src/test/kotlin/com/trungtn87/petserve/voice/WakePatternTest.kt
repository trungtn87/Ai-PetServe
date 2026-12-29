package com.trungtn87.petserve.voice

import org.junit.Assert.*
import org.junit.Test
import kotlin.math.*
import kotlin.random.Random

/** Deterministic two-syllable surrogate, never microphone recordings. */
internal fun phrase(samples: Int = 38, gain: Double = 1.0, reverse: Boolean = false,
                    noise: Int = 0): List<ShortArray> {
    val random = Random(43)
    return (-9 until samples + 19).map { frame ->
        val progress = if (reverse) 1.0 - frame.toDouble() / samples else frame.toDouble() / samples
        val f = when {
            progress < .25 -> 320.0
            progress < .5 -> 830.0
            progress < .75 -> 510.0
            else -> 1200.0
        }
        ShortArray(320) { i ->
            val angle = 2 * PI * f * i / 16000
            val signal = if (frame in 0 until samples) gain * (7000 * sin(angle) + 4200 * sin(2 * angle)) else 0.0
            (signal + random.nextInt(-noise, noise + 1)).toInt().toShort()
        }
    }
}

internal fun wakeProfile(shortWord: Boolean = false) = WakeProfile(listOf(35, 38, 42).map { size ->
    phrase(size).mapNotNull(WakeSegmenter(shortWord = shortWord)::add).single()
})

internal fun joined() = phrase().dropLast(19) + phrase(50, reverse = true).drop(9)

class WakePatternTest {
    @Test fun controlsCanEndDuringResidualSpeakerOutput() {
        val profile = wakeProfile(shortWord = true)
        fun detect(frames: List<ShortArray>): Boolean {
            val segments = WakeSegmenter.reading()
            return frames.any { frame ->
                segments.any { it.add(frame)?.let(profile::matches) == true }
            }
        }
        // An uninterrupted low-level tone keeps the quiet gate open. It
        // cannot trigger a control itself or prevent a louder cue from ending.
        fun mix(frames: List<ShortArray>) = frames.map { samples ->
            ShortArray(320) { i -> (samples[i] + 340 * sin(2 * PI * 440 * i / 16000)).toInt().toShort() }
        }
        assertTrue(detect(mix(phrase())))
        assertFalse(detect(mix(phrase(reverse = true))))
        assertFalse(detect(mix(List(90) { ShortArray(320) })))
    }

    @Test fun splitAtTheWakeBoundaryAndTakeOnlyTheTailOnce() {
        val profile = wakeProfile()
        val combined = joined()
        val segment = WakeSegmenter(profile)
        val start = combined.mapNotNull(segment::add).single()
        assertTrue(profile.matches(start))
        val audio = segment.takeCommand()!!
        assertNull(segment.takeCommand())
        // Same raw suffix, no samples preceding the detected word.
        val samples = java.nio.ByteBuffer.wrap(audio).order(java.nio.ByteOrder.LITTLE_ENDIAN).asShortBuffer()
        val frameCount = samples.remaining() / 320
        assertTrue("frames=$frameCount", frameCount in 47..54)
        for (frame in combined.dropLast(18).takeLast(frameCount)) {
            val actual = ShortArray(320)
            samples.get(actual)
            assertArrayEquals(frame, actual)
        }
    }

    @Test fun standaloneWakeNegativeAndOverlongSpeechCannotProvideACommand() {
        val profile = wakeProfile()
        for (frames in listOf(phrase(), phrase(reverse = true), phrase().dropLast(19) + phrase(490).drop(9))) {
            val segment = WakeSegmenter(profile)
            frames.forEach { segment.add(it) }
            assertNull(segment.takeCommand())
        }
        val v3 = WakeSegmenter()
        joined().forEach { v3.add(it) }
        assertNull(v3.takeCommand())
    }

    @Test fun matchesAnUnseenSpeedGainAndNoiseButRejectsReversedSyllables() {
        val profile = wakeProfile()
        assertTrue(profile.matches(phrase(40, .72, noise = 28).mapNotNull(WakeSegmenter()::add).single()))
        assertFalse(profile.matches(phrase(reverse = true).mapNotNull(WakeSegmenter()::add).single()))
    }

    @Test fun silenceShortClicksTonesClippingAndLongAudioDoNotEnroll() {
        val silence = ShortArray(320)
        for (frames in listOf(
            List(80) { silence },
            phrase(6),
            List(35) { ShortArray(320) { i -> (6000 * sin(2 * PI * 440 * i / 16000)).toInt().toShort() } },
            List(40) { ShortArray(320) { i -> if (i % 2 == 0) Short.MAX_VALUE else Short.MIN_VALUE } },
            phrase(155)
        )) {
            val segmenter = WakeSegmenter()
            assertTrue((frames + List(40) { silence }).mapNotNull(segmenter::add).isEmpty())
            assertEquals(1, phrase().mapNotNull(segmenter::add).size)
        }
    }

    @Test fun isolatedPhrasesNeedSeparateSilenceAndThreeSamples() {
        val single = phrase().mapNotNull(WakeSegmenter()::add).single()
        assertThrows(IllegalArgumentException::class.java) { WakeProfile(listOf(single,single)) }
        assertEquals(2, (phrase() + phrase()).mapNotNull(WakeSegmenter()::add).size)
    }
}
