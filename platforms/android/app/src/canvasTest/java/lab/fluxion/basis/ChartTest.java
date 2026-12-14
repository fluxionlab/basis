package lab.fluxion.basis;

import static org.junit.Assert.*;
import android.graphics.Bitmap;
import android.text.StaticLayout;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.os.SystemClock;
import android.util.Log;
import android.view.InputDevice;
import android.view.MotionEvent;
import android.view.View;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction;
import java.util.ArrayList;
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
        boolean refuse, share;
        StaticLayout seen;
        @Override boolean wantsChartCaption() { return share; }
        String damage = NONE, boardDamage = "-";
        Chart overlap;
        int response, run, step, routes;

        @Override int canvasAction(int tag,int key,int kind,int x,int y) {
            response = super.canvasAction(tag,key,kind,x,y);
            return response;
        }

        @Override void didRoute(Chart target, int pointer, int kind) {
            if (run == 0) return;
            routes++;
            trace(kind+(target == board ? 100 : 0),pointer,target.lastFlags);
        }

        void trace(int code, int pointer, int flags) {
            assertEquals((chart == null ? 0 : chart.contacts())+board.contacts(),stat(generation,18));
            assertEquals(stat(generation,19)>0,chartPage.protectedStream);
            Log.i("Basis","ChartE3 input "+run+" "+step+" "+code+" "+pointer+" "+flags+" "
                    +stat(generation,18)+" "+stat(generation,19)+" "+stat(generation,17)+" "
                    +stat(generation,32)+" "+stat(generation,26)+" "+stat(generation,27)+" "
                    +stat(generation,30)+" "+(chartPage.protectedStream?1:0));
        }

        @Override int boardAction(int kind) {
            response = super.boardAction(kind);
            return response;
        }

        Replay(FrameLayout screen) { super(screen); }

        @Override boolean applyCanvas(int tag, int count, double[] frame,
                                      int boardTag, int boardCount, double[] sheet) {
            calls++;
            seen = canvasCandidate;
            assertEquals(65538, tag);
            assertEquals(65539, boardTag);
            if (frame != null) {
                if (run==0) assertEquals(1, count);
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

    private static void pixels(Chart chart, int y) { pixels(chart,y,80); }

    private static void pixels(Chart chart, int y, int q) { pixels(chart,y,q,null,1); }

    private static void pixels(Chart chart, int y, int q, StaticLayout line, double scale) {
        int w = chart.getWidth(), h = chart.getHeight();
        Bitmap expected = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        Canvas c = new Canvas(expected);
        c.drawColor(0xffeaf1fa);
        Paint p = new Paint(0);
        p.setColor(0xff93abc9);
        c.drawRect(Math.round(62*w/256f), Math.round(8*h/160f),
                Math.round(66*w/256f), Math.round(152*h/160f), p);
        c.drawRect(Math.round(190*w/256f),Math.round(8*h/160f),
                Math.round(194*w/256f), Math.round(152*h/160f),p);
        p.setColor(0xff1768ea);
        c.drawRect(Math.round(180*w/256f),Math.round((q-12)*h/160f),
                Math.round(204*w/256f), Math.round((q+12)*h/160f),p);
        c.drawRect(Math.round(52*w/256f), Math.round((y-12)*h/160f),
                Math.round(76*w/256f), Math.round((y+12)*h/160f), p);
        if (line != null) {
            c.translate((float)(112*w/256.), (float)(16*h/160.));
            c.scale((float)(w/256./scale),(float)(h/160./scale));
            line.draw(c);
            int dark = 0;
            for (int row=h/10; row<3*h/10; ++row)
                for (int x=112*w/256; x<144*w/256; ++x)
                    if ((chart.image.getPixel(x,row)&255)<64) dark++;
            assertTrue(dark>0);
        }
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
                assertSame(h.chartLines.get(1),h.label.paragraph);
                pixels(h.chart,48,80,h.label.paragraph,h.scale);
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

    @Test public void sharedParagraph() {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            ready(app);
            app.onActivity(a -> {
                FrameLayout base = a.host.screen;
                FrameLayout screen = new FrameLayout(a);
                base.addView(screen);
                screen.layout(0,0,base.getWidth(),base.getHeight());
                Replay h = new Replay(screen);
                h.share = true;
                int sessions = h.sessions();
                StaticLayout line = null;
                CounterActivity.Label label = null;
                for (int[] row : CanvasJourney.E4A) {
                    if (row[2] == 1) h.beginDraw(line);
                    if (row[2] == -1) h.endDraw(line);
                    if (row[0] == Chart.CAPTION) {
                        h.start();
                        line = h.label.paragraph;
                        label = h.label;
                        assertEquals("甲",line.getText().toString());
                    } else if (row[0] != 0) {
                        assertEquals(row[3],h.canvasAction(row[1],0,row[0],0,0));
                    }
                    if (row[4]==0) continue;
                    int k = h.step;
                    if (k>0) assertTrue(h.flush());
                    h.layout();
                    assertNull(h.canvasCandidate);
                    assertNull(h.canvasRecord);
                    assertEquals(k<4?1:0,h.calls);
                    assertEquals(k<4?1:0,h.resources.size());
                    assertSame(k<4?line:null,h.resources.get(1));
                    assertSame(k<3?line:null,h.chartLines.get(1));
                    assertSame(k<2?line:null,h.pool.get(1));
                    assertEquals(k>=2 && k<=3,h.drawings.containsKey(line));
                    if (k<2) {
                        assertSame(line,h.seen);
                        assertSame(label,h.label);
                        assertSame(line,label.paragraph);
                        assertEquals(k==0?65540:131076,h.captionTag);
                        assertEquals(Math.round(16*h.scale),label.getLeft());
                        assertEquals(Math.round(488*h.scale),label.getTop());
                        assertEquals(Math.round(48*h.scale),label.getRight());
                        assertEquals(Math.round(520*h.scale),label.getBottom());
                        int draws = label.draws;
                        Bitmap labelImage = Bitmap.createBitmap(label.getWidth(),label.getHeight(),Bitmap.Config.ARGB_8888);
                        label.draw(new Canvas(labelImage));
                        assertEquals(draws+1,label.draws);
                        Bitmap ref = Bitmap.createBitmap(label.getWidth(),label.getHeight(),Bitmap.Config.ARGB_8888);
                        line.draw(new Canvas(ref));
                        assertTrue(ref.sameAs(labelImage));
                    } else {
                        assertNull(h.label);
                        assertNull(label.getParent());
                        assertNull(label.paragraph);
                    }
                    int area = h.board.getWidth()*h.board.getHeight();
                    if (k<3) {
                        assertEquals(k==0?1:2,h.chart.textDraws);
                        pixels(h.chart,80,80,line,h.scale);
                        area += h.chart.getWidth()*h.chart.getHeight();
                    } else assertNull(h.chart);
                    boardPixels(h.board,0);
                    StringJoiner stats = new StringJoiner(",");
                    for (int f=0; f<38; ++f) stats.add(Integer.toString(h.stat(h.generation,f)));
                    int measures = h.board.measures+(h.chart==null?0:h.chart.measures)+(h.label==null?0:h.label.measures);
                    int layouts = h.board.layouts+(h.chart==null?0:h.chart.layouts)+(h.label==null?0:h.label.layouts);
                    Log.i("Basis","ChartE4 frame "+k+" "+(h.label==null?0:h.pool.keyAt(0))+" "
                            +h.graphReads+" "+h.graphDrops+" "+h.measured+" "+h.retired+" "+h.freed+" "
                            +stats+" "+area+" "+measures+" "+layouts);
                    h.step++;
                    h.calls = 0;
                }
                h.stop();
                assertEquals(sessions,h.sessions());
                assertEquals(0,h.resources.size());
                assertNull(h.chartPage);
                assertFalse(h.pending);
                Log.i("Basis","ChartE4 exit "+h.step+" clean=1");

                for (int recover=0; recover<2; ++recover) {
                    Replay old = new Replay(screen);
                    old.share = true;
                    old.start();
                    old.layout();
                    StaticLayout prior = old.label.paragraph;
                    int gen = old.generation;
                    old.beginDraw(prior);
                    assertEquals(1,old.canvasAction(65540,0,Chart.SWITCH,0,0));
                    old.refuse = true;
                    assertFalse(old.flush());
                    assertSame(prior,old.label.paragraph);
                    assertEquals(1,old.commits);
                    assertEquals(2,old.resources.size());
                    assertNull(old.canvasCandidate);
                    assertNull(old.pool.get(1));
                    assertSame(old.seen,old.pool.get(2));
                    assertSame(old.seen,old.chartLines.get(2));
                    assertEquals("乙",old.seen.getText().toString());
                    pixels(old.chart,80,80,prior,old.scale);
                    if (recover>0) {
                        old.refuse = false;
                        assertTrue(old.flush());
                        assertSame(old.pool.get(2),old.label.paragraph);
                        pixels(old.chart,80,80,old.label.paragraph,old.scale);
                        Replay next = new Replay(screen);
                        next.inherit(old);
                        assertTrue(next.flush());
                        next.layout();
                        assertSame(next.pool.get(1),next.label.paragraph);
                        assertNotSame(prior,next.label.paragraph);
                        assertEquals("乙",next.label.paragraph.getText().toString());
                        assertEquals(-1,next.chartInput(gen,65540,0,Chart.SWITCH,0,0));
                        pixels(next.chart,80,80,next.label.paragraph,next.scale);
                        next.stop();
                        assertEquals(1,next.freed);
                    } else old.stop();
                    assertEquals(sessions,old.sessions());
                    assertSame(prior,old.resources.get(1));
                    assertEquals(1,old.freed);
                    assertEquals(1,old.resources.size());
                    old.endDraw(prior);
                    assertEquals(0,old.resources.size());
                    assertEquals(2,old.freed);
                    Log.i("Basis","ChartPool "+recover+" rejected=1 old=2 new="+recover+" clean=1");
                }
                recovery(screen,0,CanvasJourney.E4B);
                for (int run=1; run<=3; ++run) recovery(screen,run,CanvasJourney.E4C);
                base.removeView(screen);
            });
        }
    }

    private static void recovery(FrameLayout screen, int run, int[][] rows) {
        Replay h = new Replay(screen);
        int sessions = h.sessions(), gen = 0, step = 0;
        h.share = true;
        StaticLayout first = null;
        int[] actions = {0, MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE, MotionEvent.ACTION_UP};
        screen.layout(0,0,(int)Math.round(320*h.scale),(int)Math.round(480*h.scale));
        for (int[] row : rows) {
            int kind=row[0], id=row[1], x=row[2], y=row[3], tick=row[4], flags=-1;
            if (kind == Chart.CAPTION) {
                h.start();
                first = h.label.paragraph;
                gen = h.generation;
                // start throws if the synchronous opt-in response is not 1.
                flags = h.stat(gen,1);
            } else if (kind == -1) {
                h.beginDraw(first);
            } else if (kind == -2) {
                h.endDraw(first);
                assertEquals(1,h.freed);
                assertNull(h.resources.get(1));
                first = null;
            } else if (kind == -3 || kind == -4) {
                if (kind == -4) h.scale *= x;
                int width = kind == -3 ? x : 352;
                screen.layout(0,0,(int)Math.round(width*h.scale),(int)Math.round(480*h.scale));
                assertTrue(h.viewport(h.generation,width,480,h.scale));
            } else if (kind == -5) {
                Replay old = h;
                h = new Replay(screen);
                h.scale = old.scale;
                h.inherit(old);
                assertNotEquals(gen,h.generation);
                assertEquals(3,old.freed);
                assertEquals(0,old.resources.size());
                assertFalse(old.pending);
                assertNull(old.chartPage);
            } else if (kind == -6) {
                flags = h.chartInput(gen,Chart.CHART,id,1,x,y);
            } else if (kind == Chart.SWITCH) {
                flags = h.canvasAction(65540,0,kind,0,0);
            } else if (kind == Chart.LOST) {
                flags = h.boardAction(kind);
                assertNull(h.board.image);
                assertNotNull(h.chart.image);
            } else if (kind != 0) {
                touch(h,actions[kind],id,x,y);
                flags = h.chart.lastFlags;
            }
            if (kind > 0 || kind == -6) {
                assertEquals(kind == -6 ? -1 : kind <= 2 ? 7 : 1,flags);
                assertEquals(flags==7?1:0,h.chart.contacts());
                assertEquals(flags==7,h.chartPage.protectedStream);
                Log.i("Basis","ChartE4 input "+run+" "+step+" "+kind+" "+id+" "+flags+" "
                        +h.stat(h.generation,18)+" "+h.stat(h.generation,19));
            }
            if (tick==0) continue;
            h.refuse = tick==2;
            if (step>0) assertEquals(!h.refuse,h.flush());
            h.layout();
            assertEquals(h.commits,h.stat(h.generation,10));
            assertEquals(h.refuse,h.pending);
            assertNull(h.canvasCandidate);
            assertNull(h.canvasRecord);
            assertEquals((step==1 && run==0) || step==2 ? 2 : 1,h.resources.size());
            assertEquals(1,h.pool.size());
            assertEquals(1,h.chartLines.size());
            assertSame(h.pool.valueAt(0),h.chartLines.valueAt(0));
            StaticLayout line = h.label.paragraph;
            assertEquals(step<2 ? "甲" : "乙",line.getText().toString());
            if (h.refuse) {
                assertSame(first,line);
                assertSame(h.seen,h.pool.get(2));
                assertEquals("乙",h.seen.getText().toString());
            } else assertSame(line,h.pool.valueAt(0));
            if (step==1 || step==2) assertEquals(Integer.valueOf(1),h.drawings.get(first));
            assertEquals(Math.round((step<4?32:48)*h.scale),h.chart.getLeft());
            assertEquals(h.chart.getLeft(),h.board.getLeft());
            assertEquals(Math.round(48*h.scale),h.chart.getTop());
            assertEquals(Math.round(304*h.scale),h.board.getTop());
            assertEquals(Math.round(16*h.scale),h.label.getLeft());
            assertEquals(Math.round(488*h.scale),h.label.getTop());
            boolean full = step==0 || step==2 || step==4 || step==5 || step==7;
            assertEquals(full ? "0,0,256,160" : h.refuse ? "112,16,32,32"
                    : step==9 ? "52,52,24,40" : NONE,h.damage);
            assertEquals(full || step==6 ? "0,0,0,256,160" : "-",h.boardDamage);
            pixels(h.chart,step<9?80:64,80,line,h.scale);
            boardPixels(h.board,0);
            StringJoiner stats = new StringJoiner(",");
            for (int f=0; f<38; ++f) stats.add(Integer.toString(h.stat(h.generation,f)));
            int area = h.board.getWidth()*h.board.getHeight()+h.chart.getWidth()*h.chart.getHeight();
            int measures = h.board.measures+h.chart.measures+h.label.measures;
            int layouts = h.board.layouts+h.chart.layouts+h.label.layouts;
            int shown = h.resources.keyAt(h.resources.indexOfValue(line));
            Log.i("Basis","ChartE4 state "+run+" "+step+" "+h.calls+" "+shown+" "
                    +h.graphReads+" "+h.graphDrops+" "+h.measured+" "+h.retired+" "+h.freed+" "
                    +stats+" "+area+" "+measures+" "+layouts);
            h.calls = 0;
            h.damage = NONE;
            h.boardDamage = "-";
            step++;
        }
        Chart chart = h.chart, board = h.board;
        Chart.Page page = h.chartPage;
        assertEquals(run!=0,page.protectedStream);
        int current = h.generation;
        h.stop();
        assertEquals(sessions,h.sessions());
        assertEquals(-1,h.chartInput(current,Chart.CHART,7,3,64,80));
        assertFalse(h.pending || page.protectedStream);
        assertNull(page.getParent());
        assertNull(h.chartPage);
        assertNull(h.label);
        assertNull(chart.image);
        assertNull(board.image);
        assertEquals(0,chart.contacts());
        if (run!=0) {
            assertEquals(0,h.freed);
            assertSame(first,h.resources.get(1));
            assertEquals(Integer.valueOf(1),h.drawings.get(first));
            h.endDraw(first);
        }
        assertTrue(h.drawings.isEmpty());
        assertEquals(0,h.resources.size());
        assertEquals(1,h.freed);
        Log.i("Basis","ChartE4 closed "+run+" "+step+" freed="+h.freed+" clean=1");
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
        if ((step >= 2 && step <= 8) || step == 12 || step == 13) {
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

    private static void twoPointers(Replay h, int action, int flags, int y, int q) {
        MotionEvent.PointerProperties[] props = new MotionEvent.PointerProperties[2];
        MotionEvent.PointerCoords[] coords = new MotionEvent.PointerCoords[2];
        for (int i=0; i<2; ++i) {
            props[i] = new MotionEvent.PointerProperties();
            props[i].id = i == 0 ? 7 : 11;
            props[i].toolType = MotionEvent.TOOL_TYPE_FINGER;
            coords[i] = new MotionEvent.PointerCoords();
            coords[i].x = h.chart.getLeft() + h.chart.getWidth()*(i == 0 ? .25f : .75f);
            coords[i].y = h.chart.getTop() + h.chart.getHeight()*(i == 0 ? y : q)/160f;
        }
        long now = SystemClock.uptimeMillis();
        MotionEvent event = MotionEvent.obtain(now,now,action,2,props,coords,
                0,0,1,1,0,0,InputDevice.SOURCE_TOUCHSCREEN,flags);
        try { assertTrue(h.screen.dispatchTouchEvent(event)); }
        finally { event.recycle(); }
    }

    private static String elements(Chart surface) {
        if (surface == null) return "";
        ArrayList<View> children = new ArrayList<>();
        surface.addChildrenForAccessibility(children);
        assertEquals(surface.getChildCount(),children.size());
        StringBuilder order = new StringBuilder();
        int previous = View.NO_ID;
        for (int i=0; i<children.size(); ++i) {
            View item = surface.getChildAt(i);
            assertTrue(children.contains(item));
            assertEquals(previous,item.getAccessibilityTraversalAfter());
            previous = item.getId();
            AccessibilityNodeInfo node = item.createAccessibilityNodeInfo();
            assertTrue(item.isImportantForAccessibility() && item.isShown());
            assertTrue(item.getWidth() > 0 && item.getHeight() > 0);
            switch (node.getContentDescription().toString()) {
                case "标记 P", "标记 Q" -> {
                    order.append(node.getContentDescription().charAt(3));
                    assertTrue(node.getActionList().contains(AccessibilityAction.ACTION_SCROLL_FORWARD));
                    assertTrue(node.getActionList().contains(AccessibilityAction.ACTION_SCROLL_BACKWARD));
                    assertTrue(node.isScrollable());
                }
                case "白板操作区" -> {
                    order.append("B");
                    assertTrue(node.getActionList().contains(AccessibilityAction.ACTION_CLICK));
                    assertTrue(node.isClickable());
                }
                case "红色方块" -> {
                    order.append("R");
                    ArrayList<String> actions = new ArrayList<>();
                    for (AccessibilityAction action : node.getActionList()) {
                        if (action.getLabel() != null) actions.add(action.getLabel().toString());
                    }
                    assertEquals(java.util.List.of("向右移动","向左移动","向上移动","向下移动","删除"),actions);
                }
                default -> fail("unknown semantic child "+node);
            }
        }
        return order.toString();
    }

    @Test public void interaction() {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            ready(app);
            app.onActivity(a -> {
                for (int run=1; run<=6; ++run) {
                    FrameLayout screen = new FrameLayout(a);
                    FrameLayout base = a.host.screen;
                    base.addView(screen);
                    screen.layout(0,0,base.getWidth(),base.getHeight());
                    Replay h = new Replay(screen);
                    int before = h.sessions();
                    h.run = run;
                    h.start();
                    h.layout();
                    Chart chart = h.chart, board = h.board;
                    Chart.Page page = h.chartPage;
                    View p = chart.getChildAt(0), operations = board.getChildAt(0), red = null;
                    boolean active = false;
                    for (int i=0; i<CanvasJourney.E3.length; i++) {
                        int[] row = CanvasJourney.E3[i];
                        int code = row[0], pointer = row[1], x = row[2], y = row[3];
                        if (code < 0 && code != -32) active = code == -run;
                        if (!active) continue;
                        if (code == -32) page.scrollTo(0,(int)Math.round(y*h.scale));
                        if (code > 0) {
                            int kind = code%100;
                            Chart target = code >= 100 ? board : chart;
                            if (kind <= 4) {
                                int routed = h.routes;
                                if (h.chart == null) {
                                    MotionEvent late = MotionEvent.obtain(1,2,kind == 3 ?
                                            MotionEvent.ACTION_UP : MotionEvent.ACTION_CANCEL, x, y, 0);
                                    try { assertFalse(chart.onTouchEvent(late)); }
                                    finally { late.recycle(); }
                                    h.trace(code,pointer,-1);
                                } else if (pointer == 11 && kind == 1 && run != 3) {
                                    twoPointers(h,MotionEvent.ACTION_POINTER_DOWN |
                                            (1 << MotionEvent.ACTION_POINTER_INDEX_SHIFT),0,80,y);
                                } else if (run <= 2 && kind == 2) {
                                    row = CanvasJourney.E3[++i];
                                    twoPointers(h,MotionEvent.ACTION_MOVE,0,y,row[3]);
                                    assertEquals(routed+2,h.routes);
                                } else if (run <= 2 && h.step == 3) {
                                    int index = pointer == 7 ? 0 : 1;
                                    twoPointers(h,MotionEvent.ACTION_POINTER_UP |
                                            (index << MotionEvent.ACTION_POINTER_INDEX_SHIFT),
                                            kind == 4 ? MotionEvent.FLAG_CANCELED : 0,64,96);
                                } else if (run == 3 && kind == 4) {
                                    touch(h,MotionEvent.ACTION_MOVE,11,128,96);
                                    touch(h,MotionEvent.ACTION_MOVE,11,128,48);
                                    assertTrue(page.getScrollY() > 0);
                                    touch(h,MotionEvent.ACTION_CANCEL,11,128,48);
                                    assertEquals(routed+1,h.routes);
                                } else if (run == 4 && kind == 4) {
                                    row = CanvasJourney.E3[++i];
                                    twoPointers(h,MotionEvent.ACTION_CANCEL,0,80,80);
                                    assertEquals(routed+2,h.routes);
                                } else {
                                    int[] actions = {0, MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE,
                                            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL};
                                    touch(h,target,actions[kind],pointer,x,y);
                                    assertEquals(routed+1,h.routes);
                                }
                            } else {
                                h.response = -1;
                                if (kind == Chart.REMOVE) {
                                    h.canvasAction(Chart.CHART,0,kind,0,0);
                                } else if (run == 5) {
                                    assertTrue(h.boardTools.getChildAt(kind-5).performClick());
                                } else if (target == chart) {
                                    assertTrue(p.performAccessibilityAction(AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD,null));
                                } else if (kind == 6) {
                                    assertTrue(operations.performAccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK,null));
                                } else {
                                    assertTrue(red.performAccessibilityAction(kind == Chart.ERASE ?
                                            Chart.Element.DELETE : Chart.Element.RIGHT,null));
                                }
                                h.trace(code,pointer,h.response);
                            }
                        }
                        if (row[4] == 0) continue;
                        if (h.step > 0) assertTrue(h.flush());
                        h.layout();
                        assertSame(board,h.board);
                        assertSame(page,h.chartPage);
                        assertTrue(h.calls<=1 && h.measured==0 && h.resources.size()==0);
                        assertEquals(h.stat(h.generation,19)>0,page.protectedStream);
                        boolean removed = run==4 && h.step>=4;
                        int area = board.getWidth()*board.getHeight();
                        if (removed) {
                            assertNull(h.chart);
                            assertNull(chart.getParent());
                            assertNull(chart.image);
                            assertEquals(0,chart.contacts());
                            assertNull(p.getParent());
                        } else {
                            assertSame(chart,h.chart);
                            assertSame(p,chart.getChildAt(0));
                            int py = h.stat(h.generation,23), qy = h.stat(h.generation,31);
                            pixels(chart,py,qy);
                            assertEquals(Integer.toString(py),p.getStateDescription());
                            assertEquals(Integer.toString(qy),chart.getChildAt(1).getStateDescription());
                            area += chart.getWidth()*chart.getHeight();
                        }
                        boolean hasRed = run>=5 && (h.step==2 || h.step==3);
                        boardPixels(board,hasRed ? h.step+10 : 0);
                        assertSame(operations,board.getChildAt(0));
                        if (hasRed) {
                            if (red == null) red = board.getChildAt(1);
                            assertSame(red,board.getChildAt(1));
                            assertEquals(Math.round((h.step==2?40:48)*board.getWidth()/256f),red.getLeft());
                        } else if (red != null) {
                            assertNull(red.getParent());
                            assertFalse(red.performAccessibilityAction(Chart.Element.RIGHT,null));
                        }
                        StringJoiner stats = new StringJoiner(",");
                        for (int f=0; f<38; ++f) stats.add(Integer.toString(h.stat(h.generation,f)));
                        int offset = (int)Math.round(page.getScrollY()/h.scale);
                        Log.i("Basis","ChartE3 frame "+run+" "+h.step+" "+h.calls+" "+h.commits+" "
                                +offset+" "+stats+" "+area+" "+(chart.measures+board.measures)+" "
                                +(chart.layouts+board.layouts)+" "+(page.protectedStream?1:0)+" "
                                +elements(h.chart)+elements(board));
                        h.step++;
                        h.calls = 0;
                    }
                    if (run>=4) {
                        assertTrue(operations.performAccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK,null));
                        assertTrue(h.flush());
                        h.layout();
                        boardPixels(board,12);
                        assertNotSame(red,board.getChildAt(1));
                        if (red!=null) assertFalse(red.performAccessibilityAction(Chart.Element.DELETE,null));
                    }
                    if (run==6) {
                        View q = chart.getChildAt(1);
                        assertTrue(p.performAccessibilityAction(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD,null));
                        assertTrue(q.performAccessibilityAction(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD,null));
                        assertTrue(h.boardTools.getChildAt(2).performClick());
                        h.refuse = true;
                        assertFalse(h.flush());
                        assertEquals("80",q.getStateDescription());
                        assertEquals(2,board.getChildCount());
                        h.refuse = false;
                        assertTrue(h.flush());
                        h.layout();
                        pixels(chart,80,96);
                        assertEquals("96",q.getStateDescription());
                        assertTrue(q.performAccessibilityAction(AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD,null));
                        View blue = board.getChildAt(2);
                        assertEquals("蓝色方块",blue.getContentDescription());
                        for (View item : new View[]{blue,board.getChildAt(1)}) {
                            for (int action : new int[]{Chart.Element.RIGHT,Chart.Element.LEFT,
                                    Chart.Element.UP,Chart.Element.DOWN,Chart.Element.DELETE}) {
                                assertTrue(item.performAccessibilityAction(action,null));
                                assertTrue(h.flush());
                                h.layout();
                            }
                            assertNull(item.getParent());
                            assertFalse(item.performAccessibilityAction(Chart.Element.RIGHT,null));
                        }
                        pixels(chart,80);
                        boardPixels(board,0);
                        // The parent can synthesize a cancellation containing
                        // only one contact. Both live IDs still end together.
                        h.run = 0;
                        touch(h,MotionEvent.ACTION_DOWN,7,64,80);
                        twoPointers(h,MotionEvent.ACTION_POINTER_DOWN |
                                (1 << MotionEvent.ACTION_POINTER_INDEX_SHIFT),0,80,80);
                        assertEquals(2,chart.contacts());
                        touch(h,MotionEvent.ACTION_CANCEL,7,64,80);
                        assertEquals(0,chart.contacts());
                        assertEquals(0,h.stat(h.generation,18));
                        assertEquals(0,h.stat(h.generation,19));
                        assertFalse(page.protectedStream);
                    }
                    h.stop();
                    assertEquals(before,h.sessions());
                    assertFalse(h.pending || page.protectedStream);
                    assertNull(page.getParent());
                    assertNull(chart.image);
                    assertNull(board.image);
                    assertNull(operations.getParent());
                    assertFalse(operations.performAccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK,null));
                    base.removeView(screen);
                    Log.i("Basis","ChartE3 exit "+run+" "+h.step+" clean=1");
                }
            });
        }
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
