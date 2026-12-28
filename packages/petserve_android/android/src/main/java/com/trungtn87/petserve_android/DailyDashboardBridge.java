package com.trungtn87.petserve_android;

import android.app.KeyguardManager;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.Build;
import android.os.PowerManager;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.time.Instant;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** Per engine. Only listens while a dashboard is mounted. No titles cross this channel. */
final class DailyDashboardBridge {
    private final Context context;
    private final MethodChannel channel;
    private boolean watching;
    private final BroadcastReceiver changes = new BroadcastReceiver() {
        @Override public void onReceive(Context ignored, Intent intent) {
            channel.invokeMethod(Intent.ACTION_SCREEN_OFF.equals(intent.getAction())
                    ? "hide" : "recheck", null);
        }
    };

    DailyDashboardBridge(Context context, BinaryMessenger messenger) {
        this.context = context;
        channel = new MethodChannel(messenger, "petserve/daily");
        channel.setMethodCallHandler(this::handle);
    }

    private boolean unlocked() {
        KeyguardManager lock = (KeyguardManager) context.getSystemService(Context.KEYGUARD_SERVICE);
        PowerManager power = (PowerManager) context.getSystemService(Context.POWER_SERVICE);
        return power != null && power.isInteractive() && lock != null && !lock.isKeyguardLocked()
                && Build.VERSION.SDK_INT >= 23 && !lock.isDeviceLocked();
    }

    private void watch() {
        if (watching) return;
        IntentFilter filter = new IntentFilter(Intent.ACTION_SCREEN_OFF);
        filter.addAction(Intent.ACTION_SCREEN_ON);
        filter.addAction(Intent.ACTION_USER_PRESENT);
        filter.addAction(Intent.ACTION_DATE_CHANGED);
        filter.addAction(Intent.ACTION_TIME_CHANGED);
        filter.addAction(Intent.ACTION_TIMEZONE_CHANGED);
        if (Build.VERSION.SDK_INT >= 33) {
            context.registerReceiver(changes, filter, Context.RECEIVER_NOT_EXPORTED);
        } else {
            context.registerReceiver(changes, filter);
        }
        watching = true;
    }

    private void stop() {
        if (watching) context.unregisterReceiver(changes);
        watching = false;
    }

    void close() {
        stop();
        channel.setMethodCallHandler(null);
    }

    private void handle(MethodCall call, MethodChannel.Result result) {
        try {
            switch (call.method) {
                case "watch":
                    watch();
                    result.success(unlocked());
                    break;
                case "unwatch":
                    stop();
                    result.success(null);
                    break;
                case "unlocked":
                    result.success(unlocked());
                    break;
                case "openTasks":
                    if (!unlocked()) {
                        result.success(false);
                        return;
                    }
                    context.startActivity(new Intent("com.petserve.OPEN_TASKS")
                            .setClassName(context, "com.trungtn87.petserve.MainActivity")
                            .putExtra("missed", Boolean.TRUE.equals(call.arguments))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP
                                    | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT));
                    result.success(true);
                    break;
                case "times":
                    if (Build.VERSION.SDK_INT < 26) {
                        result.error("UNSUPPORTED", null, null);
                        return;
                    }
                    List<Map<String, Object>> rows = call.argument("rows");
                    Number now = call.argument("now");
                    result.success(resolveTimes(rows, now.longValue()));
                    break;
                default:
                    result.notImplemented();
            }
        } catch (RuntimeException error) {
            result.error("DAILY_UNAVAILABLE", null, null);
        }
    }

    // Match the app's Android 8+ reminder scheduler, including DST gaps and overlaps.
    @android.annotation.TargetApi(26)
    static List<Map<String, Object>> resolveTimes(List<Map<String, Object>> rows, long now) {
        List<Map<String, Object>> output = new ArrayList<>();
        DateTimeFormatter display = DateTimeFormatter.ofPattern("uuuu-MM-dd HH:mm", java.util.Locale.ROOT);
        for (Map<String, Object> row : rows) {
            Map<String, Object> wall = new HashMap<>();
            try {
                ZoneId zone = ZoneId.of((String) row.get("zone"));
                ZonedDateTime fire = Instant.ofEpochMilli(((Number) row.get("at")).longValue()).atZone(zone);
                ZonedDateTime current = Instant.ofEpochMilli(now).atZone(zone);
                wall.put("fire", display.format(fire));
                wall.put("today", current.toLocalDate().toString());
                wall.put("midnight", current.toLocalDate().plusDays(1).atStartOfDay(zone)
                        .toInstant().toEpochMilli());
                if (Boolean.TRUE.equals(row.get("once"))) {
                    ZonedDateTime next = current.toLocalDate().plusDays(1)
                            .atTime(fire.toLocalTime().withSecond(0).withNano(0)).atZone(zone);
                    wall.put("next", display.format(next));
                    wall.put("at", next.toInstant().toEpochMilli());
                }
            } catch (java.time.DateTimeException invalidZone) {
                // An unresolvable row remains visible, but never receives a write target.
            }
            output.add(wall);
        }
        return output;
    }
}
