package lab.fluxion.basis;

import android.graphics.Rect;
import android.view.View;
import android.widget.ScrollView;
import lab.fluxion.basis.CounterActivity.Host;

/** The system owns dragging and flinging. The single child's exact extent
 * comes from the layout engine, including the unmounted portions. */
final class EditorViewport extends ScrollView {
    private int pending = -1, reported;
    private boolean installing;
    int corrections, scrolls, flings;

    EditorViewport(EditorColumn column) {
        super(column.getContext());
        setSaveEnabled(false);
        setOverScrollMode(OVER_SCROLL_NEVER);
        setVerticalScrollBarEnabled(false);
        setPadding(0, 0, 0, 0);
        addView(column, 0, 0);
    }

    @Override protected void measureChildWithMargins(View child, int w, int usedW, int h, int usedH) {
        LayoutParams p = (LayoutParams) child.getLayoutParams();
        child.measure(MeasureSpec.makeMeasureSpec(p.width, MeasureSpec.EXACTLY),
                MeasureSpec.makeMeasureSpec(p.height, MeasureSpec.EXACTLY));
    }

    // A retained off-screen editor can request a caret rectangle or gain
    // focus during a restore. Neither is an instruction to move the window.
    @Override protected int computeScrollDeltaToGetChildRectOnScreen(Rect rect) { return 0; }

    @Override public void fling(int velocity) {
        flings++;
        super.fling(velocity);
    }

    @Override protected void onScrollChanged(int x, int y, int oldX, int oldY) {
        super.onScrollChanged(x, y, oldX, oldY);
        if (!installing) {
            readingOrder();
            report();
        }
    }

    private void readingOrder() {
        if (getChildCount() == 0) return;
        EditorColumn column = (EditorColumn) getChildAt(0);
        Host host = column.owner.get();
        if (host != null && host.toolbar != null) host.toolbar.readingOrder(column, this);
    }

    private void report() {
        int y = getScrollY();
        if (y == reported || getChildCount() == 0) return;
        Host host = ((EditorColumn) getChildAt(0)).owner.get();
        if (host == null || host.generation == 0) return;
        if (!host.scroll(host.generation, y / host.scale))
            throw new IllegalStateException("Rejected native scroll");
        scrolls++;
        reported = y;
        pending = -1;
        host.schedule();
    }

    void correct(int pixels) {
        // scrollTo clamps against laid-out bounds. A later system scroll
        // cancels a correction waiting for the new extent.
        pending = pixels;
        requestLayout();
    }

    @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
        installing = true;
        try {
            super.onLayout(changed, l, t, r, b);
            if (pending >= 0) {
                if (getScrollY() != pending) {
                    scrollTo(0, pending);
                    corrections++;
                }
                reported = pending;
                pending = -1;
            }
        } finally {
            installing = false;
        }
        readingOrder();
        // A size change can clamp a newer scroll that displaced a pending
        // correction. In that case report the actual, now legal position.
        report();
    }
}
