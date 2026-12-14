package lab.fluxion.basis;

import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.util.Log;
import android.util.TypedValue;
import android.view.Choreographer;
import android.view.MotionEvent;
import android.view.View;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import java.util.ArrayList;

/** The benchmark APK alone drives two real, individually released P drags. */
public final class CanvasBenchmark extends BenchmarkActivity {
    private TimedHost host;
    private NativeChart chart;
    private ScrollView page;
    private long began, input, start, end, dispatch;
    private int moves, ups, leg;

    private void contact(int kind) {
        if (kind == 1 && began == 0) began = dispatch;
        else if (kind == 2 && began != 0) {
            if (input == 0) input = dispatch;
            moves++;
        } else if (kind == 3 && began != 0) ups++;
        else throw new IllegalStateException("Unexpected gesture kind=" + kind + " leg=" + leg +
                " began=" + began + " ups=" + ups);
    }

    @Override public boolean dispatchTouchEvent(MotionEvent event) {
        dispatch = now();
        return super.dispatchTouchEvent(event);
    }

    private final class TimedHost extends CounterActivity.Host {
        final ArrayList<int[]> batches = new ArrayList<>();
        TimedHost(FrameLayout screen) { super(screen); }
        @Override void didRoute(Chart target, int pointer, int kind) {
            if (target != chart || target.lastFlags != (kind == 3 ? 1 : 7)
                    || chartPage.protectedStream != (kind != 3))
                throw new IllegalStateException("Unexpected capture");
            contact(kind);
        }
        @Override boolean flush() {
            int draws = chart == null ? 0 : chart.presentations;
            long begin = now();
            if (!super.flush()) throw new IllegalStateException("Rejected frame");
            long finished = now();
            if (input != 0 && end == 0 && chart.presentations > draws) {
                start = begin;
                end = finished;
            }
            batches.add(new int[]{stat(generation,8), stat(generation,9), stat(generation,10)});
            return true;
        }
    }

