package com.trungtn87.petserve_android;

import static android.content.Intent.*;
import static org.junit.Assert.*;
import static org.robolectric.Shadows.shadowOf;

import android.app.ActivityManager;
import android.content.ComponentName;
import android.content.ContextWrapper;
import android.content.Intent;
import android.os.Looper;
import io.flutter.embedding.engine.plugins.FlutterPlugin.FlutterPluginBinding;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.StandardMethodCodec;
import java.nio.ByteBuffer;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import org.junit.After;
import org.junit.Before;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.RuntimeEnvironment;
import org.robolectric.annotation.Config;
import org.robolectric.shadows.ShadowAppTask;

@RunWith(RobolectricTestRunner.class)
@Config(sdk = 34, manifest = Config.NONE)
public class PetserveAndroidPluginTest {
    private static class LaunchContext extends ContextWrapper {
        Intent[] stack;
        Intent single;

        LaunchContext() { super(RuntimeEnvironment.getApplication()); }
        @Override public void startActivities(Intent[] intents) { stack = intents; }
        @Override public void startActivity(Intent intent) { single = intent; }
    }

    private static class Messenger implements BinaryMessenger {
        BinaryMessageHandler handler;

        @Override public void setMessageHandler(String channel, BinaryMessageHandler handler) {
            if ("petserve/app".equals(channel)) this.handler = handler;
        }

        @Override public void send(String channel, ByteBuffer message) { fail(channel); }
        @Override public void send(String channel, ByteBuffer message, BinaryReply reply) { fail(channel); }

        List<Object> call(String method, Object argument) {
            StandardMethodCodec codec = StandardMethodCodec.INSTANCE;
            ByteBuffer request = codec.encodeMethodCall(new MethodCall(method, argument));
            List<Object> replies = new ArrayList<>();
            request.flip();
            handler.onMessage(request, reply -> {
                reply.flip();
                replies.add(codec.decodeEnvelope(reply));
            });
            return replies;
        }
    }

    private final LaunchContext context = new LaunchContext();
    private final ComponentName main = new ComponentName(context, "com.trungtn87.petserve.MainActivity");
    private final ComponentName money = new ComponentName(context, "com.trungtn87.petserve.MoneyActivity");
    private final PetserveAndroidPlugin plugin = new PetserveAndroidPlugin();
    private final Messenger messenger = new Messenger();
    private final FlutterPluginBinding binding =
        new FlutterPluginBinding(context, null, messenger, null, null, null, null);

    @Before public void attach() {
        plugin.onAttachedToEngine(binding);
    }

    @After public void detach() {
        if (messenger.handler != null) plugin.onDetachedFromEngine(binding);
        PetserveAndroidPlugin.setAppResumed(false);
    }

    private ShadowAppTask task(ComponentName base, ComponentName top) {
        ActivityManager.RecentTaskInfo info = new ActivityManager.RecentTaskInfo();
        info.baseActivity = base;
        info.topActivity = top;
        ActivityManager.AppTask task = ShadowAppTask.newInstance();
        shadowOf(task).setTaskInfo(info);
        shadowOf(context.getSystemService(ActivityManager.class)).setAppTasks(List.of(task));
        return shadowOf(task);
    }

    @Test public void openHealthBringsMainForwardWithItsRoute() {
        assertEquals(Collections.singletonList(true), messenger.call("openHealth", null));
        assertEquals("com.trungtn87.petserve.HEALTH", context.single.getAction());
        assertEquals(main, context.single.getComponent());
        int flags = FLAG_ACTIVITY_NEW_TASK | FLAG_ACTIVITY_REORDER_TO_FRONT | FLAG_ACTIVITY_SINGLE_TOP;
        assertEquals(flags, context.single.getFlags());
    }

    @Test public void openZDefBringsMainForwardWithItsRoute() {
        assertEquals(Collections.singletonList(true), messenger.call("openZDef", null));
        assertEquals("com.trungtn87.petserve.Z_DEF", context.single.getAction());
        assertEquals(main, context.single.getComponent());
        int flags = FLAG_ACTIVITY_NEW_TASK | FLAG_ACTIVITY_REORDER_TO_FRONT | FLAG_ACTIVITY_SINGLE_TOP;
        assertEquals(flags, context.single.getFlags());
    }

    @Test public void coldMoneyStartsBothActivitiesInOrderWithCommandOnlyOnMoney() {
        assertEquals(Collections.singletonList(null), messenger.call("openMoney", "sample"));

        assertNull(context.single);
        assertEquals(2, context.stack.length);
        Intent root = context.stack[0];
        assertEquals(main, root.getComponent());
        assertTrue((root.getFlags() & FLAG_ACTIVITY_NEW_TASK) != 0);
        assertFalse(root.hasExtra("command"));
        Intent target = context.stack[1];
        assertEquals(money, target.getComponent());
        assertEquals(FLAG_ACTIVITY_REORDER_TO_FRONT, target.getFlags());
        assertEquals("sample", target.getStringExtra("command"));
    }

    @Test public void moneyOnlyTaskStillNeedsMain() {
        task(money, money);
        messenger.call("openMoney", "");
        assertEquals(main, context.stack[0].getComponent());
        assertEquals(money, context.stack[1].getComponent());
    }

