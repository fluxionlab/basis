package lab.fluxion.basis;

import android.app.Activity;
import android.graphics.Canvas;
import android.graphics.Color;
import android.os.Build;
import android.os.Bundle;
import android.os.Debug;
import android.os.Process;
import android.os.SystemClock;
import android.util.Log;
import android.util.TypedValue;
import android.view.Choreographer;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.io.BufferedReader;
import java.io.FileReader;
import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import org.json.JSONObject;

/** Only present in the benchmark APK. Drive with actual adb input taps. */
public final class ButtonBenchmark extends Activity implements Choreographer.FrameCallback {
    private FrameLayout screen;
    private TimedHost host;
    private TimedLabel label;
    private Button button;
    private final HashMap<String,Object> row = new HashMap<>();
    private final ArrayList<long[]> frames = new ArrayList<>();
    private long cold, mount, ready, input, start, end, last, budget;
    private int round, firstDraws, value;
    private boolean basis;
    private static long now() { return SystemClock.elapsedRealtimeNanos(); }

    private static final class TimedHost extends CounterActivity.Host {
        long start, end;
        TimedHost(FrameLayout screen) { super(screen); }
        @Override boolean flush() {
            start = now();
            boolean ok = super.flush();
            end = now();
            return ok;
        }
    }

    private static final class TimedLabel extends TextView {
        int measures, layouts, draws;
        TimedLabel(Activity activity) { super(activity); }
        @Override protected void onMeasure(int w, int h) {
            super.onMeasure(w, h);
            measures++;
        }
        @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
            super.onLayout(changed, l, t, r, b);
            layouts++;
        }
        @Override protected void onDraw(Canvas c) {
            super.onDraw(c);
            draws++;
        }
    }

    @Override protected void onCreate(Bundle state) {
        cold = now();
        super.onCreate(state);
        basis = "basis".equals(getIntent().getStringExtra("variant"));
        screen = new FrameLayout(this);
        screen.setBackgroundColor(Color.WHITE);
        setContentView(screen);
        screen.post(this::mount);
    }

    private void mount() {
        round++;
        input = ready = last = value = 0;
        row.clear();
        frames.clear();
        mount = now();
        if (basis) {
            host = new TimedHost(screen);
            host.start();
            button = host.button;
        } else {
            LinearLayout column = new LinearLayout(this);
            column.setOrientation(LinearLayout.VERTICAL);
            column.setGravity(Gravity.CENTER);
            label = new TimedLabel(this);
            label.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 36);
            label.setTextColor(Color.BLACK);
            label.setText("0");
            column.addView(label);
            button = new Button(this);
            button.setText("Increment");
            button.setOnClickListener(view -> {
                start = now();
                label.setText(Integer.toString(++value));
                end = now();
            });
            float scale = getResources().getDisplayMetrics().density;
            column.addView(button, Math.round(160 * scale), Math.round(56 * scale));
            screen.addView(column);
        }
        Choreographer.getInstance().postFrameCallback(this);
    }

    @Override public boolean dispatchTouchEvent(MotionEvent event) {
        if (event.getActionMasked() == MotionEvent.ACTION_UP && ready != 0 && button != null)
            input = now();
        return super.dispatchTouchEvent(event);
    }

    @Override public void doFrame(long time) {
        long sample = now();
        if (last != 0 && (ready == 0 || input != 0))
            frames.add(new long[]{(time-last)/1000, budget});
        last = time;
        float hz = getDisplay().getRefreshRate();
        budget = Math.round(1e6 / hz);
        int draws = basis ? host.label.draws : label.draws;
        String text = (basis ? host.label.paragraph.getText() : label.getText()).toString();
        if (ready == 0 && draws > 0 && button.isShown() && button.isEnabled() && hasWindowFocus()) {
            ready = sample;
            firstDraws = draws;
            row.put("variant", basis ? "basis" : "native");
            row.put("platform", "android");
            row.put("system", Build.VERSION.RELEASE);
            row.put("mode", "debug");
            row.put("kind", getIntent().getStringExtra("kind"));
            row.put("hz", hz);
            row.put("size", new double[]{screen.getWidth(),screen.getHeight(),getResources().getDisplayMetrics().density});
            row.put("round", round);
            row.put("start", text);
            row.put("mount_us", (ready - mount)/1000);
            if (round == 1) {
                long epoch = Process.getStartElapsedRealtime() * 1000;
                row.put("ready_us", ready/1000 - epoch);
                row.put("cold_us", cold/1000 - epoch);
            }
            int[] xy = new int[2];
            button.getLocationOnScreen(xy);
            Log.i(getIntent().getStringExtra("logTag"), "READY " + round + " " + (xy[0]+button.getWidth()/2)
                    + " " + (xy[1]+button.getHeight()/2));
        }
        if (input == 0 || draws <= firstDraws || "0".equals(text)) {
            Choreographer.getInstance().postFrameCallback(this);
            return;
        }
        if (basis) {
            int[] stats = new int[17];
            for (int i = 0; i < stats.length; ++i) stats[i] = host.stat(host.generation, i);
            row.put("stats", stats);
            start = host.start;
            end = host.end;
        }
        row.put("end", text);
        row.put("draws", draws);
        row.put("frames", frames);
        row.put("queue_us", (start-input)/1000);
        row.put("update_us", (end-start)/1000);
        row.put("paint_us", (sample-end)/1000);
        row.put("input_us", (sample-input)/1000);
        row.put("layouts", basis ? host.label.layouts : label.layouts);
        row.put("measures", basis ? host.label.measures : label.measures);
        if (basis) row.put("paragraphs", host.measured);
        long before = bytes("VmRSS:");
        long release = now();
        if (basis) {
            host.stop();
            if (host.sessions() != 0 || host.pending || host.resources.size() != 0 ||
                    host.button != null || host.label != null || host.column != null)
                throw new IllegalStateException("Retained host");
            host = null;
        } else {
            button.setOnClickListener(null);
            screen.removeAllViews();
            label = null;
        }
        button = null;
        row.put("release_us", (now()-release)/1000);
        row.put("release_rss", new long[]{before, bytes("VmRSS:")});
        screen.postDelayed(this::report, 333);
    }

    private static long bytes(String key) {
        try (BufferedReader status = new BufferedReader(new FileReader("/proc/self/status"))) {
            String line;
            while ((line = status.readLine()) != null) {
                if (line.startsWith(key)) return Long.parseLong(line.trim().split("\\s+")[1]) * 1024;
            }
        } catch (IOException e) { throw new IllegalStateException(e); }
        throw new IllegalStateException(key);
    }

    private void report() {
        row.put("refs", screen.getChildCount());
        row.put("heap", Debug.getNativeHeapAllocatedSize());
        Runtime runtime = Runtime.getRuntime();
        row.put("java_heap", runtime.totalMemory() - runtime.freeMemory());
        row.put("peak_rss", bytes("VmHWM:"));
        Log.i(getIntent().getStringExtra("logTag"), "SAMPLE " + new JSONObject(row));
        if (round < getIntent().getIntExtra("cycles", 1)) mount();
    }

    @Override protected void onDestroy() {
        Choreographer.getInstance().removeFrameCallback(this);
        if (host != null) host.stop();
        super.onDestroy();
    }
}
