package com.trungtn87.petserve_android;

public final class GeminiAppLauncher {
    public interface Launcher {
        boolean openPackage(String packageName);
        boolean openAssistant();
        void showUnavailable();
    }

    private GeminiAppLauncher() {}

    public static boolean open(Launcher launcher) {
        for (String packageName : new String[] {
            "com.google.android.apps.bard",
            "com.google.android.googlequicksearchbox"
        }) {
            try {
                if (launcher.openPackage(packageName)) return true;
            } catch (RuntimeException error) {}
        }
        try {
            if (launcher.openAssistant()) return true;
        } catch (RuntimeException error) {}
        launcher.showUnavailable();
        return false;
    }
}
