package lab.fluxion.basis;

import android.content.Context;
import android.graphics.Color;
import android.graphics.Canvas;
import android.text.StaticLayout;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.Button;
import android.widget.TextView;
import java.lang.ref.WeakReference;
import lab.fluxion.basis.CounterActivity.Host;

/** Three siblings in the editor's screen. The preview and its indicator
 * share the same two physical edges and only the button accepts input. */
final class DocumentToolbar {
    static final int DOWN = 4, CANCEL = 5, RELEASE = 6, BACKGROUND = 7, FOREGROUND = 8,
            ACCENT = 9, DARK = 10, LIGHT = 11, ACTIVATE = 12;
    private static final int PRESSED = 2, EMPHASIZED = 4, NIGHT = 8;
    final Title title;
    final Preview preview;
    final View indicator;
    final Input input;
    private int flags;

    int layouts() { return title.layouts + preview.layouts; }
    int measures() { return title.measures + preview.measures; }

    static final class Title extends TextView {
        private int layouts, measures;
        StaticLayout paragraph;
        int draws;
        Title(Context context) { super(context); }
        @Override protected void onDraw(Canvas canvas) {
            if (paragraph == null) { super.onDraw(canvas); return; }
            int save = canvas.save();
            canvas.translate(0, (getHeight() - paragraph.getHeight()) / 2f);
            paragraph.getPaint().setColor(getCurrentTextColor());
            paragraph.draw(canvas);
            canvas.restoreToCount(save);
            draws++;
        }
        @Override protected void onMeasure(int w, int h) {
            measures++;
            super.onMeasure(w, h);
        }
        @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
            layouts++;
            super.onLayout(changed, l, t, r, b);
        }
    }

    static final class Preview extends Button {
        private int layouts, measures;
        Preview(Context context) { super(context); }
        @Override protected void onMeasure(int w, int h) {
            measures++;
            super.onMeasure(w, h);
        }
        @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
            layouts++;
            super.onLayout(changed, l, t, r, b);
        }
    }

    // Neither the listener nor the controls own a toolbar, sibling or host.
    static final class Input implements View.OnClickListener, View.OnTouchListener {
        final WeakReference<Host> owner;
        private int pointer = -1;

        Input(Host host) { owner = new WeakReference<>(host); }

        @Override public void onClick(View view) {
            Host host = owner.get();
            if (host != null) host.documentInput(ACTIVATE);
        }

        @Override public boolean onTouch(View view, MotionEvent motion) {
            Host host = owner.get();
            if (host == null) return false;
            int action = motion.getActionMasked();
            int index = motion.getActionIndex();
            if (action == MotionEvent.ACTION_DOWN) {
                pointer = motion.getPointerId(index);
                return host.documentInput(DOWN);
            }
            if (action == MotionEvent.ACTION_CANCEL) {
                pointer = -1;
                host.documentInput(CANCEL);
            } else if ((action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_POINTER_UP)
                    && pointer == motion.getPointerId(index)) {
                pointer = -1;
                float x = motion.getX(index), y = motion.getY(index);
                host.documentInput(x >= 0 && y >= 0 && x < view.getWidth() && y < view.getHeight()
                        ? RELEASE : CANCEL);
            }
            return true;
        }
    }

    DocumentToolbar(Host host, boolean rich) {
        Context context = host.screen.getContext();
        title = new Title(context);
        if (!rich) title.setText("文章");
        title.setGravity(Gravity.CENTER_VERTICAL);
        preview = new Preview(context);
        preview.setText("预览");
        preview.setTextColor(Color.WHITE);
        preview.setStateListAnimator(null);
        preview.setElevation(0);
        preview.setBackgroundColor(0xff144aa6);
        preview.setPadding(0, 0, 0, 0);
        input = new Input(host);
        preview.setOnClickListener(input);
        preview.setOnTouchListener(input);
        indicator = new View(context);
        indicator.setBackgroundColor(0x66000000);
        indicator.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        for (View v : new View[]{title, preview}) {
            v.setId(View.generateViewId());
            v.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
        }
        preview.setAccessibilityTraversalAfter(title.getId());
        host.screen.addView(title);
        host.screen.addView(preview);
        host.screen.addView(indicator);
        host.editors.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        host.column.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
    }

    void apply(Host host, int next, int[] edges, boolean reordered, boolean adopted) {
        if (edges != null) {
            host.place(title, edges, 0);
            host.place(preview, edges, 4);
            host.place(indicator, edges, 4);
        }
        if (title.paragraph != null && (adopted || reordered)) {
            float size = title.paragraph.getPaint().getTextSize();
            for (int i = 0; i < host.editors.fields.size(); i++) {
                EditorColumn.Field field = (EditorColumn.Field) host.editors.getChildAt(i);
                if (field.getTextSize() != size) field.setTextSize(TypedValue.COMPLEX_UNIT_PX, size);
            }
        }
        boolean dark = (next & NIGHT) != 0;
        int changed = next ^ flags;
        if (flags == 0 || (changed & PRESSED) != 0)
            indicator.setAlpha((next & PRESSED) == 0 ? 0 : 1);
        if (flags == 0 || (changed & (NIGHT | EMPHASIZED)) != 0) {
            title.setTextColor((next & EMPHASIZED) != 0 ? (dark ? Color.CYAN : Color.BLUE)
                    : (dark ? Color.WHITE : Color.BLACK));
            host.inks++;
        }
        if (flags == 0 || (changed & NIGHT) != 0) {
            host.screen.setBackgroundColor(dark ? Color.BLACK : Color.WHITE);
            host.editors.setBackgroundColor(dark ? Color.BLACK : Color.WHITE);
        }
        if (flags == 0 || (changed & NIGHT) != 0 || reordered) {
            for (int i = 0; i < host.editors.fields.size(); i++) {
                EditorColumn.Field row = (EditorColumn.Field) host.editors.getChildAt(i);
                if (row.getId() == View.NO_ID) row.setId(View.generateViewId());
                int ink = dark ? Color.WHITE : Color.BLACK;
                if (row.getCurrentTextColor() != ink) row.setTextColor(ink);
                // A ColorDrawable already installed on the first frame can
                // be retinted without changing padding or requesting layout.
                row.setBackgroundColor(dark ? Color.DKGRAY : Color.WHITE);
            }
        }
        flags = next;
    }

    int flags() { return flags; }

    void readingOrder(EditorColumn column, EditorViewport scroll) {
        int previous = preview.getId();
        Host host = column.owner.get();
        if (host == null) return;
        for (int i = 0; i < column.fields.size(); ++i) {
            EditorColumn.Field row = (EditorColumn.Field) column.getChildAt(i);
            if (row.key == 1 && host.illustration != null) {
                View picture = host.illustration;
                boolean show = picture.getBottom() > scroll.getScrollY()
                        && picture.getTop() < scroll.getScrollY() + scroll.getHeight();
                picture.setImportantForAccessibility(show ? View.IMPORTANT_FOR_ACCESSIBILITY_YES
                        : View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
                picture.setAccessibilityTraversalAfter(show ? previous : View.NO_ID);
                if (show) previous = picture.getId();
            }
            boolean visible = row.getBottom() > scroll.getScrollY()
                    && row.getTop() < scroll.getScrollY() + scroll.getHeight();
            row.setImportantForAccessibility(visible ? View.IMPORTANT_FOR_ACCESSIBILITY_YES
                    : View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
            row.setAccessibilityTraversalAfter(visible ? previous : View.NO_ID);
            if (visible) previous = row.getId();
        }
    }

    void detach(Host host) {
        title.paragraph = null;
        input.owner.clear();
        preview.setOnClickListener(null);
        preview.setOnTouchListener(null);
        preview.setClickable(false);
        host.screen.removeView(indicator);
        host.screen.removeView(preview);
        host.screen.removeView(title);
        if (host.generation != 0) {
            host.screen.setBackgroundColor(Color.WHITE);
            host.editors.setBackgroundColor(Color.TRANSPARENT);
        }
        host.editors.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_AUTO);
        host.column.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_AUTO);
        for (int i = 0; i < host.editors.fields.size(); ++i) {
            EditorColumn.Field row = (EditorColumn.Field) host.editors.getChildAt(i);
            if (host.generation != 0) {
                row.setTextColor(Color.BLACK);
                row.setBackgroundColor(Color.WHITE);
            }
            row.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_AUTO);
            row.setAccessibilityTraversalAfter(View.NO_ID);
        }
    }
}
