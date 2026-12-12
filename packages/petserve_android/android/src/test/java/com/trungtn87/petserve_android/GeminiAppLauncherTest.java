package com.trungtn87.petserve_android;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

public final class GeminiAppLauncherTest {
    private static final String GEMINI = "com.google.android.apps.bard";
    private static final String GOOGLE = "com.google.android.googlequicksearchbox";

    private static final class FakeLauncher implements GeminiAppLauncher.Launcher {
        final List<String> calls = new ArrayList<>();
        final String available;
        final boolean throwOnFailure;

        FakeLauncher(String available, boolean throwOnFailure) {
            this.available = available;
            this.throwOnFailure = throwOnFailure;
        }

        private boolean launch(String target) {
            calls.add(target);
            if (target.equals(available)) return true;
            if (throwOnFailure) throw new SecurityException("Blocked by test");
            return false;
        }

        @Override
        public boolean openPackage(String packageName) { return launch(packageName); }

        @Override
        public boolean openAssistant() { return launch("ASSIST"); }

        @Override
        public void showUnavailable() { calls.add("toast"); }
    }

    private static void check(String available, boolean throwsError, String... expected) {
        FakeLauncher launcher = new FakeLauncher(available, throwsError);
        boolean opened = GeminiAppLauncher.open(launcher);
        if (opened != (available != null) || !launcher.calls.equals(Arrays.asList(expected))) {
            throw new AssertionError("Unexpected launch sequence: " + launcher.calls);
        }
    }

    public static void main(String[] args) {
        check(GEMINI, false, GEMINI);
        check(GOOGLE, false, GEMINI, GOOGLE);
        check("ASSIST", false, GEMINI, GOOGLE, "ASSIST");
        check(null, false, GEMINI, GOOGLE, "ASSIST", "toast");
        check(GOOGLE, true, GEMINI, GOOGLE);
        check(null, true, GEMINI, GOOGLE, "ASSIST", "toast");
        System.out.println("6 Gemini launcher tests passed");
    }
}
