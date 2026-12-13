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
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction;
import android.os.Bundle;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.Button;
import android.widget.ScrollView;
import java.lang.ref.WeakReference;

/** A persistent local bitmap. ScrollView alone translates its content. */
final class Chart extends FrameLayout {
    static final int CHART = 65538, BOARD = 65539, GREY = 5, LOST = 9, ADJUST = 10, ERASE = 11, REMOVE = 12;

    static final int CAPTION = 13, REBIND = 14, DROP_LABEL = 15, SWITCH = 16;

    // These transparent native children carry only semantics. Their hit
    // regions and identities survive incremental bitmap updates. Touch stays
    // with Chart, including a drag that crosses an element boundary.
    static final class Element extends View {
        static final int RIGHT=0x01010001, LEFT=0x01010002, UP=0x01010003,
                DOWN=0x01010004, DELETE=0x01010005;
        final int key;
        final boolean marker;

        Element(Context context, int key, boolean marker) {
            super(context);
            this.key = key;
            this.marker = marker;
            setId(View.generateViewId());
            setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_YES);
            setFocusable(true);
            setContentDescription(marker ? (key == 1 ? "标记 P" : "标记 Q") :
                    (key == 0 ? "白板操作区" : key == 1 ? "红色方块" : "蓝色方块"));
        }

        @Override public boolean onTouchEvent(MotionEvent event) { return false; }