    private final class NativeChart extends View {
        final Paint ink = new Paint();
        int layouts, measures, draws;
        float p = 80, drawn, other;
        NativeChart() { super(CanvasBenchmark.this); }
        @Override protected void onMeasure(int w, int h) { super.onMeasure(w,h); measures++; }
        @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
            super.onLayout(changed,l,t,r,b);
            layouts++;
        }
        @Override protected void onDraw(Canvas c) {
            long begin = now();
            int save = c.save();
            c.scale(getWidth()/256f, getHeight()/160f);
            c.drawColor(Color.rgb(234,241,250));
            drawn = p;
            other = 80;
            for (int x : new int[]{64,192}) {
                ink.setColor(Color.rgb(147,171,201));
                c.drawRect(x-2,8,x+2,152,ink);
                ink.setColor(Color.rgb(23,104,234));
                float y = x == 64 ? drawn : other;
                c.drawRect(x-12,y-12,x+12,y+12,ink);
            }
            ink.setColor(Color.BLACK);
            ink.setTextSize(16);
            c.drawText("甲",112,16-ink.ascent(),ink);
            c.restoreToCount(save);
            draws++;
            if (input != 0 && end == 0) {
                start = begin;
                end = now();
            }
        }
        @Override public boolean onTouchEvent(MotionEvent event) {
            float x = event.getX()*256/getWidth(), y = event.getY()*160/getHeight();
            switch (event.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    if (Math.abs(x-64) > 12 || Math.abs(y-p) > 12) return false;
                    getParent().requestDisallowInterceptTouchEvent(true);
                    contact(1);
                    return true;
                case MotionEvent.ACTION_MOVE:
                    contact(2);
                    p = Math.max(12,Math.min(148,y));
                    invalidate();
                    return true;
                case MotionEvent.ACTION_UP:
                    getParent().requestDisallowInterceptTouchEvent(false);
                    contact(3);
                    return true;
                default: throw new IllegalStateException("Unexpected pointer");
            }
        }
    }

    private int px(double dp) {
        return (int)Math.round(dp * getResources().getDisplayMetrics().density);
    }

    private void place(FrameLayout content, View view, int top, int bottom) {
        int left = (int)Math.round(screen.getWidth()/2. - 128*getResources().getDisplayMetrics().density);
        int right = (int)Math.round(screen.getWidth()/2. + 128*getResources().getDisplayMetrics().density);
        FrameLayout.LayoutParams params = new FrameLayout.LayoutParams(right-left, px(bottom)-px(top));
        params.topMargin = px(top);
        params.leftMargin = left;
        content.addView(view, params);
    }

    @Override void startScene() {
        began = input = start = end = 0;
        moves = ups = leg = 0;
        if (basis) {
            host = new TimedHost(screen);
            host.start();
            page = host.chartPage;
            return;
        }
        page = new ScrollView(this);
        FrameLayout content = new FrameLayout(this);
        content.setMinimumHeight(Math.max(px(640),screen.getHeight()+px(64)));
        page.addView(content);
        chart = new NativeChart();
        place(content, chart, 48, 208);
        LinearLayout tools = new LinearLayout(this);
        for (String name : new String[]{"底图", "红块", "蓝块", "撤销"}) {
            Button tool = new Button(this);
            tool.setText(name);
            tools.addView(tool, new LinearLayout.LayoutParams(0,-1,1));
        }
        place(content, tools, 236, 284);
        place(content, new View(this), 304, 464);
        TextView label = new TextView(this);
        label.setText("甲");
        label.setTextSize(TypedValue.COMPLEX_UNIT_DIP,16);
        label.setTextColor(Color.BLACK);
        FrameLayout.LayoutParams box = new FrameLayout.LayoutParams(px(32),px(32));
        box.leftMargin = px(16);
        box.topMargin = px(488);
        content.addView(label, box);
        screen.addView(page);
    }

    private void prompt(View surface, int p, int target) {
        int[] xy = new int[2];
        surface.getLocationOnScreen(xy);
        int x = xy[0] + Math.round(surface.getWidth()/4f);
        int y = xy[1] + Math.round(surface.getHeight()*p/160f);
        int dest = xy[1] + Math.round(surface.getHeight()*target/160f);
        Log.i(getIntent().getStringExtra("logTag"), (leg == 0 ? "READY " : "RETURN ")
                + round + " " + x + " " + y + " " + dest);
    }

    @Override public void doFrame(long time) {
        long sample = now();
        observe(time, began != 0);
        View surface = basis ? host.chart : chart;
        int draws = basis ? host.chart.presentations : chart.draws;
        if (draws > 0 && surface.getWidth() > 0 && surface.isShown() && hasWindowFocus()) {
            String p = basis ? host.chart.getChildAt(0).getStateDescription().toString()
                    : Integer.toString((int)chart.drawn);
            String q = basis ? host.chart.getChildAt(1).getStateDescription().toString() : Integer.toString((int)chart.other);
            if (!"80".equals(q) || page.getScrollY() != 0) throw new IllegalStateException("Peer moved");
            if (ready == 0) {
                beginRecord(sample,p);
                row.put("chart", new int[]{surface.getLeft(),surface.getTop(),surface.getWidth(),surface.getHeight()});
                prompt(surface,Integer.parseInt(p),128);
            }
            if (end != 0 && !row.containsKey("input_us")) {
                row.put("queue_us", (start-input)/1000);
                row.put("update_us", (end-start)/1000);
                row.put("paint_us", (sample-end)/1000);
                row.put("input_us", (sample-input)/1000);
            }
            if (ups > leg && (basis ? !host.pending : chart.p == chart.drawn)) {
                if (ups != leg+1 || moves == 0 || (basis && host.chart.contacts() != 0))
                    throw new IllegalStateException("Unfinished stream");
                row.put(leg == 0 ? "outbound_us" : "return_us", (sample-began)/1000);
                row.put(leg == 0 ? "outbound_moves" : "return_moves", moves);
                if (leg++ == 0) {
                    row.put("turn",p);
                    moves = 0;
                    began = 0;
                    prompt(surface,Integer.parseInt(p),80);
                } else {
                    row.put("end",p);
                    row.put("scroll",page.getScrollY());
                    row.put("ups",ups);
                    row.put("q",q);
                    row.put("frames",frames);
                    row.put("draws",draws);
                    row.put("layouts",basis ? host.chart.layouts : chart.layouts);
                    row.put("measures",basis ? host.chart.measures : chart.measures);
                    if (basis) {
                        int[] stats = new int[38];
                        for (int i=0; i<stats.length; i++) stats[i] = host.stat(host.generation,i);
                        row.put("stats",stats);
                        row.put("batches",host.batches);
                        row.put("paragraphs",host.measured);
                    }
                    release();
                    return;
                }
            }
        }
        Choreographer.getInstance().postFrameCallback(this);
    }

    @Override void stopScene() {
        if (host != null) {
            host.stop();
            if (host.sessions() != 0 || host.pending || host.chart != null || host.board != null
                    || host.chartPage != null || host.boardTools != null || host.label != null
                    || host.resources.size() != 0 || host.freed != host.measured)
                throw new IllegalStateException("Retained canvas");
        }
        if (!basis && page != null) screen.removeView(page);
        host = null;
        page = null;
        chart = null;
    }
}
