package com.trungtn87.petserve.health;

import static org.junit.Assert.*;

import android.app.Application;
import com.trungtn87.petserve_android.PetserveAndroidPlugin;
import io.flutter.embedding.engine.plugins.FlutterPlugin.FlutterPluginBinding;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.StandardMethodCodec;
import java.nio.ByteBuffer;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.RuntimeEnvironment;
import org.robolectric.annotation.Config;

@RunWith(RobolectricTestRunner.class)
@Config(sdk = 34, application = Application.class)
public class HealthChatRegistrationTest {
    static class Engine implements BinaryMessenger {
        BinaryMessageHandler health;
        final PetserveAndroidPlugin plugin = new PetserveAndroidPlugin();
        final FlutterPluginBinding binding = new FlutterPluginBinding(
            RuntimeEnvironment.getApplication(), null, this, null, null, null, null);

        @Override public void send(String channel, ByteBuffer bytes) { fail(channel); }
        @Override public void send(String channel, ByteBuffer bytes, BinaryReply reply) { fail(channel); }
        @Override public void setMessageHandler(String name, BinaryMessageHandler handler) {
            if ("petserve/health_chat".equals(name)) health = handler;
        }

        Object read(String method) {
            StandardMethodCodec codec = StandardMethodCodec.INSTANCE;
            ByteBuffer request = codec.encodeMethodCall(new MethodCall(method, null));
            request.flip();
            Object[] result = {"no reply"};
            health.onMessage(request, reply -> {
                if (reply == null) {
                    result[0] = null;
                } else {
                    reply.flip();
                    result[0] = codec.decodeEnvelope(reply);
                }
            });
            return result[0];
        }
    }

    @Test public void bothEnginesReadWithoutActivityAndCannotWriteOrReadPoints() {
        RideDatabase rides = RideDatabase.Companion.getInstance(RuntimeEnvironment.getApplication());
        long saved = rides.create(1000L, 0);
        rides.save(saved, 601000L, 600000L, 2500.0,
            Collections.singletonList(new RidePoint(1.2, 3.4, 0)));
        rides.setState(saved, "done");
        rides.create(900000L, 0); // Chuyến đang ghi phải ở ngoài câu trả lời.
        Engine app = new Engine(), overlay = new Engine();
        app.plugin.onAttachedToEngine(app.binding);
        overlay.plugin.onAttachedToEngine(overlay.binding);
        for (Engine engine : new Engine[]{app, overlay}) {
            assertNotNull(engine.health);
            Map<?, ?> data = (Map<?, ?>) engine.read("rides");
            assertEquals("ok", data.get("state"));
            List<?> rows = (List<?>) data.get("rides");
            assertEquals(1, rows.size());
            Map<?, ?> ride = (Map<?, ?>) rows.get(0);
            assertEquals(Set.of("startedAt", "duration", "offset", "km"), ride.keySet());
            assertEquals(2.5, (double) ride.get("km"), 0);
            assertEquals(600000L, ride.get("duration"));
            assertNotNull(((Map<?, ?>) engine.read("sleep")).get("state"));
            for (String action : new String[]{"request", "start", "enable", "delete", "save", "points"}) {
                assertNull(engine.read(action));
            }
            engine.plugin.onDetachedFromEngine(engine.binding);
            assertNull(engine.health);
        }
        RideDatabase.Companion.resetForTests();
        SleepDatabase.Companion.resetForTests();
    }
}
