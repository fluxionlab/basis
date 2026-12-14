package lab.fluxion.basis;

import static org.junit.Assert.*;
import static lab.fluxion.basis.EditorJourney.*;

import android.os.SystemClock;
import android.view.View;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.widget.FrameLayout;
import androidx.test.core.app.ActivityScenario;
import java.util.HashMap;
import java.util.StringJoiner;
import java.util.function.Consumer;
import lab.fluxion.basis.CounterActivity.Host;
import lab.fluxion.basis.EditorColumn.Field;

abstract class EditorDevice {
    static final int ROW = 1000, STRIDE = 512;
    final HashMap<Integer, int[]> identities = new HashMap<>();
    FrameLayout root;
    Host application;
    double density = 2;

    static class Replay extends Host {
        android.content.res.Configuration configuration;
        @Override android.content.res.Configuration configuration() {
            return configuration == null ? super.configuration() : configuration;
        }

        int calls, boxes, values, candidate;
        boolean reject;
        double proposed = -1;
        Runnable duringApply;
        boolean holdImage, manualFrames;
        @Override void schedule() { if (!manualFrames) super.schedule(); }

        volatile Decode delivery;

        @Override void deliverPicture(Decode job) {
            if (!holdImage) { super.deliverPicture(job); return; }
            assertSame(android.os.Looper.getMainLooper(), android.os.Looper.myLooper());
            delivery = job;
        }

        void publishImage() {
            assertNotNull(delivery);
            super.deliverPicture(delivery);
            delivery = null;
        }

        Replay(FrameLayout screen, double density) {
            super(screen);
            scale = density;
        }

        EditorViewport viewport() { return (EditorViewport) column; }

        @Override boolean applyEditors(boolean reordered, double[] changes, String[] texts, int paragraph,
                int permille, int mask, int page, int drawerId, int transaction, double progress, String excerpt) {
            calls++;
            candidate = paragraph;
            proposed = changes[8] == 1 ? changes[9] : -1;
            if (duringApply != null) duringApply.run();
            for (int i = 0; i < changes.length; i += EditorColumn.STRIDE)
                if (changes[i + 4] != changes[i + 2]) boxes++;
            for (String s : texts) if (s != null) values++;
            return !reject && super.applyEditors(reordered, changes, texts, paragraph, permille, mask, page, drawerId, transaction, progress, excerpt);
        }

        int read(int index) { return stat(generation, index); }
        boolean business(int action) { return fixture(generation, action); }
        Field field(int index) { return (Field) editors.getChildAt(index); }
    }

