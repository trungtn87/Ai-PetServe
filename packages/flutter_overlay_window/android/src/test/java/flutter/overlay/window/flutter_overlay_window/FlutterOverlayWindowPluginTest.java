package flutter.overlay.window.flutter_overlay_window;

import static flutter.overlay.window.flutter_overlay_window.OverlayConstants.CACHED_TAG;
import static flutter.overlay.window.flutter_overlay_window.OverlayConstants.MESSENGER_TAG;
import static org.junit.Assert.*;
import static org.mockito.Mockito.*;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;

import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

import org.junit.After;
import org.junit.Before;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.annotation.Config;

import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.embedding.engine.FlutterEngineCache;
import io.flutter.embedding.engine.dart.DartExecutor;
import io.flutter.embedding.engine.plugins.FlutterPlugin.FlutterPluginBinding;
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.JSONMessageCodec;

@RunWith(RobolectricTestRunner.class)
@Config(sdk = 34, manifest = Config.NONE)
public class FlutterOverlayWindowPluginTest {
    private static final String PACKAGE = "com.example";
    private static final String MESSAGE =
            "{\"type\":\"ping\",\"payload\":{},\"timestamp\":\"2026-01-01T00:00:00Z\"}";
    private final Context context = mock(Context.class);
    private final FlutterEngine overlay = mock(FlutterEngine.class);
    private final DartExecutor executor = mock(DartExecutor.class);
    private final FlutterOverlayWindowPlugin overlayPlugin = new FlutterOverlayWindowPlugin();
    private final FlutterPluginBinding overlayBinding =
            new FlutterPluginBinding(context, overlay, executor, null, null, null, null);
    private final Host main = new Host();

    private class Host implements BinaryMessenger {
        final List<Object> received = new ArrayList<>();
        BinaryMessageHandler handler;
        final FlutterPluginBinding binding =
                new FlutterPluginBinding(context, null, this, null, null, null, null);
        final FlutterOverlayWindowPlugin plugin = new FlutterOverlayWindowPlugin() {
            @Override FlutterEngine createOverlayEngine() {
                // FlutterEngineGroup registers plugins before returning the engine to the cache.
                assertNull(FlutterEngineCache.getInstance().get(CACHED_TAG));
                overlayPlugin.onAttachedToEngine(overlayBinding);
                return overlay;
            }
        };

        void attach(String name) {
            plugin.onAttachedToEngine(binding);
            if (name != null) plugin.onAttachedToActivity(activity(name));
        }

        @Override public void setMessageHandler(String channel, BinaryMessageHandler handler) {
            if (MESSENGER_TAG.equals(channel)) this.handler = handler;
        }

        @Override public void send(String channel, ByteBuffer message) {
            send(channel, message, null);
        }

        @Override public void send(String channel, ByteBuffer message, BinaryReply callback) {
            assertEquals(MESSENGER_TAG, channel);
            received.add(decode(message));
        }
    }

    private static Object decode(ByteBuffer buffer) {
        buffer.flip();
        return JSONMessageCodec.INSTANCE.decodeMessage(buffer);
    }

    private static ByteBuffer encode(String message) {
        ByteBuffer buffer = JSONMessageCodec.INSTANCE.encodeMessage(message);
        buffer.flip();
        return buffer;
    }

    private ActivityPluginBinding activity(String name) {
        Activity activity = mock(Activity.class);
        when(activity.getComponentName()).thenReturn(new ComponentName(PACKAGE, name));
        ActivityPluginBinding binding = mock(ActivityPluginBinding.class);
        when(binding.getActivity()).thenReturn(activity);
        return binding;
    }

    @Before public void startMain() {
        PackageManager packages = mock(PackageManager.class);
        when(context.getPackageManager()).thenReturn(packages);
        when(context.getPackageName()).thenReturn(PACKAGE);
        when(packages.getLaunchIntentForPackage(PACKAGE))
                .thenReturn(new Intent().setClassName(PACKAGE, "MainActivity"));
        when(overlay.getDartExecutor()).thenReturn(executor);
        main.attach("MainActivity");
    }

    @After public void tearDown() {
        FlutterEngineCache.getInstance().remove(CACHED_TAG);
        WindowSetup.getInstance().setMessenger(null);
    }

    private void sendFromOverlay() {
        List<Object> replies = new ArrayList<>();
        OverlayService.forwardToApp(MESSAGE, replies::add);
        assertEquals(Collections.singletonList(null), replies);
    }

    @Test public void moneyAndBackupEnginesDoNotTakeOverEitherDirection() {
        verify(executor, never()).setMessageHandler(eq(MESSENGER_TAG), any());
        Host money = new Host();
        money.attach("MoneyActivity");
        Host backup = new Host();
        backup.attach(null);
        sendFromOverlay();
        assertEquals(List.of(MESSAGE), main.received);
        assertTrue(money.received.isEmpty());
        assertTrue(backup.received.isEmpty());

        money.plugin.onDetachedFromActivity();
        money.plugin.onDetachedFromEngine(money.binding);
        backup.plugin.onDetachedFromEngine(backup.binding);
        sendFromOverlay();
        assertEquals(List.of(MESSAGE, MESSAGE), main.received);

        List<Object> replies = new ArrayList<>();
        doAnswer(call -> {
            ByteBuffer data = call.getArgument(1);
            assertEquals(MESSAGE, decode(data));
            BinaryMessenger.BinaryReply callback = call.getArgument(2);
            callback.reply(encode("pong"));
            return null;
        }).when(executor).send(eq(MESSENGER_TAG), any(), any());
        main.handler.onMessage(encode(MESSAGE), data -> replies.add(decode(data)));
        assertEquals(List.of("pong"), replies);

        main.plugin.onDetachedFromActivity();
        sendFromOverlay();
        main.plugin.onDetachedFromEngine(main.binding);
        sendFromOverlay();
        assertNull(main.handler);
        assertEquals(2, main.received.size());
    }

    @Test public void missingOverlayRepliesOnceAndDoesNotClearMain() {
        FlutterEngineCache.getInstance().remove(CACHED_TAG);
        overlayPlugin.onDetachedFromEngine(overlayBinding);
        List<Object> replies = new ArrayList<>();
        main.plugin.onMessage(MESSAGE, replies::add);
        assertEquals(Collections.singletonList(null), replies);
        assertNotNull(main.handler);
        sendFromOverlay();
        assertEquals(List.of(MESSAGE), main.received);
    }

    @Test public void staleDetachCannotClearReattachedMain() {
        main.plugin.onDetachedFromActivityForConfigChanges();
        sendFromOverlay();
        assertTrue(main.received.isEmpty());
        main.plugin.onReattachedToActivityForConfigChanges(activity("MainActivity"));
        sendFromOverlay();
        assertEquals(List.of(MESSAGE), main.received);

        Host replacement = new Host();
        replacement.attach("MainActivity");
        main.plugin.onDetachedFromEngine(main.binding);
        assertNull(main.handler);
        sendFromOverlay();
        assertEquals(List.of(MESSAGE), replacement.received);
        assertEquals(List.of(MESSAGE), main.received);
    }
}
