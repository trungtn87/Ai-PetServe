package com.trungtn87.petserve.voice

import org.junit.Assert.*
import org.junit.Test

class VoiceEnginesTest {
    @Test fun chuTrungBiChanKhiChonTiengViet() {
        assertTrue(VoiceEngines.wrongScript("HELLO HELLO木炭巴布", "vi-VN"))
        assertTrue(VoiceEngines.wrongScript("xin chào こんにちは", "vi-VN"))
        assertTrue(VoiceEngines.wrongScript("안녕", "en-US"))
    }

    @Test fun tiengVietVaTiengAnhVanQua() {
        assertFalse(VoiceEngines.wrongScript("tắt nhạc rồi nhắc tôi lúc 8 giờ", "vi-VN"))
        assertFalse(VoiceEngines.wrongScript("HELLO HELLO", "vi-VN"))
        assertFalse(VoiceEngines.wrongScript("", "vi-VN"))
    }

    @Test fun khongChanKhiNguoiDungChonTiengTrungNhatHan() {
        assertFalse(VoiceEngines.wrongScript("木炭巴布", "zh-CN"))
        assertFalse(VoiceEngines.wrongScript("こんにちは", "ja-JP"))
        assertFalse(VoiceEngines.wrongScript("안녕하세요", "ko-KR"))
    }

    @Test fun uuTienDichVuGoogleVaBoQuaDichVuHang() {
        val services = listOf(
            "com.example.vendor.speech" to "com.example.vendor.speech.Recognizer",
            "com.google.android.as" to "com.google.android.as.Speech",
            "com.google.android.googlequicksearchbox" to "com.google.android.voicesearch.serviceapi.GoogleRecognitionService",
            "com.google.android.tts" to "com.google.android.tts.Recognizer",
        )
        assertEquals(
            listOf("com.google.android.googlequicksearchbox", "com.google.android.tts", "com.google.android.as"),
            VoiceEngines.googleRecognizers(services).map { it.first },
        )
        assertNull(VoiceEngines.recognizerRank("com.example.vendor.speech"))
        assertTrue(VoiceEngines.googleRecognizers(services.take(1)).isEmpty())
    }

    @Test fun chuyenBoKhacTruLucChuaNoi() {
        assertTrue(VoiceEngines.shouldSwitch(13))
        assertTrue(VoiceEngines.shouldSwitch(5))
        assertTrue(VoiceEngines.shouldSwitch(2))
        assertFalse(VoiceEngines.shouldSwitch(7))
        assertFalse(VoiceEngines.shouldSwitch(6))
        assertEquals("lỗi 13 (chưa có ngôn ngữ)", VoiceEngines.errorLabel(13))
        assertEquals("lỗi 99", VoiceEngines.errorLabel(99))
    }

    @Test fun chonBoDocGoogleKhiCo() {
        assertEquals("com.google.android.tts", VoiceEngines.ttsEngine(listOf("com.example.tts", "com.google.android.tts")))
        assertNull(VoiceEngines.ttsEngine(listOf("com.example.tts")))
    }
}
