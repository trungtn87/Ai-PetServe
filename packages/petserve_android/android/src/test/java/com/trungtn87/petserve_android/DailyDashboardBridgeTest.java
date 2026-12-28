package com.trungtn87.petserve_android;

import static org.junit.Assert.*;
import static org.robolectric.Shadows.shadowOf;

import android.app.KeyguardManager;
import android.content.Context;
import android.content.ContextWrapper;
import android.content.Intent;
import android.os.Looper;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.StandardMethodCodec;
import java.nio.ByteBuffer;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import org.junit.After;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.RuntimeEnvironment;
import org.robolectric.annotation.Config;

@RunWith(RobolectricTestRunner.class)
@Config(sdk = 34, manifest = Config.NONE)
public class DailyDashboardBridgeTest {
    private static class App extends ContextWrapper {
        Intent intent;
        App() { super(RuntimeEnvironment.getApplication()); }
        @Override public void startActivity(Intent value) { intent = value; }
    }

    private static class Messages implements BinaryMessenger {
        final StandardMethodCodec codec = StandardMethodCodec.INSTANCE;
        final List<String> events = new ArrayList<>();
        BinaryMessageHandler handler;
        @Override public void setMessageHandler(String name, BinaryMessageHandler incoming) {
            assertEquals("petserve/daily", name);
            handler = incoming;
        }
        @Override public void send(String name, ByteBuffer bytes) {
            bytes.flip();
            events.add(codec.decodeMethodCall(bytes).method);
        }
        @Override public void send(String name, ByteBuffer bytes, BinaryReply reply) {
            send(name, bytes);
        }
        Object call(String name, Object arg) {
            ByteBuffer value = codec.encodeMethodCall(new MethodCall(name, arg));
            value.flip();
            List<Object> results = new ArrayList<>();
            handler.onMessage(value, response -> {
                response.flip();
                results.add(codec.decodeEnvelope(response));
            });
            return results.get(0);
        }
    }

    private final App app = new App();
    private final Messages messages = new Messages();
    private final DailyDashboardBridge bridge = new DailyDashboardBridge(app, messages);
    @After public void release() { bridge.close(); }

    @Test public void locksBlockRoutesAndScreenOffHidesContentUntilRechecked() {
        KeyguardManager keyguard = app.getSystemService(KeyguardManager.class);
        shadowOf(keyguard).setKeyguardLocked(true);
        assertEquals(false, messages.call("watch", null));
        assertEquals(false, messages.call("openTasks", false));
        assertNull(app.intent);
        app.sendBroadcast(new Intent(Intent.ACTION_SCREEN_OFF));
        shadowOf(Looper.getMainLooper()).idle();
        assertTrue(messages.events.contains("hide"));
        shadowOf(keyguard).setKeyguardLocked(false);
        shadowOf(keyguard).setIsDeviceLocked(false);
        assertEquals(true, messages.call("unlocked", null));
        assertEquals(true, messages.call("openTasks", true));
        assertEquals("com.petserve.OPEN_TASKS", app.intent.getAction());
        assertTrue(app.intent.getBooleanExtra("missed", false));
        assertEquals("com.trungtn87.petserve.MainActivity", app.intent.getComponent().getClassName());
        messages.call("unwatch", null);
        messages.events.clear();
        app.sendBroadcast(new Intent(Intent.ACTION_USER_PRESENT));
        shadowOf(Looper.getMainLooper()).idle();
        assertTrue(messages.events.isEmpty());
    }

    @Test public void independentEnginesCanStopWatchingSeparately() {
        Messages overlay = new Messages();
        DailyDashboardBridge second = new DailyDashboardBridge(app, overlay);
        try {
            messages.call("watch", null);
            overlay.call("watch", null);
            messages.call("unwatch", null);
            app.sendBroadcast(new Intent(Intent.ACTION_TIMEZONE_CHANGED));
            shadowOf(Looper.getMainLooper()).idle();
            assertTrue(messages.events.isEmpty());
            assertEquals(List.of("recheck"), overlay.events);
            second.close();
            assertNull(overlay.handler);
            assertNotNull(messages.handler);
        } finally {
            second.close();
        }
    }

    @Test public void tomorrowUsesSourceZoneAcrossMidnightAndSummerTime() {
        long time = Instant.parse("2026-03-07T17:10:00Z").toEpochMilli();
        List<Map<String, Object>> result = DailyDashboardBridge.resolveTimes(List.of(
            Map.of("at", time, "zone", "Asia/Ho_Chi_Minh", "once", true),
            Map.of("at", time, "zone", "America/New_York", "once", true),
            Map.of("at", time, "zone", "Bad/Zone", "once", true)), time);
        assertEquals("2026-03-08 00:10", result.get(0).get("fire"));
        assertEquals(Instant.parse("2026-03-08T17:00:00Z").toEpochMilli(), result.get(0).get("midnight"));
        assertEquals("2026-03-09 00:10", result.get(0).get("next"));
        assertEquals("2026-03-08 12:10", result.get(1).get("next"));
        assertEquals(time + 23L * 3600000, result.get(1).get("at"));
        assertTrue(result.get(2).isEmpty());
    }
}