        @Override public void onInitializeAccessibilityNodeInfo(AccessibilityNodeInfo node) {
            super.onInitializeAccessibilityNodeInfo(node);
            if (marker) {
                node.setClassName("android.widget.SeekBar");
                node.setScrollable(true);
                node.addAction(AccessibilityAction.ACTION_SCROLL_FORWARD);
                node.addAction(AccessibilityAction.ACTION_SCROLL_BACKWARD);
            } else if (key == 0) {
                node.setClassName("android.widget.Button");
                node.setClickable(true);
                node.addAction(new AccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK, "添加红块"));
            } else {
                node.addAction(new AccessibilityAction(RIGHT, "向右移动"));
                node.addAction(new AccessibilityAction(LEFT, "向左移动"));
                node.addAction(new AccessibilityAction(UP, "向上移动"));
                node.addAction(new AccessibilityAction(DOWN, "向下移动"));
                node.addAction(new AccessibilityAction(DELETE, "删除"));
            }
        }

        @Override public boolean performAccessibilityAction(int action, Bundle arguments) {
            if (!(getParent() instanceof Chart chart)) return false;
            CounterActivity.Host host = chart.owner.get();
            if (host == null || host.generation != chart.generation) return false;
            int x = 0, y = 0, kind = ADJUST;
            if (marker && action == AccessibilityNodeInfo.ACTION_SCROLL_FORWARD) y = 16;
            else if (marker && action == AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD) y = -16;
            else if (!marker && key == 0 && action == AccessibilityNodeInfo.ACTION_CLICK) kind = 6;
            else if (!marker && key > 0 && action >= RIGHT && action <= DELETE) {
                switch (action) {
                    case RIGHT: x = 8; break;
                    case LEFT: x = -8; break;
                    case UP: y = -8; break;
                    case DOWN: y = 8; break;
                    case DELETE: kind = ERASE; break;
                    default: return false;
                }
            } else return super.performAccessibilityAction(action, arguments);
            return host.canvasAction(chart.tag, key, kind, x, y) == 1;
        }
    }

    private Element element(int key) {
        for (int i = 0; i < getChildCount(); ++i) {
            Element item = (Element)getChildAt(i);
            if (item.key == key) return item;
        }
        return null;
    }

    // Called only after publication. Keep native children out of the
    // parent layout pass. They don't contribute to the surface size.
    void refreshElements() {
        CounterActivity.Host h = owner.get();
        if (h == null || image == null) return;
        boolean marker = tag == CHART, removed = false;
        int previous = View.NO_ID;
        int index = 0;
        for (int key = marker ? 1 : 0; key <= 2; key++) {
            Element current = element(key);
            int x, y, width, height;
            String value = null;
            if (marker) {
                x = key == 1 ? 52 : 180;
                y = h.stat(generation,key == 1 ? 23 : 31)-12;
                width = height = 24;
                value = Integer.toString(y+12);
            } else if (key == 0) {
                x = y = 0;
                width = 256;
                height = 40;
            } else {
                int field = key == 1 ? 33 : 35;
                x = h.stat(generation,field);
                if (x < 0) {
                    if (current != null) {
                        removeViewInLayout(current);
                        removed = true;
                    }
                    continue;
                }
                y = h.stat(generation,field+1);
                width = height = 48;
                value = x+", "+y;
            }
            double sx = image.getWidth()/256., sy = image.getHeight()/160.;
            int left = (int)Math.round(x*sx), top = (int)Math.round(y*sy);
            int right = (int)Math.round((x+width)*sx), bottom = (int)Math.round((y+height)*sy);
            if (current == null) {
                current = new Element(getContext(), key, marker);
                addViewInLayout(current,index,new LayoutParams(right-left,bottom-top),true);
            }
            current.setAccessibilityTraversalAfter(previous);
            previous = current.getId();
            current.setStateDescription(value);
            LayoutParams bounds = (LayoutParams)current.getLayoutParams();
            bounds.leftMargin = left;
            bounds.topMargin = top;
            bounds.width = right-left;
            bounds.height = bottom-top;
            current.measure(MeasureSpec.makeMeasureSpec(bounds.width,MeasureSpec.EXACTLY),
                            MeasureSpec.makeMeasureSpec(bounds.height,MeasureSpec.EXACTLY));
            current.layout(left,top,right,bottom);
            index++;
        }
        if (removed) focusOperations();
    }

    void focusOperations() {
        Element operations = element(0);
        if (operations != null) {
            operations.requestFocus();
            operations.performAccessibilityAction(AccessibilityNodeInfo.ACTION_ACCESSIBILITY_FOCUS,null);
        }
    }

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
    int presentations, layouts, measures, lastFlags, textDraws;

    Chart(CounterActivity.Host host, int tag) {
        super(host.screen.getContext());
        this.tag = tag;
        generation = host.generation;
        owner = new WeakReference<>(host);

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
        setWillNotDraw(false);
        setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO);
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
        CounterActivity.Host host = owner.get();
        if (tag == CHART && host.canvasRecord != null && host.canvasRecord[7] != 0) {
            int save = c.save();
            c.translate((float)(host.canvasRecord[8]*sx), (float)(host.canvasRecord[9]*sy));
            c.scale((float)(sx/host.scale), (float)(sy/host.scale));
            host.canvasCandidate.draw(c);
            c.restoreToCount(save);
            textDraws++;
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
        return dispatchPointer(host,event.getPointerId(i),kind,
                event.getX(i)*256.0/getWidth(),event.getY(i)*160.0/getHeight());
    }

    private boolean dispatchPointer(CounterActivity.Host host, int pointer, int kind, double x, double y) {
        // Down opens a new stream. Every other action needs a live contact.
        boolean active = contacts.get(pointer);
        if (kind == 1 ? active : !active) return false;
        lastFlags = host.chartInput(generation, tag, pointer, kind, x, y);
        if (lastFlags < 0) return false;
        if (kind == 1) contacts.put(pointer, true);
        if (kind >= 3) contacts.delete(pointer);
        getParent().requestDisallowInterceptTouchEvent((lastFlags & 4) != 0);
        if ((lastFlags & 1) != 0) host.schedule();
        host.didRoute(this,pointer,kind);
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
                // Palm rejection can cancel one pointer while its peers continue.
                return route(host, event, event.getActionIndex(),
                        (event.getFlags() & MotionEvent.FLAG_CANCELED) != 0 ? 4 : 3);
            case MotionEvent.ACTION_MOVE:
            case MotionEvent.ACTION_CANCEL:
                boolean cancel = event.getActionMasked() == MotionEvent.ACTION_CANCEL;
                boolean handled = false;
                for (int i = 0; i < event.getPointerCount(); ++i)
                    handled |= route(host, event, i, cancel ? 4 : 2);
                // CANCEL ends this whole gesture. A parent can supply fewer
                // coordinates than we have contacts. Locus uses each last
                // known position, so no synthetic movement is necessary.
                if (cancel && handled) {
                    while (contacts.size() > 0) {
                        if (!dispatchPointer(host,contacts.keyAt(0),4,0,0)) return false;
                    }
                }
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
        removeAllViewsInLayout();
        ((FrameLayout)getParent()).removeView(this);
    }
}
