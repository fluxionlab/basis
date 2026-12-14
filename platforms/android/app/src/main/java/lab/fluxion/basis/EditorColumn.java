package lab.fluxion.basis;

import android.graphics.Rect;
import android.text.Editable;
import android.text.InputFilter;
import android.text.NoCopySpan;
import android.text.SpanWatcher;
import android.text.Spannable;
import android.text.Spanned;
import android.util.SparseArray;
import android.view.Gravity;
import android.view.autofill.AutofillValue;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputConnectionWrapper;
import android.view.inputmethod.TextAttribute;
import android.widget.EditText;
import android.widget.FrameLayout;
import java.lang.ref.WeakReference;
import java.lang.reflect.Proxy;
import java.util.Collections;
import java.util.LinkedHashSet;
import java.util.Set;
import java.util.WeakHashMap;
import lab.fluxion.basis.CounterActivity.Host;

/** One retained EditText per live tag. Only a host replacement restores focus. */
final class EditorColumn extends FrameLayout {
    static final int STRIDE = Bounds.EDITOR_STRIDE, LIMIT = 256;
    final WeakReference<Host> owner;
    final SparseArray<Field> fields = new SparseArray<>();
    final LinkedHashSet<Field> dirty = new LinkedHashSet<>();
    int mounts, removals, frameWrites, updates, texts, selections, setters;
    int measures, layouts, snapshots, decisions;
    int allocations, reuses, peak, requests, traversals, passes;
    double contentWidth, contentHeight;

    EditorColumn(Host host) {
        super(host.screen.getContext());
        owner = new WeakReference<>(host);
        // Keep automatic focus search off the first editable row.
        setFocusableInTouchMode(true);
        setDescendantFocusability(FOCUS_BEFORE_DESCENDANTS);
    }

    @Override protected void onMeasure(int width, int height) {
        super.onMeasure(width, height);
        passes++;
    }

