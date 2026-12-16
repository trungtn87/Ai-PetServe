package flutter.overlay.window.flutter_overlay_window;

/** Geometry uses Gravity.CENTER and physical pixels throughout. */
final class EdgePolicy {
    static int side(int x, int preference) {
        return preference == 0 ? (x < 0 ? -1 : 1) : preference;
    }

    static int edge(int screen, int width, int side) {
        return side * Math.max(0, (screen - width) / 2);
    }

    static boolean near(int screen, int width, int x, int threshold) {
        return Math.abs(x) + threshold >= edge(screen, width, 1);
    }

    static int restore(float fraction, int screen, int width) {
        return Math.round(Math.max(-1f, Math.min(1f, fraction)) * edge(screen, width, 1));
    }

    static boolean accepts(String key, int value) {
        switch (key) {
            case "delay": return value == 3 || value == 5 || value == 10 || value == 15 || value == 30;
            case "percent": return value == 15 || value == 20 || value == 30 || value == 40;
            case "fade": return value == 0 || value == 30 || value == 60 || value == 75;
            case "side": return value >= -1 && value <= 1;
            case "auto": case "remember": case "fullscreen": return value == 0 || value == 1;
            default: return false;
        }
    }

    static boolean mayDock(boolean enabled, boolean compact, boolean touched, boolean hidden) {
        return enabled && compact && !touched && !hidden;
    }
}