    @Test public void warmMoneyReusesMainAtEitherEndOfStack() {
        for (ComponentName top : List.of(main, money)) {
            task(top.equals(main) ? money : main, top);
            context.single = null;
            messenger.call("openMoney", "sample");
            assertNull(context.stack);
            assertEquals(money, context.single.getComponent());
            assertEquals(FLAG_ACTIVITY_NEW_TASK | FLAG_ACTIVITY_REORDER_TO_FRONT, context.single.getFlags());
            assertEquals("sample", context.single.getStringExtra("command"));
        }
    }

    @Test public void openAppOverMoneyUsesExplicitIntentAndRepliesOnResume() {
        ShadowAppTask task = task(main, money);
        List<Object> replies = messenger.call("openApp", null);
        assertFalse(task.hasMovedToFront());
        assertEquals(main, context.single.getComponent());
        assertNull(context.single.getAction());
        assertFalse(context.single.hasCategory(CATEGORY_LAUNCHER));
        assertEquals(FLAG_ACTIVITY_NEW_TASK | FLAG_ACTIVITY_REORDER_TO_FRONT | FLAG_ACTIVITY_SINGLE_TOP,
            context.single.getFlags());
        assertTrue(replies.isEmpty());

        PetserveAndroidPlugin.setAppResumed(true);
        assertEquals(List.of(true), replies);
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofSeconds(5));
        assertEquals(1, replies.size());
    }

    @Test public void openAppMovesTaskOnlyWhenMainIsOnTop() {
        ShadowAppTask task = task(money, main);
        PetserveAndroidPlugin.setAppResumed(true);
        assertEquals(List.of(true), messenger.call("openApp", null));
        assertTrue(task.hasMovedToFront());
        assertNull(context.single);
    }

    @Test public void openAppTimesOutAtFourSecondsThenAllowsRetry() {
        var looper = shadowOf(Looper.getMainLooper());
        List<Object> first = messenger.call("openApp", null);
        assertEquals(main, context.single.getComponent());
        looper.idleFor(Duration.ofMillis(3999));
        assertTrue(first.isEmpty());
        looper.idleFor(Duration.ofMillis(1));
        assertEquals(List.of(false), first);

        List<Object> retry = messenger.call("openApp", null);
        assertTrue(retry.isEmpty());
        PetserveAndroidPlugin.setAppResumed(true);
        assertEquals(List.of(true), retry);
        assertEquals(List.of(false), first);
    }

    @Test public void pendingOpenAppRejectsDuplicateButDoesNotBlockMoneyCommand() {
        task(main, money);
        List<Object> first = messenger.call("openApp", null);
        Intent launch = context.single;
        assertEquals(main, launch.getComponent());
        assertEquals(List.of(false), messenger.call("openApp", null));
        assertSame(launch, context.single);

        assertEquals(Collections.singletonList(null), messenger.call("openMoney", "sample"));
        assertEquals(money, context.single.getComponent());
        assertEquals("sample", context.single.getStringExtra("command"));
        assertNull(context.stack);
        assertTrue(first.isEmpty());
        PetserveAndroidPlugin.setAppResumed(true);
        assertEquals(List.of(true), first);
    }

    @Test public void shareTextOpensChooserWithPlainTextAndNoAttachmentOrRecipient() {
        String sample = "Dòng mẫu A\nDòng mẫu B";
        assertEquals(List.of(true), messenger.call("shareText", Map.of("text", sample)));
        Intent chooser = context.single;
        assertEquals(ACTION_CHOOSER, chooser.getAction());
        assertTrue((chooser.getFlags() & FLAG_ACTIVITY_NEW_TASK) != 0);
        Intent send = chooser.getParcelableExtra(EXTRA_INTENT, Intent.class);
        assertEquals(ACTION_SEND, send.getAction());
        assertEquals("text/plain", send.getType());
        assertEquals(sample, send.getStringExtra(EXTRA_TEXT));
        assertEquals("Nhật ký PetServe Z", send.getStringExtra(EXTRA_SUBJECT));
        assertFalse(send.hasExtra(EXTRA_STREAM));
        assertNull(send.getComponent());
        assertNull(send.getPackage());
    }

    @Test public void onlyDetachingRequestingEngineCancelsOpenAndAllowsImmediateRetry() {
        List<Object> replies = messenger.call("openApp", null);
        PetserveAndroidPlugin other = new PetserveAndroidPlugin();
        FlutterPluginBinding otherBinding =
            new FlutterPluginBinding(context, null, new Messenger(), null, null, null, null);
        other.onAttachedToEngine(otherBinding);
        other.onDetachedFromEngine(otherBinding);
        assertTrue(replies.isEmpty());

        plugin.onDetachedFromEngine(binding);
        assertNull(messenger.handler);
        assertEquals(List.of(false), replies);
        plugin.onAttachedToEngine(binding);
        List<Object> retry = messenger.call("openApp", null);
        PetserveAndroidPlugin.setAppResumed(true);
        assertEquals(List.of(true), retry);
        assertEquals(1, replies.size());
    }
}
