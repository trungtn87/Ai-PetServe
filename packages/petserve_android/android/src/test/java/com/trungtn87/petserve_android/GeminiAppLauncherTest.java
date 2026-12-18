package com.trungtn87.petserve_android;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import org.junit.Test;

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

    @Test public void opensGeminiFirst() {
        check(GEMINI, false, GEMINI);
    }

    @Test public void fallsBackToGoogle() {
        check(GOOGLE, false, GEMINI, GOOGLE);
    }

    @Test public void fallsBackToAssistant() {
        check("ASSIST", false, GEMINI, GOOGLE, "ASSIST");
    }

    @Test public void reportsUnavailableAfterAllAttempts() {
        check(null, false, GEMINI, GOOGLE, "ASSIST", "toast");
    }

    @Test public void triesGoogleWhenGeminiIsBlocked() {
        check(GOOGLE, true, GEMINI, GOOGLE);
    }

    @Test public void reportsUnavailableWhenAllAttemptsAreBlocked() {
        check(null, true, GEMINI, GOOGLE, "ASSIST", "toast");
    }
}
