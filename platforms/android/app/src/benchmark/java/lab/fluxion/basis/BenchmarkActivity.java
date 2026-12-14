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
import android.view.Choreographer;
import android.widget.FrameLayout;
import android.widget.TextView;
import java.io.BufferedReader;
import java.io.FileReader;
import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import org.json.JSONObject;

/** Identical launch, frame, process memory and sampling boundaries for all scenes. */
abstract class BenchmarkActivity extends Activity implements Choreographer.FrameCallback {
    FrameLayout screen;
    boolean basis;
    int round;
    long ready;
    private long cold, mount, last, budget;
    final HashMap<String,Object> row = new HashMap<>();
    final ArrayList<long[]> frames = new ArrayList<>();
    static long now() { return SystemClock.elapsedRealtimeNanos(); }

    abstract void startScene();
    abstract void stopScene();

    static final class TimedLabel extends TextView {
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
        ready = last = 0;
        row.clear();
        frames.clear();
        mount = now();
        startScene();
        Choreographer.getInstance().postFrameCallback(this);
    }

    void observe(long time, boolean active) {
        if (last != 0 && (ready == 0 || active))
            frames.add(new long[]{(time-last)/1000, budget});
        last = time;
        float hz = getDisplay().getRefreshRate();
        budget = Math.round(1e6 / hz);
    }

    void beginRecord(long sample, String text) {
        ready = sample;
        row.put("variant", basis ? "basis" : "native");
        row.put("platform", "android");
        row.put("system", Build.VERSION.RELEASE);
        row.put("mode", "debug");
        row.put("kind", getIntent().getStringExtra("kind"));
        row.put("hz", getDisplay().getRefreshRate());
        row.put("size", new double[]{screen.getWidth(),screen.getHeight(),getResources().getDisplayMetrics().density});
        row.put("round", round);
        row.put("start", text);
        row.put("mount_us", (ready - mount)/1000);
        if (round == 1) {
            long epoch = Process.getStartElapsedRealtime() * 1000;
            row.put("ready_us", ready/1000 - epoch);
            row.put("cold_us", cold/1000 - epoch);
        }
    }

    void release() {
        long before = bytes("VmRSS:");
        long release = now();
        stopScene();
        row.put("release_us", (now()-release)/1000);
        row.put("release_rss", new long[]{before, bytes("VmRSS:")});
        screen.postDelayed(reportTask, 333);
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
        String json = new JSONObject(row).toString();
        // Stay under logcat's per-message limit at high display rates.
        String tag = getIntent().getStringExtra("logTag");
        int offset = 0;
        while (json.length() - offset > 1000) {
            Log.i(tag, "PART " + offset + " " + json.substring(offset, offset + 1000));
            offset += 1000;
        }
        Log.i(tag, "SAMPLE " + json.substring(offset));
        if (round < getIntent().getIntExtra("cycles", 1)) mount();
    }

    @Override protected void onDestroy() {
        Choreographer.getInstance().removeFrameCallback(this);
        screen.removeCallbacks(reportTask);
        stopScene();
        super.onDestroy();
    }

    private final Runnable reportTask = this::report;
}
