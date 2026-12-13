package lab.fluxion.basis;

import static org.junit.Assert.*;
import static lab.fluxion.basis.NavigationJourney.N1;
import static lab.fluxion.basis.NavigationJourney.N2;
import android.view.accessibility.AccessibilityNodeInfo;
import android.widget.Button;
import android.content.res.Configuration;
import android.os.SystemClock;
import android.util.Log;
import android.view.MotionEvent;
import android.view.View;
import android.widget.FrameLayout;
import android.window.BackEvent;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import java.util.StringJoiner;
import lab.fluxion.basis.CounterActivity.Host;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public final class NavigationTest {
    static final class Replay extends Host {
        final boolean capable;
        int calls, mask, pulses, announcements;
        Button focusTarget;

        @Override void announceNavigation(Button target) {
            focusTarget = target;
            announcements++;
            super.announceNavigation(target);
        }

        Replay(FrameLayout screen, int cap) {
            super(screen);
            scale = 2;
            capable = cap == 1;
        }

        @Override Configuration configuration() {
            Configuration config = new Configuration(super.configuration());
            config.fontScale = 1;
            config.uiMode = Configuration.UI_MODE_NIGHT_NO;
            return config;
        }
        @Override boolean hasHaptics() { return capable; }
        @Override void playFeedback() { pulses++; }
        @Override boolean loadsSamplePicture() { return false; }
        @Override boolean applyEditors(boolean reordered, double[] changes, String[] values, int paragraph,
                int permille, int commands, int page, int drawerId, int transaction, double progress, String excerpt) {
            calls++;
            mask |= commands;
            return super.applyEditors(reordered, changes, values, paragraph, permille,
                    commands, page, drawerId, transaction, progress, excerpt);
        }

        String stats(int start, int count) {
            StringJoiner values = new StringJoiner(",");
            for (int i = 0; i < count; i++) values.add(Integer.toString(stat(generation, start + i)));
            return values.toString();
        }
    }

    static void layout(FrameLayout screen) {
        int w = screen.getWidth(), h = screen.getHeight();
        if (w == 0) {
            w = screen.getLayoutParams().width;
            h = screen.getLayoutParams().height;
        }
        screen.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY));
        screen.layout(0, 0, w, h);
    }

    static void touch(View target, int action, float x, float y) {
        long now = SystemClock.uptimeMillis();
        MotionEvent e = MotionEvent.obtain(now, now, action, x, y, 0);
        try { assertTrue(target.dispatchTouchEvent(e)); }
        finally { e.recycle(); }
    }

    private static void run(Host app, int cap, int[][] journey) {
        boolean modal = journey == N2;
        String group = modal ? "N2" : "N1";
        FrameLayout root = new FrameLayout(app.screen.getContext());
        app.screen.addView(root, 780, 1688);
        layout(root);
        Replay h = new Replay(root, cap);
        EditorColumn list = null;
        View[] rows = new View[17];
        int mounted = 16;
        ArticleDetail live = null, drawer = null;
        ArticleDetail.PredictiveBack gesture = null;
        for (int i = 0; i < journey.length; i++) {
            int op = journey[i][0];
            int id = journey[i][1];
            boolean vertical = modal && (id == 1 || id == 2);
            h.calls = h.mask = 0;
            if (op == -2) {
                h.stop();
                assertFalse(h.pending);
                assertNull(h.detail);
                assertNull(h.drawer);
                assertNull(h.editors);
                assertNull(h.toolbar);
                assertNull(list.owner.get());
                assertEquals(list.mounts, list.removals);
                assertEquals(0, root.getChildCount());
                assertEquals(0, h.resources.size());
                assertTrue(h.drawings.isEmpty());
                assertEquals(h.retired, h.measured);
                assertEquals(1, app.sessions());
                app.screen.removeView(root);
                Log.i("Basis", group + " exit cap=" + cap + " clean=1 retired=" + h.retired + " feedback=" + h.pulses);
                continue;
            }
            switch (op) {
                case 0:
                    h.generation = h.open(390, 844, h.scale);
                    assertTrue(h.editorViewport(h.generation, 390, 844, h.scale, 0, 47, 0, 34, 0));
                    break;
                case 4: case 5: case 6:
                    touch(root, op == 4 ? MotionEvent.ACTION_DOWN :
                            op == 5 ? MotionEvent.ACTION_CANCEL : MotionEvent.ACTION_UP,
                            h.toolbar.preview.getLeft() + 8, h.toolbar.preview.getTop() + 8);
                    break;
                case 3:
                    h.column.scrollTo(0, (int) Math.round(journey[i][2] * h.scale));
                    break;
                case DocumentToolbar.ACTIVATE:
                    assertTrue(h.toolbar.preview.performAccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK, null));
                    break;
                case ArticleDetail.OPEN_DRAWER:
                    assertTrue(live.openDrawer.performAccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK, null));
                    break;
                case -3:
                    assertTrue(h.top().back.performAccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK, null));
                    break;
                case ArticleDetail.START:
                case ArticleDetail.PROGRESS:
                case ArticleDetail.CANCEL:
                case ArticleDetail.COMMIT:
                    if (vertical) {
                        int action = op == ArticleDetail.START ? MotionEvent.ACTION_DOWN :
                                op == ArticleDetail.PROGRESS ? MotionEvent.ACTION_MOVE :
                                op == ArticleDetail.CANCEL ? MotionEvent.ACTION_CANCEL : MotionEvent.ACTION_UP;
                        int percent = journey[action == MotionEvent.ACTION_UP ? i-1 : i][2];
                        touch(root, action, 390, 1080 + 640 * percent / 100f);
                    } else {
                        ArticleDetail.PredictiveBack system = (ArticleDetail.PredictiveBack) h.top().system;
                        if (op == ArticleDetail.START)
                            system.onBackStarted(new BackEvent(0, 200, 0, BackEvent.EDGE_LEFT));
                        else if (op == ArticleDetail.PROGRESS)
                            system.onBackProgressed(new BackEvent(390, 200, journey[i][2] / 100f, BackEvent.EDGE_LEFT));
                        else if (op == ArticleDetail.CANCEL) {
                            system.onBackCancelled();
                            assertNull(system.target.get());
                            assertNotSame(system, h.top().system);
                            system.onBackInvoked();
                            if (h.drawer == null) gesture = (ArticleDetail.PredictiveBack) h.detail.system;
                        }
                        else system.onBackInvoked();
                    }
                    break;
                case -1: break;
                default: fail("Unknown input " + op);
            }
            assertTrue(h.flush());
            layout(root);
            if (list == null) {
                list = h.editors;
                for (int j = 0; j < mounted; j++) rows[j] = list.getChildAt(j);
            }
            if (op == 3) {
                assertEquals(1, ((EditorViewport) h.column).scrolls);
                rows[mounted] = list.getChildAt(mounted);
                mounted++;
            }
            assertSame(list, h.editors);
            assertEquals(mounted, list.getChildCount());
            assertEquals(mounted, list.mounts);
            assertEquals(0, list.removals);
            for (int j = 0; j < mounted; j++) assertSame(rows[j], list.getChildAt(j));
            assertEquals("行1·5", ((EditorColumn.Field) rows[0]).getText().toString());
            assertEquals(h.feedbackRequests, h.pulses);
            assertEquals(h.commits, h.stat(h.generation, 10));
            assertSame(h.column, root.getChildAt(0));
            assertSame(h.toolbar.title, root.getChildAt(1));
            assertSame(h.toolbar.preview, root.getChildAt(2));
            assertSame(h.toolbar.indicator, root.getChildAt(3));
            assertEquals(190, h.column.getTop());
            assertEquals(94, h.toolbar.preview.getTop());
            assertTrue(h.toolbar.preview.hasOnClickListeners());
            ArticleDetail d = h.detail;
            if (d != null) {
                if (live == null) {
                    live = d;
                    gesture = (ArticleDetail.PredictiveBack) d.system;
                }
                assertSame(live, d);
                assertEquals(h.drawer == null ? 5 : 6, root.getChildCount());
                assertSame(d, root.getChildAt(4));
                assertSame(root.findOnBackInvokedDispatcher(), d.findOnBackInvokedDispatcher());
                assertSame(d.sheet, d.getChildAt(0));
                assertEquals(1, d.getChildCount());
                assertEquals(3, d.sheet.getChildCount());
                assertSame(d.back, d.sheet.getChildAt(0));
                assertSame(d.openDrawer, d.sheet.getChildAt(1));
                assertSame(d.excerpt, d.sheet.getChildAt(2));
                assertTrue(d.openDrawer.hasOnClickListeners());
                assertEquals(d.back.getId(), d.openDrawer.getAccessibilityTraversalAfter());
                assertEquals(d.openDrawer.getId(), d.excerpt.getAccessibilityTraversalAfter());
                assertEquals("文章信息", d.openDrawer.getText().toString());
                assertTrue(d.back.hasOnClickListeners());
                assertTrue(d.back.isShown());
                assertEquals("返回列表", d.back.getText().toString());
                assertEquals("行1·5", d.excerpt.getText().toString());
                assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                        h.column.getImportantForAccessibility());
                assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                        h.toolbar.preview.getImportantForAccessibility());
                assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                        h.toolbar.title.getImportantForAccessibility());
                if (h.drawer != null) {
                    assertNull(d.system);
                    assertNull(gesture.target.get());
                    if (drawer == null) drawer = h.drawer;
                    assertSame(drawer, h.drawer);
                    assertSame(drawer, root.getChildAt(5));
                    assertSame(drawer, drawer.system.target.get());
                    assertSame(drawer.sheet, drawer.getChildAt(0));
                    assertEquals(1, drawer.getChildCount());
                    assertEquals(2, drawer.sheet.getChildCount());
                    assertSame(drawer.back, drawer.sheet.getChildAt(0));
                    assertSame(drawer.excerpt, drawer.sheet.getChildAt(1));
                    assertEquals(drawer.back.getId(), drawer.excerpt.getAccessibilityTraversalAfter());
                    assertTrue(drawer.back.hasOnClickListeners() && drawer.back.isShown() && drawer.back.isEnabled());
                    assertEquals(640, drawer.sheet.getHeight());
                    assertEquals("关闭抽屉", drawer.back.getText().toString());
                    assertEquals("文章信息\n行1·5", drawer.excerpt.getText().toString());
                    assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                            d.getImportantForAccessibility());
                    assertFalse(d.openDrawer.isEnabled() || d.back.isEnabled() || d.begin());
                    assertSame(drawer.back, h.focusTarget);
                    gesture.onBackInvoked();
                } else {
                    if (drawer != null) {
                        assertNull(drawer.owner.get());
                        assertNull(drawer.system);
                        assertNull(drawer.getParent());
                        assertFalse(drawer.back.hasOnClickListeners() || drawer.begin());
                        assertNotSame(gesture, d.system);
                        gesture.onBackInvoked();
                        gesture = (ArticleDetail.PredictiveBack) d.system;
                        drawer = null;
                    }
                    assertSame(gesture, d.system);
                    assertSame(d, gesture.target.get());
                    assertSame(h.stat(h.generation, 50) == 0 ? d.back : d.openDrawer, h.focusTarget);
                    assertTrue(d.back.isEnabled() && d.openDrawer.isEnabled());
                    assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_AUTO, d.getImportantForAccessibility());
                }
                assertEquals(h.top().transaction, h.stat(h.generation, 54));
                assertFalse(h.documentInput(DocumentToolbar.ACTIVATE));
                // A fresh DOWN would cancel the drag already held by the root.
                // Probe background hits only between complete touch streams.
                if (!vertical || h.top().transaction == 0) {
                    touch(root, MotionEvent.ACTION_DOWN, 80, 228);
                    touch(root, MotionEvent.ACTION_CANCEL, 80, 228);
                }
                assertFalse(h.pending);
            } else {
                assertEquals(4, root.getChildCount());
                assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO, h.column.getImportantForAccessibility());
                if (live != null) {
                    assertSame(h.toolbar.preview, h.focusTarget);
                    assertFalse(live.openDrawer.hasOnClickListeners());
                    assertNull(live.getParent());
                    assertNull(live.owner.get());
                    assertNull(gesture.target.get());
                    assertFalse(live.back.hasOnClickListeners());
                    assertFalse(live.back.performClick());
                    gesture.onBackInvoked();
                    assertFalse(h.pending);
                }
            }
            assertEquals(h.stat(h.generation, 48) + h.stat(h.generation, 50), h.announcements);
            String page = d == null ? "0,0,0,0,0" : d.page + "," + h.top().transaction + "," +
                    Math.round(h.top().progress * 100) + "," + Math.round(d.sheet.getX() / h.scale) + "," + d.excerpt.length();
            if (modal) page += drawer == null ? " drawer=0,0" :
                    " drawer=" + drawer.page + "," + Math.round((drawer.sheet.getY() - 1048) / h.scale);
            Log.i("Basis", group + " frame cap=" + cap + " step=" + i + " op=" + op + " calls=" + h.calls
                    + " mask=" + h.mask + " flags=" + h.toolbar.flags() + " page=" + page
                    + " feedback=" + h.pulses + " offset=" + Math.round(h.column.getScrollY() / h.scale)
                    + " row=" + h.stats(1000, 13) + " work=" + h.stats(0, modal ? 59 : 57)
                    + " native=" + h.measured + "," + list.frameWrites + "," + list.updates + ","
                    + h.backDecisions + "," + (list.measures + h.toolbar.measures())
                    + "," + (list.layouts + h.toolbar.layouts()));
        }
    }

    @Test public void navigation() {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            boolean[] ready = {false};
            long until = SystemClock.uptimeMillis() + 10000;
            do {
                app.onActivity(a -> ready[0] = a.host != null && a.host.shownImage != null && a.hasWindowFocus());
                if (!ready[0]) SystemClock.sleep(25);
            } while (!ready[0] && SystemClock.uptimeMillis() < until);
            assertTrue(ready[0]);
            app.onActivity(a -> {
                for (int[][] trace : new int[][][]{N1, N2}) {
                    run(a.host, 0, trace);
                    run(a.host, 1, trace);
                }
            });
        }
    }
}
