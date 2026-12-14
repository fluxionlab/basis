package lab.fluxion.basis;

import static org.junit.Assert.*;
import android.graphics.Insets;
import android.graphics.drawable.BitmapDrawable;
import android.os.SystemClock;
import android.util.Log;
import android.view.WindowInsets;
import android.view.MotionEvent;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.window.BackEvent;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public final class ArticleTest {
    private static void gestures(CounterActivity.Host h, EditorColumn.Field field) {
        dock(h, 0);
        for (boolean modal : new boolean[]{false, true}) {
            // End a drag, confirm a predictive gesture, then send an unanimated
            // back during a touch. Each has its own freshly installed target.
            for (int route = 0; route < 3; route++) {
                int pulses = h.feedbackRequests, removed = h.stat(h.generation, 49);
                int starts = h.backDecisions;
                assertTrue(h.toolbar.preview.performClick() && h.flush());
                if (modal) assertTrue(h.detail.openDrawer.performClick() && h.flush());
                NavigationTest.layout(h.screen);
                ArticleDetail top = h.top();
                float extent = modal ? top.sheet.getHeight() : top.getWidth();
                float x = modal ? top.back.getRight() + 8 : 2;
                float y = modal ? top.sheet.getY() + 40 : top.back.getBottom() + 8;
                float half = extent * 0.5f;
                int offset = h.column.getScrollY();
                for (int i = 0; i < 5; ++i) {
                    float distance = half + (i < 2 ? 1 : i - 3);
                    float cross = i == 0 ? distance + 12 : 0;
                    float endX = x + (modal ? cross : distance), endY = y + (modal ? distance : cross);
                    NavigationTest.touch(h.screen, MotionEvent.ACTION_DOWN, x, y);
                    assertTrue(h.flush());
                    assertTrue(top.transaction > 0);
                    NavigationTest.touch(h.screen, MotionEvent.ACTION_MOVE,
                            i == 0 ? endX : x + (modal ? 0 : half),
                            i == 0 ? endY : y + (modal ? half : 0));
                    assertTrue(h.flush());
                    assertEquals(i == 0 ? 0 : 0.5, top.progress, 0.0001);
                    if (i == 4 && route != 0) {
                        ArticleDetail.PredictiveBack old = (ArticleDetail.PredictiveBack) top.system;
                        if (route == 1) {
                            old.onBackStarted(new BackEvent(0, y, 0, BackEvent.EDGE_LEFT));
                            old.onBackProgressed(new BackEvent(half, y, 0.75f, BackEvent.EDGE_LEFT));
                            NavigationTest.touch(h.screen, MotionEvent.ACTION_CANCEL, endX, endY);
                            assertTrue(h.flush());
                            assertEquals(0.75, top.progress, 0);
                            old.onBackCancelled();
                            assertTrue(h.flush());
                            assertSame(top, h.top());
                            assertEquals(0, top.transaction);
                            assertEquals(0, top.progress, 0);
                            assertEquals(pulses, h.feedbackRequests);
                            assertEquals(removed, h.stat(h.generation, 49));
                            ArticleDetail.PredictiveBack next = (ArticleDetail.PredictiveBack) top.system;
                            next.onBackStarted(new BackEvent(top.getWidth(), y, 0, BackEvent.EDGE_RIGHT));
                            next.onBackProgressed(new BackEvent(half, y, 0.25f, BackEvent.EDGE_RIGHT));
                            old.onBackInvoked();
                            old.onBackCancelled();
                            assertTrue(h.flush());
                            assertSame(top, h.top());
                            assertEquals(0.25, top.progress, 0);
                            next.onBackInvoked(); // explicit confirmation below half
                        } else {
                            old.onBackInvoked();
                            NavigationTest.touch(h.screen, MotionEvent.ACTION_CANCEL, endX, endY);
                        }
                    } else {
                        NavigationTest.touch(h.screen, i == 1 ? MotionEvent.ACTION_CANCEL : MotionEvent.ACTION_UP,
                                endX, endY);
                    }
                    assertTrue(h.flush());
                    int closed = i == 4 ? 1 : 0;
                    assertEquals(removed + closed, h.stat(h.generation, 49));
                    assertEquals(removed + closed, h.stat(h.generation, 50));
                    assertEquals(pulses + (h.hasHaptics() ? closed : 0), h.feedbackRequests);
                    assertEquals(offset, h.column.getScrollY());
                    if (closed == 0) {
                        assertSame(top, h.top());
                        assertEquals(0, top.transaction);
                        assertEquals(0, top.progress, 0);
                    }
                }
                assertNull(top.getParent());
                assertNull(h.drawer);
                if (modal) assertTrue(h.detail.back.performClick() && h.flush());
                assertNull(h.detail);
                assertTrue(field.isFocused());
                assertEquals(1, field.getSelectionStart());
                assertEquals(4, field.getSelectionEnd());
                assertEquals("行1·5好", field.getText().toString());
                Log.i("Basis", "Article back route=" + (route + (modal ? 3 : 0))
                        + " starts=" + (h.backDecisions - starts)
                        + " removed=" + (h.stat(h.generation, 49) - removed));
            }
        }
    }

    private static void coveredEdge(CounterActivity.Host h) {
        // Baseline, early cancel, covered cancel / short / long / missing
        // touch terminal, then predictive cancel / invoke / missing terminal.
        for (int i = 0; i < 9; ++i) {
            int pulses = h.feedbackRequests;
            int removed = h.stat(h.generation, 49), closed = h.stat(h.generation, 50);
            assertTrue(h.toolbar.preview.performClick() && h.flush());
            NavigationTest.layout(h.screen);
            ArticleDetail detail = h.detail;
            ArticleDetail.PredictiveBack old = (ArticleDetail.PredictiveBack) detail.system;
            assertTrue(detail.openDrawer.performClick());
            int decisions = h.backDecisions;
            if (i >= 6) old.onBackStarted(new BackEvent(0, 300, 0, BackEvent.EDGE_LEFT));
            else if (i != 0) NavigationTest.touch(h.screen, MotionEvent.ACTION_DOWN, 2, 300);
            if (i == 1) NavigationTest.touch(h.screen, MotionEvent.ACTION_CANCEL, 2, 300);
            assertEquals(decisions + (i == 0 ? 0 : 1), h.backDecisions);
            assertTrue(h.flush());
            NavigationTest.layout(h.screen);
            ArticleDetail drawer = h.drawer;
            assertNotNull(drawer);
            assertNull(old.target.get());
            if (i >= 2 && i <= 4)
                NavigationTest.touch(h.screen, i == 2 ? MotionEvent.ACTION_CANCEL : MotionEvent.ACTION_UP,
                        h.screen.getWidth() * (i == 4 ? 0.75f : 0.25f), 300);
            if (i == 6) old.onBackCancelled();
            if (i == 7) old.onBackInvoked();
            assertTrue(h.flush());
            assertSame(drawer, h.drawer);
            assertEquals(pulses, h.feedbackRequests);
            assertEquals(closed, h.stat(h.generation, 50));
            for (int pass = 1; pass <= 2; ++pass) {
                assertTrue(h.drawer.back.performClick() && h.flush());
                assertNull(h.drawer);
                assertSame(detail, h.detail);
                assertEquals(removed + pass, h.stat(h.generation, 49));
                if (pass == 1) {
                    old.onBackInvoked();
                    if (i == 5) NavigationTest.touch(h.screen, MotionEvent.ACTION_UP, h.screen.getWidth()-1, 300);
                    assertTrue(h.flush());
                    assertSame(detail, h.detail);
                    assertTrue(detail.openDrawer.performClick() && h.flush());
                    assertNotNull(h.drawer);
                    assertNotSame(drawer, h.drawer);
                }
            }
            assertTrue(detail.back.performClick() && h.flush());
            assertNull(h.detail);
            assertEquals(removed + 3, h.stat(h.generation, 49));
            assertEquals(closed + 3, h.stat(h.generation, 50));
            assertEquals(pulses + (h.hasHaptics() ? 3 : 0), h.feedbackRequests);
        }
    }

    private static void dock(CounterActivity.Host h, int height) {
        h.screen.dispatchApplyWindowInsets(new WindowInsets.Builder(h.screen.getRootWindowInsets())
                .setInsets(WindowInsets.Type.ime(), Insets.of(0, 0, 0, height))
                .setVisible(WindowInsets.Type.ime(), height > 0).build());
        assertTrue(h.flush());
        NavigationTest.layout(h.screen);
    }

    private static void keyboardDrawer(CounterActivity.Host h, EditorColumn.Field field) {
        int start = field.getSelectionStart(), end = field.getSelectionEnd();
        assertEquals(1, start);
        assertEquals(4, end);
        int[] heights = {0, (int) Math.round(224 * h.scale), (int) Math.round(340 * h.scale)};
        for (int i = 0; i < heights.length; ++i) {
            dock(h, heights[i]);
            int pulses = h.feedbackRequests, removed = h.stat(h.generation, 49);
            assertTrue(h.toolbar.preview.performClick() && h.flush());
            assertTrue(h.detail.openDrawer.performClick() && h.flush());
            NavigationTest.layout(h.screen);
            ArticleDetail drawer = h.drawer;
            for (int j = 0; j < heights.length; ++j) {
                int height = heights[(i+j)%3];
                if (j != 0) dock(h, height);
                assertSame(drawer, h.drawer);
                float y = drawer.sheet.getY();
                assertEquals(h.screen.getHeight() - height, drawer.sheet.getBottom());
                assertTrue(y + drawer.back.getBottom() <= h.column.getBottom());
                float x = drawer.back.getX() + drawer.back.getWidth() * 0.5f;
                float closeY = y + drawer.back.getY() + drawer.back.getHeight() * 0.5f;
                // Pressed state can be delayed. Observe delivery without consuming it.
                boolean[] hit = {false};
                drawer.back.setOnTouchListener((view, event) -> {
                    if (event.getActionMasked() == MotionEvent.ACTION_DOWN) hit[0] = true;
                    return false;
                });
                NavigationTest.touch(h.screen, MotionEvent.ACTION_DOWN, x, closeY);
                NavigationTest.touch(h.screen, MotionEvent.ACTION_CANCEL, x, closeY);
                drawer.back.setOnTouchListener(null);
                assertTrue(hit[0]);
                assertTrue(field.isFocused());
                float mid = drawer.getWidth() * 0.5f;
                float from = y + (float) (40 * h.scale);
                float distance = drawer.sheet.getHeight() * (j == 2 ? 0.75f : 0.25f);
                NavigationTest.touch(h.screen, MotionEvent.ACTION_DOWN, mid, from);
                assertTrue(h.flush());
                NavigationTest.touch(h.screen, MotionEvent.ACTION_MOVE, mid, from + distance);
                assertTrue(h.flush());
                assertEquals(y + distance, drawer.sheet.getY(), 0.5);
                NavigationTest.touch(h.screen, MotionEvent.ACTION_UP, mid, from + distance);
                assertTrue(h.flush());
                if (j != 2) {
                    assertSame(drawer, h.drawer);
                    assertEquals(y, drawer.sheet.getY(), 0.5);
                    assertEquals(pulses, h.feedbackRequests);
                }
            }
            assertNull(h.drawer);
            assertTrue(h.detail.back.performClick() && h.flush());
            assertNull(h.detail);
            assertEquals(removed + 2, h.stat(h.generation, 49));
            assertEquals(pulses + (h.hasHaptics() ? 2 : 0), h.feedbackRequests);
            assertSame(field, h.editors.getChildAt(0));
            assertTrue(field.isFocused());
            assertEquals("行1·5好", field.getText().toString());
            assertEquals(start, field.getSelectionStart());
            assertEquals(end, field.getSelectionEnd());
        }
    }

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
                first.setSelection(1, 4);
                assertTrue(h.flush());
                coveredEdge(h);
                keyboardDrawer(h, first);
                gestures(h, first);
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
