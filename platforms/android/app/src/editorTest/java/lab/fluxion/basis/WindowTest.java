package lab.fluxion.basis;

import static org.junit.Assert.*;
import static lab.fluxion.basis.EditorJourney.*;

import android.os.SystemClock;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Typeface;
import android.graphics.text.PositionedGlyphs;
import android.graphics.text.TextRunShaper;
import android.text.Spanned;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.text.style.RelativeSizeSpan;
import android.text.style.StyleSpan;
import android.graphics.Insets;
import android.graphics.Color;
import android.graphics.drawable.ColorDrawable;
import android.content.res.Configuration;
import android.view.WindowInsets;
import android.util.Log;
import android.view.MotionEvent;
import android.view.View;
import android.view.inputmethod.InputConnection;
import android.widget.FrameLayout;
import android.widget.ScrollView;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import java.util.HashMap;
import java.util.HashSet;
import android.view.autofill.AutofillId;
import java.util.StringJoiner;
import lab.fluxion.basis.EditorColumn.Field;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public final class WindowTest extends EditorDevice {
    private int px(double points) { return (int) Math.round(points * density); }

    @Test public void adaptiveWindow() {
        device(a -> {
            // Check the Activity's own installation and real system bar coordinates.
            WindowInsets actual = application.screen.getRootWindowInsets();
            assertNotNull(actual);
            Insets safe = actual.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            assertEquals(safe.top, application.column.getTop());
            assertEquals(safe.left, application.column.getLeft());
            assertTrue(application.nextWindow(application.generation, 5));
            root.setLayoutParams(new FrameLayout.LayoutParams(px(A1[0][1]), px(A1[0][2])));
            layout(root);
            Replay h = mount(null);
            h.observeInsets();
            Field focused = null;
            for (int step = 0; step < A1.length; ++step) {
                int[] v = A1[step];
                h.reject = v[0] == 2;
                switch (v[0]) {
                case 0: case 2:
                    root.setLayoutParams(new FrameLayout.LayoutParams(px(v[1]), px(v[2])));
                    layout(root);
                    WindowInsets insets = new WindowInsets.Builder()
                            .setInsets(WindowInsets.Type.statusBars(), Insets.of(px(v[3]), px(v[4]), px(v[5]), 0))
                            .setInsets(WindowInsets.Type.navigationBars(), Insets.of(0, 0, 0, px(v[6])))
                            .setInsets(WindowInsets.Type.ime(), Insets.of(0, 0, 0, px(v[7]))).build();
                    root.dispatchApplyWindowInsets(insets);
                    assertTrue(h.pending);
                    break;
                case 1:
                    focused = find(h, 14);
                    assertTrue(focused.requestFocus());
                    focused.setSelection(focused.length());
                    assertTrue(input(focused).commitText("好", 1));
                    break;
                case 3: break;
                case 4: assertTrue(h.business(16)); break;
                default: fail("Unknown A1 action");
                }
                assertEquals(!h.reject, h.flush());
                assertTrue(h.calls <= 1);
                layout(root);
                EditorViewport scroll = h.viewport();
                Field[] rows = fields(h.editors);
                int first = rows.length > 0 ? rows[0].key : 0, edit = 0;
                for (int i = 0; i < rows.length; ++i) {
                    Field row = rows[i];
                    if (!h.reject) checkField(h, row, i);
                    assertEquals(first + i, row.key);
                    assertEquals(0, row.getLeft());
                    assertEquals(px((row.key - 1) * 48), row.getTop());
                    assertEquals(scroll.getWidth(), row.getWidth());
                    assertEquals(px(48), row.getHeight());
                    int y = screenY(row, scroll);
                    assertEquals(row.getTop() - scroll.getScrollY(), y);
                    if (row.key == 14 && focused != null) {
                        assertSame(focused, row);
                        assertTrue(row.isFocused() && y >= 0 && y + row.getHeight() <= scroll.getHeight());
                        assertEquals("行14·5好", row.getText().toString());
                        assertEquals(6, row.getSelectionStart());
                        assertEquals(6, row.getSelectionEnd());
                        edit = row.key;
                    } else {
                        assertEquals("行" + row.key + "·5", row.getText().toString());
                    }
                }
                int[] work = {1, 2, 4, 5, 6, 7, 8, 9, 27, 11, 12, 13, 14, 15, 16};
                for (int i = 0; i < work.length; i++) work[i] = h.read(work[i]);
                int[] box = {scroll.getLeft(), scroll.getTop(), scroll.getWidth(), scroll.getHeight()};
                for (int i = 0; i < box.length; ++i) {
                    assertEquals(0, box[i] % 2);
                    box[i] /= 2;
                }
                assertEquals(0, scroll.getScrollY() % 2);
                Log.i("Basis", "Adaptive A1 step=" + step + " rect=" + numbers(box)
                        + " offset=" + scroll.getScrollY()/2 + " rows=" + first + "," + rows.length
                        + " focus=" + edit + " base=" + h.commits + " calls=" + h.calls
                        + " work=" + numbers(work) + " native=" + h.editors.measures + ","
                        + h.editors.layouts + "," + h.editors.decisions);
                h.calls = 0;
            }
            detached(focused);
            assertEquals(h.editors.mounts, h.editors.removals);
            assertEquals(1, h.read(30));
            close(h);
            Log.i("Basis", "Adaptive A1 clean=1");
        });
    }

    // Shape the three *adopted* UTF-16 ranges with their effective paint.
    // Compare each fallback against Latin at the same weight and scale.
    private void checkFonts(Replay h, double size) {
        android.text.StaticLayout title = h.title;
        DocumentToolbar bar = h.toolbar;
        assertSame(title, bar.title.paragraph);
        assertEquals("A中文🙂", bar.title.getContentDescription().toString());
        assertEquals("A中文🙂", title.getText().toString());
        assertEquals(5, title.getLineEnd(0));
        assertEquals(1, title.getLineCount());
        assertEquals(size*density, title.getPaint().getTextSize(), .01);
        assertTrue(title.getHeight() <= bar.title.getHeight());
        assertTrue(title.getLineWidth(0) <= bar.title.getWidth());
        assertEquals(px(326), bar.title.getWidth());
        assertEquals(bar.title.getRight(), bar.preview.getLeft());
        assertEquals(bar.title.getBottom(), h.column.getTop());
        assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_YES, bar.title.getImportantForAccessibility());
        assertEquals(bar.title.getId(), bar.preview.getAccessibilityTraversalAfter());
        Spanned content = (Spanned) title.getText();
        assertEquals(3, content.getSpans(0, 5, StyleSpan.class).length);
        assertEquals(3, content.getSpans(0, 5, RelativeSizeSpan.class).length);
        StringJoiner names = new StringJoiner(",");
        for (int start : new int[]{0,1,3}) {
            int end = start == 0 ? 1 : start == 1 ? 3 : 5;
            StyleSpan[] styles = content.getSpans(start, end, StyleSpan.class);
            RelativeSizeSpan[] sizes = content.getSpans(start, end, RelativeSizeSpan.class);
            assertEquals(1, styles.length);
            assertEquals(1, sizes.length);
            for (Object span : new Object[]{styles[0], sizes[0]}) {
                assertEquals(start, content.getSpanStart(span));
                assertEquals(end, content.getSpanEnd(span));
            }
            assertEquals(start == 1 ? Typeface.BOLD : Typeface.NORMAL, styles[0].getStyle());
            assertEquals(start == 1 ? 18.0 / 16 : 1, sizes[0].getSizeChange(), 0);
            TextPaint paint = new TextPaint(title.getPaint());
            styles[0].updateMeasureState(paint);
            sizes[0].updateMeasureState(paint);
            PositionedGlyphs latin = TextRunShaper.shapeTextRun("A", 0, 1, 0, 1, 0, 0, false, paint);
            PositionedGlyphs glyphs = TextRunShaper.shapeTextRun(content.toString(), start, end-start,
                    start, end-start, 0, 0, false, paint);
            assertEquals(start == 1 ? 2 : 1, glyphs.glyphCount());
            for (int i = 0; i < glyphs.glyphCount(); ++i) {
                assertNotEquals(0, glyphs.getGlyphId(i));
                assertEquals(start == 0, latin.getFont(0).equals(glyphs.getFont(i)));
            }
            names.add(String.valueOf(glyphs.getFont(0).getFile()));
        }
        int previous = bar.preview.getId();
        for (Field field : fields(h.editors)) {
            assertEquals(size*density, field.getTextSize(), .01);
            assertTrue(field.getLayout().getHeight() <= field.getHeight());
            assertEquals("行" + field.key + "·5", field.getText().toString());
            assertEquals(px(48), field.getHeight());
            assertEquals(px((field.key-1)*48), field.getTop());
            if (field.key <= 15) {
                assertEquals(previous, field.getAccessibilityTraversalAfter());
                previous = field.getId();
            } else {
                assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                        field.getImportantForAccessibility());
            }
        }
        Log.i("Basis", "A3 fonts base=" + size + " actual=" + names);
    }

    @Test public void articleTitle() {
        device(a -> {
            assertTrue(application.nextWindow(application.generation, 7));
            Replay h = new Replay(root, density);
            h.configuration = new Configuration(a.getResources().getConfiguration());
            h.configuration.uiMode = Configuration.UI_MODE_NIGHT_NO;
            h.configuration.fontScale = 1;
            h.generation = h.open(390, 844, density);
            assertTrue(h.generation > 0);
            h.observeInsets();
            DocumentToolbar bar = null;
            for (int step = 0; step < A3.length; ++step) {
                int op = A3[step][0], arg = A3[step][1];
                android.text.StaticLayout previous = h.title;
                h.calls = 0;
                h.reject = op == 1;
                switch (op) {
                case 0:
                    root.setLayoutParams(new FrameLayout.LayoutParams(px(390), px(844)));
                    layout(root);
                    root.dispatchApplyWindowInsets(new WindowInsets.Builder()
                            .setInsets(WindowInsets.Type.statusBars(), Insets.of(0, 94, 0, 0))
                            .setInsets(WindowInsets.Type.navigationBars(), Insets.of(0, 0, 0, 68)).build());
                    break;
                case 1: case 3:
                    assertFalse(h.fontScale(h.generation-1, arg));
                    assertTrue(h.fontScale(h.generation, arg));
                    break;
                case 2: break;
                case 4: assertTrue(h.business(129)); break;
                default: fail("unknown A3 action");
                }
                assertEquals(!h.reject, h.flush());
                layout(root);
                if (step == 0) bar = h.toolbar;
                int scale = 0;
                if (op != 4) {
                    assertSame(bar, h.toolbar);
                    checkFonts(h, step == 2 ? 20 : 16);
                    scale = (int)Math.round(h.title.getPaint().getTextSize() * 1000 / density / 16);
                    if (step == 1 || step >= 4) assertSame(previous, h.title);
                    else {
                        assertNotSame(previous, h.title);
                        int before = bar.title.draws;
                        Bitmap bitmap = Bitmap.createBitmap(bar.title.getWidth(), bar.title.getHeight(), Bitmap.Config.ARGB_8888);
                        bar.title.draw(new Canvas(bitmap));
                        assertEquals(before+1, bar.title.draws);
                        bitmap.recycle();
                    }
                } else {
                    released(bar);
                    assertNull(bar.title.paragraph);
                    assertNull(h.title);
                    assertEquals(0, h.resources.size());
                }
                int[] work = {1,2,3,44,45,4,5,6,7,8,9,27,11,12,13,14,15,16};
                for (int i = 0; i < work.length; ++i) work[i] = h.read(work[i]);
                Log.i("Basis", "Adaptive A3 step=" + step + " scale=" + scale + " y=" + h.column.getTop()/2
                        + " rows=" + h.editors.getChildCount() + " base=" + h.commits + " calls=" + h.calls
                        + " work=" + numbers(work) + " pool=" + h.measured + "," + h.retired + "," + h.resources.size()
                        + " native=" + (h.editors.measures + bar.measures()) + ","
                        + (h.editors.layouts + bar.layouts()) + "," + h.editors.decisions);
            }
            assertEquals(1, h.read(30));
            close(h);
            Log.i("Basis", "Adaptive A3 clean=1");
        });
    }

    private Replay manualArticle() {
        assertTrue(application.nextWindow(application.generation, 7));
        root.setLayoutParams(new FrameLayout.LayoutParams(px(390), px(844)));
        layout(root);
        Replay h = new Replay(root, density);
        h.manualFrames = h.holdImage = true;
        h.start();
        return h;
    }

    @Test public void articleStagedRelease() {
        scenario(app -> {
            Replay[] session = new Replay[1];
            app.onActivity(a -> session[0] = manualArticle());
            Replay h = session[0];
            for (int index = 1; index <= 2; ++index) {
                int i = index;
                app.onActivity(a -> {
                    byte[] file = android.util.Base64.decode(PNG[i], android.util.Base64.DEFAULT);
                    assertTrue(h.loadPicture(file, 4+i));
                    assertNull(h.stagedImage);
                });
                long deadline = SystemClock.uptimeMillis() + 5000;
                while (h.delivery == null && SystemClock.uptimeMillis() < deadline) SystemClock.sleep(10);
                app.onActivity(a -> {
                    h.publishImage();
                    assertEquals(i == 1 ? 64 : 88, h.stagedImage.getHeight());
                    assertNull(h.illustration);
                });
            }
            app.onActivity(a -> {
                assertTrue(h.business(16));
                h.reject = true;
                assertFalse(h.flush());
                assertNotNull(h.stagedImage);
                h.reject = false;
                assertTrue(h.flush());
                assertNotNull(h.toolbar);
                assertNull(h.stagedImage);
                assertNull(h.shownImage);
                assertNull(h.illustration);
                close(h);
            });
        });
    }

    @Test public void articleCoalescedClear() {
        scenario(app -> {
            Replay[] session = new Replay[1];
            app.onActivity(a -> {
                Replay h = session[0] = manualArticle();
                byte[] file = android.util.Base64.decode(PNG[1], android.util.Base64.DEFAULT);
                assertTrue(h.loadPicture(file, 5));
            });
            Replay h = session[0];
            long deadline = SystemClock.uptimeMillis() + 5000;
            while (h.delivery == null && SystemClock.uptimeMillis() < deadline) SystemClock.sleep(10);
            app.onActivity(a -> {
                h.publishImage();
                assertNotNull(h.stagedImage);
                assertNull(h.illustration);
                assertTrue(h.business(129));
                assertTrue(h.flush());
                assertEquals(0, h.read(47));
                assertNull(h.stagedImage);
                assertNull(h.shownImage);
                assertNull(h.illustration);
                close(h);
            });
        });
    }

    @Test public void articleSourceRecovery() {
        scenario(app -> {
            for (boolean refuse : new boolean[] {false, true}) {
                Replay[] session = new Replay[1];
                Field[] owner = new Field[1];
                app.onActivity(a -> {
                    Replay h = session[0] = manualArticle();
                    assertTrue(h.business(9) && h.flush());
                    layout(root);
                    owner[0] = h.field(1);
                    assertEquals(1, owner[0].key);
                    byte[] file = android.util.Base64.decode(PNG[1], android.util.Base64.DEFAULT);
                    assertTrue(h.loadPicture(file, 5) && h.flush());
                    layout(root);
                    h.viewport().scrollTo(0, px(146));
                    assertTrue(h.flush());
                    layout(root);
                });
                Replay h = session[0];
                long deadline = SystemClock.uptimeMillis() + 5000;
                while (h.delivery == null && SystemClock.uptimeMillis() < deadline) SystemClock.sleep(10);
                app.onActivity(a -> {
                    h.publishImage();
                    Bitmap decoded = h.stagedImage;
                    assertNotNull(decoded);
                    h.calls = 0;
                    assertTrue(h.business(9));
                    assertFalse(h.flush());
                    assertEquals(0, h.calls);
                    assertSame(decoded, h.stagedImage);
                    assertEquals(0, h.imageToken);
                    assertEquals(px(40), h.illustration.getHeight());
                    assertEquals(px(146), h.viewport().getScrollY());
                    h.reject = refuse;
                    assertEquals(!refuse, h.flush());
                    assertEquals(1, h.calls);
                    if (refuse) {
                        assertSame(decoded, h.stagedImage);
                        assertEquals(0, h.imageToken);
                        assertEquals(px(146), h.viewport().getScrollY());
                        h.reject = false;
                        h.calls = 0;
                        assertTrue(h.flush());
                        assertEquals(1, h.calls);
                    }
                    for (int repaired = 0; repaired <= 1; ++repaired) {
                        if (repaired == 1) {
                            h.calls = 0;
                            assertTrue(h.business(19) && h.flush());
                            assertTrue(h.calls <= 1);
                        }
                        layout(root);
                        assertNull(h.stagedImage);
                        assertSame(decoded, h.shownImage);
                        assertSame(decoded, ((android.graphics.drawable.BitmapDrawable)
                                h.illustration.getDrawable()).getBitmap());
                        assertEquals(5, h.imageToken);
                        assertEquals(px(64), h.illustration.getHeight());
                        assertSame(owner[0], h.field(0));
                        assertEquals(px(170), h.viewport().getScrollY());
                        assertEquals(px(160), h.field(1).getTop());
                        h.calls = 0;
                        assertTrue(h.flush());
                        assertEquals(0, h.calls);
                    }
                    assertEquals(1, h.backgroundDecodes);
                    assertEquals(1, h.uiDeliveries);
                    close(h);
                    assertNull(h.stagedImage);
                    assertNull(h.shownImage);
                    assertNull(h.illustration);
                });
            }
        });
    }

    private Replay raceArticle(Replay old) {
        Replay h = new Replay(root, density);
        h.manualFrames = h.holdImage = true;
        h.configuration = new Configuration(root.getResources().getConfiguration());
        h.configuration.uiMode = Configuration.UI_MODE_NIGHT_NO;
        h.configuration.fontScale = 1;
        if (old == null) {
            assertTrue(application.nextWindow(application.generation, 7));
            h.generation = h.open(390, 844, density);
        } else {
            EditorColumn prior = old.editors;
            Field[] rows = fields(prior);
            DocumentToolbar bar = old.toolbar;
            h.inherit(old);
            released(bar);
            released(old, prior, rows);
            assertNull(old.stagedImage);
            assertNull(old.shownImage);
            assertNull(old.illustration);
        }
        assertTrue(h.editorViewport(h.generation, 390, 844, density, 0, 47, 0, 34, 0));
        return h;
    }

    private static void startDecode(Replay h, int request, int index) {
        assertNull(h.delivery);
        byte[] data = android.util.Base64.decode(PNG[index], android.util.Base64.DEFAULT);
        assertTrue(h.loadPicture(data, request));
        java.util.Arrays.fill(data, (byte) 0);
    }

    private static Replay.Decode awaitDecode(Replay h, int height) {
        long deadline = SystemClock.uptimeMillis() + 5000;
        while (h.delivery == null && SystemClock.uptimeMillis() < deadline) SystemClock.sleep(10);
        Replay.Decode job = h.delivery;
        assertNotNull(job);
        assertTrue(job.background);
        assertSame(h, job.owner.get());
        assertEquals(height, job.pixels == null ? 0 : job.pixels.getHeight());
        h.delivery = null;
        return job;
    }

    @Test public void articleFocus() {
        scenario(app -> {
            for (int rank : new int[] {0, 1}) {
                Replay[] session = new Replay[1];
                app.onActivity(a -> {
                    root.setLayoutParams(new FrameLayout.LayoutParams(px(390), px(844)));
                    layout(root);
                    Replay h = session[0] = raceArticle(null);
                    assertTrue(h.flush());
                    startDecode(h, 5, 2);
                    assertTrue(h.flush());
                    layout(root);
                });
                Replay h = session[0];
                Replay.Decode image = awaitDecode(h, 88);
                app.onActivity(a -> {
                    Field field = h.field(rank);
                    assertTrue(field.requestFocus());
                    field.setSelection(field.length());
                    assertTrue(input(field).commitText("好", 1));
                    int keyboard = rank == 0 ? 224 : 180;
                    root.setLayoutParams(new FrameLayout.LayoutParams(px(844), px(390)));
                    layout(root);
                    assertTrue(h.editorViewport(h.generation, 844, 390, density, 47, 0, 47, 21, keyboard));
                    assertTrue(h.flush());
                    layout(root);
                    EditorViewport scroll = h.viewport();
                    assertEquals(px(390 - keyboard), scroll.getBottom());
                    int before = screenY(field, scroll);
                    assertTrue(before >= 0 && before + field.getHeight() <= scroll.getHeight());
                    h.delivery = image;
                    h.publishImage();
                    h.reject = true;
                    assertFalse(h.flush());
                    assertEquals(before, screenY(field, scroll));
                    assertEquals(px(40), h.illustration.getHeight());
                    h.reject = false;
                    h.calls = 0;
                    assertTrue(h.flush() && h.flush());
                    layout(root);
                    assertEquals(1, h.calls);
                    assertEquals(px(88), h.illustration.getHeight());
                    assertSame(field, h.field(rank));
                    assertTrue(field.isFocused());
                    assertEquals(rank == 0 ? "行1·5好" : "行2·5好", field.getText().toString());
                    assertEquals(5, field.getSelectionStart());
                    assertEquals(5, field.getSelectionEnd());
                    int y = screenY(field, scroll);
                    assertTrue(y >= 0 && y + field.getHeight() <= scroll.getHeight());
                    close(h);
                });
            }
        });
    }

    @Test public void articleRejectedRemoval() {
        scenario(app -> {
            for (boolean stop : new boolean[] {false, true}) {
                Replay[] session = new Replay[1];
                Field[] second = new Field[1];
                app.onActivity(a -> {
                    root.setLayoutParams(new FrameLayout.LayoutParams(px(390), px(844)));
                    layout(root);
                    Replay h = session[0] = raceArticle(null);
                    assertTrue(h.flush());
                    layout(root);
                    second[0] = h.field(1);
                    startDecode(h, 5, 1);
                });
                Replay h = session[0];
                Replay.Decode old = awaitDecode(h, 64);
                app.onActivity(a -> {
                    h.reject = true;
                    byte[] data = android.util.Base64.decode(PNG[2], android.util.Base64.DEFAULT);
                    for (int op : new int[] {19, 130}) {
                        h.calls = 0;
                        assertTrue(h.business(op));
                        assertFalse(h.flush());
                        assertEquals(1, h.calls);
                        assertEquals(old.tag, h.field(0).tag);
                        assertSame(second[0], h.field(1));
                        assertFalse(h.loadPicture(data, 6));
                        assertEquals(0, h.read(46));
                        assertEquals(0, h.read(47));
                    }
                    if (stop) {
                        close(h);
                    } else {
                        h.reject = false;
                        h.calls = 0;
                        assertTrue(h.flush());
                        layout(root);
                        int tag = h.field(0).tag;
                        assertNotEquals(old.tag, tag);
                        assertFalse(h.picture(h.generation, tag, 5, true, 80, 64));
                        assertFalse(h.picture(h.generation, tag, 6, true, 0, 0));
                        assertSame(second[0], h.field(1));
                        assertEquals(px(48), h.viewport().getScrollY());
                        assertEquals(px(48), h.field(1).getTop());
                    }
                    h.delivery = old;
                    h.publishImage();
                    assertNull(old.pixels);
                    assertNull(h.stagedImage);
                    assertNull(h.shownImage);
                    assertNull(h.illustration);
                    assertEquals(0, h.uiDeliveries);
                    if (!stop) {
                        assertTrue(h.flush());
                        assertEquals(1, h.calls);
                        startDecode(h, 7, 1);
                    }
                });
                if (stop) continue;
                Replay.Decode fresh = awaitDecode(h, 64);
                app.onActivity(a -> {
                    h.delivery = fresh;
                    h.publishImage();
                    h.calls = 0;
                    assertTrue(h.flush() && h.flush());
                    layout(root);
                    assertEquals(1, h.calls);
                    assertEquals(7, h.imageToken);
                    assertEquals(px(64), h.illustration.getHeight());
                    assertSame(second[0], h.field(1));
                    assertEquals(px(112), h.viewport().getScrollY());
                    assertEquals(px(112), h.field(1).getTop());
                    close(h);
                    assertNull(h.stagedImage);
                    assertNull(h.shownImage);
                });
            }
        });
    }

    @Test public void articleRaces() {
        scenario(app -> {
            Replay[] session = new Replay[2];
            Replay.Decode[] jobs = new Replay.Decode[3];
            Field[] owner = new Field[1];
            Bitmap[] candidate = new Bitmap[1];
            app.onActivity(a -> {
                root.setLayoutParams(new FrameLayout.LayoutParams(px(390), px(844)));
                layout(root);
            });
            for (int i = 0; i < A6.length; ++i) {
                final int step = i, branch = A6[i][0], op = A6[i][1];
                // Hold the actual decoded job before ticking this request.
                // Never block the main looper while waiting for a callback.
                if (op == 1 || op == 2) {
                    int index = op == 2 ? 2 : branch == 2 || branch == 10 ? 0 : 1;
                    app.onActivity(a -> {
                        Replay h = session[0];
                        if (op == 1) owner[0] = h.field(0);
                        if (op == 2 && branch == 4) assertNotEquals(jobs[0].tag, h.field(0).tag);
                        startDecode(h, op + 4, index);
                        assertNull(h.stagedImage);
                        candidate[0] = null;
                    });
                    jobs[op-1] = awaitDecode(session[0], index == 0 ? 0 : index == 1 ? 64 : 88);
                }
                if (op == 8) {
                    app.onActivity(a -> {
                        Replay other = session[1] = raceArticle(null);
                        assertTrue(other.flush());
                        assertNotEquals(session[0].generation, other.generation);
                        assertEquals(session[0].field(0).tag, other.field(0).tag);
                        startDecode(other, 5, 1);
                        assertTrue(other.flush());
                    });
                    jobs[2] = awaitDecode(session[1], 64);
                }
                app.onActivity(a -> {
                    if (op == 0) session[0] = raceArticle(null);
                    if (op == 9) {
                        session[1] = session[0];
                        session[0] = raceArticle(session[1]);
                    }
                    Replay h = session[0];
                    h.calls = 0;
                    h.reject = op == 12;
                    int before = h.uiDeliveries;
                    switch (op) {
                    case 0: case 1: case 2: case 9: case 13: break;
                    case 3: case 12: case 4: {
                        int k = op == 4 ? 1 : 0;
                        Replay.Decode job = jobs[k];
                        if (op == 3 && branch == 6) {
                            assertFalse(h.picture(job.generation, h.field(0).tag, 6, true, 80, 64));
                            h.delivery = job;
                            h.publishImage();
                            assertEquals(before, h.uiDeliveries);
                            session[1].delivery = job;
                            session[1].publishImage();
                            assertNull(session[1].stagedImage);
                            assertFalse(session[1].pending);
                        } else {
                            h.delivery = job;
                            h.publishImage();
                        }
                        assertNull(job.pixels);
                        jobs[k] = null;
                        break;
                    }
                    case 5: h.viewport().scrollTo(0, px(861)); break;
                    case 6: case 7: assertTrue(h.business(op == 6 ? 19 : 130)); break;
                    case 8: {
                        Replay other = session[1];
                        h.delivery = jobs[2];
                        h.publishImage();
                        assertEquals(5, other.read(46));
                        EditorColumn prior = other.editors;
                        Field[] rows = fields(prior);
                        DocumentToolbar bar = other.toolbar;
                        other.stop();
                        released(bar);
                        released(other, prior, rows);
                        other.delivery = jobs[2];
                        other.publishImage();
                        assertNull(jobs[2].pixels);
                        jobs[2] = null;
                        session[1] = null;
                        break;
                    }
                    case 10: case 11:
                        assertTrue(h.documentInput(op == 10 ? DocumentToolbar.BACKGROUND : DocumentToolbar.FOREGROUND));
                        break;
                    case 14: assertTrue(h.business(129)); break;
                    case 15: case 16:
                        if (op == 15) assertEquals(1, h.read(30));
                        close(h);
                        if (op == 16) {
                            h.delivery = jobs[0];
                            h.publishImage();
                            assertNull(jobs[0].pixels);
                            jobs[0] = null;
                        }
                        for (Replay.Decode job : jobs) assertNull(job);
                        assertNull(h.delivery);
                        assertNull(h.illustration);
                        assertNull(h.shownImage);
                        assertNull(h.stagedImage);
                        assertFalse(h.pending);
                        assertEquals(0, h.calls);
                        assertEquals(before, h.uiDeliveries);
                        candidate[0] = null;
                        owner[0] = null;
                        session[0] = session[1] = null;
                        Log.i("Basis", "Adaptive A6 step=" + step + " case=" + branch + " clean=1");
                        return;
                    default: fail("unknown image race action");
                    }
                    int accepted = h.uiDeliveries - before;
                    if (accepted != 0) {
                        assertEquals(1, accepted);
                        candidate[0] = h.stagedImage;
                        assertEquals(op == 4 ? 88 : 64, h.stagedImage.getHeight());
                    }
                    assertEquals(h.backgroundDecodes, h.uiDeliveries);
                    assertEquals(!h.reject, h.flush());
                    layout(root);
                    if (op == 5) {
                        assertTrue(h.editors.reuses > 0 && owner[0].key > 1);
                        assertNotEquals(jobs[0].tag, owner[0].tag);
                    }
                    if (op == 10 || op == 11) {
                        assertSame(owner[0], h.field(0));
                        assertEquals(jobs[0].tag, owner[0].tag);
                    }
                    assertEquals(h.reject, h.stagedImage != null);
                    if (h.reject) assertSame(candidate[0], h.stagedImage);
                    assertEquals(h.imageToken != 0, h.shownImage != null);
                    int height = h.illustration == null ? 0 : h.illustration.getHeight()/2;
                    if (h.illustration != null) {
                        assertEquals(px(80), h.illustration.getWidth());
                        assertEquals(px(height), h.illustration.getHeight());
                        if (h.shownImage != null) {
                            assertEquals(h.imageToken == 5 ? 64 : 88, height);
                            assertSame(candidate[0], h.shownImage);
                            assertSame(h.shownImage, ((android.graphics.drawable.BitmapDrawable)
                                    h.illustration.getDrawable()).getBitmap());
                            assertEquals(height == 64 ? Color.RED : Color.BLUE, h.shownImage.getPixel(20,20));
                        } else assertEquals(40, height);
                    }
                    Field[] rows = fields(h.editors);
                    int first = rows.length == 0 ? 0 : rows[0].key;
                    for (int j = 0; j < rows.length; ++j) {
                        Field field = rows[j];
                        assertEquals(first + j, field.key);
                        assertEquals("行" + field.key + "·5", field.getText().toString());
                        int y = (field.key - (op == 6 ? 2 : 1))*48 + (first == 17 ? 40 : height);
                        assertEquals(px(y), field.getTop());
                        assertEquals(px(48), field.getHeight());
                    }
                    int held = 0;
                    for (Replay.Decode job : jobs) if (job != null) held++;
                    int[] work = {1,2,3,44,45,4,5,6,7,8,9,18,19,24,25,26,27,11,12,13,14,15,16};
                    for (int j = 0; j < work.length; ++j) work[j] = h.read(work[j]);
                    Log.i("Basis", "Adaptive A6 step=" + step + " case=" + branch
                            + " image=" + h.read(46) + "," + h.read(47) + "," + h.imageToken + "," + height
                            + "," + (h.illustration == null ? 0 : 1) + " delivery=" + accepted + "," + held
                            + " rows=" + first + "," + rows.length + "," + Math.round(h.viewport().getScrollY()/density)
                            + " base=" + h.commits + " calls=" + h.calls + " work=" + numbers(work)
                            + " native=" + h.editors.measures + "," + h.editors.layouts + "," + h.editors.decisions);
                });
            }
        });
    }

    @Test public void articlePictures() {
        scenario(app -> {
            Replay[] session = new Replay[1];
            app.onActivity(a -> session[0] = new Replay(root, density));
            Replay h = session[0];
            Bitmap[] retained = {null};
            for (int index = 0; index < A5.length; ++index) {
                final int step = index, op = A5[step][0], arg = A5[step][1];
                app.onActivity(a -> {
                    h.calls = 0;
                    h.reject = op == 4;
                    switch (op) {
                    case 0:
                        assertTrue(application.nextWindow(application.generation, 7));
                        root.setLayoutParams(new FrameLayout.LayoutParams(px(390), px(844)));
                        layout(root);
                        // Each Activity callback executes exactly one recorded
                        // tick. A VSync between callbacks must not retry step 7.
                        h.manualFrames = h.holdImage = true;
                        h.configuration = new Configuration(a.getResources().getConfiguration());
                        h.configuration.uiMode = Configuration.UI_MODE_NIGHT_NO;
                        h.configuration.fontScale = 1;
                        h.generation = h.open(390, 844, density);
                        assertTrue(h.editorViewport(h.generation, 390, 844, density, 0, 47, 0, 34, 0));
                        break;
                    case 1:
                        byte[] file = android.util.Base64.decode(PNG[Math.min(2, arg - 5)], android.util.Base64.DEFAULT);
                        assertTrue(h.loadPicture(file, arg));
                        java.util.Arrays.fill(file, (byte) 0);
                        break;
                    case 2: case 4:
                        h.publishImage();
                        assertEquals(arg, h.stagedImage == null ? 0 : h.stagedImage.getHeight());
                        break;
                    case 3: h.viewport().scrollTo(0, px(arg)); break;
                    case 5: break;
                    case 6: assertTrue(h.business(129)); break;
                    default: fail("unknown image action");
                    }
                    assertEquals(!h.reject, h.flush());
                    layout(root);
                    EditorViewport scroll = h.viewport();
                    Field[] rows = fields(h.editors);
                    int y = scroll.getScrollY();
                    assertTrue(y >= 0 && y <= Math.max(0, h.editors.getHeight() - scroll.getHeight()));
                    assertEquals(h.reject, h.stagedImage != null);
                    assertEquals(h.imageToken != 0, h.shownImage != null);
                    int height = h.shownImage != null ? h.shownImage.getHeight() : h.illustration == null ? 0 : 40;
                    int visible = 0, first = 0, top = 0;
                    int previous = h.toolbar == null ? View.NO_ID : h.toolbar.preview.getId();
                    if (h.illustration != null) {
                        assertSame(android.widget.ImageView.class, h.illustration.getClass());
                        assertSame(h.editors, h.illustration.getParent());
                        assertEquals("插图", h.illustration.getContentDescription());
                        assertEquals(px(80), h.illustration.getWidth());
                        assertEquals(px(height), h.illustration.getHeight());
                        assertEquals(0, h.illustration.getTop());
                        Bitmap bitmap = Bitmap.createBitmap(px(80), px(height), Bitmap.Config.ARGB_8888);
                        h.illustration.draw(new Canvas(bitmap));
                        assertEquals(height == 64 ? Color.RED : height == 88 ? Color.BLUE : Color.GRAY,
                                bitmap.getPixel(px(20), px(20)));
                        if (h.shownImage != null) {
                            assertEquals(80, h.shownImage.getWidth());
                            assertSame(h.shownImage, ((android.graphics.drawable.BitmapDrawable)
                                    h.illustration.getDrawable()).getBitmap());
                        }
                        visible = h.illustration.getImportantForAccessibility() == View.IMPORTANT_FOR_ACCESSIBILITY_YES ? 1 : 0;
                        assertEquals(visible == 1 ? previous : View.NO_ID, h.illustration.getAccessibilityTraversalAfter());
                        if (visible == 1) previous = h.illustration.getId();
                    }
                    if (step == 11) retained[0] = h.shownImage;
                    if (step == 12 || step == 13) {
                        assertNotNull(retained[0]);
                        assertSame(retained[0], h.shownImage);
                        if (step == 13) {
                            assertNotEquals(1, rows[0].tag);
                            assertTrue(h.editors.reuses > 0);
                            retained[0] = null;
                        }
                    }
                    if (op != 6) {
                        assertEquals("A中文🙂", h.toolbar.title.getContentDescription());
                        assertEquals(px(32 * 48 + height), h.editors.getHeight());
                    }
                    for (int i = 0; i < rows.length; i++) {
                        Field row = rows[i];
                        if (!h.reject) checkField(h, row, i);
                        assertEquals("行" + row.key + "·5", row.getText().toString());
                        assertEquals(px((row.key - 1) * 48 + height), row.getTop());
                        assertEquals(px(48), row.getHeight());
                        boolean shown = row.getBottom() > y && row.getTop() < y + scroll.getHeight();
                        assertEquals(shown ? previous : View.NO_ID, row.getAccessibilityTraversalAfter());
                        assertEquals(shown ? View.IMPORTANT_FOR_ACCESSIBILITY_YES :
                                View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS, row.getImportantForAccessibility());
                        if (shown) {
                            previous = row.getId();
                            if (first == 0) {
                                first = row.key;
                                top = (int) Math.round(((first == 1 ? 0 : row.getTop()) - y) / density);
                            }
                        }
                    }
                    int[] work = {1,2,3,44,45,4,5,6,7,8,9,27,11,12,13,14,15,16};
                    for (int i = 0; i < work.length; ++i) work[i] = h.read(work[i]);
                    Log.i("Basis", "Adaptive A5 step=" + step + " image=" + h.read(46) + "," + h.read(47)
                            + "," + h.imageToken + "," + height + "," + (h.illustration != null ? 1 : 0) + "," + visible
                            + " anchor=" + Math.round(y / density) + "," + first + "," + top + " rows=" + rows.length
                            + " base=" + h.commits + " calls=" + h.calls + " work=" + numbers(work)
                            + " native=" + h.editors.measures + "," + h.editors.layouts + "," + h.editors.decisions);
                });
                if (op == 1) {
                    long deadline = SystemClock.uptimeMillis() + 5000;
                    while (h.delivery == null && SystemClock.uptimeMillis() < deadline) SystemClock.sleep(10);
                    assertNotNull(h.delivery);
                }
            }
            app.onActivity(a -> {
                assertNull(h.delivery);
                assertNull(h.illustration);
                assertNull(h.shownImage);
                assertNull(h.stagedImage);
                assertEquals(1, h.read(30));
                close(h);
                Log.i("Basis", "Adaptive A5 clean=1 worker=" + h.backgroundDecodes + " ui=" + h.uiDeliveries);
            });
        });
    }

    @Test public void articleDraws() {
        device(a -> {
            assertTrue(application.nextWindow(application.generation, 7));
            root.setLayoutParams(new FrameLayout.LayoutParams(px(390), px(844)));
            layout(root);
            Replay old = null, h = null;
            StaticLayout p = null, q = null, r = null;
            DocumentToolbar bar = null;
            Bitmap previous = null;
            int pastDraws = 0;
            for (int step = 0; step < A4.length; ++step) {
                int op = A4[step][0], arg = A4[step][1];
                if (h != null) {
                    h.calls = h.candidate = 0;
                    h.reject = op == 3;
                }
                switch (op) {
                case 0: case 5:
                    old = h;
                    h = new Replay(root, density);
                    if (old == null) {
                        h.configuration = new Configuration(a.getResources().getConfiguration());
                        h.configuration.uiMode = Configuration.UI_MODE_NIGHT_NO;
                        h.configuration.fontScale = arg / 1000f;
                        h.generation = h.open(390, 844, density);
                    } else {
                        h.configuration = new Configuration(old.configuration);
                        EditorColumn column = old.editors;
                        Field[] rows = fields(column);
                        pastDraws = bar.title.draws;
                        h.inherit(old);
                        released(bar);
                        assertNull(bar.title.paragraph);
                        for (Field row : rows) detached(row);
                        assertNull(column.owner.get());
                        assertEquals(column.mounts, column.removals);
                        assertNull(old.title);
                        assertFalse(old.pending);
                        assertEquals(0, old.generation);
                        assertEquals(0, old.pool.size());
                        assertEquals(old.measured, old.retired);
                        assertEquals(1, old.resources.size());
                        assertSame(p, old.resources.valueAt(0));
                        assertEquals(-1, old.resources.indexOfValue(q));
                    }
                    assertTrue(h.generation > 0);
                    h.observeInsets();
                    root.dispatchApplyWindowInsets(new WindowInsets.Builder()
                            .setInsets(WindowInsets.Type.statusBars(), Insets.of(0, 94, 0, 0))
                            .setInsets(WindowInsets.Type.navigationBars(), Insets.of(0, 0, 0, 68)).build());
                    break;
                case 1: case 4: case 7: case 8: break;
                case 2: assertTrue(h.documentInput(DocumentToolbar.ACCENT)); break;
                case 3:
                    h.configuration.fontScale = arg / 1000f;
                    h.appearance(h.configuration);
                    assertTrue(h.pending);
                    break;
                case 6:
                    assertEquals(16*density, p.getPaint().getTextSize(), .01);
                    assertEquals(old.resources.keyAt(old.resources.indexOfValue(p)),
                            h.resources.keyAt(h.resources.indexOfValue(r)));
                    try { h.beginDraw(p); fail("foreign paragraph"); }
                    catch (IllegalArgumentException expected) { }
                    try { h.endDraw(p); fail("foreign completion"); }
                    catch (IllegalArgumentException expected) { }
                    old.endDraw(p);
                    assertEquals(0, old.resources.size());
                    assertEquals(old.measured, old.freed);
                    assertTrue(old.drawings.isEmpty());
                    break;
                case 9: assertTrue(h.business(129)); break;
                case 10:
                    assertEquals(1, h.read(30));
                    EditorColumn column = h.editors;
                    h.stop();
                    assertEquals(1, h.resources.size());
                    assertSame(r, h.resources.valueAt(0));
                    assertEquals(20*density, r.getPaint().getTextSize(), .01);
                    h.endDraw(r);
                    try { h.endDraw(r); fail("duplicate completion"); }
                    catch (IllegalArgumentException expected) { }
                    assertEquals(h.measured, h.freed);
                    released(h, column, new Field[0]);
                    assertEquals(1, h.sessions());
                    previous.recycle();
                    Log.i("Basis", "Adaptive A4 clean=1");
                    continue;
                default: fail("unknown drawing action");
                }
                assertEquals(!h.reject, h.flush());
                layout(root);
                int shown = 0;
                if (op != 9) {
                    if (op == 0 || op == 5) bar = h.toolbar;
                    assertSame(bar, h.toolbar);
                    if (op == 0) p = h.title;
                    if (op == 3) {
                        q = h.pool.get(h.candidate);
                        assertNotNull(q);
                        assertNotSame(p, q);
                        assertEquals(-1, h.pool.indexOfValue(p));
                        try { h.beginDraw(q); fail("unconfirmed paragraph"); }
                        catch (IllegalArgumentException expected) { }
                    } else assertTrue(h.pool.indexOfValue(h.title) >= 0);
                    if (op == 5) {
                        r = h.title;
                        assertNotSame(p, r);
                        assertNotSame(q, r);
                    }
                    assertSame(step < 4 ? p : step == 4 ? q : r, h.title);
                    assertSame(h.title, bar.title.paragraph);
                    shown = h.resources.keyAt(h.resources.indexOfValue(h.title));
                    assertEquals("A中文🙂", h.title.getText().toString());
                    assertEquals(step < 2 ? Color.BLACK : Color.BLUE, bar.title.getCurrentTextColor());
                    assertEquals(px(326), bar.title.getWidth());
                    assertEquals(bar.title.getBottom(), h.column.getTop());
                    int key = 0;
                    for (Field field : fields(h.editors)) {
                        key++;
                        assertEquals(key, field.key);
                        assertEquals("行" + key + "·5", field.getText().toString());
                        assertEquals(px((key-1)*48), field.getTop());
                        assertEquals(px(48), field.getHeight());
                        assertEquals((step < 4 ? 16 : 20)*density, field.getLayout().getPaint().getTextSize(), .01);
                        assertEquals(field.getTextSize(), h.title.getPaint().getTextSize(), .01);
                    }
                    if (op == 0 || op == 7) h.beginDraw(h.title);
                    if (op == 0 || op == 1 || op == 2 || op == 4 || op == 5 || op == 7) {
                        int before = bar.title.draws;
                        Bitmap image = Bitmap.createBitmap(bar.title.getWidth(), bar.title.getHeight(), Bitmap.Config.ARGB_8888);
                        bar.title.draw(new Canvas(image));
                        assertEquals(before + 1, bar.title.draws);
                        if (previous != null) {
                            assertEquals(op != 2 && op != 4, previous.sameAs(image));
                            previous.recycle();
                        }
                        previous = image;
                    }
                } else {
                    released(bar);
                    assertNull(bar.title.paragraph);
                    assertNull(h.title);
                    assertEquals(h.editors.mounts, h.editors.removals);
                    try { h.beginDraw(r); fail("detached title"); }
                    catch (IllegalArgumentException expected) { }
                }
                int[] work = {1,2,3,44,45,4,5,6,7,8,9,27,11,12,13,14,15,16};
                for (int i = 0; i < work.length; i++) work[i] = h.read(work[i]);
                int held = 0;
                for (int count : h.drawings.values()) held += count;
                Log.i("Basis", "Adaptive A4 step=" + step + " epoch=" + (old == null ? 1 : 2)
                        + " candidate=" + h.candidate + " shown=" + shown + " y=" + h.column.getTop()/2
                        + " rows=" + h.editors.getChildCount() + " base=" + h.commits + " calls=" + h.calls
                        + " work=" + numbers(work) + " pool=" + h.measured + "," + h.retired + ","
                        + h.resources.size() + "," + h.freed + "," + held + "," + (old == null ? 0 : old.resources.size())
                        + " paint=" + (h.titleAdoptions + (old == null ? 0 : old.titleAdoptions))
                        + "," + (pastDraws + bar.title.draws) + " native=" + (h.editors.measures + bar.measures())
                        + "," + (h.editors.layouts + bar.layouts()) + "," + h.editors.decisions + "," + h.editors.layouts);
            }
        });
    }

    @Test public void systemFontScale() {
        device(a -> {
            assertTrue(application.nextWindow(application.generation, 7));
            root.setLayoutParams(new FrameLayout.LayoutParams(px(390), px(844)));
            layout(root);
            Replay h = new Replay(root, density);
            h.configuration = new Configuration(a.getResources().getConfiguration());
            h.configuration.fontScale = 1;
            h.start();
            for (float factor : new float[]{1.25f, 1}) {
                h.configuration.fontScale = factor;
                h.appearance(h.configuration);
                assertTrue(h.pending);
                assertTrue(h.flush());
                layout(root);
                assertEquals(16 * factor * density, h.title.getPaint().getTextSize(), .01);
                assertEquals(h.title.getPaint().getTextSize(), h.field(0).getTextSize(), .01);
                Log.i("Basis", "A3 system category=" + factor + " size=" + h.field(0).getTextSize()/density);
            }
            close(h);
        });
    }

    @Test public void documentToolbar() {
        device(a -> {
            assertTrue(application.nextWindow(application.generation, 6));
            Replay h = new Replay(root, density);
            h.configuration = new Configuration(a.getResources().getConfiguration());
            h.configuration.uiMode = Configuration.UI_MODE_NIGHT_NO;
            h.generation = h.open(390, 844, density);
            assertTrue(h.generation > 0);
            h.observeInsets();
            DocumentToolbar toolbar = null;
            long down = 0;
            for (int step = 0; step < A2.length; ++step) {
                int op = A2[step][0], arg = A2[step][1];
                h.calls = 0;
                h.reject = op == DocumentToolbar.ACCENT;
                switch (op) {
                case 0:
                    boolean portrait = arg == 390;
                    root.setLayoutParams(new FrameLayout.LayoutParams(px(arg), px(portrait ? 844 : 390)));
                    layout(root);
                    root.dispatchApplyWindowInsets(new WindowInsets.Builder()
                            .setInsets(WindowInsets.Type.statusBars(), portrait ? Insets.of(0, 94, 0, 0)
                                    : Insets.of(94, 0, 94, 0))
                            .setInsets(WindowInsets.Type.navigationBars(), Insets.of(0, 0, 0, portrait ? 68 : 42))
                            .build());
                    break;
                case 1: break;
                case 2: h.viewport().scrollTo(0, px(arg)); break;
                case 3: assertTrue(h.business(129)); break;
                case DocumentToolbar.DOWN: case DocumentToolbar.CANCEL: case DocumentToolbar.RELEASE:
                    if (op == DocumentToolbar.DOWN) down = SystemClock.uptimeMillis();
                    int action = op == DocumentToolbar.DOWN ? MotionEvent.ACTION_DOWN :
                            op == DocumentToolbar.CANCEL ? MotionEvent.ACTION_CANCEL : MotionEvent.ACTION_UP;
                    MotionEvent motion = MotionEvent.obtain(down, SystemClock.uptimeMillis(), action,
                            toolbar.preview.getLeft() + px(32), toolbar.preview.getTop() + px(24), 0);
                    assertTrue(root.dispatchTouchEvent(motion));
                    motion.recycle();
                    break;
                case DocumentToolbar.DARK: case DocumentToolbar.LIGHT:
                    h.configuration.uiMode = op == DocumentToolbar.DARK
                            ? Configuration.UI_MODE_NIGHT_YES : Configuration.UI_MODE_NIGHT_NO;
                    h.appearance(h.configuration);
                    assertTrue(h.pending);
                    break;
                default: assertTrue(h.documentInput(op));
                }
                assertEquals(!h.reject, h.flush());
                assertTrue(h.calls <= 1);
                layout(root);
                if (step == 0) toolbar = h.toolbar;
                EditorViewport scroll = h.viewport();
                int split = 0, flags = 0;
                StringJoiner visible = new StringJoiner(",");
                if (op == 3) {
                    assertNull(h.toolbar);
                    released(toolbar);
                    assertFalse(h.documentInput(DocumentToolbar.ACTIVATE));
                } else {
                    assertNotNull(toolbar);
                    assertSame(toolbar, h.toolbar);
                    assertEquals(4, root.getChildCount());
                    assertSame(scroll, root.getChildAt(0));
                    assertSame(toolbar.title, root.getChildAt(1));
                    assertSame(toolbar.preview, root.getChildAt(2));
                    assertSame(toolbar.indicator, root.getChildAt(3));
                    assertEquals("文章", toolbar.title.getText().toString());
                    assertEquals("预览", toolbar.preview.getText().toString());
                    assertTrue(toolbar.title instanceof android.widget.TextView);
                    assertTrue(toolbar.preview instanceof android.widget.Button);
                    assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_YES, toolbar.title.getImportantForAccessibility());
                    assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_YES, toolbar.preview.getImportantForAccessibility());
                    assertEquals(toolbar.title.getId(), toolbar.preview.getAccessibilityTraversalAfter());
                    assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO, toolbar.indicator.getImportantForAccessibility());
                    assertFalse(toolbar.indicator.isClickable() || toolbar.indicator.isFocusable());
                    split = toolbar.title.getRight() / 2;
                    assertEquals(scroll.getLeft(), toolbar.title.getLeft());
                    assertEquals(scroll.getTop(), toolbar.title.getBottom());
                    assertEquals(px(48), toolbar.title.getHeight());
                    for (View v : new View[]{toolbar.preview, toolbar.indicator}) {
                        assertEquals(toolbar.title.getRight(), v.getLeft());
                        assertEquals(scroll.getRight(), v.getRight());
                        assertEquals(scroll.getTop(), v.getBottom());
                        assertEquals(px(64), v.getWidth());
                        assertEquals(px(48), v.getHeight());
                    }
                    int fill = ((ColorDrawable) h.editors.getBackground()).getColor();
                    boolean dark = fill == Color.BLACK;
                    assertEquals(dark ? Color.BLACK : Color.WHITE, fill);
                    int ink = toolbar.title.getCurrentTextColor();
                    boolean accent = ink == (dark ? Color.CYAN : Color.BLUE);
                    if (!accent) assertEquals(dark ? Color.WHITE : Color.BLACK, ink);
                    flags = 1 + (toolbar.indicator.getAlpha() == 1 ? 2 : 0) + (accent ? 4 : 0) + (dark ? 8 : 0);
                    assertEquals(1 + Math.max(0, Math.min(step, 13) - 10), h.inks);
                    int previous = toolbar.preview.getId();
                    for (Field row : fields(h.editors)) {
                        assertTrue(row.onCheckIsTextEditor());
                        assertEquals("行" + row.key + "·5", row.getText().toString());
                        assertEquals(dark ? Color.DKGRAY : Color.WHITE, ((ColorDrawable) row.getBackground()).getColor());
                        int y = row.getTop() - scroll.getScrollY();
                        if (y + row.getHeight() > 0 && y < scroll.getHeight()) {
                            assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_YES, row.getImportantForAccessibility());
                            assertEquals(previous, row.getAccessibilityTraversalAfter());
                            previous = row.getId();
                            visible.add(Integer.toString(row.key));
                        } else {
                            assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                                    row.getImportantForAccessibility());
                            assertEquals(View.NO_ID, row.getAccessibilityTraversalAfter());
                        }
                    }
                }
                int[] work = {1, 2, 3, 44, 45, 4, 5, 6, 7, 8, 9, 27, 11, 12, 13, 14, 15, 16};
                for (int i = 0; i < work.length; i++) work[i] = h.read(work[i]);
                int[] box = {scroll.getLeft(), scroll.getTop(), scroll.getWidth(), scroll.getHeight()};
                for (int i = 0; i < box.length; i++) {
                    assertEquals(0, box[i] % 2);
                    box[i] /= 2;
                }
                Log.i("Basis", "Adaptive A2 step=" + step + " rect=" + numbers(box)
                        + " split=" + split + " flags=" + flags + " actions=" + h.read(43)
                        + " offset=" + scroll.getScrollY()/2 + " visible=" + visible
                        + " base=" + h.commits + " calls=" + h.calls + " work=" + numbers(work)
                        + " native=" + (h.editors.measures + toolbar.measures()) + ","
                        + (h.editors.layouts + toolbar.layouts()) + "," + h.editors.decisions);
            }
            assertTrue(h.editors.reuses > 0);
            assertEquals(h.editors.mounts, h.editors.removals);
            assertEquals(1, h.read(30));
            close(h);
            Log.i("Basis", "Adaptive A2 clean=1");
        });
    }

    private Replay openList(int count, double scale) {
        density = scale;
        root.setLayoutParams(new FrameLayout.LayoutParams(px(320), px(120)));
        layout(root);
        assertTrue(application.nextWindow(application.generation, count));
        Replay h = mount(null);
        assertTrue(h.column instanceof ScrollView);
        assertSame(h.editors, h.viewport().getChildAt(0));
        assertFalse(h.scroll(h.generation - 1, 0));
        assertFalse(h.scroll(h.generation, Double.NaN));
        assertFalse(h.scroll(h.generation, -1));
        assertFalse(h.offsetCurrent(h.generation));
        layout(root);
        return h;
    }

    private static Field find(Replay h, int key) {
        for (Field f : fields(h.editors)) if (f.key == key) return f;
        throw new AssertionError("Missing editor " + key);
    }

    private static int screenY(View field, View root) {
        int[] screen = new int[2], origin = new int[2];
        field.getLocationInWindow(screen);
        root.getLocationInWindow(origin);
        assertEquals(origin[0], screen[0]);
        return screen[1] - origin[1];
    }

    private static final class Before {
        final Field field;
        final int key, width, height, measures, layouts, requests, version;
        final String text;

        Before(Field f) {
            field = f;
            key = f.key;
            width = f.getWidth();
            height = f.getHeight();
            measures = f.measures;
            layouts = f.layouts;
            requests = f.requests;
            version = f.version();
            text = f.getText().toString();
        }

        void check(Field f) {
            assertSame(field, f);
            assertEquals(key, f.key);
            if (width != f.getWidth() || height != f.getHeight()) {
                assertTrue(f.requests > requests && f.measures > measures && f.layouts > layouts);
            } else if (version == f.version() && text.contentEquals(f.getText())) {
                // Even a new content range or a new y must not measure an
                // unchanged EditText. A position change can require layout.
                assertEquals(measures, f.measures);
            }
        }
    }

    private void trace(String name, int[] actions, int n, int scale) {
        Replay h = openList(actions == W2_WIDTH ? -n : n, scale);
        boolean editing = actions == W3_COMMIT || actions == W3_CANCEL || actions == W3_REFUSAL || actions == W4_HEAD;
        HashMap<Integer, Before> prior = new HashMap<>();
        int generation = h.generation, tag = h.field(0).tag;
        int baseMounts = 0, baseRemovals = 0, reuses = 0;
        InputConnection old = input(h.field(0));
        String prefix = "BasisWindow scale=" + scale + " " + name;
        boolean codes = actions == W1 && n == 32 && scale == 2;
        if (codes) h.setOneTimeCodeKey(1);
        HashSet<AutofillId> oldIds = new HashSet<>();
        HashSet<Field> retained = new HashSet<>();
        for (int step = 0; step < actions.length; ++step) {
            int action = actions[step];
            if (action == -15) {
                Field two = find(h, 2);
                tag = two.tag;
                generation = h.generation;
                old = input(two);
                EditorViewport viewport = h.viewport();
                h = mount(h);
                assertNotEquals(generation, h.generation);
                assertFalse(h.scroll(generation, 61));
                assertEquals(0, viewport.getChildCount());
                assertNull(viewport.getParent());
                assertNotSame(two, find(h, 2));
                assertEquals(tag, find(h, 2).tag);
                baseMounts = h.read(17) - h.read(21);
                baseRemovals = h.read(29);
                reuses = 0;
                prior.clear();
            }
            EditorViewport viewport = h.viewport();
            EditorColumn c = h.editors;
            h.reject = actions == W4_HEAD && action == -101;
            boolean conflict = action >= -12 && action <= -9;
            if (conflict) assertTrue(h.business(109));
            if (action == -11) {
                Field two = find(h, 2);
                old = input(two);
                tag = two.tag;
            }
            int edit = action == -9 ? -8 : action == -10 ? -6 :
                    action == -12 || action == -13 ? -4 : action;
            if (edit <= -4 && edit >= -8) {
                Field target = find(h, action == -13 ? 3 : 2);
                if (edit == -4) {
                    tag = target.tag;
                    generation = target.generation;
                    assertTrue(target.requestFocus());
                    old = input(target);
                } else if (edit == -8) {
                    assertTrue(c.requestFocus());
                } else {
                    // Retain the original connection across the offscreen move.
                    assertTrue(edit == -5 ? old.setComposingText("ni", 1)
                            : old.commitText(edit == -6 ? "你" : "", 1));
                }
                assertTrue(h.pending);
            }
            int y = action == -11 || action == -12 ? 965 : action == -14 ? 122 : action;
            if (y >= 0 || y == -3) {
                viewport.scrollTo(0, y == -3 ? c.getHeight() - viewport.getHeight() : px(y / 2.0));
                assertTrue(h.pending);
                if (action == -14) assertTrue(old.commitText("新", 1));
            } else if (action == -2 || action == -16) {
                assertFalse(h.snapshot(generation, tag, 99, "旧", 1, 1, -1, -1, false));
                assertFalse(old.commitText("旧", 1));
                assertFalse(old.setComposingText("旧", 1));
                assertFalse(old.setSelection(0, 0));
                assertFalse(old.deleteSurroundingText(1, 1));
                if (action == -16) generation = h.generation;
            } else if (action <= -101) {
                assertTrue(h.business(-action));
            } else {
                assertTrue(action == -1 || action == -15 || (action >= -13 && action <= -4));
            }
            if (step != 0 && action != -15)
                assertEquals(!h.reject && !conflict && action != -109, h.flush());
            if (h.reject || conflict || action == -109) assertTrue(h.pending);
            if (h.reject) {
                assertEquals(170, h.proposed, 0);
                assertEquals(px(120), viewport.getScrollY());
            }
            assertTrue(h.calls <= 1);
            assertEquals(h.read(10), h.commits);
            layout(root);
            assertTrue(h.business(h.reject ? 91 : 90));
            assertEquals(h.read(21), c.getChildCount());
            assertEquals(c.fields.size(), c.getChildCount());
            assertEquals(h.read(17), c.mounts + baseMounts);
            assertEquals(h.read(29), c.removals + baseRemovals);
            assertEquals(1, viewport.getChildCount());
            assertEquals(0, viewport.getScrollX());
            assertEquals(px(320), viewport.getWidth());
            assertEquals(px(120), viewport.getHeight());
            assertEquals(px(c.contentHeight), c.getHeight());
            assertEquals(px(c.contentWidth), c.getWidth());
            assertEquals(c.getHeight(), c.getMeasuredHeight());
            assertEquals(c.getWidth(), c.getMeasuredWidth());
            assertEquals(0, c.getLeft() | c.getTop());
            assertEquals(0, viewport.flings);
            if (actions == W1) assertEquals(0, viewport.corrections);
            int rebound = 0, first = 0;
            StringJoiner rows = new StringJoiner("/");
            HashMap<Integer, Before> next = new HashMap<>();
            for (int i = 0; i < c.getChildCount(); ++i) {
                Field f = h.field(i);
                checkField(h, f, i);
                assertSame(f, c.fields.get(f.tag));
                assertEquals(f.getWidth(), f.getMeasuredWidth());
                assertEquals(f.getHeight(), f.getMeasuredHeight());
                assertTrue(f.getWidth() > 0 && f.getHeight() > 0 && f.getLayout() != null);
                assertEquals(0, f.getLeft());
                if (prior.containsKey(f.tag)) prior.get(f.tag).check(f);
                else for (Before previous : prior.values()) if (previous.field == f) rebound++;
                next.put(f.tag, new Before(f));
                int top = screenY(f, root);
                assertEquals(f.getTop() - viewport.getScrollY(), top);
                if (first == 0 && top + f.getHeight() > 0 && top < viewport.getHeight()) first = f.key;
                String detail = "";
                if (editing) detail = ":" + numbers(edit(f)).replace(',', ':') + ":" + units(f);
                else {
                    assertFalse(f.isFocused());
                    assertEquals(-1, edit(f)[3]);
                    assertTrue(f.length() <= (actions == W1 ? 0 : 1));
                    if (actions != W1) detail = ":" + (f.length() == 0 ? 0 : (int) f.getText().charAt(0));
                }
                rows.add(f.key + ":" + f.tag + ":" + f.getTop() + ":" + f.getHeight() + ":"
                        + f.getWidth() + ":" + top + detail);
            }
            assertEquals(conflict && y >= 0 ? 0 : h.read(40), first);
            for (Before previous : prior.values()) if (previous.field.getParent() != c) detached(previous.field);
            if (codes) {
                int selected = codeTag(h, 1);
                if (step == 3 || step == 4 || step == 6) {
                    HashSet<AutofillId> ids = new HashSet<>();
                    HashSet<Field> live = new HashSet<>();
                    for (Field f : fields(c)) {
                        assertTrue(live.add(f));
                        assertTrue(ids.add(f.getAutofillId()));
                        assertFalse(oldIds.contains(f.getAutofillId()));
                    }
                    assertEquals(5, live.size());
                    if (step == 3) retained.addAll(live);
                    else {
                        assertEquals(retained, live);
                        assertEquals(5, rebound);
                    }
                    oldIds.addAll(ids);
                }
                if (step < 4) assertEquals(tag, selected);
                else if (step < 6) assertEquals(0, selected);
                else assertTrue(selected > 0 && selected != tag);
                Log.i("Basis", "Code W step=" + step + " action=" + action + " tag=" + selected);
            }
            prior = next;
            assertEquals(c.reuses - reuses, rebound);
            reuses = c.reuses;
            int[] stats = new int[43];
            for (int i = 0; i < stats.length; i++) stats[i] = h.read(i);
            int[] work = {h.calls, h.measured, c.frameWrites, c.updates, c.allocations, c.reuses, rebound, c.peak};
            int[] actual = {c.layouts, c.measures, c.snapshots, c.decisions, viewport.scrolls,
                    viewport.corrections, c.requests, c.passes, c.traversals};
            Log.i("Basis", prefix + " n=" + n + " step=" + step + " action=" + action +
                    " offset=" + viewport.getScrollY() + " content=" + c.getWidth() + "," + c.getHeight()
                    + " rows=" + rows + " work=" + numbers(work) + " stats=" + numbers(stats)
                    + " android=" + numbers(actual));
            h.calls = 0;
        }
        if (actions == W1) {
            h.viewport().scrollTo(0, px(48));
            assertTrue(h.pending);
        }
        if (actions == W4_BATCH) {
            assertTrue(h.business(127));
            assertEquals(1, h.read(15));
        }
        close(h);
        Log.i("Basis", prefix + "Close n=" + n + " clean=1");
    }

    @Test public void windows() {
        scenario(app -> {
            for (int scale : new int[]{2, 3}) for (int n : WINDOW_SIZES) {
                app.onActivity(a -> trace("W1", W1, n, scale));
                app.onActivity(a -> trace("W2", W2, n, scale));
                app.onActivity(a -> trace("W2Width", W2_WIDTH, n, scale));
                app.onActivity(a -> trace("W2Pixel", W2_PIXEL, n, scale));
                app.onActivity(a -> trace("W3Commit", W3_COMMIT, n, scale));
                app.onActivity(a -> trace("W3Cancel", W3_CANCEL, n, scale));
                app.onActivity(a -> trace("W3Refusal", W3_REFUSAL, n, scale));
                app.onActivity(a -> trace("W4Head", W4_HEAD, n, scale));
                app.onActivity(a -> trace("W4Batch", W4_BATCH, n, scale));
            }
        });
    }

    private void publish(int[] pair, int stage, int scale, boolean stopQueued) {
        Replay h = openList(32, scale);
        EditorColumn c = h.editors;
        EditorViewport view = h.viewport();
        int source = pair[0], event = pair[1];
        boolean moving = source == 128, front = event == 2 || event == 5;
        boolean edit = event != 2 && event != 3, newer = event == 3 || event == 4 || event == 6;
        if (!moving) {
            view.scrollTo(0, px(120));
            assertTrue(find(h, 3).requestFocus() && h.flush());
            layout(root);
        }
        Field field = h.field(1);
        int tag = field.tag;
        assertEquals(moving ? 2 : 3, field.key);
        Runnable deliver = () -> {
            if (event == 6) view.scrollTo(0, px(61));
            if (edit) {
                if (moving) assertTrue(field.requestFocus() && c.synchronize());
                assertTrue(input(field).commitText("新", 1) && c.synchronize());
                if (moving) {
                    assertTrue(c.requestFocus());
                    // Leave the final blur for the host to capture on departure.
                    if (stage != 2 && stage != 4) assertTrue(c.synchronize());
                }
            }
            if (front) assertTrue(h.moveEditor(field, 0));
            if (event == 3 || event == 4) view.scrollTo(0, px(61));
        };
        assertTrue(h.business(source));
        if (stage != 4) {
            if (stage == 0) h.duringApply = deliver;
            h.reject = true;
            assertFalse(h.flush());
            h.duringApply = null;
            h.reject = false;
        }
        if (stage == 1) deliver.run();
        if (stage == 2 || stage == 4) h.duringApply = deliver;
        assertTrue(h.flush());
        h.duringApply = null;
        layout(root);
        boolean stale = moving && stage == 3;
        if (stage == 3 && !stale) deliver.run();
        int queued = h.read(16);
        if (stopQueued) {
            assertEquals(3, queued);
            close(h);
            return;
        }
        assertTrue(h.flush());
        layout(root);
        assertTrue(h.business(90));
        boolean atFront = front && !stale;
        boolean retained = !moving || (atFront && stage < 2);
        if (!retained) {
            assertFalse(h.snapshot(h.generation, tag, 99, "旧", 1, 1, -1, -1, false));
            assertFalse(h.move(h.generation, tag, 0));
        }
        if (moving) {
            view.scrollTo(0, atFront ? 0 : px(1424));
            assertTrue(h.flush());
            layout(root);
            assertEquals(atFront ? 2 : 1, h.read(19));
        } else {
            assertEquals(px(newer ? 61 : 170), view.getScrollY());
            assertEquals(!newer || stage == 3 ? 1 : 0, view.corrections);
            assertEquals(newer ? 1 : 3, h.read(40));
            assertEquals(5, c.getChildCount());
            for (int i = 0; i < 5; ++i) assertEquals(newer ? (i == 0 ? 33 : i) : i + 2, h.field(i).key);
        }
        Field actual = find(h, moving ? 2 : 3);
        assertEquals(retained, actual.tag == tag);
        if (retained) assertSame(field, actual);
        assertEquals(px(moving ? (atFront ? 0 : 1495.5) : 146.5), actual.getTop());
        assertEquals(actual.getTop() - view.getScrollY(), screenY(actual, root));
        assertEquals(edit && !stale ? "新" : "", actual.getText().toString());
        assertEquals(!moving, actual.isFocused());
        assertEquals(actual.length(), actual.getSelectionStart());
        assertEquals(actual.length(), actual.getSelectionEnd());
        assertTrue(h.business(90));
        for (int i = 0; i < c.getChildCount(); i++) checkField(h, h.field(i), i);
        assertEquals(0, h.read(16));
        assertTrue(c.peak <= 5 && h.read(38) <= 8);
        int calls = h.calls, corrections = view.corrections;
        assertTrue(h.flush());
        layout(root);
        assertEquals(calls, h.calls);
        assertEquals(corrections, view.corrections);
        Log.i("Basis", "Publication scale=" + scale + " stage=" + stage + " source=" + source +
                " input=" + event + " queued=" + queued + " offset=" + view.getScrollY()/scale +
                " key=" + actual.key + " y=" + actual.getTop() + " version=" + actual.version());
        close(h);
    }

    @Test public void publication() {
        scenario(app -> {
            for (int scale : new int[]{2, 3}) for (int stage : new int[]{0, 1, 2, 3, 4})
                for (int[] pair : PUBLICATION) app.onActivity(a -> publish(pair, stage, scale, false));
            app.onActivity(a -> publish(PUBLICATION[0], 2, 2, true));
        });
    }

    @Test public void pixelEdges() {
        device(a -> {
            for (int n : WINDOW_SIZES) {
                Replay h = openList(n, 3);
                for (int pixels : WINDOW_EDGES) {
                    h.viewport().scrollTo(0, pixels);
                    assertTrue(h.flush());
                    layout(root);
                    assertTrue(h.business(90));
                    int y = screenY(find(h, 4), root);
                    assertEquals(pixels, h.viewport().getScrollY());
                    StringJoiner keys = new StringJoiner(",");
                    for (Field f : fields(h.editors)) keys.add(Integer.toString(f.key));
                    Log.i("Basis", "PixelEdge n=" + n + " px=" + pixels + " y4=" + y + " keys=" + keys);
                }
                close(h);
            }
        });
    }

    @Test public void newerScrollBeforeTraversal() {
        device(a -> {
            Replay h = openList(32, 2);
            EditorViewport view = h.viewport();
            view.scrollTo(0, px(120));
            assertTrue(h.flush());
            layout(root);
            assertTrue(h.business(101) && h.flush());
            // Publication has returned but the old extent still constrains
            // scrollTo. A new motion before traversal owns the next frame.
            view.scrollTo(0, px(61));
            assertTrue(h.pending);
            layout(root);
            assertEquals(px(61), view.getScrollY());
            assertTrue(h.flush());
            layout(root);
            assertEquals(1, h.read(40));
            assertEquals(px(61), view.getScrollY());
            assertEquals(0, view.corrections);
            assertTrue(h.business(90));
            close(h);
        });
    }

    @Test public void minimumSizeAcrossDensityChanges() {
        device(a -> {
            Replay h = openList(32, 2);
            try {
                h.viewport().scrollTo(0, px(61));
                assertTrue(h.flush());
                for (int action : new int[]{101, 102, 118, 104, 119}) {
                    assertTrue(h.business(action) && h.flush());
                    layout(root);
                    assertTrue(h.business(90));
                }
                Field tiny = find(h, 32);
                for (int scale : new int[]{2, 3, 2}) {
                    if (scale != density) {
                        density = h.scale = scale;
                        root.setLayoutParams(new FrameLayout.LayoutParams(px(320), px(120)));
                        layout(root);
                        h.resize();
                        assertTrue(h.flush());
                        layout(root);
                    }
                    assertEquals(px(320), h.viewport().getWidth());
                    assertEquals(px(320), find(h, 2).getWidth());
                    assertEquals(px(120), h.viewport().getHeight());
                    assertSame(tiny, find(h, 32));
                    assertEquals(1, tiny.getWidth());
                    assertEquals(1, tiny.getHeight());
                    assertEquals(px(110), tiny.getTop());
                    assertEquals(tiny.getBottom(), find(h, 2).getTop());
                    assertEquals(-px(13), screenY(find(h, 2), root));
                    assertTrue(h.business(90));
                }
            } finally {
                close(h);
            }
        });
    }

    @Test public void physicalDensity() {
        device(a -> {
            Replay h = openList(32, a.getResources().getDisplayMetrics().density);
            EditorViewport viewport = h.viewport();
            int extent = px(1544);
            assertEquals(extent, h.editors.getHeight());
            for (int key = 1; key <= 28; key++) {
                int edge = px(key * 48 + (key / 2) * .5);
                for (int before = 1; before >= 0; before--) {
                    viewport.scrollTo(0, edge - before);
                    assertTrue(h.flush());
                    layout(root);
                    assertEquals(key + 1 - before, h.read(40));
                    Field current = find(h, key), next = find(h, key + 1);
                    assertEquals(edge, current.getBottom());
                    assertEquals(current.getBottom(), next.getTop());
                    assertEquals(before, screenY(next, root));
                }
            }
            viewport.scrollTo(0, extent + 1);
            assertTrue(h.flush());
            layout(root);
            assertEquals(extent - px(120), viewport.getScrollY());
            assertFalse(viewport.canScrollVertically(1));
            int scrolls = viewport.scrolls;
            for (int height : new int[]{200, 120}) {
                root.setLayoutParams(new FrameLayout.LayoutParams(px(320), px(height)));
                layout(root);
                h.resize();
                assertTrue(h.flush());
                layout(root);
                assertEquals(extent - px(200), viewport.getScrollY());
                assertEquals(scrolls, viewport.scrolls);
            }
            close(h);
            Log.i("Basis", "BasisWindow density=" + density + " edges=56 clean=1");
        });
    }

    private static void touch(EditorViewport viewport, long start, int action, int ms, float y) {
        MotionEvent event = MotionEvent.obtain(start, start + ms, action, 12, y, 0);
        try {
            assertTrue(viewport.dispatchTouchEvent(event));
        } finally {
            event.recycle();
        }
    }

    @Test public void coast() {
        scenario(app -> {
            Replay[] live = new Replay[1];
            int[] start = new int[3];
            app.onActivity(a -> {
                Replay h = live[0] = openList(1000, a.getResources().getDisplayMetrics().density);
                EditorViewport view = h.viewport();
                long down = SystemClock.uptimeMillis() - 48;
                touch(view, down, MotionEvent.ACTION_DOWN, 0, px(112));
                for (int i = 1; i <= 5; i++) touch(view, down, MotionEvent.ACTION_MOVE, 8*i, px(112 - 16*i));
                touch(view, down, MotionEvent.ACTION_UP, 48, px(16));
                assertTrue(h.flush());
                start[0] = view.scrolls;
                start[1] = h.commits;
                start[2] = view.getScrollY();
                assertTrue(start[2] > 0);
            });
            // Allow real Choreographer and ScrollView frames to run after UP.
            long until = SystemClock.uptimeMillis() + 10000;
            int[] idle = {0, -1};
            do {
                SystemClock.sleep(50);
                app.onActivity(a -> {
                    int y = live[0].viewport().getScrollY();
                    idle[0] = y == idle[1] && !live[0].pending ? idle[0] + 1 : 0;
                    idle[1] = y;
                });
            } while (idle[0] < 5 && SystemClock.uptimeMillis() < until);
            app.onActivity(a -> {
                Replay h = live[0];
                EditorViewport view = h.viewport();
                assertEquals(5, idle[0]);
                assertTrue(view.getScrollY() > start[2]);
                assertTrue(h.business(90));
                int first = h.read(40);
                Field row = find(h, first);
                assertTrue(screenY(row, root) <= 0 && row.getBottom() > view.getScrollY());
                Log.i("Basis", "BasisWindow coast " + view.flings + " " + (view.scrolls - start[0])
                        + " " + (h.commits - start[1]) + " " + h.editors.reuses + " " + view.corrections
                        + " " + first + " " + view.getScrollY());
                close(h);
            });
        });
    }
}
