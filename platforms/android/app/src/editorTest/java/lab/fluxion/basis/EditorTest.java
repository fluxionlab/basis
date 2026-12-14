package lab.fluxion.basis;

import static org.junit.Assert.*;
import static lab.fluxion.basis.EditorJourney.*;

import android.util.Log;
import android.view.autofill.AutofillId;
import android.view.autofill.AutofillValue;
import android.view.inputmethod.InputConnection;
import android.widget.EditText;
import android.widget.ScrollView;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import dalvik.system.DexFile;
import java.io.IOException;
import java.util.Enumeration;
import java.util.HashSet;
import java.util.Set;
import java.util.StringJoiner;
import lab.fluxion.basis.EditorColumn.Field;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public final class EditorTest extends EditorDevice {
    private void replay(int track, int path) {
        if (track == 4) assertTrue(application.fixture(application.generation, path == 4 ? -3 : -1));
        Replay h = mount(null);
        Field b = track == 4 ? null : h.field(1);
        Field[] previous = new Field[0];
        int count = track == 1 ? E1.length : track == 2 ? E2.length : track == 3 ? E3.length :
                path > 2 ? 1 : E4.length;
        int step = 0;
        for (int k = 0; k < count; k++) {
            if (track == 3 && E3[k][0] != path) continue;
            int action = track == 1 ? E1[k][path == 1 ? 1 : 0] :
                    track == 2 ? E2[k] : track == 3 ? E3[k][1] : E4[k];
            boolean accepted = true;
            if (action == 80) {
                h = mount(h);
                previous = new Field[0];
            } else if (step != 0) {
                h.calls = h.boxes = h.values = 0;
                h.reject = action == 3;
                accepted = action(h, b, action);
                if (track != 3) assertEquals(action != 18, accepted);
                if (action == 1 || action == 2 || action == 4 || (action >= 60 && action <= 63))
                    assertTrue("missing notification for " + action, h.pending);
                assertEquals(action != 3 && action != 14, h.flush());
            }
            EditorColumn column = h.editors;
            layout(root);
            int n = h.read(21);
            assertTrue(h.calls <= 1);
            assertEquals(n, column.getChildCount());
            assertEquals(n, column.fields.size());
            assertEquals(h.read(17), column.mounts);
            assertEquals(h.read(29), column.removals);
            assertEquals(640, column.getWidth());
            assertEquals(240, column.getHeight());
            assertEquals(n > 0 ? 320 : 0, column.contentWidth, 0);
            assertEquals(n * 48, column.contentHeight, 0);
            assertTrue(column.layouts >= column.mounts);
            assertTrue(column.measures >= column.mounts);
            for (Field old : previous) if (column.fields.get(old.tag) == null) detached(old);
            StringJoiner keys = new StringJoiner(",");
            StringJoiner shown = new StringJoiner(track == 1 ? "," : "/");
            for (int i = 0; i < n; i++) {
                int offset = ROW + STRIDE * i;
                keys.add(Integer.toString(h.read(offset)));
                checkField(h, column.fields.get(h.read(offset + 1)), i);
                Field f = h.field(i);
                for (Field old : previous) if (old.key == f.key) assertSame(old, f);
                assertEquals(0, f.getLeft());
                assertEquals(i * 96, f.getTop());
                assertEquals(640, f.getRight());
                assertEquals((i + 1) * 96, f.getBottom());
                if (track == 2 || track == 4) {
                    shown.add(f.key + ":" + f.tag + ":" + units(f) + ":" + numbers(edit(f)));
                } else {
                    shown.add(Integer.toString(f.key));
                    assertEquals(f.key - 'A' + 1, f.tag);
                    if (f.key != 'B') assertEquals(Character.toString((char)f.key), f.getText().toString());
                    if (track == 3) assertEquals('A' + i, f.key);
                }
            }
            previous = fields(column);
            String line = "E" + track + " path=" + path + " step=" + step + " action=" + action;
            if (track == 3) line += " accepted=" + (accepted ? 1 : 0);
            else line += " keys=" + keys + " shown=" + shown;
            if (track == 1) line += " base=" + h.commits;
            if (track == 2 || track == 4) {
                line += " content=" + (int)column.contentWidth + "," + (int)column.contentHeight;
            } else {
                Field current = track == 1 ? b : h.field(1);
                line += " edit=" + numbers(edit(current)) + "," + units(current);
            }
            line += " work=" + h.calls + ",";
            if (track == 1) line += h.boxes + "," + h.values + ",";
            line += h.measured + "," + column.frameWrites + "," + column.updates;
            if (track == 3) line += "," + column.texts + "," + column.selections;
            int[] stats = new int[track == 1 ? 24 : track == 3 ? 34 : 33];
            for (int i = 0; i < stats.length; i++) stats[i] = h.read(i);
            Log.i("Basis", "BasisEditor " + line + " stats=" + numbers(stats) + " layouts=" + column.layouts
                    + " snapshots=" + column.snapshots + " setters=" + column.setters
                    + " measures=" + column.measures + " decisions=" + column.decisions);
            step++;
            if (track == 1 && path == 2 && h.reject) break;
        }
        if (track == 4 && path == 3) {
            assertTrue(h.business(17));
            assertEquals(1, h.read(15));
            assertEquals(1, h.editors.mounts);
        }
        if (track == 4 && path == 4) assertTrue(h.business(20));
        close(h);
        Log.i("Basis", "BasisEditor E" + track + "Close path=" + path + " clean=1");
    }

    @Test public void oneTimeCode() {
        device(a -> {
            // Check the public Activity entry and switching off without a remount.
            assertEquals(0, codeTag(application, 0));
            assertTrue(a.setOneTimeCodeKey('B'));
            assertEquals(2, codeTag(application, 'B'));
            assertTrue(a.setOneTimeCodeKey(0));
            assertEquals(0, codeTag(application, 0));
            Replay h = mount(null);
            EditorColumn c = h.editors;
            Field[] initial = fields(c);
            AutofillId[] ids = new AutofillId[initial.length];
            for (int i = 0; i < initial.length; i++) ids[i] = initial[i].getAutofillId();
            Field b = initial[1];
            int tag = b.tag, generation = h.generation;
            String code = "888888";
            assertEquals(0, codeTag(h, 0));
            h.setOneTimeCodeKey('B');
            for (int step = 0; step < OTP_FILL.length; ++step) {
                int action = OTP_FILL[step];
                switch (action) {
                case 0: break;
                case 1: assertTrue(b.requestFocus()); break;
                case 81: case 82:
                    b.autofill(AutofillValue.forText(code));
                    b.setSelection(code.length());
                    if (action == 81) assertTrue(h.pending);
                    break;
                case 3: assertTrue(h.moveEditor(b, 0)); break;
                case 83: assertFalse(h.business(action)); break;
                case 19: assertTrue(h.business(action)); break;
                case 18: assertFalse(h.snapshot(generation, tag, 3, code, 6, 6, -1, -1, true)); break;
                default: fail("Unknown fill action");
                }
                if (step > 0) assertTrue(h.flush());
                layout(root);
                assertTrue(h.calls <= 1);
                assertEquals(h.read(10), h.commits);
                assertEquals(0, c.texts + c.selections + c.setters);
                assertEquals(Math.min(step, 2), c.snapshots);
                assertEquals(step >= 7 ? 1 : 0, c.removals);
                String order = step < 5 ? "ABC" : step < 7 ? "BAC" : "AC";
                assertEquals(order.length(), c.getChildCount());
                assertEquals(320, c.contentWidth, 0);
                assertEquals(48 * order.length(), c.contentHeight, 0);
                for (int i = 0; i < order.length(); ++i) {
                    Field f = h.field(i);
                    assertSame(initial[order.charAt(i) - 'A'], f);
                    assertEquals(ids[order.charAt(i) - 'A'], f.getAutofillId());
                    assertSame(f, c.fields.get(f.tag));
                    checkField(h, f, i);
                    assertEquals(0, f.getLeft());
                    assertEquals(i * 96, f.getTop());
                    assertEquals(640, f.getRight());
                    assertEquals((i + 1) * 96, f.getBottom());
                    if (f != b) {
                        assertFalse(f.isFocused());
                        assertEquals(0, f.version());
                        assertEquals(Character.toString((char) f.key), f.getText().toString());
                    }
                }
                int selected = codeTag(h, 'B');
                if (step < 7) {
                    assertEquals(tag, selected);
                    int caret = step >= 2 ? 6 : 0;
                    assertArrayEquals(new int[]{Math.min(step, 2), caret, caret, -1, -1, step > 0 ? 1 : 0}, edit(b));
                    assertTrue((step >= 2 ? code : "").contentEquals(b.getText()));
                } else {
                    detached(b);
                    assertEquals(0, selected);
                }
                int[] stats = new int[34];
                for (int i = 0; i < stats.length; ++i) stats[i] = h.read(i);
                int[] work = {h.calls, h.measured, c.frameWrites, c.updates};
                int[] actual = {c.layouts, c.measures, c.snapshots, c.decisions};
                Log.i("Basis", "Code F step=" + step + " action=" + action + " tag=" + selected
                        + " work=" + numbers(work) + " stats=" + numbers(stats) + " native=" + numbers(actual));
                h.calls = 0;
            }
            close(h);
            Log.i("Basis", "Code F clean=1");

            Replay old = mount(null);
            old.setOneTimeCodeKey('A');
            assertEquals(1, codeTag(old, 'A'));
            old.setOneTimeCodeKey('C');
            assertEquals(3, codeTag(old, 'C'));
            Replay next = mount(old);
            assertEquals(3, codeTag(next, 'C'));
            next.setOneTimeCodeKey(0);
            assertEquals(0, codeTag(next, 0));
            close(next);
        });
    }

    @Test public void replay() {
        device(a -> {
            for (int path = 0; path < 3; path++) replay(1, path);
            replay(2, 0);
            for (int path = 1; path <= 4; path++) replay(4, path);
            assertTrue(application.fixture(application.generation, -2));
            Replay duplicate = new Replay(root, density);
            assertEquals(0, duplicate.open(320, 120, 2));
            assertEquals(1, duplicate.sessions());
            assertEquals(0, root.getChildCount());
            Log.i("Basis", "BasisEditor E2Duplicate refused=1");
            for (int path = 0; path < 6; path++) replay(3, path);
        });
    }

    @SuppressWarnings("deprecation")
    @Test public void registration() {
        device(a -> {
            Set<Class<?>> controls = new HashSet<>(), live = new HashSet<>();
            // Inspect the application DEX, not classes from the instrumentation APK.
            try {
                DexFile apk = new DexFile(a.getApplicationInfo().sourceDir);
                try {
                    Enumeration<String> names = apk.entries();
                    while (names.hasMoreElements()) {
                        String name = names.nextElement();
                        if (!name.startsWith(a.getPackageName() + ".")) continue;
                        Class<?> type = Class.forName(name, false, a.getClassLoader());
                        if ((android.widget.TextView.class.isAssignableFrom(type) || ScrollView.class.isAssignableFrom(type))
                                && type != Chart.Page.class)
                            controls.add(type);
                    }
                } finally {
                    apk.close();
                }
            } catch (IOException | ClassNotFoundException e) {
                throw new AssertionError(e);
            }
            assertEquals(3, a.host.editors.getChildCount());
            for (Field f : fields(a.host.editors)) {
                assertEquals(Field.class, f.getClass());
                assertSame(f, a.host.editors.fields.get(f.tag));
                assertSame(a.host, f.column().owner.get());
                assertTrue(f.onCheckIsTextEditor());
                live.add(f.getClass());
            }
            assertFalse(a.host.scroll(a.host.generation, 48));
            assertTrue(application.nextWindow(application.generation, 32));
            Replay list = mount(null);
            try {
                assertSame(list.editors, list.viewport().getChildAt(0));
                live.add(list.column.getClass());
                for (Field f : fields(list.editors)) live.add(f.getClass());
            } finally {
                close(list);
            }
            assertTrue(application.nextWindow(application.generation, 6));
            Replay article = mount(null);
            try {
                live.add(article.toolbar.title.getClass());
                live.add(article.toolbar.preview.getClass());
                assertEquals(controls, live);
                assertTrue(article.toolbar.preview.performClick());
                assertTrue(article.flush());
                assertEquals(1, article.read(43));
                article = mount(article);
                assertSame(article, article.toolbar.input.owner.get());
                assertEquals(1, article.read(43));
            } finally {
                close(article);
            }
        });
    }

    @Test public void handover() {
        device(a -> {
            int path = 0;
            for (int[] pair : HANDOVER) {
                int before = pair[0], after = pair[1];
                Replay h = mount(null);
                Field old = h.field(1);
                checkField(h, old, 1);
                assertTrue(action(h, old, 1) && h.flush());
                assertTrue(action(h, old, 2));
                if (before != 2) {
                    assertTrue(h.flush());
                    if (before != 0) {
                        assertTrue(h.business(74) && h.flush());
                        assertEquals(1, h.read(33));
                    }
                }
                if (before == 3) {
                    h.reject = true;
                    assertTrue(h.moveEditor(old, 0));
                    assertFalse(h.flush());
                } else if (after == 0) {
                    assertTrue(action(h, old, before));
                }
                h = mount(h);
                int index = before == 3 ? 0 : 1;
                Field b = h.field(index);
                assertNotSame(old, b);
                assertEquals('B', b.key);
                assertEquals(old.tag, b.tag);
                assertNotEquals(old.generation, b.generation);
                assertFalse(action(h, old, 66));
                int[] initial = edit(b);
                int expected = after == 0 ? before : 2;
                for (int i = 0; i < 4; i++) {
                    if (i != 0) assertTrue(h.flush());
                    checkField(h, b, index);
                    assertArrayEquals(SAMPLE[expected], edit(b));
                    assertEquals(TEXT[expected], b.getText().toString());
                    assertEquals(0, h.read(33));
                    assertEquals(0, h.editors.snapshots);
                    assertEquals(1, h.calls);
                }
                if (after != 0) {
                    assertTrue(h.business(74) && h.flush());
                    assertEquals(1, h.read(33));
                    assertArrayEquals(SAMPLE[2], edit(b));
                    assertTrue(action(h, b, after) && h.flush());
                    assertEquals(0, h.read(33));
                    assertArrayEquals(SAMPLE[after], edit(b));
                }
                String ended = b.getText().toString();
                assertEquals(3, b.version());
                assertEquals(-1, edit(b)[3]);
                assertFalse(h.business(75));
                assertTrue(h.business(76) && h.flush());
                checkField(h, b, index);
                assertEquals("好", b.getText().toString());
                assertArrayEquals(new int[]{3, 1, 1, -1, -1, 1}, edit(b));
                assertEquals(after == 0 ? 0 : 1, h.editors.snapshots);
                assertEquals(4, h.editors.updates);
                assertEquals(2, h.calls);
                assertEquals(0, h.read(33));
                close(h);
                Log.i("Basis", "Handover path=" + path++ + " before=" + before + " after=" + after
                        + " version=" + initial[0] + " mark=" + initial[3] + "," + initial[4]
                        + " ended=" + ended + " write=好 clean=1");
            }
        });
    }

    @Test public void inputLimitAndSelection() {
        device(a -> {
            Replay h = mount(null);
            Field b = h.field(1);
            assertTrue(b.requestFocus() && h.flush());
            InputConnection ic = input(b);
            String limit = new String(new char[252]) + "😀字中";
            assertEquals(256, limit.length());
            assertTrue(ic.commitText(limit, 1) && h.flush());
            assertFalse(ic.commitText("😀", 1));
            assertTrue(ic.setSelection(254, 256));
            assertTrue(ic.setComposingText("ni", 1));
            assertTrue(ic.setSelection(254, 255));
            assertFalse(ic.setComposingText("nin", 1));
            assertFalse(ic.commitText("你们好", 1));
            assertTrue(h.flush());
            assertArrayEquals(new int[]{3, 254, 255, 254, 256, 1}, edit(b));
            String composed = limit.substring(0, 254) + "ni";
            assertEquals(composed, b.getText().toString());
            checkField(h, b, 1);
            for (int i = 0; i < 2; i++) {
                h = mount(h);
                b = h.field(1);
                checkField(h, b, 1);
                assertEquals(composed, b.getText().toString());
                assertArrayEquals(new int[]{3, 254, 255, 254, 256, 1}, edit(b));
            }
            assertFalse(ic.commitText("旧", 1));
            assertTrue(input(b).commitText("😀", 1) && h.flush());
            checkField(h, b, 1);
            assertEquals(limit.substring(0, 254) + "😀", b.getText().toString());
            assertArrayEquals(new int[]{4, 256, 256, -1, -1, 1}, edit(b));
            close(h);
        });
    }

    @Test public void pendingAndInFlight() {
        device(a -> {
            Replay h = mount(null);
            Field b = h.field(1);
            assertTrue(b.requestFocus());
            assertTrue(h.moveEditor(b, 0) && h.flush());
            assertSame(b, h.field(0));
            int writes = h.editors.updates;
            assertTrue(h.business(6));
            h.duringApply = () -> {
                assertTrue(input(b).commitText("你", 1));
                assertFalse(h.flush());
            };
            assertTrue(h.flush());
            h.duringApply = null;
            assertTrue(h.pending);
            assertEquals(1, h.read(16));
            assertTrue(h.flush());
            assertEquals(0, h.read(16));
            assertEquals(writes, h.editors.updates);
            assertEquals("你", b.getText().toString());
            checkField(h, b, 0);
            assertTrue(h.business(17));
            assertEquals(1, h.read(15));
            close(h);
        });
    }

    @Test public void composingConnectionSurvivesReorder() {
        device(a -> {
            for (int pass = 0; pass < 3; pass++) {
                Replay h = mount(null);
                Field b = h.field(1);
                assertTrue(b.requestFocus() && h.flush());
                InputConnection ic = input(b);
                assertTrue(ic.setComposingText("ni", 1) && h.flush());
                assertTrue(h.moveEditor(b, 0));
                h.reject = true;
                assertFalse(h.flush());
                assertSame(b, h.field(1));
                h.reject = false;
                assertTrue(h.flush());
                assertSame(b, h.field(0));
                assertArrayEquals(SAMPLE[2], edit(b));
                assertTrue(h.business(74) && h.flush());
                if (pass == 0) {
                    assertTrue(ic.commitText("你", 1) && h.flush());
                    assertArrayEquals(SAMPLE[4], edit(b));
                    checkField(h, b, 0);
                } else if (pass == 1) {
                    assertTrue(ic.finishComposingText());
                    assertTrue(h.pending);
                }
                close(h);
                assertFalse(ic.setComposingText("旧", 1));
            }
        });
    }
}
