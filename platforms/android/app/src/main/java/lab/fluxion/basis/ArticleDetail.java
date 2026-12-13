package lab.fluxion.basis;

import android.graphics.Color;
import android.os.Build;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.TextView;
import android.window.BackEvent;
import android.window.OnBackAnimationCallback;
import android.window.OnBackInvokedCallback;
import android.window.OnBackInvokedDispatcher;
import java.lang.ref.WeakReference;
import lab.fluxion.basis.CounterActivity.Host;

/** A stationary input shield and a separately translated document. */
final class ArticleDetail extends FrameLayout {
    static final int START = 16, PROGRESS = 17, CANCEL = 18, COMMIT = 19, OPEN_DRAWER = 20;
    final WeakReference<Host> owner;
    final int generation, page;
    final FrameLayout sheet;
    final Button back, openDrawer;
    final boolean modal;
    final TextView excerpt;
    int transaction;
    double progress;
    private int active, pointer = -1;
    private float origin, perpendicular;
    private boolean directed;
    private final int slop;
    private final int edge;
    SystemBack system;

    ArticleDetail(Host host, int id, String text, boolean modal) {
        super(host.screen.getContext());
        owner = new WeakReference<>(host);
        generation = host.generation;
        page = id;
        this.modal = modal;
        edge = (int) Math.round(16 * host.scale);
        slop = ViewConfiguration.get(getContext()).getScaledTouchSlop();
        sheet = new FrameLayout(getContext());
        sheet.setBackgroundColor(Color.WHITE);
        if (modal) setBackgroundColor(0x52000000);
        addView(sheet, new LayoutParams(LayoutParams.MATCH_PARENT,
                modal ? (int) Math.round(320 * host.scale) : LayoutParams.MATCH_PARENT, Gravity.BOTTOM));
        back = new Button(getContext());
        back.setText(modal ? "关闭抽屉" : "返回列表");
        back.setId(View.generateViewId());
        WeakReference<ArticleDetail> target = new WeakReference<>(this);
        back.setOnClickListener(v -> {
            ArticleDetail detail = target.get();
            if (detail != null && detail.back == v) detail.closePage();
        });
        sheet.addView(back, new LayoutParams((int) Math.round(96 * host.scale),
                (int) Math.round(48 * host.scale), Gravity.TOP | Gravity.LEFT));
        if (modal) {
            openDrawer = null;
        } else {
            openDrawer = new Button(getContext());
            openDrawer.setId(View.generateViewId());
            openDrawer.setText("文章信息");
            openDrawer.setAccessibilityTraversalAfter(back.getId());
            openDrawer.setOnClickListener(v -> {
                ArticleDetail detail = target.get();
                if (detail != null && detail.openDrawer == v && detail.active == 0)
                    detail.send(OPEN_DRAWER, 0, 0);
            });
            sheet.addView(openDrawer, new LayoutParams((int) Math.round(96 * host.scale),
                    (int) Math.round(48 * host.scale), Gravity.TOP | Gravity.RIGHT));
        }
        excerpt = new TextView(getContext());
        excerpt.setText(modal ? "文章信息\n" + text : text);
        excerpt.setTextSize(24);
        excerpt.setTextColor(Color.BLACK);
        excerpt.setAccessibilityTraversalAfter(modal ? back.getId() : openDrawer.getId());
        LayoutParams body = new LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT);
        body.topMargin = (int) Math.round(64 * host.scale);
        sheet.addView(excerpt, body);
        setAccessibilityPaneTitle(modal ? "文章信息" : "文章详情");
        host.screen.addView(this, LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT);
        if (Build.VERSION.SDK_INT >= 33) {
            system = newSystemBack();
            system.register();
        }
        if (!modal) background(host, true);
    }

    private SystemBack newSystemBack() {
        return Build.VERSION.SDK_INT >= 34 ? new PredictiveBack(this) : new SystemBack(this);
    }

    void cover(boolean covered) {
        // The drawer can have been queued before our touch or predictive start.
        // Late callbacks must remain inert even when this same view is restored.
        if (covered) {
            active = 0;
            pointer = -1;
            if (Build.VERSION.SDK_INT >= 33) {
                system.unregister();
                system = null;
            }
        } else if (Build.VERSION.SDK_INT >= 33) {
            system = newSystemBack();
            system.register();
        }
        setImportantForAccessibility(covered ? IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                : IMPORTANT_FOR_ACCESSIBILITY_AUTO);
        back.setEnabled(!covered);
        openDrawer.setEnabled(!covered);
    }

    private static void background(Host host, boolean hidden) {
        host.column.setImportantForAccessibility(hidden ? IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                : IMPORTANT_FOR_ACCESSIBILITY_NO);
        for (View view : new View[]{host.toolbar.title, host.toolbar.preview})
            view.setImportantForAccessibility(hidden ? IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                    : IMPORTANT_FOR_ACCESSIBILITY_YES);
    }

    void place(Host host) {
        FrameLayout.LayoutParams title = (FrameLayout.LayoutParams) host.toolbar.title.getLayoutParams();
        FrameLayout.LayoutParams preview = (FrameLayout.LayoutParams) host.toolbar.preview.getLayoutParams();
        if (modal) {
            LayoutParams size = (LayoutParams) sheet.getLayoutParams();
            size.bottomMargin = host.dockedKeyboard;
            size.height = Math.min((int) Math.round(320 * host.scale),
                    Math.max(1, host.screen.getHeight() - size.bottomMargin - title.topMargin));
            sheet.setLayoutParams(size);
            present(transaction, progress);
        }
        sheet.setPadding(title.leftMargin + edge, modal ? edge : title.topMargin,
                Math.max(0, host.screen.getWidth() - preview.leftMargin - preview.width) + edge, 0);
    }

    void present(int tx, double value) {
        transaction = tx;
        progress = value;
        if (modal) sheet.setTranslationY((float) (value * sheet.getLayoutParams().height));
        else sheet.setTranslationX((float) (value * getWidth()));
    }

    @Override protected void onSizeChanged(int w, int h, int oldW, int oldH) {
        super.onSizeChanged(w, h, oldW, oldH);
        present(transaction, progress);
    }

    private boolean send(int event, int id, double value) {
        Host host = owner.get();
        if (host == null || host.top() != this || !host.back(generation, page, event, id, value)) return false;
        host.schedule();
        return true;
    }

    boolean begin() {
        Host host = owner.get();
        if (active != 0 || host == null || host.top() != this || host.lastBack == Integer.MAX_VALUE) return false;
        host.backDecisions++;
        if (!send(START, host.lastBack + 1, 0)) return false;
        active = ++host.lastBack;
        return true;
    }

    boolean move(double value) {
        return active != 0 && send(PROGRESS, active, value);
    }

    boolean end(boolean commit) {
        if (active == 0 || !send(commit ? COMMIT : CANCEL, active, 0)) return false;
        active = 0;
        pointer = -1;
        return true;
    }

    boolean closePage() { return begin() && end(true); }

    void systemClose() {
        if (pointer >= 0) end(false);
        closePage();
    }

    void interrupt() {
        if (!end(false) || system == null) return;
        // An invoke with no start is a valid button back. Retire the old
        // receiver so its late invoke can't look like a new button press.
        system.unregister();
        system = newSystemBack();
        system.register();
    }

    // Native predictive back wins by cancelling touch delivery. A drag
    // starting inside our left edge is also available on three-button devices.
    @Override public boolean dispatchTouchEvent(MotionEvent event) {
        Host host = owner.get();
        if (host == null || host.top() != this) return true;
        int action = event.getActionMasked();
        if (action == MotionEvent.ACTION_DOWN) {
            boolean candidate = modal ? event.getY() >= sheet.getY() && event.getY() < sheet.getY() + sheet.getHeight() &&
                    !(event.getX() >= back.getLeft() && event.getX() < back.getRight() &&
                        event.getY() - sheet.getY() >= back.getTop() &&
                        event.getY() - sheet.getY() < back.getBottom()) : event.getX() < edge;
            if (candidate && begin()) {
                pointer = event.getPointerId(0);
                origin = modal ? event.getY() : event.getX();
                perpendicular = modal ? event.getX() : event.getY();
                directed = false;
            }
        }
        if (pointer < 0) {
            super.dispatchTouchEvent(event);
            return true; // the exposed portion of the underlying list is inert
        }
        int index = event.findPointerIndex(pointer);
        if (action == MotionEvent.ACTION_CANCEL || index < 0) {
            end(false);
        } else if (action == MotionEvent.ACTION_MOVE || action == MotionEvent.ACTION_UP ||
                (action == MotionEvent.ACTION_POINTER_UP && event.getActionIndex() == index)) {
            float distance = (modal ? event.getY(index) : event.getX(index)) - origin;
            if (!directed) {
                float cross = Math.abs((modal ? event.getX(index) : event.getY(index)) - perpendicular);
                if (Math.max(Math.abs(distance), cross) <= slop && action == MotionEvent.ACTION_MOVE)
                    return true;
                if (distance <= cross) {
                    end(false);
                    return true;
                }
                directed = true;
            }
            double fraction = distance / Math.max(1, modal ? sheet.getHeight() : getWidth());
            if (action == MotionEvent.ACTION_MOVE) move(Math.min(1, Math.max(0, fraction)));
            else end(fraction > 0.5);
        }
        return true;
    }

    static class SystemBack implements OnBackInvokedCallback {
        final WeakReference<ArticleDetail> target;
        private final WeakReference<OnBackInvokedDispatcher> dispatcher;
        SystemBack(ArticleDetail view) {
            target = new WeakReference<>(view);
            dispatcher = new WeakReference<>(view.findOnBackInvokedDispatcher());
        }
        void register() {
            dispatcher.get().registerOnBackInvokedCallback(
                    OnBackInvokedDispatcher.PRIORITY_DEFAULT, this);
        }
        void unregister() {
            OnBackInvokedDispatcher source = dispatcher.get();
            if (source != null) source.unregisterOnBackInvokedCallback(this);
            dispatcher.clear();
            target.clear();
        }
        @Override public void onBackInvoked() {
            ArticleDetail d = target.get();
            if (d != null) d.systemClose();
        }
    }

    static final class PredictiveBack extends SystemBack implements OnBackAnimationCallback {
        private boolean started;
        PredictiveBack(ArticleDetail view) { super(view); }
        @Override public void onBackStarted(BackEvent event) {
            ArticleDetail d = target.get();
            if (d != null && !started) {
                if (d.pointer >= 0) d.end(false);
                started = d.begin();
            }
        }
        @Override public void onBackProgressed(BackEvent event) {
            ArticleDetail d = target.get();
            if (d != null && started) d.move(event.getProgress());
        }
        @Override public void onBackCancelled() {
            ArticleDetail d = target.get();
            if (d != null && started) d.interrupt();
            started = false;
        }
        @Override public void onBackInvoked() {
            ArticleDetail d = target.get();
            if (started) {
                if (d != null) d.end(true);
                started = false;
            } else super.onBackInvoked();
        }
    }

    void detach(Host host) {
        if (Build.VERSION.SDK_INT >= 33 && system != null) system.unregister();
        system = null;
        active = 0;
        pointer = -1;
        owner.clear();
        if (openDrawer != null) {
            openDrawer.setOnClickListener(null);
            openDrawer.setClickable(false);
        }
        back.setOnClickListener(null);
        back.setClickable(false);
        host.screen.removeView(this);
        if (!modal) background(host, false);
    }
}
