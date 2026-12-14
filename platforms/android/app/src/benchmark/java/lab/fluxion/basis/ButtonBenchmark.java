package lab.fluxion.basis;

import android.graphics.Color;
import android.util.Log;
import android.util.TypedValue;
import android.view.Choreographer;
import android.view.Gravity;
import android.view.MotionEvent;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;

/** Only present in the benchmark APK. Drive with actual adb input taps. */
public final class ButtonBenchmark extends BenchmarkActivity {
    private TimedHost host;
    private TimedLabel label;
    private Button button;
    private long input, start, end;
    private int firstDraws, value;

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

    @Override void startScene() {
        value = 0;
        input = 0;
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
            column.addView(label, LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT);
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
    }

    @Override public boolean dispatchTouchEvent(MotionEvent event) {
        if (event.getActionMasked() == MotionEvent.ACTION_UP && ready != 0 && button != null)
            input = now();
        return super.dispatchTouchEvent(event);
    }

    @Override public void doFrame(long time) {
        long sample = now();
        observe(time, input != 0);
        int draws = basis ? host.label.draws : label.draws;
        String text = (basis ? host.label.paragraph.getText() : label.getText()).toString();
        if (ready == 0 && draws > 0 && button.isShown() && button.isEnabled() && hasWindowFocus()) {
            beginRecord(sample, text);
            firstDraws = draws;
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
        release();
    }

    @Override void stopScene() {
        if (host != null) {
            host.stop();
            if (host.sessions() != 0 || host.pending || host.resources.size() != 0 ||
                    host.button != null || host.label != null || host.column != null)
                throw new IllegalStateException("Retained host");
            host = null;
        } else if (button != null) {
            button.setOnClickListener(null);
            screen.removeAllViews();
            label = null;
        }
        button = null;
    }
}
