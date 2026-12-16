package flutter.overlay.window.flutter_overlay_window;

import android.animation.ValueAnimator;
import android.content.Context;
import android.content.BroadcastReceiver;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.SystemClock;
import android.content.SharedPreferences;
import android.graphics.Point;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.view.WindowManager.LayoutParams;
import java.util.HashMap;
import java.util.Map;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/** Owned by one overlay service. All changes run on the Android main thread. */
final class PetEdge {
    private final View view;
    private final WindowManager wm;
    private final Point screen;
    private final LayoutParams p;
    private final SharedPreferences prefs;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable idle = () -> dock(true);
    private long deadline;
    private boolean overrideFullscreen, returnToEdge;
    private final Runnable timeout = this::checkDeadline;
    private final BroadcastReceiver wake = new BroadcastReceiver() {
        @Override public void onReceive(Context context, Intent intent) {
            checkDeadline();
        }
    };
    private ValueAnimator slide;
    private boolean compact, touching, docked, paused, immersive, hidden, disposed;
    private int side;
    private int fullWidth;

    private static SharedPreferences settings(Context context) {
        return context.getSharedPreferences("pet_edge", Context.MODE_PRIVATE);
    }

    static void handle(Context context, MethodCall call, MethodChannel.Result result) {
        SharedPreferences prefs = settings(context);
        PetEdge current = OverlayService.activeEdge();
        switch (call.method) {
            case "read":
                Map<String,Object> data = new HashMap<>();
                for (String key : new String[]{"auto", "remember", "fullscreen", "delay", "percent", "fade", "side"}) {
                    if (prefs.contains(key)) data.put(key, prefs.getInt(key, 0));
                }
                data.put("supported", Build.VERSION.SDK_INT >= 30);
                result.success(data);
                return;
            case "set":
                String key = call.argument("key");
                Integer value = call.argument("value");
                if (key == null || value == null || !EdgePolicy.accepts(key, value)) {
                    result.error("setting", "Tùy chọn không hợp lệ", null);
                    return;
                }
                SharedPreferences.Editor edit = prefs.edit().putInt(key, value);
                if (key.equals("remember") && value == 0) edit.remove("x").remove("y");
                edit.apply();
                if (current != null) current.refresh();
                break;
            case "pause":
                int minutes = (int) call.arguments;
                if (current == null || !current.compact ||
                    (minutes != 0 && minutes != 15 && minutes != 30 && minutes != 60)) {
                    result.success(false);
                    return;
                }
                current.pause(minutes);
                break;
            case "resume":
                if (current != null) current.resume();
                break;
            default: result.notImplemented(); return;
        }
        result.success(true);
    }

    PetEdge(View view, WindowManager wm, Point screen) {
        this.view = view;
        this.wm = wm;
        this.screen = screen;
        p = (LayoutParams) view.getLayoutParams();
        prefs = settings(view.getContext());
        compact = p.width == dp(96) && p.height == dp(96);
        fullWidth = p.width;
        if (compact && enabled("remember") && prefs.contains("x")) {
            p.x = EdgePolicy.restore(prefs.getFloat("x", 0), screen.x, fullWidth);
            p.y = EdgePolicy.restore(prefs.getFloat("y", 0), screen.y, p.height);
        }
        // Handler delays do not count deep sleep. Recheck elapsed time on wake.
        view.getContext().registerReceiver(wake, new IntentFilter(Intent.ACTION_SCREEN_ON));
        if (Build.VERSION.SDK_INT >= 30) {
            view.setOnApplyWindowInsetsListener((v, insets) -> {
                boolean next = !insets.isVisible(WindowInsets.Type.statusBars())
                        && !insets.isVisible(WindowInsets.Type.navigationBars());
                if (next != immersive) {
                    immersive = next;
                    overrideFullscreen = false;
                    handler.post(this::visibility);
                }
                return v.onApplyWindowInsets(insets);
            });
            view.requestApplyInsets();
        }
        schedule();
    }

