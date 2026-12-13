package lab.fluxion.basis;

import static org.junit.Assert.*;
import static lab.fluxion.basis.NavigationJourney.N1;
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
        int calls, mask, pulses;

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
                int permille, int commands, int page, int transaction, double progress, String excerpt) {
            calls++;
            mask |= commands;
            return super.applyEditors(reordered, changes, values, paragraph, permille,
                    commands, page, transaction, progress, excerpt);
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

    private static void run(Host app, int cap) {
        FrameLayout root = new FrameLayout(app.screen.getContext());
        app.screen.addView(root, 780, 1688);
        layout(root);
        Replay h = new Replay(root, cap);
        EditorColumn list = null;
        View[] rows = new View[16];
        ArticleDetail live = null;
        ArticleDetail.PredictiveBack gesture = null;
        for (int i = 0; i < N1.length; i++) {
            int op = N1[i][0];
            h.calls = h.mask = 0;
            if (op == -2) {
                h.stop();
                assertFalse(h.pending);
                assertNull(h.detail);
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
                Log.i("Basis", "N1 exit cap=" + cap + " clean=1 retired=" + h.retired + " feedback=" + h.pulses);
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
                case ArticleDetail.START:
                    gesture.onBackStarted(new BackEvent(0, 200, 0, BackEvent.EDGE_LEFT));
                    break;
                case ArticleDetail.PROGRESS:
                    gesture.onBackProgressed(new BackEvent(390, 200, N1[i][2] / 100f, BackEvent.EDGE_LEFT));
                    break;
                case ArticleDetail.CANCEL: gesture.onBackCancelled(); break;
                case ArticleDetail.COMMIT: gesture.onBackInvoked(); break;
                case -1: break;
                default: fail("Unknown input " + op);
            }
            assertTrue(h.flush());
            layout(root);
            if (list == null) {
                list = h.editors;
                assertEquals(rows.length, list.getChildCount());
                for (int j = 0; j < rows.length; j++) rows[j] = list.getChildAt(j);
            }
            assertSame(list, h.editors);
            assertEquals(rows.length, list.mounts);
            assertEquals(0, list.removals);
            for (int j = 0; j < rows.length; j++) assertSame(rows[j], list.getChildAt(j));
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
                assertSame(gesture, d.system);
                assertSame(d, gesture.target.get());
                assertEquals(5, root.getChildCount());
                assertSame(d, root.getChildAt(4));
                assertSame(root.findOnBackInvokedDispatcher(), d.findOnBackInvokedDispatcher());
                assertSame(d.sheet, d.getChildAt(0));
                assertEquals(1, d.getChildCount());
                assertEquals(2, d.sheet.getChildCount());
                assertSame(d.back, d.sheet.getChildAt(0));
                assertSame(d.excerpt, d.sheet.getChildAt(1));
                assertTrue(d.back.hasOnClickListeners());
                assertTrue(d.back.isShown());
                assertEquals("返回列表", d.back.getText().toString());
                assertEquals("行1·5", d.excerpt.getText().toString());
                assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                        h.column.getImportantForAccessibility());
                assertEquals(d.transaction, h.stat(h.generation, 54));
                assertFalse(h.documentInput(DocumentToolbar.ACTIVATE));
                touch(root, MotionEvent.ACTION_DOWN, 80, 228);
                touch(root, MotionEvent.ACTION_CANCEL, 80, 228);
                assertFalse(h.pending);
            } else {
                assertEquals(4, root.getChildCount());
                assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO, h.column.getImportantForAccessibility());
                if (live != null) {
                    assertNull(live.getParent());
                    assertNull(live.owner.get());
                    assertNull(gesture.target.get());
                    assertFalse(live.back.hasOnClickListeners());
                    assertFalse(live.back.performClick());
                    gesture.onBackInvoked();
                    assertFalse(h.pending);
                }
            }
            String page = d == null ? "0,0,0,0,0" : d.page + "," + d.transaction + "," +
                    Math.round(d.progress * 100) + "," + Math.round(d.sheet.getX() / h.scale) + "," + d.excerpt.length();
            Log.i("Basis", "N1 frame cap=" + cap + " step=" + i + " op=" + op + " calls=" + h.calls
                    + " mask=" + h.mask + " flags=" + h.toolbar.flags() + " page=" + page
                    + " feedback=" + h.pulses + " offset=" + Math.round(h.column.getScrollY() / h.scale)
                    + " row=" + h.stats(1000, 13) + " work=" + h.stats(0, 57)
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
                run(a.host, 0);
                run(a.host, 1);
            });
        }
    }
}
