package com.trungtn87.petserve_android;

import android.app.ActivityManager;
import android.content.Context;
import android.content.Intent;
import android.os.Handler;
import android.os.Looper;
import android.widget.Toast;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodChannel;

public final class PetserveAndroidPlugin implements FlutterPlugin {
    private MethodChannel channel;
    private MethodChannel alarmChannel;
    private MethodChannel voiceChannel;
    private static boolean appResumed;
    private static MethodChannel.Result pendingOpen;
    private static final Handler handler = new Handler(Looper.getMainLooper());

    public static void setAppResumed(boolean resumed) {
        appResumed = resumed;
        if (resumed) finishOpen(true);
    }

    private static void finishOpen(boolean success) {
        MethodChannel.Result pending = pendingOpen;
        pendingOpen = null;
        if (pending != null) pending.success(success);
    }

    private static void awaitForeground(MethodChannel.Result result) {
        pendingOpen = result;
        if (appResumed) finishOpen(true);
        handler.postDelayed(() -> {
            if (pendingOpen == result) finishOpen(false);
        }, 4000);
    }

    @Override
    public void onAttachedToEngine(FlutterPluginBinding binding) {
        Context context = binding.getApplicationContext();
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
        channel = new MethodChannel(binding.getBinaryMessenger(), "petserve/app");
        channel.setMethodCallHandler((call, result) -> {
            if (call.method.equals("openMoney")) {
                try {
                    Intent intent = new Intent().setClassName(context, "com.trungtn87.petserve.MoneyActivity");
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT);
                    intent.putExtra("command", (String) call.arguments);
                    context.startActivity(intent);
                    result.success(null);
                } catch (RuntimeException error) {
                    result.error("money", "Không mở được MoneyFlow.", null);
                }
                return;
            }
            if (call.method.equals("shareText")) {
                // Nhật ký: chỉ mở bảng chia sẻ, Owner tự chọn nơi gửi.
                try {
                    String text = call.argument("text");
                    String subject = call.argument("subject");
                    Intent send = new Intent(Intent.ACTION_SEND)
                        .setType("text/plain")
                        .putExtra(Intent.EXTRA_TEXT, text == null ? "" : text)
                        .putExtra(Intent.EXTRA_SUBJECT, subject == null ? "" : subject);
                    Intent chooser = Intent.createChooser(send, subject);
                    chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    context.startActivity(chooser);
                    result.success(null);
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
                Intent intent = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
                if (intent == null) {
                    result.success(false);
                    return;
                }
                // Chỉ đưa lên trước khi màn trên cùng là màn chính của app.
                // MoneyFlow (MoneyActivity) cũng thuộc gói này, nên không được
                // chọn task theo tên gói, kẻo "Mở app" lại mở MoneyFlow.
                android.content.ComponentName main = intent.getComponent();
                if (main != null && android.os.Build.VERSION.SDK_INT >= 23) {
                    ActivityManager manager = (ActivityManager) context.getSystemService(Context.ACTIVITY_SERVICE);
                    for (ActivityManager.AppTask task : manager.getAppTasks()) {
                        ActivityManager.RecentTaskInfo info = task.getTaskInfo();
                        if (main.equals(info.topActivity)) {
                            task.moveToFront();
                            awaitForeground(result);
                            return;
                        }
                    }
                }
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT);
                context.startActivity(intent);
                awaitForeground(result);
            } catch (Exception error) {
                result.success(false);
            }
        });
    }

    @Override
    public void onDetachedFromEngine(FlutterPluginBinding binding) {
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
