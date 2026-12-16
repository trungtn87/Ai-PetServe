package flutter.overlay.window.flutter_overlay_window;

import org.junit.Test;
import static org.junit.Assert.*;

public class EdgePolicyTest {
    @Test public void dockFitsPortraitAndLandscape() {
        for (int screen : new int[] {320, 391, 1080, 2340}) {
            for (int width : new int[] {13, 17, 34, 96}) {
                int right = EdgePolicy.edge(screen, width, 1);
                assertEquals(-right, EdgePolicy.edge(screen, width, -1));
                assertTrue(right * 2 + width <= screen);
                assertTrue(right * 2 + width >= screen - 1);
                assertTrue(EdgePolicy.near(screen, width, -right + 8, 8));
                assertFalse(EdgePolicy.near(screen, width, right - 9, 8));
            }
        }
    }

    @Test public void remembersRelativePositionWithinBounds() {
        assertEquals(-100, EdgePolicy.restore(-0.5f, 496, 96));
        assertEquals(112, EdgePolicy.restore(2f, 320, 96));
        assertEquals(0, EdgePolicy.restore(-1f, 50, 96));
    }

    @Test public void nearestAndFixedEdges() {
        assertEquals(-1, EdgePolicy.side(-1, 0));
        assertEquals(1, EdgePolicy.side(0, 0));
        assertEquals(-1, EdgePolicy.side(100, -1));
        assertEquals(1, EdgePolicy.side(-100, 1));
    }

    @Test public void onlyIdleCompactPetMayDock() {
        assertTrue(EdgePolicy.mayDock(true, true, false, false));
        assertFalse(EdgePolicy.mayDock(false, true, false, false));
        assertFalse(EdgePolicy.mayDock(true, false, false, false));
        assertFalse(EdgePolicy.mayDock(true, true, true, false));
        assertFalse(EdgePolicy.mayDock(true, true, false, true));
    }

    @Test public void noInvisibleHandleOrZeroTimeout() {
        assertTrue(EdgePolicy.accepts("delay", 5));
        assertTrue(EdgePolicy.accepts("percent", 20));
        assertTrue(EdgePolicy.accepts("fade", 60));
        assertFalse(EdgePolicy.accepts("delay", 0));
        assertFalse(EdgePolicy.accepts("fade", 100));
        assertFalse(EdgePolicy.accepts("percent", 0));
        assertFalse(EdgePolicy.accepts("x", 0));
    }
}
