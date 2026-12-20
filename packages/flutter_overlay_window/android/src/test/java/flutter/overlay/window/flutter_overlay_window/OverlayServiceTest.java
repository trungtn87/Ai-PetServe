package flutter.overlay.window.flutter_overlay_window;

import static android.app.Service.START_NOT_STICKY;
import static org.junit.Assert.*;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;
import static org.robolectric.Shadows.shadowOf;

import android.app.PendingIntent;
import android.content.Intent;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;

import org.junit.After;
import org.junit.Before;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.Robolectric;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.android.controller.ServiceController;
import org.robolectric.annotation.Config;
import org.robolectric.annotation.Implementation;
import org.robolectric.annotation.Implements;
import org.robolectric.shadow.api.Shadow;
import org.robolectric.shadows.ShadowViewGroup;
import org.robolectric.shadows.ShadowWindowManagerImpl;

import io.flutter.embedding.android.FlutterView;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.embedding.engine.FlutterEngineCache;
import io.flutter.embedding.engine.dart.DartExecutor;
import io.flutter.embedding.engine.systemchannels.LifecycleChannel;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

@RunWith(RobolectricTestRunner.class)
@Config(sdk = 34, manifest = Config.NONE, shadows = OverlayServiceTest.TestFlutterView.class)
public class OverlayServiceTest {
    // Keep real Android views and window management, without starting native Flutter.
    @Implements(value = FlutterView.class, isInAndroidSdk = false)
    public static class TestFlutterView extends ShadowViewGroup {
        FlutterEngine engine;

        @Implementation protected void attachToFlutterEngine(FlutterEngine engine) {
            this.engine = engine;
        }

        @Implementation protected void detachFromFlutterEngine() {
            engine = null;
        }
    }

    private ServiceController<OverlayService> controller;
    private OverlayService service;
    private WindowManager windows;
    private ShadowWindowManagerImpl shadowWindows;
    private FlutterEngine engine;

    @Before public void setUp() {
        engine = mock(FlutterEngine.class);
        when(engine.getDartExecutor()).thenReturn(mock(DartExecutor.class));
        when(engine.getLifecycleChannel()).thenReturn(mock(LifecycleChannel.class));
        FlutterEngineCache.getInstance().put(OverlayConstants.CACHED_TAG, engine);
        controller = Robolectric.buildService(OverlayService.class).create();
        service = controller.get();
        windows = service.getSystemService(WindowManager.class);
        shadowWindows = Shadow.extract(windows);
    }

    @After public void tearDown() {
        if (controller != null) controller.destroy();
        OverlayService.setAlarmActive(false);
        FlutterEngineCache.getInstance().remove(OverlayConstants.CACHED_TAG);
        WindowSetup.getInstance().setWidth(WindowManager.LayoutParams.MATCH_PARENT);
        WindowSetup.getInstance().setHeight(WindowManager.LayoutParams.MATCH_PARENT);
        WindowSetup.getInstance().setEnableDrag(false);
    }

    private View show(int startId) {
        int size = Math.round(96 * service.getResources().getDisplayMetrics().density);
        WindowSetup.getInstance().setWidth(size);
        WindowSetup.getInstance().setHeight(size);
        assertEquals(START_NOT_STICKY, service.onStartCommand(new Intent(), 0, startId));
        assertTrue(OverlayService.isRunning);
        assertFalse(shadowOf(service).isStoppedBySelf());
        assertEquals(1, shadowWindows.getViews().size());
        View view = shadowWindows.getViews().get(0);
        assertSame(engine, Shadow.<TestFlutterView>extract(view).engine);
        return view;
    }

    private void assertStopped() {
        assertTrue(shadowOf(service).isStoppedBySelf());
        assertTrue(shadowWindows.getViews().isEmpty());
        assertFalse(OverlayService.isRunning);
        assertFalse(OverlayService.updateNotification());
    }

    @Test public void nullIntentStopsEvenWithCachedEngine() {
        assertEquals(START_NOT_STICKY, service.onStartCommand(null, 0, 1));
        assertStopped();
    }

    @Test public void missingEngineStopsWithoutOpeningWindow() {
        FlutterEngineCache.getInstance().remove(OverlayConstants.CACHED_TAG);
        assertEquals(START_NOT_STICKY, service.onStartCommand(new Intent(), 0, 1));
        assertStopped();
    }

    @Test public void secondShowReplacesViewWithoutStoppingService() {
        View first = show(1);
        View second = show(2);
        assertNotSame(first, second);
        assertNull(Shadow.<TestFlutterView>extract(first).engine);
        assertNotNull(OverlayService.activeEdge());
    }

