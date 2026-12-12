package lab.fluxion.basis;

import android.app.Activity;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.os.Bundle;
import android.text.Layout;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.util.SparseArray;
import android.view.Choreographer;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.Button;
import android.widget.FrameLayout;

public final class CounterActivity extends Activity {
    Host host;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        FrameLayout screen = new FrameLayout(this);
        screen.setBackgroundColor(Color.WHITE);
        setContentView(screen);
        screen.post(() -> {
            if (isDestroyed() || isFinishing()) return;
            host = new Host(screen);
            host.start();
        });
    }

    @Override protected void onDestroy() {
        if (host != null && host.generation != 0) host.stop();
        host = null;
        super.onDestroy();
    }

    static final class Label extends View {
        StaticLayout paragraph;
        int draws, measures, layouts;

        Label(Context context) { super(context); }

        @Override protected void onMeasure(int width, int height) {
            super.onMeasure(width, height);
            measures++;
        }

        @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
            layouts++;
        }

        @Override protected void onDraw(Canvas canvas) {
            if (paragraph == null) return;
            paragraph.draw(canvas);
            draws++;
        }
    }

    static class Host extends Native implements Choreographer.FrameCallback {
        final FrameLayout screen;
        final double scale;
        final SparseArray<StaticLayout> pool = new SparseArray<>();
        FrameLayout column;
        Button button;
        Label label;
        boolean pending, tinted;
        int generation, measured, retired, writes, inks, commits;

        Host(FrameLayout screen) {
            this.screen = screen;
            scale = screen.getResources().getDisplayMetrics().density;
        }

        void start() {
            generation = open(screen.getWidth() / scale, screen.getHeight() / scale, scale);
            if (generation == 0 || !tick(generation)) throw new IllegalStateException("Mount failed");
        }

        private void attach() {
            column = new FrameLayout(screen.getContext());
            label = new Label(screen.getContext());
            button = new Button(screen.getContext());
            button.setText("Increment");
            button.setOnClickListener(view -> event(1, null));
            button.setOnTouchListener((view, motion) -> {
                if (motion.getActionMasked() == MotionEvent.ACTION_CANCEL) event(2, null);
                return false;
            });
            screen.addView(column);
            column.addView(label);
            column.addView(button);
        }

        void event(int kind, String text) {
            if (!send(generation, kind, text)) throw new IllegalStateException("Input rejected");
            if (!pending) {
                pending = true;
                Choreographer.getInstance().postFrameCallback(this);
            }
        }

        @Override public void doFrame(long frameTimeNanos) {
            pending = false;
            if (!tick(generation)) throw new IllegalStateException("Frame rejected");
        }

        @Override double[] measure(String text, double size) {
            if (measured == Integer.MAX_VALUE) return null;
            TextPaint paint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
            paint.setTextSize((float) (size * scale));
            int width = Math.max(1, (int) Math.ceil(Layout.getDesiredWidth(text, paint)));
            StaticLayout paragraph = StaticLayout.Builder.obtain(text, 0, text.length(), paint, width)
                    .setMaxLines(1).build();
            pool.put(++measured, paragraph);
            return new double[]{measured, width / scale, paragraph.getHeight() / scale,
                    paragraph.getLineBaseline(0) / scale};
        }

        @Override void retire(int id) {
            if (pool.get(id) == null) throw new IllegalStateException("Unknown paragraph");
            // The label keeps its own reference until a replacement is confirmed.
            pool.remove(id);
            retired++;
        }

        private void place(View view, int[] edges, int i) {
            int left = edges[i], top = edges[i + 1];
            int width = edges[i + 2] - left, height = edges[i + 3] - top;
            FrameLayout.LayoutParams previous = (FrameLayout.LayoutParams) view.getLayoutParams();
            if (previous.width != width || previous.height != height
                    || previous.leftMargin != left || previous.topMargin != top) {
                FrameLayout.LayoutParams next = new FrameLayout.LayoutParams(width, height, Gravity.TOP | Gravity.LEFT);
                next.leftMargin = left;
                next.topMargin = top;
                view.setLayoutParams(next);
                writes++;
            }
        }

        @Override boolean apply(int changed, int paragraph, int ink, double[] boxes) {
            StaticLayout next = pool.get(paragraph);
            int[] edges = Bounds.pixels(changed, boxes, scale);
            if (edges == null || ((changed & 4) != 0 && next == null)) return false;
            if (column == null) attach();
            if ((changed & 2) != 0) place(column, edges, 0);
            if ((changed & 4) != 0) {
                place(label, edges, 4);
                label.paragraph = next;
                label.setContentDescription(next.getText());
            }
            if ((changed & 8) != 0) place(button, edges, 8);
            if (ink >= 0) {
                tinted = ink != 0;
                inks++;
            }
            if ((changed & 4) != 0 || ink >= 0) {
                label.paragraph.getPaint().setColor(tinted ? Color.BLUE : Color.BLACK);
                label.invalidate();
            }
            commits++;
            return true;
        }

        void stop() {
            Choreographer.getInstance().removeFrameCallback(this);
            pending = false;
            boolean clean = close(generation);
            generation = 0;
            if (button != null) {
                button.setOnClickListener(null);
                button.setOnTouchListener(null);
                label.paragraph = null;
                label.setContentDescription(null);
                column.removeAllViews();
                screen.removeView(column);
                column = null;
                button = null;
                label = null;
            }
            if (!clean || measured != retired || pool.size() != 0)
                throw new IllegalStateException("Unbalanced teardown");
        }
    }
}
