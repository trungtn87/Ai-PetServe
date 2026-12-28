package com.trungtn87.petserve_android;

import android.app.ActivityManager;
import android.content.ClipData;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.widget.Toast;
import androidx.core.content.FileProvider;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodChannel;
import java.io.File;

public final class PetserveAndroidPlugin implements FlutterPlugin {
    private static final String MAIN_ACTIVITY = "com.trungtn87.petserve.MainActivity";
    private static final String MONEY_ACTIVITY = "com.trungtn87.petserve.MoneyActivity";
    private MethodChannel channel;
    private MethodChannel healthChannel;
    private MethodChannel alarmChannel;
    private MethodChannel voiceChannel;
    private DailyDashboardBridge daily;
    private static boolean appResumed;
    private static PetserveAndroidPlugin pendingOpen;
    private MethodChannel.Result openResult;
    private final Runnable openTimeout = () -> finishOpen(false);
    private static final Handler handler = new Handler(Looper.getMainLooper());

    public static void setAppResumed(boolean resumed) {
        appResumed = resumed;
        if (resumed && pendingOpen != null) pendingOpen.finishOpen(true);
    }

    private void finishOpen(boolean success) {
        if (pendingOpen != this) return;
        handler.removeCallbacks(openTimeout);
        pendingOpen = null;
        MethodChannel.Result result = openResult;
        openResult = null;
        result.success(success);
    }

    private void awaitForeground(MethodChannel.Result result) {
        if (appResumed) {
            result.success(true);
            return;
        }
        pendingOpen = this;
        openResult = result;
        handler.postDelayed(openTimeout, 4000);
    }

    private static ActivityManager.AppTask findMainTask(Context context, ComponentName main, boolean topOnly) {
        ActivityManager manager = (ActivityManager) context.getSystemService(Context.ACTIVITY_SERVICE);
        for (ActivityManager.AppTask task : manager.getAppTasks()) {
            ActivityManager.RecentTaskInfo info;
            try {
                info = task.getTaskInfo();
            } catch (IllegalArgumentException removed) {
                // Task đã bị vuốt khỏi danh sách gần đây.
                continue;
            }
            if (info == null) continue;
            if (Build.VERSION.SDK_INT >= 23) {
                if (main.equals(info.topActivity) || (!topOnly && main.equals(info.baseActivity))) {
                    return task;
                }
            } else if (!topOnly && info.baseIntent != null && main.equals(info.baseIntent.getComponent())) {
                return task;
            }
        }
        return null;
    }