    @Test public void alarmHidesChatUntilDismissalWithoutReplacingItsView() {
        View chat = show(1);
        assertTrue(OverlayService.updateOverlay(0, 0, 332, 430, false));
        WindowManager.LayoutParams params = (WindowManager.LayoutParams) chat.getLayoutParams();
        int width = params.width;
        OverlayService.setAlarmActive(true);
        assertEquals(View.GONE, chat.getVisibility());
        OverlayService.setAlarmActive(true);
        assertFalse(OverlayService.setOverlayVisible(true));
        assertEquals(View.GONE, chat.getVisibility());
        OverlayService.setAlarmActive(false);
        assertEquals(View.VISIBLE, chat.getVisibility());
        assertSame(chat, shadowWindows.getViews().get(0));
        assertEquals(width, params.width);
    }

    @Test public void alarmAlsoCoversLateWindowAndKeepsPreviouslyHiddenWindowHidden() {
        OverlayService.setAlarmActive(true);
        View view = show(1);
        assertEquals(View.GONE, view.getVisibility());
        OverlayService.setAlarmActive(false);
        assertEquals(View.VISIBLE, view.getVisibility());
        assertTrue(OverlayService.setOverlayVisible(false));
        OverlayService.setAlarmActive(true);
        OverlayService.setAlarmActive(false);
        assertEquals(View.GONE, view.getVisibility());
        assertTrue(OverlayService.setOverlayVisible(true));
        assertEquals(View.VISIBLE, view.getVisibility());
    }

    @Test public void replacementStillCollapsesAndDrags() {
        show(1);
        View view = show(2);
        WindowManager.LayoutParams params = (WindowManager.LayoutParams) view.getLayoutParams();
        int petSize = params.width;
        assertTrue(OverlayService.updateOverlay(0, 0, 332, 430, false));
        assertTrue(params.width > petSize);
        assertTrue(OverlayService.updateOverlay(0, 0, 96, 96, true));
        assertEquals(petSize, params.width);
        assertEquals(petSize, params.height);

        int startX = params.x;
        touch(view, MotionEvent.ACTION_DOWN, 10);
        touch(view, MotionEvent.ACTION_MOVE, 90); // Cross the drag threshold.
        touch(view, MotionEvent.ACTION_MOVE, 110);
        touch(view, MotionEvent.ACTION_UP, 110);
        assertEquals(startX + 20, params.x);
    }

    private void touch(View view, int action, float x) {
        MotionEvent event = MotionEvent.obtain(0, 0, action, x, 100, 0);
        service.onTouch(view, event);
        event.recycle();
    }

    @Test public void notificationRevealsPausedViewInPlace() {
        View view = show(1);
        PetEdge.handle(service, new MethodCall("pause", 0), mock(MethodChannel.Result.class));
        WindowManager.LayoutParams params = (WindowManager.LayoutParams) view.getLayoutParams();
        assertEquals(0f, params.alpha, 0f);
        OverlayService.setAlarmActive(true);
        OverlayService.setAlarmActive(false);
        assertEquals(0f, params.alpha, 0f);
        PendingIntent action = shadowOf(service).getLastForegroundNotification().contentIntent;
        assertTrue(shadowOf(action).isForegroundService());
        assertTrue(shadowOf(action).isImmutable());
        assertNotEquals(0, shadowOf(action).getFlags() & PendingIntent.FLAG_UPDATE_CURRENT);
        Intent reveal = shadowOf(action).getSavedIntent();
        assertEquals(START_NOT_STICKY, service.onStartCommand(reveal, 0, 2));
        assertSame(view, shadowWindows.getViews().get(0));
        assertEquals(1f, params.alpha, 0f);
        assertEquals(0, params.flags & WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE);
        assertFalse(shadowOf(service).isStoppedBySelf());
    }

    @Test public void closeCleansUpAlreadyRemovedView() {
        View view = show(1);
        windows.removeViewImmediate(view);
        Intent close = new Intent().putExtra(OverlayService.INTENT_EXTRA_IS_CLOSE_WINDOW, true);
        assertEquals(START_NOT_STICKY, service.onStartCommand(close, 0, 2));
        assertNull(Shadow.<TestFlutterView>extract(view).engine);
        assertStopped();
    }

    @Test public void destroyCleansUpAlreadyRemovedView() {
        View view = show(1);
        windows.removeViewImmediate(view);
        controller.destroy();
        controller = null;
        assertNull(Shadow.<TestFlutterView>extract(view).engine);
        assertFalse(OverlayService.isRunning);
        assertFalse(OverlayService.updateNotification());
    }
}