    static void layout(FrameLayout screen) {
        int w = screen.getLayoutParams().width;
        int h = screen.getLayoutParams().height;
        screen.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY));
        screen.layout(0, 0, w, h);
    }

    void device(Consumer<CounterActivity> run) {
        scenario(app -> app.onActivity(run::accept));
    }

    void scenario(Consumer<ActivityScenario<CounterActivity>> run) {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            long until = SystemClock.uptimeMillis() + 10000;
            do {
                app.onActivity(a -> {
                    if (a.host != null && a.host.editors != null && a.host.column.isLaidOut() && a.hasWindowFocus())
                        application = a.host;
                });
                if (application != null) break;
                SystemClock.sleep(16);
            } while (SystemClock.uptimeMillis() < until);
            assertNotNull(application);
            app.onActivity(a -> {
                assertSame(a.host, application);
                assertEquals(1, a.host.sessions());
                root = new FrameLayout(a);
                a.host.screen.addView(root, 640, 240);
                layout(root);
            });
            run.accept(app);
            app.onActivity(a -> {
                assertEquals(0, root.getChildCount());
                a.host.screen.removeView(root);
                assertEquals(1, a.host.sessions());
                a.host.stop();
                assertEquals(0, a.host.sessions());
            });
        }
    }

    static Field[] fields(EditorColumn column) {
        Field[] fields = new Field[column.fields.size()];
        Host host = column.owner.get();
        assertEquals(fields.length + (host != null && host.illustration != null ? 1 : 0), column.getChildCount());
        for (int i = 0; i < fields.length; i++) fields[i] = (Field) column.getChildAt(i);
        return fields;
    }

    static int codeTag(Host h, int key) {
        assertNull(h.login);
        int tag = 0;
        for (Field f : fields(h.editors)) {
            if (f.key == key) {
                assertArrayEquals(new String[]{"smsOTPCode"}, f.getAutofillHints());
                tag = f.tag;
            } else {
                assertNull(f.getAutofillHints());
            }
        }
        return tag;
    }

    static void detached(Field f) {
        assertNull(f.getAutofillHints());
        assertNull(f.getParent());
        assertFalse(f.isAttachedToWindow());
        assertFalse(f.isFocused());
    }

    static void released(DocumentToolbar toolbar) {
        assertNull(toolbar.preview.getParent());
        assertNull(toolbar.title.getParent());
        assertNull(toolbar.indicator.getParent());
        assertNull(toolbar.input.owner.get());
        assertFalse(toolbar.preview.hasOnClickListeners());
        assertFalse(toolbar.preview.performClick());
    }

    static void released(Replay old, EditorColumn column, Field[] fields) {
        for (Field f : fields) detached(f);
        assertNull(column.getParent());
        assertNull(column.owner.get());
        assertEquals(0, column.fields.size());
        assertEquals(0, column.getChildCount());
        assertTrue(column.dirty.isEmpty());
        assertEquals(column.mounts, column.removals);
        assertEquals(0, old.generation);
        assertFalse(old.pending);
        assertNull(old.toolbar);
        assertNull(old.column);
        assertNull(old.editors);
        assertEquals(0, old.pool.size());
        assertEquals(0, old.resources.size());
        assertTrue(old.drawings.isEmpty());
    }

    Replay newHost() { return new Replay(root, density); }

    Replay mount(Replay old) {
        Replay h = newHost();
        if (old == null) {
            identities.clear();
            h.start();
        } else {
            EditorColumn before = old.editors;
            Field[] previous = fields(before);
            DocumentToolbar toolbar = old.toolbar;
            h.inherit(old);
            if (toolbar != null) released(toolbar);
            released(old, before, previous);
            assertTrue(h.flush());
        }
        assertEquals(2, h.sessions());
        assertEquals(1, h.commits);
        assertSame(h.column, root.getChildAt(0));
        return h;
    }

    static void close(Replay h) {
        int generation = h.generation;
        EditorColumn before = h.editors;
        FrameLayout container = h.column;
        Field[] previous = fields(before);
        DocumentToolbar toolbar = h.toolbar;
        h.stop();
        if (toolbar != null) released(toolbar);
        released(h, before, previous);
        assertNull(container.getParent());
        assertEquals(0, container.getChildCount());
        assertEquals(1, h.sessions());
        assertEquals(-1, h.stat(generation, 11));
        assertFalse(h.tick(generation));
    }

    static InputConnection input(Field b) {
        InputConnection ic = b.onCreateInputConnection(new EditorInfo());
        assertNotNull(ic);
        return ic;
    }

    static boolean action(Replay h, Field b, int action) {
        switch (action) {
            case 0: return true;
            case 1: return b.requestFocus();
            case 2: return input(b).setComposingText(TEXT[action], 1);
            case 3: return h.moveEditor(b, 0);
            case 4: case 60: case 62: return input(b).commitText(TEXT[action], 1);
            case 61: return input(b).setSelection(SAMPLE[action][1], SAMPLE[action][2]);
            case 63: return input(b).finishComposingText();
            case 18: case 64: case 65: case 66:
                int sample = action == 18 ? 66 : action;
                int[] v = SAMPLE[sample];
                return h.snapshot(b.generation, b.tag, v[0], TEXT[sample], v[1], v[2], v[3], v[4], true);
            default: return h.business(action);
        }
    }

    static int[] edit(Field field) {
        return new int[]{field.version(), field.getSelectionStart(), field.getSelectionEnd(),
                BaseInputConnection.getComposingSpanStart(field.getText()),
                BaseInputConnection.getComposingSpanEnd(field.getText()), field.isFocused() ? 1 : 0};
    }

    static String numbers(int[] data) {
        StringJoiner result = new StringJoiner(",");
        for (int n : data) result.add(Integer.toString(n));
        return result.toString();
    }

    static String units(Field field) {
        StringJoiner result = new StringJoiner(",");
        for (int i = 0; i < field.length(); i++) result.add(Integer.toString(field.getText().charAt(i)));
        return result.toString();
    }

    void checkField(Replay h, Field f, int index) {
        assertNotNull(f);
        assertEquals(Field.class, f.getClass());
        assertSame(h.editors, f.column());
        assertTrue(f.isShown());
        assertTrue(f.isAttachedToWindow());
        assertEquals(h.generation, f.generation);
        int offset = ROW + index * STRIDE;
        int[] identity = new int[6];
        for (int i = 0; i < identity.length; i++) {
            identity[i] = h.read(offset + i);
            assertTrue(identity[i] >= 0);
        }
        assertEquals(f.key, identity[0]);
        assertEquals(f.tag, identity[1]);
        identities.putIfAbsent(f.tag, identity);
        assertArrayEquals(identities.get(f.tag), identity);
        int[] v = edit(f);
        for (int i = 0; i < v.length; i++) assertEquals(v[i], h.read(offset + 6 + i));
        assertEquals(f.length(), h.read(offset + 12));
        for (int i = 0; i < f.length(); i++)
            assertEquals(f.getText().charAt(i), h.read(offset + 13 + i));
    }
}
