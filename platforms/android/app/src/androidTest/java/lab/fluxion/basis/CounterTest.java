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
        int width = (int) Math.ceil(Layout.getDesiredWidth(text, paint));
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
            for (int[] step : Journey.ROWS) {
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
                        case 0: assertTrue(h.tick(h.generation)); break;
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
                    Log.i("Basis", "root=" + BuildConfig.ROOT + " text=" + value + " stats="
                            + Arrays.toString(stats) + " measures=" + h.measured + " nativeMeasures="
                            + h.label.measures + " layouts=" + h.label.layouts + " draws=" + h.label.draws);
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
                assertTrue(first.tick(gen));
                assertEquals(text, first.label.paragraph.getText().toString());
                first.stop();
                for (int i = 0; i < 10; i++) {
                    Host host = new Host(screen) {
                        @Override boolean apply(int changed, int id, int ink, double[] boxes, int tag, int flags) {
                            return super.apply(changed, commits == 0 ? id : Integer.MAX_VALUE, ink, boxes, tag, flags);
                        }
                    };
                    host.start();
                    assertFalse(host.send(gen, 1, null));
                    StaticLayout shown = host.label.paragraph;
                    assertTrue(host.send(host.generation, 1, null));
                    assertFalse(host.tick(host.generation));
                    assertSame(shown, host.label.paragraph);
                    assertEquals(1, host.commits);
                    assertEquals(1, host.stat(host.generation, 10));
                    assertFalse(host.tick(host.generation));
                    host.stop();
                    assertEquals(0, screen.getChildCount());
                }
            });
        }
    }
}
