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
        String damage = NONE, boardDamage = "-";
        Chart overlap;
        int response;

        @Override int boardAction(int kind) {
            response = super.boardAction(kind);
            return response;
        }

        Replay(FrameLayout screen) { super(screen); }

        @Override boolean applyCanvas(int tag, int count, double[] frame,
                                      int boardTag, int boardCount, double[] sheet) {
            calls++;
            assertEquals(65538, tag);
            assertEquals(65539, boardTag);
            if (frame != null) {
                assertEquals(1, count);
                damage = Math.round(frame[7])+","+Math.round(frame[8])+","+Math.round(frame[9])+","+Math.round(frame[10]);
            }
            if (sheet != null) {
                int start = 7+boardCount*4;
                StringJoiner fields = new StringJoiner(",");
                fields.add(Integer.toString((sheet.length-start)/5));
                for (int i = 7; i < start; ++i) fields.add(Long.toString(Math.round(sheet[i])));
                boardDamage = fields.toString();
                if (overlap == null) overlap = new Chart(this, boardTag);
                double[] variant = sheet;
                int n = boardCount;
                if (boardCount == 1 && sheet[9] == 56) {
                    variant = new double[sheet.length+4];
                    System.arraycopy(sheet,0,variant,0,11);
                    variant[9] = 48;
                    System.arraycopy(new double[]{48,48,48,48},0,variant,11,4);
                    System.arraycopy(sheet,11,variant,15,sheet.length-11);
                    n = 2;
                }
                assertTrue(overlap.accepts(boardTag,n,variant));
                overlap.present(n,variant);
            }
            return !refuse && super.applyCanvas(tag,count,frame,boardTag,boardCount,sheet);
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
        touch(h, h.chart, action, pointer, x, y);
    }

    private static void touch(CounterActivity.Host h, Chart chart, int action, int pointer, int x, int y) {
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

    private static void boardPixels(Chart board, int step) {
        int w = board.image.getWidth(), h = board.image.getHeight();
        Bitmap expected = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(expected);
        Paint p = new Paint(0);
        if (step >= 1 && step <= 9) {
            p.setColor(0xff808080);
            c.drawRect(Math.round(8*w/256f), Math.round(16*h/160f),
                    Math.round(248*w/256f), Math.round(144*h/160f), p);
        }
        if ((step >= 2 && step <= 8) || step == 12) {
            int x = step < 4 || step == 12 ? 40 : 48;
            p.setColor(0x80ff0000);
            c.drawRect(Math.round(x*w/256f), Math.round(48*h/160f),
                    Math.round((x+48)*w/256f), Math.round(96*h/160f), p);
        }
        if (step >= 3 && step < 8) {
            int x = step < 5 ? 64 : 176;
            p.setColor(0x800000ff);
            c.drawRect(Math.round(x*w/256f), Math.round(64*h/160f),
                    Math.round((x+48)*w/256f), Math.round(112*h/160f), p);
        }
        assertTrue("full board at "+step, expected.sameAs(board.image));
        Bitmap shown = Bitmap.createBitmap(w,h,Bitmap.Config.ARGB_8888);
        if (board.getParent() == null) board.onDraw(new Canvas(shown));
        else board.draw(new Canvas(shown));
        assertTrue(expected.sameAs(shown));
        int sample = shown.getPixel(w*72/256,h/2);
        if (step == 10 || step == 11) assertEquals(0,sample);
        if (step == 12) assertEquals(0x80ff0000,sample);
        if (step == 3 || step == 4)
            assertTrue(android.graphics.Color.blue(sample) > android.graphics.Color.red(sample)
                    && android.graphics.Color.red(sample) > android.graphics.Color.green(sample));
        expected.recycle();
        shown.recycle();
    }

    @Test public void surfaceLoss() {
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
                assertEquals(1, h.boardAction(6));
                assertTrue(h.flush());
                h.layout();
                Chart board = h.board;
                Chart.Page page = h.chartPage;
                page.scrollTo(0, board.getTop());
                for (int phase = 0; phase < 3; ++phase) {
                    for (int end : new int[]{MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL}) {
                        for (int x : new int[]{56, 140}) {
                            int calls = h.stat(h.generation, 17);
                            touch(h, board, MotionEvent.ACTION_DOWN, 7, x, 64);
                            assertEquals(x == 56 ? 7 : 0, board.lastFlags);
                            assertEquals(1, board.contacts());
                            assertEquals(1, h.stat(h.generation, 18));
                            assertEquals(x == 56 ? 1 : 0, h.stat(h.generation, 19));
                            assertEquals(x == 56, page.protectedStream);
                            if (phase != 0) {
                                assertEquals(1, h.boardAction(Chart.LOST));
                                assertNull(board.image);
                                if (phase == 2) assertTrue(h.flush());
                            }
                            assertEquals(phase == 1, board.image == null);
                            touch(h, board, end, 7, x, 64);
                            // Observe the terminal callback before another tick or Down.
                            int delta = h.stat(h.generation, 17) - calls;
                            assertEquals(2, delta);
                            assertEquals(x == 56 ? 1 : 0, board.lastFlags);
                            assertEquals(0, board.contacts());
                            assertEquals(0, h.stat(h.generation, 18));
                            assertEquals(0, h.stat(h.generation, 19));
                            assertFalse(page.protectedStream);
                            assertTrue(h.flush());
                            assertNotNull(board.image);
                            touch(h, board, MotionEvent.ACTION_DOWN, 7, 56, 64);
                            assertEquals(7, board.lastFlags);
                            Log.i("Basis", "ChartLoss "+phase+" "+end+" "+x+" "+delta+" "+board.lastFlags);
                            touch(h, board, MotionEvent.ACTION_UP, 7, 56, 64);
                            assertEquals(0, board.contacts());
                            assertFalse(page.protectedStream);
                        }
                    }
                }
                h.stop();
                assertEquals(before, h.sessions());
                base.removeView(screen);
            });
        }
    }

    @Test public void board() {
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
                Chart chart = h.chart, paper = h.board;
                Chart.Page page = h.chartPage;
                assertSame(chart.getParent(),paper.getParent());
                assertSame(chart.getParent(),h.boardTools.getParent());
                assertEquals(4,h.boardTools.getChildCount());
                assertTrue(paper.isShown());
                assertNotSame(chart,paper);
                int step = 0;
                int[] actions = {0, MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE, MotionEvent.ACTION_UP};
                double width = screen.getWidth()/h.scale, height = screen.getHeight()/h.scale;
                for (int[] row : CanvasJourney.E2) {
                    int kind = row[0], pointer = row[1], x = row[2], y = row[3];
                    if (kind == -2) {
                        h.scale *= 2;
                        assertTrue(h.viewport(h.generation,width,height,h.scale));
                    } else if (kind > 0) {
                        h.response = -1;
                        if (kind == 9) {
                            h.boardAction(kind);
                            assertNull(paper.image);
                            assertNotNull(chart.image);
                        } else if (kind >= 5) {
                            assertTrue(h.boardTools.getChildAt(kind-5).performClick());
                        } else {
                            touch(h,paper,actions[kind],pointer,x,y);
                            h.response = paper.lastFlags;
                        }
                        assertEquals(kind <= 2 ? 7 : 1,h.response);
                        assertEquals(kind <= 2,page.protectedStream);
                        Log.i("Basis","ChartE2 input "+step+" "+pointer+" "+kind+" "+x+" "+y+" "+h.response
                                +" "+h.stat(h.generation,18)+" "+h.stat(h.generation,19));
                    }
                    if (row[4] == 0) continue;
                    if (step > 0) assertTrue(h.flush());
                    h.layout();
                    assertSame(chart,h.chart);
                    assertSame(paper,h.board);
                    assertEquals(0,paper.contacts());
                    assertEquals(0,chart.contacts());
                    assertEquals(0,h.resources.size());
                    assertEquals(Math.round(304*h.scale),paper.getTop());
                    assertEquals(chart.getLeft(),paper.getLeft());
                    pixels(chart,80);
                    boardPixels(paper,step);
                    boardPixels(h.overlap,step);
                    StringJoiner stats = new StringJoiner(",");
                    for (int f = 0; f < 31; ++f) stats.add(Integer.toString(h.stat(h.generation, f)));
                    Log.i("Basis","ChartE2 frame "+step+" "+h.calls+" "+h.commits+" "+h.measured+" "+stats+" "
                            +paper.getWidth()*paper.getHeight()+" "+chart.presentations+" "+paper.presentations+" "
                            +(chart.measures+paper.measures)+" "+(chart.layouts+paper.layouts)+" "+h.boardDamage);
                    h.calls = 0;
                    h.boardDamage = "-";
                    step++;
                }
                int old = h.generation;
                h.stop();
                assertEquals(before,h.sessions());
                assertEquals(-1,h.chartInput(old,65539,7,1,56,64));
                assertFalse(h.pending);
                assertTrue(h.resources.size()==0 && paper.image==null && chart.image==null);
                assertNull(paper.getParent());
                assertNull(page.getParent());
                assertNull(h.board);
                assertNull(h.boardTools);
                assertNull(h.chart);
                assertNull(h.chartPage);
                base.removeView(screen);
                Log.i("Basis","ChartE2 exit "+step+" clean=1");
            });
        }
    }
}
