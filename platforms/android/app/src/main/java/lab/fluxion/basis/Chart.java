package lab.fluxion.basis;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PorterDuff;
import android.graphics.Rect;
import android.util.SparseBooleanArray;
import android.view.MotionEvent;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.Button;
import android.widget.ScrollView;
import java.lang.ref.WeakReference;

/** A persistent local bitmap. ScrollView alone translates its content. */
final class Chart extends View {
    static final int CHART = 65538, BOARD = 65539, GREY = 5, LOST = 9;

    static LinearLayout tools(CounterActivity.Host host) {
        LinearLayout row = new LinearLayout(host.screen.getContext());
        WeakReference<CounterActivity.Host> owner = new WeakReference<>(host);
        int kind = GREY;
        for (String label : new String[]{"底图","红块","蓝块","撤销"}) {
            Button tool = new Button(row.getContext());
            tool.setText(label);
            int action = kind++;
            tool.setOnClickListener(view -> {
                CounterActivity.Host h = owner.get();
                if (h != null && h.boardTools == view.getParent()) h.boardAction(action);
            });
            row.addView(tool, new LinearLayout.LayoutParams(0, -1, 1));
        }
        return row;
    }

    static void detachTools(LinearLayout row) {
        for (int i = 0; i < row.getChildCount(); ++i) row.getChildAt(i).setOnClickListener(null);
        ((FrameLayout)row.getParent()).removeView(row);
    }

    static final class Page extends ScrollView {
        boolean protectedStream;
        Page(Context context) {
            super(context);
            addView(new FrameLayout(context));
        }

        @Override public void requestDisallowInterceptTouchEvent(boolean disallow) {
            super.requestDisallowInterceptTouchEvent(disallow);
            protectedStream = disallow;
        }
    }

    private final WeakReference<CounterActivity.Host> owner;
    private final int generation, tag;
    private final SparseBooleanArray contacts = new SparseBooleanArray();
    Bitmap image;
    int presentations, layouts, measures, lastFlags;

    Chart(CounterActivity.Host host, int tag) {
        super(host.screen.getContext());
        this.tag = tag;
        generation = host.generation;
        owner = new WeakReference<>(host);
        setContentDescription(tag == BOARD ? "白板" : "图表");
    }

    private static Rect box(double[] data, int i, double sx, double sy) {
        return new Rect((int)Math.round(data[i]*sx), (int)Math.round(data[i+1]*sy),
                (int)Math.round((data[i]+data[i+2])*sx), (int)Math.round((data[i+1]+data[i+3])*sy));
    }

    boolean accepts(int binding, int count, double[] data) {
        CounterActivity.Host host = owner.get();
        int start = 7 + count*4;
        if (host == null || binding != tag || count < 1 || count > 64 || data.length < start
                || (data.length-start)%5 != 0 || data[2] != host.scale) return false;
        int left = Bounds.extent(data[3], host.scale), top = Bounds.extent(data[4], host.scale);
        int w = Bounds.extent(data[5], host.scale) - left, h = Bounds.extent(data[6], host.scale) - top;
        int height = Bounds.extent(data[1], host.scale);
        if (left < 0 || top < 0 || w < 1 || h < 1 || top+h > height
                || left+w > Bounds.extent(data[0], host.scale)) return false;
        return (image != null && w == image.getWidth() && h == image.getHeight()) ||
                (count == 1 && data[9] == 256 && data[10] == 160);
    }

    void present(int count, double[] data) {
        int start = 7 + count*4;
        int left = Bounds.extent(data[3], data[2]), top = Bounds.extent(data[4], data[2]);
        int w = Bounds.extent(data[5], data[2]) - left, h = Bounds.extent(data[6], data[2]) - top;
        if (image == null || w != image.getWidth() || h != image.getHeight()) {
            image = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        }
        Canvas c = new Canvas(image);
        Path clip = new Path();
        double sx = w/256., sy = h/160.;
        for (int i = 7; i < start; i += 4) {
            Rect d = box(data, i, sx, sy);
            clip.addRect(d.left, d.top, d.right, d.bottom, Path.Direction.CW);
        }
        c.clipPath(clip);
        c.drawColor(0, PorterDuff.Mode.CLEAR);
        Paint ink = new Paint(0);
        for (int i = start; i < data.length; i += 5) {
            ink.setColor(Integer.rotateRight((int)(long)data[i+4], 8));
            c.drawRect(box(data, i, sx, sy), ink);
        }
        FrameLayout.LayoutParams old = (FrameLayout.LayoutParams)getLayoutParams();
        if (old == null || w != old.width || h != old.height || left != old.leftMargin || top != old.topMargin) {
            FrameLayout.LayoutParams frame = new FrameLayout.LayoutParams(w, h);
            frame.leftMargin = left;
            frame.topMargin = top;
            setLayoutParams(frame);
        }
        invalidate();
        presentations++;
    }

    @Override protected void onDraw(Canvas canvas) {
        if (image != null) canvas.drawBitmap(image, 0, 0, null);
    }
    @Override protected void onMeasure(int width, int height) {
        measures++;
        super.onMeasure(width, height);
    }
    @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
        layouts++;
        super.onLayout(changed, l, t, r, b);
    }

    private boolean route(CounterActivity.Host host, MotionEvent event, int i, int kind) {
        int pointer = event.getPointerId(i);
        // Down opens a new stream. Every other action needs a live contact.
        boolean active = contacts.get(pointer);
        if (kind == 1 ? active : !active) return false;
        lastFlags = host.chartInput(generation, tag, pointer, kind,
                event.getX(i)*256.0/getWidth(), event.getY(i)*160.0/getHeight());
        if (lastFlags < 0) return false;
        if (kind == 1) contacts.put(pointer, true);
        if (kind >= 3) contacts.delete(pointer);
        getParent().requestDisallowInterceptTouchEvent((lastFlags & 4) != 0);
        if ((lastFlags & 1) != 0) host.schedule();
        return true; // Keep blank streams until the parent intercepts or they end.
    }

    @Override public boolean onTouchEvent(MotionEvent event) {
        CounterActivity.Host host = owner.get();
        // An attached view keeps its confirmed geometry and contacts while
        // a discarded bitmap awaits a full paint. Detach clears the owner.
        if (host == null || host.generation != generation) return false;
        switch (event.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
            case MotionEvent.ACTION_POINTER_DOWN:
                return route(host, event, event.getActionIndex(), 1);
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_POINTER_UP:
                return route(host, event, event.getActionIndex(), 3);
            case MotionEvent.ACTION_MOVE:
            case MotionEvent.ACTION_CANCEL:
                boolean cancel = event.getActionMasked() == MotionEvent.ACTION_CANCEL;
                boolean handled = false;
                for (int i = 0; i < event.getPointerCount(); ++i)
                    handled |= route(host, event, i, cancel ? 4 : 2);
                return handled;
            default:
                return false;
        }
    }

    int contacts() { return contacts.size(); }

    void detach() {
        owner.clear();
        contacts.clear();
        image = null;
        getParent().requestDisallowInterceptTouchEvent(false);
        ((FrameLayout)getParent()).removeView(this);
    }
}
