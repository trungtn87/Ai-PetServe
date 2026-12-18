package com.trungtn87.petserve;

import static org.junit.Assert.*;
import static org.robolectric.Shadows.shadowOf;

import android.app.ActivityManager;
import android.app.Application;
import android.content.ComponentName;
import android.content.Intent;
import androidx.activity.OnBackPressedCallback;
import com.trungtn87.petserve.alarm.AlarmScheduler;
import java.util.List;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.annotation.Config;
import org.robolectric.shadows.ShadowAppTask;

@RunWith(RobolectricTestRunner.class)
@Config(sdk = 34, application = Application.class)
public class ActivityNavigationTest {
    @Test public void moneyAtTaskRootOpensMainBeforeExiting() {
        MoneyActivity money = Robolectric.buildActivity(MoneyActivity.class).get();
        shadowOf(money).setIsTaskRoot(true);

        money.getOnBackPressedDispatcher().onBackPressed();

        Intent main = shadowOf(money).getNextStartedActivity();
        assertEquals(new ComponentName(money, MainActivity.class), main.getComponent());
        assertEquals(0, main.getFlags() & Intent.FLAG_ACTIVITY_NEW_TASK);
        assertTrue(money.isFinishing());
    }

    @Test public void childRouteHandlesBackFirstThenMoneyRevealsExistingMain() {
        MoneyActivity money = Robolectric.buildActivity(MoneyActivity.class).get();
        shadowOf(money).setIsTaskRoot(false);
        OnBackPressedCallback child = new OnBackPressedCallback(true) {
            @Override public void handleOnBackPressed() { setEnabled(false); }
        };
        money.getOnBackPressedDispatcher().addCallback(child);

        money.getOnBackPressedDispatcher().onBackPressed();
        assertFalse(child.isEnabled());
        assertFalse(money.isFinishing());

        money.getOnBackPressedDispatcher().onBackPressed();
        assertTrue(money.isFinishing());
        assertNull(shadowOf(money).getNextStartedActivity());
    }

    private MainActivity mainAboveMoney() {
        MainActivity main = Robolectric.buildActivity(MainActivity.class).get();
        shadowOf(main).setIsTaskRoot(false);
        ActivityManager.RecentTaskInfo info = new ActivityManager.RecentTaskInfo();
        info.taskId = main.getTaskId();
        info.baseActivity = new ComponentName(main, MoneyActivity.class);
        info.topActivity = main.getComponentName();
        ActivityManager.AppTask task = ShadowAppTask.newInstance();
        shadowOf(task).setTaskInfo(info);
        shadowOf(main.getSystemService(ActivityManager.class)).setAppTasks(List.of(task));
        return main;
    }

    @Test public void homeAboveMoneyMovesWholeTaskToBackground() {
        MainActivity main = mainAboveMoney();
        main.setFrameworkHandlesBack(false);

        assertTrue(main.getBackCallbackState());
        assertTrue(main.popSystemNavigator());
        assertTrue(shadowOf(main).isTaskMovedToBack());
        assertFalse(main.isFinishing());
    }

    @Test public void shareFromAnotherTaskKeepsDefaultBackHandling() {
        MainActivity main = Robolectric.buildActivity(MainActivity.class, new Intent(Intent.ACTION_SEND)).get();
        shadowOf(main).setIsTaskRoot(false);
        main.setFrameworkHandlesBack(false);
        assertFalse(main.getBackCallbackState());
        assertFalse(main.popSystemNavigator());
        assertFalse(shadowOf(main).isTaskMovedToBack());
    }

    @Test public void backCannotBackgroundAnActiveAlarm() {
        MainActivity main = mainAboveMoney();
        new AlarmScheduler(main).getPrefs().edit()
            .putString("active", "{\"id\":\"sample\",\"sessionId\":\"test\"}").commit();

        assertTrue(main.popSystemNavigator());
        assertFalse(shadowOf(main).isTaskMovedToBack());
        assertFalse(main.isFinishing());
    }
}