    @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
        super.onLayout(changed, l, t, r, b);
        traversals++;
    }

    static LayoutParams[] frames(double[] batch, int count, double scale) {
        int[][] pixels = Bounds.editor(batch, count, scale);
        if (pixels == null) return null;
        LayoutParams[] frames = new LayoutParams[count + 1];
        for (int i = 0; i <= count; i++) {
            int[] edges = pixels[i];
            if (edges == null) continue;
            LayoutParams p = new LayoutParams(edges[2] - edges[0], edges[3] - edges[1],
                    Gravity.LEFT | Gravity.TOP);
            p.leftMargin = edges[0];
            p.topMargin = edges[1];
            frames[i] = p;
        }
        return frames;
    }

    private static final class Value {
        final String text;
        final int version, start, end, mark, limit;
        final boolean focused;

        Value(double[] row, int i, String text) {
            this.text = text;
            version = (int) row[i + 8];
            start = (int) row[i + 9];
            end = (int) row[i + 10];
            mark = (int) row[i + 11];
            limit = (int) row[i + 12];
            focused = row[i + 13] != 0;
        }

        Value(Field field, int version) {
            this.version = version;
            Editable editable = field.getText();
            text = editable.toString();
            start = Math.min(field.getSelectionStart(), field.getSelectionEnd());
            end = Math.max(field.getSelectionStart(), field.getSelectionEnd());
            mark = BaseInputConnection.getComposingSpanStart(editable);
            limit = BaseInputConnection.getComposingSpanEnd(editable);
            focused = field.isFocused();
        }

        boolean same(Value v) {
            return text.equals(v.text) && start == v.start && end == v.end && mark == v.mark
                    && limit == v.limit && focused == v.focused;
        }
    }

    // A span-only finishComposingText need not produce a text or caret change.
    private static final class Marks implements SpanWatcher, NoCopySpan {
        private final WeakReference<Field> target;
        Marks(Field field) { target = new WeakReference<>(field); }

        private void changed(Spannable text) {
            Field field = target.get();
            if (field != null && field.last != null && (
                    BaseInputConnection.getComposingSpanStart(text) != field.last.mark ||
                    BaseInputConnection.getComposingSpanEnd(text) != field.last.limit)) field.changed();
        }

        @Override public void onSpanAdded(Spannable s, Object o, int a, int b) { changed(s); }
        @Override public void onSpanRemoved(Spannable s, Object o, int a, int b) { changed(s); }
        @Override public void onSpanChanged(Spannable s, Object o, int a, int b, int c, int d) { changed(s); }
    }

    static final class Field extends EditText {
        final int generation;
        int key, tag, measures, layouts, requests;
        // An IME may hold more than one connection. Sever every old target
        // on unbind, including selection, deletion and composition methods.
        private final Set<Connection> connections =
                Collections.newSetFromMap(new WeakHashMap<>());
        private static final InputConnection INACTIVE = (InputConnection) Proxy.newProxyInstance(
                Field.class.getClassLoader(), new Class<?>[]{InputConnection.class}, (proxy, method, args) -> {
                    if (method.getReturnType() == boolean.class) return false;
                    if (method.getReturnType() == int.class) return 0;
                    return null;
                });
        private final Marks marks = new Marks(this);
        private Value last;
        private boolean installing = true;

        Field(Host host) {
            super(host.screen.getContext());
            generation = host.generation;
            setSaveEnabled(false);
            setFilters(new InputFilter[]{new InputFilter.LengthFilter(LIMIT)});
        }

        void updateOneTimeCodeKey(int selected) {
            // AndroidX HintConstants.AUTOFILL_HINT_SMS_OTP for a single whole-code field.
            if (key == selected) setAutofillHints("smsOTPCode");
            else setAutofillHints();
        }

        void bind(int key, int tag, int selected) {
            this.key = key;
            this.tag = tag;
            if (last != null) {
                // API 35 ignores a null reset for an implicitly allocated ID.
                // Make the current ID explicit while detached, then retire it
                // so the next content gets a fresh ID from the view context.
                setAutofillId(getAutofillId());
                setAutofillId(null);
                last = null;
                setText("", BufferType.EDITABLE);
                scrollTo(0, 0);
            }
            if (key == selected) updateOneTimeCodeKey(selected);
            watchMarks();
        }

        private void watchMarks() {
            Editable text = getText();
            if (text.getSpanStart(marks) < 0) text.setSpan(marks, 0, text.length(), Spanned.SPAN_INCLUSIVE_INCLUSIVE);
        }

        @Override public void autofill(AutofillValue value) {
            super.autofill(value);
            // TextView can replace its entire Editable, dropping NoCopySpan watchers.
            if (column() != null) watchMarks();
        }

        int version() { return last.version; }
        EditorColumn column() { return (EditorColumn) getParent(); }

        private void changed() {
            EditorColumn column = column();
            if (installing || column == null) return;
            column.dirty.add(this);
            column.owner.get().schedule();
        }

        @Override public void requestLayout() {
            super.requestLayout();
            requests++;
            if (column() != null) column().requests++;
        }

        @Override protected void onMeasure(int w, int h) {
            if (MeasureSpec.getMode(w) != MeasureSpec.EXACTLY || MeasureSpec.getMode(h) != MeasureSpec.EXACTLY)
                throw new IllegalStateException("Editor needs exact layout bounds");
            super.onMeasure(w, h);
            measures++;
            if (column() != null) column().measures++;
        }

        @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
            super.onLayout(changed, l, t, r, b);
            layouts++;
            if (column() != null) column().layouts++;
        }

        @Override protected void onSelectionChanged(int a, int b) {
            super.onSelectionChanged(a, b);
            changed();
        }

        @Override protected void onFocusChanged(boolean focused, int direction, Rect old) {
            super.onFocusChanged(focused, direction, old);
            changed();
        }

        @Override protected void onTextChanged(CharSequence s, int start, int before, int count) {
            super.onTextChanged(s, start, before, count);
            changed();
        }

        // Reject an oversized IME replacement before it removes composing
        // spans or changes the selection. The filter also bounds paste.
        private boolean accepts(CharSequence replacement) {
            EditorColumn column = column();
            if (column == null) return false;
            column.decisions++;
            Editable text = getText();
            int a = BaseInputConnection.getComposingSpanStart(text);
            int b = BaseInputConnection.getComposingSpanEnd(text);
            int removed = a < 0 ? Math.abs(getSelectionEnd() - getSelectionStart()) : b - a;
            return replacement.length() <= LIMIT - text.length() + removed;
        }

        private static final class Connection extends InputConnectionWrapper {
            private final WeakReference<Field> field;

            Connection(InputConnection target, Field owner) {
                super(target, true);
                field = new WeakReference<>(owner);
            }

            private boolean accepts(CharSequence text) {
                Field owner = field.get();
                return owner != null && owner.accepts(text);
            }

            void disconnect() {
                field.clear();
                super.closeConnection();
                setTarget(INACTIVE);
            }

            @Override public boolean commitText(CharSequence text, int position) {
                return accepts(text) && super.commitText(text, position);
            }

            @Override public boolean setComposingText(CharSequence text, int position) {
                return accepts(text) && super.setComposingText(text, position);
            }

            @Override public boolean commitText(CharSequence text, int position, TextAttribute attr) {
                return accepts(text) && super.commitText(text, position, attr);
            }

            @Override public boolean setComposingText(CharSequence text, int position, TextAttribute attr) {
                return accepts(text) && super.setComposingText(text, position, attr);
            }
        }

        @Override public InputConnection onCreateInputConnection(EditorInfo info) {
            InputConnection connection = super.onCreateInputConnection(info);
            if (connection == null) return null;
            Connection wrapper = new Connection(connection, this);
            synchronized (connections) {
                connections.add(wrapper);
            }
            return wrapper;
        }

        boolean synchronize() {
            Value value = new Value(this, last.version + 1);
            if (value.same(last)) return true;
            EditorColumn column = column();
            if (!column.owner.get().snapshot(generation, tag, value.version, value.text,
                    value.start, value.end, value.mark, value.limit, value.focused)) return false;
            last = value;
            column.snapshots++;
            return true;
        }

        boolean install(Value value) {
            boolean fresh = last == null;
            // Recheck native input during submit. A newer event stays queued
            // for the next tick and must never be overwritten by this one.
            if (!fresh && (!synchronize() || last.version != value.version || last.mark >= 0
                    || (value.text.equals(last.text) && last.start == value.start && last.end == value.end)))
                return true;
            installing = true;
            EditorColumn column = column();
            if (!fresh && (last.start != value.start || last.end != value.end)) column.selections++;
            if (fresh && value.focused && !requestFocus()) return false;
            if (!value.text.contentEquals(getText())) {
                getText().replace(0, getText().length(), value.text);
                if (!fresh) column.texts++;
            }
            if (fresh && value.mark >= 0) {
                InputConnection input = onCreateInputConnection(new EditorInfo());
                if (input == null || !input.setComposingRegion(value.mark, value.limit)) return false;
            }
            if (getSelectionStart() != value.start || getSelectionEnd() != value.end) {
                setSelection(value.start, value.end);
                if (!fresh) column.setters++;
            }
            last = value;
            installing = false;
            column.updates++;
            return !fresh || value.same(new Value(this, value.version));
        }

        void detach() {
            installing = true;
            EditorColumn column = column();
            Connection[] active;
            synchronized (connections) {
                active = connections.toArray(new Connection[0]);
                connections.clear();
            }
            for (Connection connection : active) if (connection != null) connection.disconnect();
            cancelPendingInputEvents();
            column.dirty.remove(this);
            getText().removeSpan(marks);
            if (key == column.owner.get().oneTimeCodeKey) updateOneTimeCodeKey(0);
            if (isFocused()) column.requestFocus();
            column.removeView(this);
            column.removals++;
        }
    }

    boolean synchronize() {
        for (Field field : dirty) if (!field.synchronize()) return false;
        dirty.clear();
        return true;
    }

    boolean apply(boolean first, boolean reordered, double[] changes, String[] values, LayoutParams[] frames) {
        if (first) requestFocus();
        Field[] next = new Field[values.length];
        SparseArray<Field> removed = fields.clone();
        EditorViewport viewport = getParent() instanceof EditorViewport ? (EditorViewport) getParent() : null;
        for (int i = 0; i < next.length; i++) removed.remove((int) changes[(i + 1) * STRIDE + 1]);
        // A late edit can arrive during submit on a field about to leave.
        if (viewport != null && removed.size() > 0 && !synchronize()) return false;
        boolean changed = false;
        for (int i = 0; i < next.length; i++) {
            int offset = (i + 1) * STRIDE;
            int key = (int) changes[offset], tag = (int) changes[offset + 1];
            Field field = fields.get(tag);
            if (field == null) {
                if (viewport != null && removed.size() > 0) {
                    field = removed.valueAt(0);
                    removed.removeAt(0);
                    fields.remove(field.tag);
                    field.detach();
                    reuses++;
                } else {
                    field = new Field(owner.get());
                    allocations++;
                }
                field.bind(key, tag, owner.get().oneTimeCodeKey);
                fields.put(tag, field);
                addView(field, frames[i + 1]);
                mounts++;
                peak = Math.max(peak, getChildCount());
            }
            next[i] = field;
            changed |= getChildAt(i) != field;
        }
        // Moving an attached child to the front does not detach its window
        // or input connection. Preserve even a focused, composing EditText.
        if (reordered && changed) for (Field field : next) bringChildToFront(field);
        if (frames[0] != null) {
            contentWidth = changes[6];
            contentHeight = changes[7];
            if (viewport == null) {
                setLayoutParams(frames[0]);
            } else {
                double scale = owner.get().scale;
                viewport.setLayoutParams(frames[0]);
                setLayoutParams(new LayoutParams(Bounds.extent(contentWidth, scale),
                        Bounds.extent(contentHeight, scale), Gravity.TOP | Gravity.LEFT));
            }
            frameWrites++;
        }
        for (int i = 0; i < next.length; i++) {
            if (frames[i + 1] != null) {
                LayoutParams old = (LayoutParams) next[i].getLayoutParams(), frame = frames[i + 1];
                if (old.width != frame.width || old.height != frame.height) {
                    next[i].setLayoutParams(frame);
                } else if (old.leftMargin != frame.leftMargin || old.topMargin != frame.topMargin) {
                    // A translation needs the parent pass, not a new text measurement.
                    old.leftMargin = frame.leftMargin;
                    old.topMargin = frame.topMargin;
                    requestLayout();
                }
                frameWrites++;
            }
            if (values[i] != null && !next[i].install(new Value(changes, (i + 1) * STRIDE, values[i]))) {
                if (first) return false;
                throw new IllegalStateException("Invalid fresh editor snapshot");
            }
        }
        for (int i = 0; i < removed.size(); i++) {
            fields.remove(removed.keyAt(i));
            removed.valueAt(i).detach();
        }
        if (viewport != null && changes[8] == 1) {
            Host host = owner.get();
            if (host.offsetCurrent(host.generation)) viewport.correct(Bounds.extent(changes[9], host.scale));
        }
        return true;
    }

    void detach() {
        if (getParent() instanceof EditorViewport) ((EditorViewport) getParent()).removeView(this);
        for (int i = 0; i < fields.size(); i++) fields.valueAt(i).detach();
        fields.clear();
        owner.clear();
    }
}
