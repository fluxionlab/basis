package lab.fluxion.basis;

import static org.junit.Assert.*;
import android.graphics.Insets;
import android.graphics.drawable.BitmapDrawable;
import android.os.SystemClock;
import android.view.WindowInsets;
import android.view.MotionEvent;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public final class ArticleTest {
    @Test public void article() {
        // Run against the launcher Activity and the ordinary .so.
        CounterActivity.Host[] ready = new CounterActivity.Host[1];
        ArticleDetail[] closing = new ArticleDetail[1];
        ArticleDetail.SystemBack[] handle = new ArticleDetail.SystemBack[1];
        int[] pulses = new int[1];
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            long until = SystemClock.uptimeMillis() + 10000;
            do {
                app.onActivity(a -> {
                    CounterActivity.Host h = a.host;
                    if (h != null && h.shownImage != null && h.illustration.isLaidOut()
                            && h.toolbar.title.draws > 0 && a.hasWindowFocus()) ready[0] = h;
                });
                if (ready[0] != null) break;
                SystemClock.sleep(25);
            } while (SystemClock.uptimeMillis() < until);
            assertNotNull(ready[0]);
            app.onActivity(a -> {
                CounterActivity.Host h = a.host;
                assertSame(ready[0], h);
                assertEquals(1, h.backgroundDecodes);
                assertEquals(1, h.uiDeliveries);
                assertTrue(h.illustration.isShown());
                assertSame(h.shownImage, ((BitmapDrawable) h.illustration.getDrawable()).getBitmap());
                assertEquals(288, h.shownImage.getWidth());
                assertEquals(96, h.shownImage.getHeight());
                assertEquals(Math.round(96 * h.scale), h.illustration.getHeight());
                assertEquals("A中文🙂", h.toolbar.title.getContentDescription());
                assertEquals("预览", h.toolbar.preview.getText().toString());
                assertEquals("插图", h.illustration.getContentDescription());
                assertEquals(h.toolbar.preview.getId(), h.illustration.getAccessibilityTraversalAfter());
                Insets insets = h.screen.getRootWindowInsets().getInsets(
                        WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
                assertEquals(insets.top, h.toolbar.title.getTop());
                EditorColumn.Field first = (EditorColumn.Field) h.editors.getChildAt(0);
                assertEquals(1, first.key);
                assertEquals(h.illustration.getBottom(), first.getTop());
                assertEquals(h.illustration.getId(), first.getAccessibilityTraversalAfter());
                assertTrue(h.toolbar.preview.performClick());
                assertTrue(h.flush());
                assertEquals(1, h.stat(h.generation, 43)); // EDITOR_ACTIONS
                NavigationTest.layout(h.screen);
                ArticleDetail page = h.detail;
                assertNotNull(page);
                assertEquals(first.getText().toString(), page.excerpt.getText().toString());
                assertEquals(1, h.stat(h.generation, 53));
                assertTrue(page.back.isShown());
                assertSame(page, h.screen.getChildAt(h.screen.getChildCount() - 1));
                for (boolean commit : new boolean[]{false, true}) {
                    float width = h.screen.getWidth();
                    NavigationTest.touch(h.screen, MotionEvent.ACTION_DOWN, 2, 300);
                    assertTrue(h.flush());
                    NavigationTest.touch(h.screen, MotionEvent.ACTION_MOVE, 2 + width / 2, 300);
                    assertTrue(h.flush());
                    assertEquals(width / 2, page.sheet.getX(), 0.5);
                    NavigationTest.touch(h.screen, commit ? MotionEvent.ACTION_UP : MotionEvent.ACTION_CANCEL,
                            2 + width * 0.8f, 300);
                    assertTrue(h.flush());
                    if (!commit) {
                        assertSame(page, h.detail);
                        assertEquals(0, page.sheet.getX(), 0);
                    }
                }
                assertNull(h.detail);
                assertNull(page.getParent());
                assertEquals(1, h.stat(h.generation, 50));
                assertEquals(h.hasHaptics() ? 1 : 0, h.feedbackRequests);
                assertTrue(first.requestFocus());
                first.setSelection(first.length());
                InputConnection input = first.onCreateInputConnection(new EditorInfo());
                assertNotNull(input);
                assertTrue(input.commitText("好", 1));
                assertTrue(h.flush());
                assertEquals("行1·5好", first.getText().toString());
                assertEquals(5, h.stat(h.generation, 1012)); // EDITOR_ROW + EDITOR_LENGTH
                assertEquals(1, h.stat(h.generation, 0));
                assertEquals(1, h.uiDeliveries);
                assertTrue(h.toolbar.preview.performClick() && h.flush());
                NavigationTest.layout(h.screen);
                ArticleDetail retained = h.detail;
                assertTrue(retained.openDrawer.performClick() && h.flush());
                NavigationTest.layout(h.screen);
                assertTrue(h.drawer.back.isShown());
                assertTrue(h.drawer.back.performClick() && h.flush());
                assertNull(h.drawer);
                assertSame(retained, h.detail);
                assertTrue(retained.back.performClick() && h.flush());
                assertSame(first, h.editors.getChildAt(0));
                assertEquals(3, h.stat(h.generation, 50));
                // The ordinary Activity can be destroyed with a pending drag.
                assertTrue(h.toolbar.preview.performClick());
                assertTrue(h.flush());
                closing[0] = h.detail;
                handle[0] = closing[0].system;
                assertEquals(first.getText().toString(), closing[0].excerpt.getText().toString());
                assertTrue(closing[0].begin());
                assertTrue(closing[0].move(0.5));
                assertTrue(h.pending);
                pulses[0] = h.feedbackRequests;
            });
        }
        assertNull(closing[0].owner.get());
        assertNull(closing[0].getParent());
        assertNull(handle[0].target.get());
        assertFalse(closing[0].back.hasOnClickListeners());
        assertEquals(pulses[0], ready[0].feedbackRequests);
        assertEquals(0, ready[0].generation);
        assertNull(ready[0].shownImage);
        assertNull(ready[0].illustration);
        assertNull(ready[0].editors);
        assertFalse(ready[0].pending);
    }
}
