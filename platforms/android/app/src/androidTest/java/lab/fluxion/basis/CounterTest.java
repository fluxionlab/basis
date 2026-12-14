package lab.fluxion.basis;

import static org.junit.Assert.*;

import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Rect;
import android.os.Looper;
import android.os.SystemClock;
import android.text.Layout;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.util.Log;
import android.view.MotionEvent;
import android.view.View;
import android.widget.Button;
import android.widget.FrameLayout;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import java.util.Arrays;
import java.util.function.Predicate;
import lab.fluxion.basis.CounterActivity.Host;
import lab.fluxion.basis.CounterActivity.Label;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public final class CounterTest {
    private static void await(ActivityScenario<CounterActivity> scenario, Predicate<Host> condition) {
        long until = SystemClock.uptimeMillis() + 10000;
        boolean[] ready = {false};
        do {
            scenario.onActivity(a -> ready[0] = a.host != null && condition.test(a.host));
            if (ready[0]) return;
            SystemClock.sleep(16);
        } while (SystemClock.uptimeMillis() < until);
        fail("Missing scheduled frame or draw");
    }

    private static StaticLayout expected(String text, double scale, boolean tinted) {
        TextPaint paint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        paint.setTextSize((float) (36 * scale));
        paint.setColor(tinted ? Color.BLUE : Color.BLACK);
        int width = Math.max(1, (int) Math.ceil(Layout.getDesiredWidth(text, paint)));
        return StaticLayout.Builder.obtain(text, 0, text.length(), paint, width).build();
    }

    private static Bitmap raster(Label label, StaticLayout reference) {
        Bitmap image = Bitmap.createBitmap(label.getWidth(), label.getHeight(), Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(image);
        if (reference == null) label.draw(canvas);
        else reference.draw(canvas);
        return image;
    }

    private static void checkViews(Host h, String value, boolean tinted) {
        Label label = h.label;
        Button button = h.button;
        assertSame(h.screen.getChildAt(0), h.column);
        assertEquals(2, h.column.getChildCount());
        assertSame(label, h.column.getChildAt(0));
        assertSame(button, h.column.getChildAt(1));
        assertTrue(button.hasOnClickListeners());
        assertTrue(button.isEnabled() && button.isClickable() && button.getGlobalVisibleRect(new Rect()));
        assertTrue(label.getGlobalVisibleRect(new Rect()));
        assertEquals(1, h.pool.size());
        assertSame(label.paragraph, h.pool.valueAt(0));
        assertEquals(value, label.paragraph.getText().toString());
        assertEquals(value, label.getContentDescription().toString());
        StaticLayout reference = expected(value, h.scale, tinted);
        int width = h.screen.getWidth(), height = h.screen.getHeight();
        assertEquals(width, h.column.getWidth());
        assertEquals(height, h.column.getHeight());
        assertEquals(Math.round((width - reference.getWidth()) / 2.0), label.getLeft());
        assertEquals(Math.round((width + reference.getWidth()) / 2.0), label.getRight());
        assertEquals(Math.round((height - reference.getHeight() - 56 * h.scale) / 2), label.getTop());
        assertEquals(label.getTop() + reference.getHeight(), label.getBottom());
        assertEquals(label.getBottom(), button.getTop());
        assertEquals(Math.round((height + reference.getHeight() + 56 * h.scale) / 2), button.getBottom());
        assertEquals(Math.round((width - 160 * h.scale) / 2), button.getLeft());
        assertEquals(Math.round((width + 160 * h.scale) / 2), button.getRight());

        Bitmap drawn = raster(label, null);
        assertTrue(drawn.sameAs(raster(label, reference)));
        assertFalse(drawn.sameAs(raster(label, expected(value, h.scale, !tinted))));
        String stale = "0".equals(value) ? "1" : "0";
        assertFalse(drawn.sameAs(raster(label, expected(stale, h.scale, tinted))));
    }

    @Test public void nativeButton() {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            await(app, h -> h.label.draws > 0);
            Object[] views = new Object[3];
            app.onActivity(a -> {
                assertSame(Looper.getMainLooper(), Looper.myLooper());
                views[0] = a.host.column;
                views[1] = a.host.label;
                views[2] = a.host.button;
            });
            for (int row = 0; row < Journey.ROWS.length; ++row) {
                final int index = row;
                int[] step = Journey.ROWS[row];
                int[] before = new int[6];
                StaticLayout[] previous = new StaticLayout[1];
                app.onActivity(a -> {
                    Host h = a.host;
                    before[0] = h.label.draws;
                    before[1] = h.label.layouts;
                    before[2] = h.label.measures;
                    before[3] = h.stat(h.generation, 5);
                    before[4] = h.stat(h.generation, 6);
                    before[5] = h.writes;
                    previous[0] = h.label.paragraph;
                    switch (step[0]) {
                        case 0: assertTrue(h.flush()); break;
                        case 1: assertTrue(h.button.performClick()); break;
                        case 2: h.event(3, null); break;
                        case 3:
                            assertTrue(h.button.performClick());
                            assertTrue(h.button.performClick());
                            break;
                        default: fail("Unknown action");
                    }
                    assertEquals(step[0] != 0, h.pending);
                    assertEquals(step[4], h.commits + (h.pending ? 1 : 0));
                    assertEquals(before[0], h.label.draws);
                });
                if (step[0] != 0) await(app, h -> !h.pending && h.label.draws > before[0]);
                app.onActivity(a -> {
                    Host h = a.host;
                    assertSame(views[0], h.column);
                    assertSame(views[1], h.label);
                    assertSame(views[2], h.button);
                    int[] stats = new int[17];
                    for (int i = 0; i < stats.length; i++) stats[i] = h.stat(h.generation, i);
                    if (step[0] == 0 || step[0] == 2) {
                        assertSame(previous[0], h.label.paragraph);
                        assertEquals(before[1], h.label.layouts);
                        assertEquals(before[2], h.label.measures);
                        assertEquals(before[3], stats[5]);
                        assertEquals(before[4], stats[6]);
                        assertEquals(before[5], h.writes);
                    } else assertNotSame(previous[0], h.label.paragraph);
                    assertEquals(1, stats[0]);
                    assertEquals(step[3], stats[1]);
                    assertEquals(step[5], stats[2]);
                    assertEquals(step[6], stats[3]);
                    assertEquals(step[5], stats[4]);
                    assertEquals(h.writes, stats[7]);
                    assertEquals(step[4] + 2, stats[8]);
                    assertEquals(32 * step[4] + 48 * stats[8], stats[9]);
                    assertEquals(step[4], stats[10]);
                    assertEquals(3, stats[14]);
                    assertEquals(0, stats[15]);
                    assertEquals(0, stats[16]);
                    assertEquals(step[4], h.commits);
                    assertEquals(step[5], h.measured);
                    assertEquals(h.measured - 1, h.retired);
                    assertEquals(step[6] - 1, h.inks);
                    String value = Integer.toString(step[BuildConfig.ROOT]);
                    String vector = Arrays.toString(stats).replace(" ", "");
                    Log.i("Basis", "Basis trace root=" + BuildConfig.ROOT + " step=" + index
                            + " text=" + value + " measures=" + h.measured + " layouts=" + h.label.layouts
                            + " draws=" + h.label.draws + " stats=" + vector.substring(1, vector.length() - 1)
                            + " nativeMeasures=" + h.label.measures);
                    checkViews(h, value, step[6] == 2);
                });
            }
            app.onActivity(a -> {
                Host h = a.host;
                long now = SystemClock.uptimeMillis();
                MotionEvent cancel = MotionEvent.obtain(now, now, MotionEvent.ACTION_CANCEL, 1, 1, 0);
                h.button.dispatchTouchEvent(cancel);
                cancel.recycle();
                assertTrue(h.pending);
            });
            await(app, h -> !h.pending);
            app.onActivity(a -> {
                Host h = a.host;
                assertEquals(5, h.stat(h.generation, 1));
                assertEquals(4, h.commits);
                assertTrue(h.button.performClick());
                assertEquals(1, h.stat(h.generation, 16));
                h.stop();
                assertFalse(h.pending);
                assertNull(((Label) views[1]).paragraph);
                assertNull(((Label) views[1]).getParent());
                assertFalse(((Button) views[2]).hasOnClickListeners());
                assertNull(((Button) views[2]).getParent());
                assertEquals(0, h.screen.getChildCount());
            });
        }
    }

    @Test public void rejectAndRetire() {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            await(app, h -> h.label.draws > 0);
            app.onActivity(a -> {
                Host first = a.host;
                FrameLayout screen = first.screen;
                int gen = first.generation;
                String text = "A\0\uD83D\uDE00";
                assertFalse(first.send(gen + 1, 1, null));
                assertFalse(first.send(gen, 0, null));
                assertFalse(first.send(gen, 4, new String(new char[65])));
                assertEquals(0, first.stat(gen, 1));
                assertTrue(first.send(gen, 4, text));
                assertTrue(first.flush());
                assertEquals(text, first.label.paragraph.getText().toString());
                first.stop();
                for (int i = 0; i < 10; i++) {
                    FaultHost host = new FaultHost(screen);
                    host.start();
                    host.reject = true;
                    assertFalse(host.send(gen, 1, null));
                    StaticLayout shown = host.label.paragraph;
                    assertTrue(host.send(host.generation, 1, null));
                    for (int attempt = 0; attempt < 2; attempt++) {
                        assertFalse(host.flush());
                        assertSame(shown, host.label.paragraph);
                        assertEquals(1, host.commits);
                        assertEquals(1, host.stat(host.generation, 10));
                        assertEquals(1, host.retired);
                        assertEquals(0, host.freed);
                        assertEquals(2, host.resources.size());
                        assertTrue(host.pending);
                    }
                    host.reject = false;
                    assertTrue(host.flush());
                    assertEquals(2, host.commits);
                    assertSame(host.pool.get(2), host.label.paragraph);
                    assertEquals(Integer.toString(Journey.ROWS[2][BuildConfig.ROOT]),
                            host.label.paragraph.getText());
                    assertEquals(1, host.freed);
                    assertFalse(host.pending);
                    host.stop();
                    assertEquals(2, host.freed);
                    assertEquals(0, host.sessions());
                    assertEquals(0, screen.getChildCount());
                }
            });
        }
    }

    @Test public void recreate() {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            await(app, h -> h.label != null && h.label.draws > 0);
            Host[] old = new Host[1];
            int[] gen = new int[1];
            app.onActivity(a -> {
                Host h = a.host;
                old[0] = h;
                gen[0] = h.generation;
                assertTrue(h.button.performClick());
                assertTrue(h.event(3, null));
            });
            await(app, h -> h.commits == 2 && h.label.draws > 1);
            app.recreate();
            await(app, h -> h.label != null && h.label.draws > 0);
            app.onActivity(a -> {
                Host h = a.host;
                assertEquals(1, h.sessions());
                assertTrue(h.generation > gen[0]);
                assertEquals(0, old[0].generation);
                assertNull(old[0].column);
                assertFalse(old[0].pending);
                assertEquals(0, old[0].resources.size());
                assertFalse(old[0].send(gen[0], 1, null));
                assertEquals(1, h.stat(h.generation, 0));
                assertEquals(2, h.stat(h.generation, 1));
                assertEquals(1, h.measured);
                checkViews(h, Integer.toString(Journey.ROWS[2][BuildConfig.ROOT]), true);
            });
        }
    }

    static final class FaultHost extends Host {
        boolean reject;
        Runnable interrupt, attached;
        int calls;

        FaultHost(FrameLayout screen) { super(screen); }

        @Override boolean apply(int changed, int id, int ink, double[] boxes, int tag, int flags) {
            calls++;
            if (reject && (flags & 16) != 0) return false;
            if (!super.apply(changed, reject ? Integer.MAX_VALUE : id, ink, boxes, tag, flags))
                return false;
            if (attached != null) {
                attached.run();
                attached = null;
            }
            return true;
        }

        @Override boolean stageParagraph(StaticLayout next) {
            if (!super.stageParagraph(next)) return false;
            if (interrupt == null) return true;
            interrupt.run();
            interrupt = null;
            return false;
        }
    }

    @Test public void scheduledRecovery() {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            await(app, h -> h.label.draws > 0);
            app.onActivity(a -> {
                FrameLayout screen = a.host.screen;
                a.host.stop();
                FaultHost h = new FaultHost(screen);
                a.host = h;
                h.start();
                h.reject = true;
                assertTrue(h.button.performClick());
            });
            await(app, h -> ((FaultHost) h).calls >= 2);
            app.onActivity(a -> {
                FaultHost h = (FaultHost) a.host;
                assertTrue(h.pending);
                assertEquals(1, h.commits);
                assertEquals(2, h.measured);
                assertEquals(0, h.freed);
                assertEquals(2, h.resources.size());
                assertSame(h.resources.get(1), h.label.paragraph);
                assertSame(h.resources.get(2), h.pool.get(2));
                h.reject = false;
            });
            await(app, h -> h.commits == 2 && !h.pending && h.label.draws > 0);
            app.onActivity(a -> {
                Host h = a.host;
                assertEquals(1, h.freed);
                assertEquals(1, h.resources.size());
                assertEquals(1, h.stat(h.generation, 1));
                checkViews(h, Integer.toString(Journey.ROWS[2][BuildConfig.ROOT]), false);
            });
        }
    }

    // Independent viewports in one attached window. Run each replay in a
    // single UI callback so a display tick cannot interleave two test steps.
    private static void layout(FrameLayout screen, int width, int height) {
        screen.measure(View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY));
        screen.layout(0, 0, width, height);
    }

    private static FaultHost mount(FrameLayout root) {
        FrameLayout screen = new FrameLayout(root.getContext());
        root.addView(screen);
        FaultHost h = new FaultHost(screen);
        layout(screen, (int) Math.round(320 * h.scale), (int) Math.round(480 * h.scale));
        h.start();
        assertEquals(1, h.commits);
        return h;
    }

    private static void finish(FaultHost h) {
        int sessions = h.sessions();
        Label label = h.label;
        Button button = h.button;
        h.stop();
        assertEquals(sessions - 1, h.sessions());
        assertFalse(h.pending);
        assertNull(h.column);
        assertNull(h.title);
        if (label != null) {
            assertNull(label.paragraph);
            assertNull(label.getParent());
        }
        if (button != null) {
            assertNull(button.getParent());
            assertFalse(button.hasOnClickListeners());
        }
        assertEquals(0, h.screen.getChildCount());
        assertEquals(0, h.pool.size());
        assertEquals(h.drawings.size(), h.resources.size());
        ((FrameLayout) h.screen.getParent()).removeView(h.screen);
    }

    private static void event(Host h, int action) {
        switch (action) {
            case 0: break;
            case 1: assertTrue(h.button.performClick()); break;
            case 2:
                long now = SystemClock.uptimeMillis();
                MotionEvent cancel = MotionEvent.obtain(now, now, MotionEvent.ACTION_CANCEL, 1, 1, 0);
                h.button.dispatchTouchEvent(cancel);
                cancel.recycle();
                break;
            case -4: assertTrue(h.event(4, "B")); break;
            case 12: assertTrue(h.event(4, Integer.toString(Journey.ROWS[0][BuildConfig.ROOT]))); break;
            default: assertTrue(h.event(Math.abs(action), null)); break;
        }
    }

    private static void trace(FaultHost h, int path, int row) {
        layout(h.screen, h.screen.getWidth(), h.screen.getHeight());
        int[] stats = new int[17];
        for (int i = 0; i < stats.length; i++) stats[i] = h.stat(h.generation, i);
        assertEquals(1, stats[0]);
        assertEquals(h.commits, stats[10]);
        assertEquals(0, stats[15]);
        assertEquals(h.measured - h.retired, h.pool.size());
        Label label = h.label;
        if (label != null) {
            assertTrue(label.isShown());
            StaticLayout ref = expected(label.getContentDescription().toString(), h.scale, h.tinted);
            assertTrue(raster(label, null).sameAs(raster(label, ref)));
        }
        String vector = Arrays.toString(stats).replace(" ", "");
        Log.i("Basis", "Basis trace root=" + BuildConfig.ROOT + " path=" + path + " row=" + row
                + " measures=" + h.measured + " retired=" + h.retired + " freed=" + h.freed
                + " layouts=" + (label == null ? 0 : label.layouts)
                + " draws=" + (label == null ? 0 : label.draws)
                + " stats=" + vector.substring(1, vector.length() - 1)
                + " nativeMeasures=" + (label == null ? 0 : label.measures));
    }

    private static Rect box(View view) {
        return new Rect(view.getLeft(), view.getTop(), view.getRight(), view.getBottom());
    }

    private static void compare(FaultHost h, FaultHost r) {
        layout(r.screen, r.screen.getWidth(), r.screen.getHeight());
        assertEquals(box(r.column), box(h.column));
        assertEquals(r.column.getChildCount(), h.column.getChildCount());
        assertEquals(r.buttonTag, h.buttonTag);
        for (int i = 0; i < r.column.getChildCount(); i++) {
            View expected = r.column.getChildAt(i), actual = h.column.getChildAt(i);
            assertEquals(expected.getClass(), actual.getClass());
            assertEquals(expected.getVisibility(), actual.getVisibility());
            assertEquals(box(expected), box(actual));
        }
        if (r.button != null) assertEquals(r.button.getText(), h.button.getText());
        if (r.label != null) {
            assertEquals(r.label.getContentDescription(), h.label.getContentDescription());
            assertTrue(raster(h.label, null).sameAs(raster(r.label, null)));
        }
    }

    private static void visible(FaultHost h, int value, boolean blue) {
        assertEquals(Integer.toString(value), h.label.paragraph.getText().toString());
        assertEquals(h.label.paragraph.getText(), h.label.getContentDescription());
        assertEquals(blue, h.tinted);
        assertTrue(h.button.isShown());
        assertEquals(3, h.buttonTag);
        assertSame(h.label, h.column.getChildAt(0));
        assertSame(h.button, h.column.getChildAt(1));
        assertEquals(h.screen.getWidth(), h.column.getWidth());
        assertEquals(h.screen.getHeight(), h.column.getHeight());
        assertEquals(h.label.getBottom(), h.button.getTop());
    }

    private static void recovery(FrameLayout root, int retry, int[][] rows) {
        FaultHost h = mount(root), r = mount(root);
        View[] views = {h.column, h.label, h.button};
        int i = 0;
        for (int[] s : rows) {
            int calls = h.calls, solves = h.stat(h.generation, 4), writes = h.writes;
            StaticLayout previous = h.label.paragraph;
            h.reject = s[0] == 4;
            for (Host each : new Host[]{h, r}) {
                if (h.reject) { event(each, 1); event(each, 3); }
                else event(each, s[0] == 2 ? 3 : s[0]);
            }
            assertEquals(!h.reject, h.flush());
            assertTrue(r.flush());
            assertEquals(i == 2 ? 0 : 1, h.calls - calls);
            assertArrayEquals(views, new View[]{h.column, h.label, h.button});
            assertEquals(s[3], h.stat(h.generation, 1));
            assertEquals(s[4], h.commits);
            assertEquals(s[5], h.stat(h.generation, 2));
            assertEquals(s[6], h.stat(h.generation, 3));
            assertEquals(s[5], h.measured);
            assertEquals(h.retired - (h.reject ? 1 : 0), h.freed);
            if (h.reject || i == 2 || i == 3) {
                assertEquals(writes, h.writes);
                assertSame(previous, h.label.paragraph);
                if (!h.reject) assertEquals(solves, h.stat(h.generation, 4));
            }
            trace(h, 10 + retry, i);
            visible(h, s[BuildConfig.ROOT], i == 1 || i == 2);
            if (!h.reject) compare(h, r);
            i++;
        }
        finish(h);
        finish(r);
    }

    private static void interrupted(FrameLayout root) {
        FaultHost[] hosts = {mount(root), mount(root)}, refs = {mount(root), mount(root)};
        int i = 0;
        for (int[] s : Journey.INTERLEAVED) {
            int k = s[0], action = s[1];
            FaultHost h = hosts[k], r = refs[k], other = hosts[1-k];
            int calls = h.calls, peer = other.calls;
            if (action == 6) { finish(other); finish(refs[0]); }
            if (action == 4 || action == 1 || action == 6) {
                event(h, 1); event(r, 1);
                if (action == 4) { event(h, 3); event(r, 3); }
            } else assertTrue(action == 0 || action == 5);
            boolean abort = action == 4 || action == 5;
            StaticLayout shown = h.label.paragraph;
            if (abort) h.interrupt = () -> {
                assertNotSame(shown, h.label.paragraph);
                assertSame(h.pool.valueAt(0), h.label.paragraph);
                assertFalse(h.tinted);
                assertEquals(1, h.commits);
                assertFalse(h.flush());
                assertFalse(other.flush());
                if (action == 4) {
                    event(h, 1);
                    assertFalse(h.buttonEvent(h.generation, 3, 3, 1));
                    event(h, 2);
                    assertFalse(h.buttonEvent(other.generation, 3, 5, 1));
                }
            };
            assertEquals(!abort, h.flush());
            assertNull(h.interrupt);
            assertTrue(r.flush());
            if (action == 4) { event(r, 1); event(r, 2); }
            assertEquals(i == 4 ? 0 : 1, h.calls - calls);
            assertEquals(peer, other.calls);
            assertEquals(s[4], h.stat(h.generation, 1));
            assertEquals(s[5], h.commits);
            assertEquals(s[6], h.stat(h.generation, 16));
            assertEquals(h.retired - (abort ? 1 : 0), h.freed);
            trace(h, 2, i++);
            visible(h, s[1 + BuildConfig.ROOT], k == 0 && !abort);
            if (abort) assertSame(shown, h.label.paragraph);
            else compare(h, r);
        }
        finish(hosts[1]);
        finish(refs[1]);
    }

    private static void rotation(FrameLayout root) {
        FaultHost h = mount(root);
        int i = 0;
        for (int[] s : Journey.ROTATED) {
            int action = s[0], calls = h.calls;
            int width = (int) Math.round(s[5] * h.scale), height = (int) Math.round(s[6] * h.scale);
            if (action == 8) {
                FaultHost old = h;
                int gen = old.generation;
                StaticLayout late = old.label.paragraph;
                old.beginDraw(late);
                h = new FaultHost(old.screen);
                h.inherit(old);
                assertTrue(h.generation > gen);
                assertEquals(0, old.generation);
                assertEquals(old.measured, old.retired);
                assertNull(old.column);
                assertFalse(old.send(gen, 1, null));
                assertFalse(old.tick(gen));
                assertFalse(old.close(gen));
                assertTrue(h.flush());
                assertEquals(1, h.calls);
                assertEquals(1, h.measured);
                assertSame(h.pool.get(1), h.label.paragraph);
                assertNotSame(late, h.label.paragraph);
                assertFalse(h.buttonEvent(gen, 3, 3, 1));
                assertFalse(h.drawings.containsKey(late));
                old.endDraw(late);
                assertEquals(old.measured, old.freed);
            } else {
                if (action == 7) {
                    layout(h.screen, width, height);
                    h.resize();
                    assertTrue(h.pending);
                } else if (action == 4) {
                    event(h, 1); event(h, 3);
                } else {
                    assertTrue(action == 0 || action == 1);
                    event(h, action);
                }
                assertTrue(h.flush());
                assertEquals(action == 0 ? 0 : 1, h.calls - calls);
            }
            assertEquals(s[3], h.stat(h.generation, 1));
            assertEquals(s[4], h.commits);
            trace(h, 3, i++);
            visible(h, s[BuildConfig.ROOT], true);
            FaultHost r = mount(root);
            layout(r.screen, width, height);
            r.resize();
            event(r, 1); event(r, 3);
            if (action == 1) event(r, 1);
            assertTrue(r.flush());
            compare(h, r);
            finish(r);
        }
        finish(h);
    }

    private static void reattach(FrameLayout root) {
        FaultHost h = mount(root);
        event(h, 5); event(h, 10); event(h, 6);
        assertTrue(h.flush());
        for (int i = 0; i < 2; i++) {
            FaultHost next = new FaultHost(h.screen);
            next.inherit(h);
            assertFalse(next.send(next.generation, 1, null));
            boolean hidden = i == 0;
            next.attached = () -> {
                assertEquals(7, next.buttonTag);
                assertEquals(hidden, next.button.getVisibility() == View.GONE);
                assertSame(next.title, next.label.paragraph);
                assertFalse(next.buttonEvent(next.generation, 3, 0, 1));
                if (hidden) {
                    assertFalse(next.buttonEvent(next.generation, 7, 0, 1));
                    next.button.performClick();
                } else event(next, 1);
            };
            assertTrue(next.flush());
            assertNull(next.attached);
            assertEquals(i, next.stat(next.generation, 16));
            if (hidden) event(next, 7);
            assertTrue(next.flush());
            assertEquals(4 + i, next.stat(next.generation, 1));
            assertEquals(Integer.toString(Journey.ROWS[hidden ? 0 : 2][BuildConfig.ROOT]),
                    next.button.getText());
            assertSame(next.title, next.label.paragraph);
            h = next;
        }
        finish(h);
    }

    private static void topology(FrameLayout root) {
        FaultHost h = mount(root), r = mount(root);
        Button button = h.button;
        Label label = h.label;
        int i = 0;
        for (int[] s : Journey.TOPOLOGY) {
            int before = h.stat(h.generation, 8), calls = h.calls, writes = h.writes;
            h.reject = s[0] < 0;
            event(h, s[0]); event(r, s[0]);
            assertEquals(!h.reject, h.flush());
            assertTrue(r.flush());
            if (i == 0 || h.reject) assertEquals(writes, h.writes);
            assertEquals(s[6] == 0 ? 0 : 1, h.calls - calls);
            assertEquals(s[6], h.stat(h.generation, 8) - before);
            assertFalse(h.buttonEvent(h.generation, 3, 0, 1));
            assertFalse(h.buttonEvent(h.generation, 11, 0, 1));
            assertEquals(s[3], h.stat(h.generation, 1));
            assertEquals(s[4], h.commits);
            assertEquals(s[5], h.stat(h.generation, 14));
            assertSame(label, h.label);
            assertSame(s[1] == 0 ? null : button, h.button);
            assertEquals(s[1], h.buttonTag);
            if (s[1] == 0) {
                assertNull(button.getParent());
                assertFalse(button.hasOnClickListeners());
            }
            int order = 0;
            for (int j = 0; j < h.column.getChildCount(); j++) {
                View child = h.column.getChildAt(j);
                assertTrue(child == label || child == button);
                if (child.isShown()) order = order * 10 + (child == label ? 2 : 3);
            }
            assertEquals(s[2], order);
            if (order == 2) assertFalse(h.send(h.generation, 1, null));
            assertEquals(i >= 7, h.tinted);
            assertEquals(Integer.toString(Journey.ROWS[i == 0 ? 0 : 2][BuildConfig.ROOT]),
                    h.label.getContentDescription());
            trace(h, 4, i++);
            if (!h.reject) compare(h, r);
        }
        finish(h);
        finish(r);
    }

    private static void ownership(FrameLayout root) {
        FaultHost h = mount(root), r = mount(root);
        StaticLayout late = h.label.paragraph;
        int i = 0;
        for (int[] s : Journey.OWNERSHIP) {
            int calls = h.calls;
            h.reject = s[0] < 0;
            event(h, s[0]); event(r, s[0]);
            assertEquals(!h.reject, h.flush());
            assertTrue(r.flush());
            if (i == 0) {
                h.beginDraw(h.label.paragraph);
                h.beginDraw(h.title);
            }
            assertEquals(i == 2 ? 0 : 1, h.calls - calls);
            assertEquals(s[1], h.commits);
            assertEquals(s[2], h.measured);
            assertEquals(s[3], h.retired);
            assertEquals(s[4], h.freed);
            assertEquals(i + 1, h.stat(h.generation, 1));
            assertEquals(s[5], (h.label == null ? 0 : 1) + (h.title == null ? 0 : 1));
            assertSame(s[6] == 1 ? late : h.pool.get(s[6]), h.label == null ? null : h.label.paragraph);
            assertEquals(2, h.drawings.get(late).intValue());
            if (s[5] == 2) {
                assertSame(h.label.paragraph, h.title);
                assertEquals(h.title.getText(), h.button.getText());
            }
            trace(h, 5, i++);
            if (!h.reject) compare(h, r);
        }
        finish(h);
        finish(r);
        assertSame(late, h.resources.get(1));
        h.endDraw(late);
        assertEquals(2, h.freed);
        assertSame(late, h.resources.get(1));
        h.endDraw(late);
        assertEquals(3, h.freed);
        assertEquals(0, h.resources.size());
        assertTrue(h.drawings.isEmpty());
    }

    @Test public void captionRecovery() {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            await(app, h -> h.label.draws > 0);
            app.onActivity(a -> {
                FrameLayout root = a.host.screen;
                a.host.stop();
                int row = 0;
                for (int[] sample : Journey.CAPTIONS) {
                    String value = Character.toString((char) sample[0]);
                    FaultHost h = mount(root), r = mount(root);
                    Label label = h.label;
                    StaticLayout shown = label.paragraph;
                    h.reject = true;
                    for (Host host : new Host[]{h, r}) {
                        event(host, 1);
                        event(host, 3);
                    }
                    assertFalse(h.flush());
                    assertTrue(r.flush());
                    assertSame(shown, label.paragraph);
                    assertTrue(h.pending);
                    assertEquals(1, h.commits);
                    h.reject = false;
                    for (Host host : new Host[]{h, r}) {
                        assertTrue(host.event(4, value));
                        assertTrue(host.flush());
                    }
                    assertSame(label, h.label);
                    assertEquals(2, h.commits);
                    assertEquals(3, h.stat(h.generation, 1));
                    assertEquals(2, h.freed);
                    assertFalse(h.pending);
                    layout(h.screen, h.screen.getWidth(), h.screen.getHeight());
                    compare(h, r);
                    assertEquals(value, label.paragraph.getText().toString());
                    assertEquals(value, label.getContentDescription().toString());
                    assertEquals(Color.BLUE, label.paragraph.getPaint().getColor());
                    assertEquals(expected(value, h.scale, true).getWidth(), label.getWidth());
                    assertTrue(raster(label, null).sameAs(raster(label, expected(value, h.scale, true))));
                    assertTrue(h.flush());
                    assertEquals(3, h.calls);
                    assertFalse(h.pending);
                    for (Host host : new Host[]{h, r}) {
                        event(host, 10);
                        assertTrue(host.flush());
                    }
                    StaticLayout late = h.title;
                    assertSame(label.paragraph, late);
                    h.beginDraw(late);
                    FaultHost next = new FaultHost(h.screen);
                    next.inherit(h);
                    assertTrue(next.flush());
                    assertEquals(h.measured, h.retired);
                    assertEquals(2, h.freed);
                    assertNull(label.paragraph);
                    assertEquals(1, next.measured);
                    assertNotSame(late, next.label.paragraph);
                    assertSame(next.title, next.label.paragraph);
                    assertEquals(value, next.button.getText().toString());
                    layout(next.screen, next.screen.getWidth(), next.screen.getHeight());
                    compare(next, r);
                    h.endDraw(late);
                    assertEquals(3, h.freed);
                    int solves = next.stat(next.generation, 4), writes = next.writes;
                    event(next, 3);
                    assertTrue(next.flush());
                    assertFalse(next.tinted);
                    assertEquals(solves, next.stat(next.generation, 4));
                    assertEquals(writes, next.writes);
                    event(next, 1);
                    assertTrue(next.flush());
                    assertEquals(6, next.stat(next.generation, 1));
                    assertEquals(1, next.stat(next.generation, 0));
                    assertEquals(Integer.toString(Journey.RECOVERY[1][BuildConfig.ROOT]),
                            next.label.paragraph.getText().toString());
                    finish(r);
                    finish(next);
                    assertEquals(next.measured, next.freed);
                    Log.i("Basis", "FR03 root=" + BuildConfig.ROOT + " row=" + row++ + " unit=" + sample[0]);
                }
                assertEquals(0, a.host.sessions());
                assertEquals(0, root.getChildCount());
            });
        }
    }

    @Test public void replayRecovery() {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            await(app, h -> h.label.draws > 0);
            app.onActivity(a -> {
                FrameLayout root = a.host.screen;
                a.host.stop();
                recovery(root, 0, Journey.IDLE_RECOVERY);
                recovery(root, 1, Journey.RECOVERY);
                interrupted(root);
                rotation(root);
                reattach(root);
                topology(root);
                ownership(root);
                assertEquals(0, root.getChildCount());
                assertEquals(0, a.host.sessions());
            });
        }
    }
}