    private boolean enabled(String key) { return prefs.getInt(key, 1) == 1; }
    private int dp(float value) { return Math.round(value * view.getResources().getDisplayMetrics().density); }
    private void apply() {
        if (!disposed && view.isAttachedToWindow()) wm.updateViewLayout(view, p);
    }
    private void stopSlide() {
        if (slide != null) slide.cancel();
        slide = null;
    }
    private void schedule() {
        handler.removeCallbacks(idle);
        if (!disposed && !docked && EdgePolicy.mayDock(enabled("auto"), compact, touching, hidden))
            handler.postDelayed(idle, prefs.getInt("delay", 5) * 1000L);
    }
    private void dock(boolean animate) {
        if (disposed || docked || !EdgePolicy.mayDock(enabled("auto"), compact, touching, hidden)) return;
        stopSlide();
        side = EdgePolicy.side(p.x, prefs.getInt("side", 0));
        int target = EdgePolicy.edge(screen.x, fullWidth, side);
        float alpha = 1 - prefs.getInt("fade", 60) / 100f;
        if (!animate) {
            finishDock(alpha);
            return;
        }
        slide = ValueAnimator.ofInt(p.x, target);
        slide.setDuration(300);
        slide.addUpdateListener(anim -> {
            float fraction = anim.getAnimatedFraction();
            p.x = (int) anim.getAnimatedValue();
            p.alpha = 1 - fraction * (1 - alpha);
            if (fraction >= 1) finishDock(alpha);
            else apply();
        });
        slide.start();
    }
    private void finishDock(float alpha) {
        docked = true;
        p.width = dp(84 * prefs.getInt("percent", 20) / 100f);
        p.x = EdgePolicy.edge(screen.x, p.width, side);
        p.alpha = alpha;
        apply();
    }
    private void expand() {
        stopSlide();
        if (docked) {
            p.width = fullWidth;
            p.x = EdgePolicy.edge(screen.x, fullWidth, side);
            docked = false;
        }
        if (!hidden) p.alpha = 1;
    }
    void down() {
        touching = true;
        handler.removeCallbacks(idle);
        if (!docked && slide != null) { expand(); apply(); }
    }
    void drag() {
        if (docked) { expand(); apply(); }
    }
    void up(boolean moved) {
        touching = false;
        if (!compact) return;
        if (moved && enabled("remember")) {
            prefs.edit().putFloat("x", p.x / (float) Math.max(1, (screen.x - fullWidth) / 2))
                    .putFloat("y", p.y / (float) Math.max(1, (screen.y - p.height) / 2)).apply();
        }
        if (moved && EdgePolicy.near(screen.x, fullWidth, p.x, dp(8))) dock(true);
        else schedule();
    }
    void resizing(boolean isPet) {
        if (disposed) return;
        if (compact) expand();
        compact = isPet;
        touching = false;
        if (compact) fullWidth = dp(96);
        if (!compact && hidden) {
            hidden = false;
            p.alpha = 1;
            p.flags &= ~LayoutParams.FLAG_NOT_TOUCHABLE;
        }
        handler.removeCallbacks(idle);
        handler.post(this::visibility);
    }
    void rotated() {
        if (!compact) return;
        boolean wasDocked = docked;
        expand();
        if (wasDocked) dock(false);
        else schedule();
    }
    private void refresh() {
        if (!compact) return;
        boolean wasDocked = docked;
        expand();
        visibility();
        if (wasDocked) dock(false);
        apply();
    }
    private void pause(int minutes) {
        paused = true;
        overrideFullscreen = false;
        deadline = minutes == 0 ? 0 : SystemClock.elapsedRealtime() + minutes * 60000L;
        checkDeadline();
        visibility();
    }
    private void checkDeadline() {
        handler.removeCallbacks(timeout);
        if (!paused || deadline == 0) return;
        long remaining = deadline - SystemClock.elapsedRealtime();
        if (remaining > 0) handler.postDelayed(timeout, remaining);
        else {
            paused = false;
            visibility();
        }
    }
    void resume() {
        paused = false;
        overrideFullscreen = immersive;
        returnToEdge = false;
        handler.removeCallbacks(timeout);
        if (!compact) return;
        expand();
        visibility();
        apply();
    }
    private void visibility() {
        if (disposed || !compact) return;
        boolean fullscreen = immersive && enabled("fullscreen") && !overrideFullscreen;
        if (fullscreen && !paused) returnToEdge = true;
        boolean hide = paused || fullscreen;
        if (hidden != hide) {

            expand();
            hidden = hide;
            p.alpha = hide ? 0 : 1;
            if (hide) p.flags |= LayoutParams.FLAG_NOT_TOUCHABLE;
            else p.flags &= ~LayoutParams.FLAG_NOT_TOUCHABLE;
            apply();
            if (!hide && returnToEdge) {
                returnToEdge = false;
                dock(false);
            }
        }
        schedule();
    }
    void dispose() {
        disposed = true;
        stopSlide();
        handler.removeCallbacksAndMessages(null);
        view.getContext().unregisterReceiver(wake);
        view.setOnApplyWindowInsetsListener(null);
    }
}