    private static void openMoney(Context context, String command) {
        ComponentName main = new ComponentName(context, MAIN_ACTIVITY);
        Intent money = new Intent().setClassName(context, MONEY_ACTIVITY)
            .addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
            .putExtra("command", command);
        if (findMainTask(context, main, false) == null) {
            // Chỉ màn đầu mở task. Quay lại từ MoneyFlow sẽ thấy Trang chủ.
            Intent root = Intent.makeMainActivity(main).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            context.startActivities(new Intent[] {root, money});
        } else {
            context.startActivity(money.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        }
    }

    static Intent logFileIntent(Context context, File file) {
        if (!file.isFile()) return null;
        Uri uri = FileProvider.getUriForFile(context, context.getPackageName() + ".logs", file);
        Intent send = new Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        send.setClipData(ClipData.newRawUri(file.getName(), uri));
        return send;
    }

    @Override
    public void onAttachedToEngine(FlutterPluginBinding binding) {
        Context context = binding.getApplicationContext();
        try {
            Class<?> health = Class.forName("com.trungtn87.petserve.health.HealthChatHandler");
            healthChannel = (MethodChannel) health.getMethod("register", io.flutter.plugin.common.BinaryMessenger.class, Context.class)
                .invoke(null, binding.getBinaryMessenger(), context);
        } catch (ReflectiveOperationException error) {
            android.util.Log.e("PetServe", "Health chat registration failed");
        }
        daily = new DailyDashboardBridge(context, binding.getBinaryMessenger());
        // The app-owned alarm bridge must also be available to the overlay engine.
        try {
            Class<?> alarm = Class.forName("com.trungtn87.petserve.alarm.AlarmMethodHandler");
            alarmChannel = (MethodChannel) alarm.getMethod("register", io.flutter.plugin.common.BinaryMessenger.class, Context.class)
                .invoke(null, binding.getBinaryMessenger(), context);
        } catch (ReflectiveOperationException error) {
            android.util.Log.e("PetServe", "Alarm bridge registration failed", error);
        }
        try {
            Class<?> voice = Class.forName("com.trungtn87.petserve.voice.VoiceBridge");
            voiceChannel = (MethodChannel) voice.getMethod("register", io.flutter.plugin.common.BinaryMessenger.class, Context.class)
                .invoke(null, binding.getBinaryMessenger(), context);
        } catch (ReflectiveOperationException error) {
            android.util.Log.e("PetServe", "Voice bridge registration failed", error);
        }
        // The floating Z can outlive MainActivity. Only expose non-Activity operations here.
        try {
            Class.forName("com.trungtn87.petserve.TransferBridge")
                .getMethod("register", io.flutter.plugin.common.BinaryMessenger.class, Context.class)
                .invoke(null, binding.getBinaryMessenger(), context);
        } catch (ReflectiveOperationException error) {
            android.util.Log.e("PetServe", "Transfer bridge registration failed", error);
        }
        channel = new MethodChannel(binding.getBinaryMessenger(), "petserve/app");
        channel.setMethodCallHandler((call, result) -> {
            if (call.method.equals("openMoney")) {
                try {
                    openMoney(context, (String) call.arguments);
                    result.success(null);
                } catch (RuntimeException error) {
                    result.error("money", "Không mở được MoneyFlow.", null);
                }
                return;
            }
            if (call.method.equals("openHealth") || call.method.equals("openZDef")) {
                String action = call.method.equals("openZDef")
                    ? "com.trungtn87.petserve.Z_DEF" : "com.trungtn87.petserve.HEALTH";
                try {
                    context.startActivity(new Intent(action)
                        .setClassName(context, MAIN_ACTIVITY).addFlags(
                            Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT
                            | Intent.FLAG_ACTIVITY_SINGLE_TOP));
                    result.success(true);
                } catch (RuntimeException error) {
                    result.success(false);
                }
                return;
            }
            if (call.method.equals("shareLogFile") || call.method.equals("shareText")) {
                // Nhật ký: chỉ mở bảng chia sẻ, Owner tự chọn nơi gửi.
                try {
                    String subject = "Nhật ký PetServe Z";
                    Intent send;
                    if (call.method.equals("shareLogFile")) {
                        File log = new File(context.getFilesDir(), "logs/petserve-z.log");
                        send = logFileIntent(context, log);
                        if (send == null) {
                            result.success(false);
                            return;
                        }
                    } else {
                        String text = call.argument("text");
                        send = new Intent(Intent.ACTION_SEND)
                            .setType("text/plain")
                            .putExtra(Intent.EXTRA_TEXT, text);
                    }
                    send.putExtra(Intent.EXTRA_SUBJECT, subject);
                    Intent chooser = Intent.createChooser(send, subject);
                    chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    context.startActivity(chooser);
                    result.success(true);
                } catch (RuntimeException error) {
                    result.error("share", "Không mở được bảng chia sẻ.", null);
                }
                return;
            }
            if (call.method.equals("openGemini")) {
                result.success(GeminiAppLauncher.open(new GeminiAppLauncher.Launcher() {
                    @Override
                    public boolean openPackage(String packageName) {
                        Intent intent = context.getPackageManager().getLaunchIntentForPackage(packageName);
                        if (intent == null) return false;
                        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
                        return true;
                    }

                    @Override
                    public boolean openAssistant() {
                        context.startActivity(new Intent(Intent.ACTION_ASSIST).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
                        return true;
                    }

                    @Override
                    public void showUnavailable() {
                        Toast.makeText(context, "Chưa cài Gemini hoặc ứng dụng trợ lý.", Toast.LENGTH_SHORT).show();
                    }
                }));
                return;
            }
            if (!call.method.equals("openApp")) {
                result.notImplemented();
                return;
            }
            if (pendingOpen != null) {
                result.success(false);
                return;
            }
            try {
                ComponentName main = new ComponentName(context, MAIN_ACTIVITY);
                ActivityManager.AppTask task = findMainTask(context, main, true);
                if (task != null) {
                    task.moveToFront();
                } else {
                    // Intent launcher có thể chỉ đưa cả task lên với MoneyFlow vẫn ở trên.
                    context.startActivity(new Intent().setComponent(main).addFlags(
                        Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT
                        | Intent.FLAG_ACTIVITY_SINGLE_TOP));
                }
                awaitForeground(result);
            } catch (Exception error) {
                result.success(false);
            }
        });
    }

    @Override
    public void onDetachedFromEngine(FlutterPluginBinding binding) {
        if (daily != null) daily.close();
        daily = null;
        finishOpen(false);
        if (healthChannel != null) {
            healthChannel.setMethodCallHandler(null);
            healthChannel = null;
        }
        if (voiceChannel != null) {
            try {
                Class.forName("com.trungtn87.petserve.voice.VoiceBridge").getMethod("unregister", MethodChannel.class).invoke(null, voiceChannel);
            } catch (ReflectiveOperationException error) {
                android.util.Log.e("PetServe", "Voice bridge detach failed", error);
            }
            voiceChannel = null;
        }
        if (alarmChannel != null) {
            try {
                Class.forName("com.trungtn87.petserve.alarm.AlarmMethodHandler").getMethod("unregister", MethodChannel.class).invoke(null, alarmChannel);
            } catch (ReflectiveOperationException error) {
                android.util.Log.e("PetServe", "Alarm bridge detach failed", error);
            }
            alarmChannel = null;
        }
        channel.setMethodCallHandler(null);
        channel = null;
    }
}
