package lab.fluxion.basis;

import static org.junit.Assert.*;
import android.os.Build;
import android.os.SystemClock;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.WindowInsets;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import org.junit.Test;
import org.junit.runner.RunWith;

/** Also runnable by itself on API 30–33 without BackEvent. */
@RunWith(AndroidJUnit4.class)
public final class SystemBackTest {
    private static void await(ActivityScenario<CounterActivity> app, int closes) {
        boolean[] ready = {false};
        long until = SystemClock.uptimeMillis() + 10000;
        do {
            app.onActivity(a -> {
                CounterActivity.Host h = a.host;
                if (h == null || h.shownImage == null || !a.hasWindowFocus()) return;
                if (h.screen.getRootWindowInsets().isVisible(WindowInsets.Type.ime())) {
                    a.getWindow().getInsetsController().hide(WindowInsets.Type.ime());
                    return;
                }
                ready[0] = h.stat(h.generation, 50) == closes;
            });
            if (ready[0]) return;
            SystemClock.sleep(25);
        } while (SystemClock.uptimeMillis() < until);
        fail("Timed out awaiting ordinary back " + closes);
    }

    @Test public void ordinaryBack() {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            await(app, 0);
            app.onActivity(a -> {
                CounterActivity.Host h = a.host;
                float x = 2, y = h.screen.getHeight() * 0.75f;
                NavigationTest.touch(h.screen, MotionEvent.ACTION_DOWN, x, y);
                NavigationTest.touch(h.screen, MotionEvent.ACTION_MOVE, x, y * 0.9f);
                NavigationTest.touch(h.screen, MotionEvent.ACTION_MOVE, x, y * 0.8f);
                NavigationTest.touch(h.screen, MotionEvent.ACTION_CANCEL, x, y * 0.8f);
                assertTrue(h.flush());
                assertTrue(h.column.getScrollY() > 0);
                assertEquals(0, h.backDecisions);
                assertNull(h.top());
                h.column.scrollTo(0, 0);
                assertTrue(h.flush());
                assertTrue(h.toolbar.preview.performClick() && h.flush());
            });
            // Real key injection, with no predictive start or progress required.
            for (int pass = 1; pass <= 3; ++pass) {
                int n = pass;
                app.onActivity(a -> {
                    CounterActivity.Host h = a.host;
                    if (n == 2) {
                        assertTrue(h.toolbar.preview.performClick() && h.flush());
                        assertTrue(h.detail.openDrawer.performClick() && h.flush());
                    }
                    assertEquals(n == 2, h.top().modal);
                    assertEquals(Build.VERSION.SDK_INT >= 33, h.top().system != null);
                });
                InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK);
                await(app, pass);
                app.onActivity(a -> {
                    CounterActivity.Host h = a.host;
                    assertNull(h.drawer);
                    assertEquals(n == 2, h.detail != null);
                    assertEquals(n, h.stat(h.generation, 49));
                    assertEquals(h.hasHaptics() ? n : 0, h.feedbackRequests);
                });
            }
            // Check the Activity fallback separately even on the API 35 job.
            app.onActivity(a -> {
                CounterActivity.Host h = a.host;
                int feedback = h.feedbackRequests;
                h.screen.setHapticFeedbackEnabled(false);
                assertFalse(h.hasHaptics());
                assertTrue(h.toolbar.preview.performClick() && h.flush());
                a.onBackPressed();
                assertTrue(h.flush());
                assertNull(h.detail);
                assertEquals(4, h.stat(h.generation, 49));
                assertEquals(4, h.stat(h.generation, 50));
                assertEquals(feedback, h.feedbackRequests);
            });
        }
    }
}
