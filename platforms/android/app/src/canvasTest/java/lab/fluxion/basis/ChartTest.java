package lab.fluxion.basis;

import static org.junit.Assert.*;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.os.SystemClock;
import android.util.Log;
import android.view.InputDevice;
import android.view.MotionEvent;
import android.view.View;
import android.widget.FrameLayout;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import java.util.StringJoiner;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public final class ChartTest {
    private static final String NONE = "0,0,0,0";
    private static final class Replay extends CounterActivity.Host {
        int calls;
        boolean refuse;
        String damage = NONE;

        Replay(FrameLayout screen) { super(screen); }

        @Override boolean applyCanvas(int tag, int count, double[] frame) {
            calls++;
            assertEquals(65538, tag);
            assertEquals(1, count);
            damage = Math.round(frame[7])+","+Math.round(frame[8])+","+Math.round(frame[9])+","+Math.round(frame[10]);
            return !refuse && super.applyCanvas(tag, count, frame);
        }

        void layout() {
            int exact = View.MeasureSpec.EXACTLY;
            screen.measure(View.MeasureSpec.makeMeasureSpec(screen.getWidth(), exact),
                    View.MeasureSpec.makeMeasureSpec(screen.getHeight(), exact));
            screen.layout(0, 0, screen.getWidth(), screen.getHeight());
        }
    }

    // Dispatch from the page, so Android's actual parent interception and
    // child-coordinate conversion run before the callback is inspected.
    private static void touch(CounterActivity.Host h, int action, int pointer, int x, int y) {
        Chart chart = h.chart;
        MotionEvent.PointerProperties prop = new MotionEvent.PointerProperties();
        prop.id = pointer;
        prop.toolType = MotionEvent.TOOL_TYPE_FINGER;
        MotionEvent.PointerCoords coords = new MotionEvent.PointerCoords();
        coords.x = chart.getLeft() + chart.getWidth()*x/256f;
        coords.y = chart.getTop() + chart.getHeight()*y/160f - h.chartPage.getScrollY();
        long now = SystemClock.uptimeMillis();
        MotionEvent event = MotionEvent.obtain(now, now, action, 1,
                new MotionEvent.PointerProperties[]{prop}, new MotionEvent.PointerCoords[]{coords},
                0, 0, 1, 1, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0);
        try { assertTrue(h.screen.dispatchTouchEvent(event)); }
        finally { event.recycle(); }
    }

    private static void pixels(Chart chart, int y) {
        int w = chart.getWidth(), h = chart.getHeight();
        Bitmap expected = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(expected);
        c.drawColor(0xffeaf1fa);
        Paint p = new Paint(0);
        p.setColor(0xff93abc9);
        c.drawRect(Math.round(62*w/256f), Math.round(8*h/160f),
                Math.round(66*w/256f), Math.round(152*h/160f), p);
        p.setColor(0xff1768ea);
        c.drawRect(Math.round(52*w/256f), Math.round((y-12)*h/160f),
                Math.round(76*w/256f), Math.round((y+12)*h/160f), p);
        assertTrue(expected.sameAs(chart.image));
        Bitmap drawn = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        chart.draw(new Canvas(drawn));
        assertTrue(expected.sameAs(drawn));
        assertEquals(0xff1768ea, drawn.getPixel(w/4, h*y/160));
    }

    private static void ready(ActivityScenario<CounterActivity> app) {
        boolean[] ready = {false};
        long until = SystemClock.uptimeMillis() + 10000;
        do {
            app.onActivity(a -> ready[0] = a.host != null && a.host.chart != null
                    && a.host.chart.isLaidOut() && a.hasWindowFocus());
            if (ready[0]) return;
            SystemClock.sleep(25);
        } while (SystemClock.uptimeMillis() < until);
        fail("Missing ordinary chart");
    }

    @Test public void gestures() {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            ready(app);
            app.onActivity(a -> {
                CounterActivity.Host h = a.host;
                Chart.Page page = h.chartPage;
                assertTrue(page.canScrollVertically(1));
                assertEquals(1, h.sessions());
                touch(h, MotionEvent.ACTION_DOWN, 7, 64, 80);
                touch(h, MotionEvent.ACTION_MOVE, 7, 64, 64);
                touch(h, MotionEvent.ACTION_MOVE, 7, 64, 48);
                assertTrue(page.protectedStream);
                assertEquals(0, page.getScrollY());
                touch(h, MotionEvent.ACTION_UP, 7, 64, 48);
                assertFalse(page.protectedStream);
                assertTrue(h.flush());
                pixels(h.chart, 48);
                touch(h, MotionEvent.ACTION_DOWN, 7, 128, 144);
                assertFalse(page.protectedStream);
                touch(h, MotionEvent.ACTION_MOVE, 7, 128, 96);
                touch(h, MotionEvent.ACTION_MOVE, 7, 128, 48);
                assertTrue(page.getScrollY() > 0);
                touch(h, MotionEvent.ACTION_CANCEL, 7, 128, 48);
                assertEquals(0, h.chart.contacts());
                assertEquals(0, h.stat(h.generation, 18));
            });
        }
    }

    @Test public void journey() {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            ready(app);
            app.onActivity(a -> {
                FrameLayout screen = new FrameLayout(a);
                FrameLayout base = a.host.screen;
                base.addView(screen);
                screen.layout(0, 0, base.getWidth(), base.getHeight());
                Replay h = new Replay(screen);
                int before = h.sessions();
                h.start();
                h.layout();
                Chart chart = h.chart;
                Chart.Page page = h.chartPage;
                assertSame(screen, page.getParent());
                assertSame(page.getChildAt(0), chart.getParent());
                assertTrue(chart.isShown());
                int width = page.getWidth(), height = page.getHeight();
                View content = page.getChildAt(0);
                Log.i("Basis", "ChartE1 geometry "+width+" "+height+" "+h.scale+" "+content.getWidth()+" "
                        +content.getHeight()+" "+chart.getLeft()+" "+chart.getTop()+" "+chart.getRight()+" "+chart.getBottom());
                int step = 0;
                int[] actions = {0, MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE,
                        MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL};
                for (int[] row : CanvasJourney.E1) {
                    int kind = row[0], pointer = row[1], x = row[2], y = row[3], tick = row[4];
                    if (kind > 0) {
                        touch(h, actions[kind], pointer, x, y);
                        Log.i("Basis", "ChartE1 input "+step+" "+pointer+" "+kind+" "+x+" "+y+" "+chart.lastFlags
                                +" "+h.stat(h.generation,18)+" "+h.stat(h.generation,19)+" "
                                +h.stat(h.generation,23+kind)+" "+(page.protectedStream ? 1 : 0));
                        assertEquals(kind <= 2 ? 7 : 1, chart.lastFlags);
                        assertEquals(kind <= 2, page.protectedStream);
                    } else if (kind == -1) page.scrollTo(0, (int)Math.round(y*h.scale));
                    if (tick == 0) continue;
                    h.refuse = tick == 2;
                    if (step > 0) assertEquals(!h.refuse, h.flush());
                    h.layout();
                    assertSame(chart, h.chart);
                    int shown = step < 3 ? 80 : step < 5 ? 64 : 48;
                    pixels(chart, shown);
                    int[] point = new int[2], origin = new int[2];
                    chart.getLocationInWindow(point);
                    screen.getLocationInWindow(origin);
                    int center = point[1]-origin[1]+Math.round(chart.getHeight()*shown/160f);
                    StringJoiner stats = new StringJoiner(",");
                    for (int f = 0; f < 31; ++f) stats.add(Integer.toString(h.stat(h.generation, f)));
                    Log.i("Basis", "ChartE1 frame "+step+" "+h.calls+" "+h.commits+" "+shown+" "+page.getScrollY()
                            +" "+center+" "+h.measured+" "+stats+" "+chart.presentations+" "+chart.measures+" "
                            +chart.layouts+" "+h.damage+" "+chart.getWidth()*chart.getHeight());
                    h.calls = 0;
                    h.damage = NONE;
                    step++;
                }
                int old = h.generation;
                h.stop();
                assertEquals(before, h.sessions());
                assertEquals(-1, h.chartInput(old,65538,7,1,64,48));
                assertFalse(h.pending);
                assertEquals(0, chart.contacts());
                assertEquals(0, h.resources.size());
                assertNull(chart.image);
                assertNull(chart.getParent());
                assertNull(page.getParent());
                assertNull(h.chart);
                assertNull(h.chartPage);
                base.removeView(screen);
                Log.i("Basis", "ChartE1 exit "+step+" clean=1");
            });
        }
    }
}
