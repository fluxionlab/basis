package lab.fluxion.basis;

import static org.junit.Assert.*;
import static lab.fluxion.basis.NavigationJourney.N1;
import static lab.fluxion.basis.NavigationJourney.N2;
import static lab.fluxion.basis.NavigationJourney.N3;
import static lab.fluxion.basis.NavigationJourney.N4;
import static lab.fluxion.basis.NavigationJourney.N4_HALF;
import static lab.fluxion.basis.NavigationJourney.N4_REFUSED;
import static lab.fluxion.basis.NavigationJourney.N4_REPLACE;
import static lab.fluxion.basis.NavigationJourney.N4_REPEAT;
import android.view.accessibility.AccessibilityNodeInfo;
import android.widget.Button;
import android.content.res.Configuration;
import android.graphics.Insets;
import android.os.SystemClock;
import android.view.WindowInsets;
import android.util.Log;
import android.view.MotionEvent;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.View;
import android.widget.FrameLayout;
import android.window.BackEvent;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import java.util.StringJoiner;
import lab.fluxion.basis.CounterActivity.Host;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public final class NavigationTest {
    static final class Replay extends Host {
        final boolean capable;
        int calls, mask, pulses, announcements, refuse;
        Button focusTarget;

        @Override void announceNavigation(Button target) {
            focusTarget = target;
            announcements++;
            super.announceNavigation(target);
        }

        Replay(FrameLayout screen, int cap) {
            super(screen);
            scale = 2;
            capable = cap == 1;
        }

        @Override Configuration configuration() {
            Configuration config = new Configuration(super.configuration());
            config.fontScale = 1;
            config.uiMode = Configuration.UI_MODE_NIGHT_NO;
            return config;
        }
        @Override boolean hasHaptics() { return capable; }
        @Override void playFeedback() { pulses++; }
        @Override boolean loadsSamplePicture() { return false; }
        @Override boolean applyEditors(boolean reordered, double[] changes, String[] values, int paragraph,
                int permille, int commands, int page, int drawerId, int transaction, double progress, String excerpt) {
            calls++;
            mask |= commands;
            if (refuse != 0) {
                assertEquals(1, page);
                assertEquals(0, drawerId);
                assertFalse(flush());
                assertTrue(back(generation, drawer.page, ArticleDetail.COMMIT, refuse, 0));
                refuse = 0;
                return false;
            }
            return super.applyEditors(reordered, changes, values, paragraph, permille,
                    commands, page, drawerId, transaction, progress, excerpt);
        }

        String stats(int start, int count) {
            StringJoiner values = new StringJoiner(",");
            for (int i = 0; i < count; i++) values.add(Integer.toString(stat(generation, start + i)));
            return values.toString();
        }
    }

    static void layout(FrameLayout screen) {
        int w = screen.getWidth(), h = screen.getHeight();
        if (w == 0) {
            w = screen.getLayoutParams().width;
            h = screen.getLayoutParams().height;
        }
        screen.measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY));
        screen.layout(0, 0, w, h);
    }

    // Feed the same Insets listener as the Activity. The attached replay
    // window uses a density of two irrespective of the device density.
    static void viewport(Replay h, int left, int top, int right, int bottom, int ime) {
        h.screen.dispatchApplyWindowInsets(new WindowInsets.Builder()
                .setInsets(WindowInsets.Type.systemBars(), Insets.of(2*left, 2*top, 2*right, 2*bottom))
                .setInsets(WindowInsets.Type.ime(), Insets.of(0, 0, 0, 2*ime))
                .setVisible(WindowInsets.Type.ime(), ime > 0).build());
        assertTrue(h.pending);
    }

    static void size(FrameLayout root, int width, int height) {
        root.measure(View.MeasureSpec.makeMeasureSpec(2 * width, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(2 * height, View.MeasureSpec.EXACTLY));
        root.layout(0, 0, 2 * width, 2 * height);
    }

    static void touch(View target, int action, float x, float y) {
        long now = SystemClock.uptimeMillis();
        MotionEvent e = MotionEvent.obtain(now, now, action, x, y, 0);
        try { assertTrue(target.dispatchTouchEvent(e)); }
        finally { e.recycle(); }
    }

    private static void run(Host app, int cap, int[][] journey) {
        boolean modal = journey != N1, editing = modal && journey != N2;
        String group = journey == N3 ? "N3" : editing ? "N4" : modal ? "N2" : "N1";
        String excerpt = editing ? "中🙂文" : "行1·5";
        int editedIndex = 2;
        EditorColumn.Field third = null;
        FrameLayout root = new FrameLayout(app.screen.getContext());
        app.screen.addView(root, 780, 1688);
        layout(root);
        Replay h = new Replay(root, cap);
        EditorColumn list = null;
        View[] rows = new View[17];
        int mounted = 16, removals = 0, restoredLayers = 0, oldGeneration = 0;
        ArticleDetail.SystemBack stale = null;
        ArticleDetail live = null, drawer = null;
        ArticleDetail.PredictiveBack gesture = null;
        try {
        for (int i = 0; i < journey.length; i++) {
            int op = journey[i][0];
            int id = journey[i][1];
            int value = journey[i][2];
            boolean vertical = journey == N2 && (id == 1 || id == 2);
            h.calls = h.mask = 0;
            if (op == -2) {
                ArticleDetail.SystemBack last = h.top() == null ? null : h.top().system;
                h.stop();
                if (last != null) assertNull(last.target.get());
                assertFalse(h.pending);
                assertNull(h.detail);
                assertNull(h.drawer);
                assertNull(h.editors);
                assertNull(h.toolbar);
                assertNull(list.owner.get());
                assertEquals(list.mounts, list.removals);
                assertEquals(0, root.getChildCount());
                assertEquals(0, h.resources.size());
                assertTrue(h.drawings.isEmpty());
                assertEquals(h.retired, h.measured);
                assertEquals(1, app.sessions());
                app.screen.removeView(root);
                Log.i("Basis", group + " exit cap=" + cap + " clean=1 retired=" + h.retired + " feedback=" + h.pulses);
                continue;
            }
            switch (op) {
                case -13: case -14: {
                    boolean wide = op == -13;
                    int w = wide ? 844 : 390, height = wide ? 390 : 844;
                    size(root, w, height);
                    viewport(h, wide ? 47 : 0, wide ? 0 : 47, wide ? 47 : 0, wide ? 21 : 34, 0);
                    break;
                }
                case -15: {
                    Replay old = h;
                    stale = old.top().system;
                    oldGeneration = h.generation;
                    restoredLayers = h.drawer == null ? 1 : 2;
                    h = new Replay(root, cap);
                    h.inherit(old);
                    assertTrue(h.generation > oldGeneration);
                    assertEquals(0, old.generation);
                    assertEquals(0, old.pulses);
                    assertFalse(old.pending);
                    assertNull(old.editors);
                    assertNull(old.drawer);
                    assertNull(old.detail);
                    assertNull(stale.target.get());
                    assertNull(list.owner.get());
                    assertEquals(list.mounts, list.removals);
                    assertEquals(0, root.getChildCount());
                    assertEquals(0, old.resources.size());
                    assertTrue(old.drawings.isEmpty());
                    assertEquals(old.retired, old.measured);
                    assertEquals(2, app.sessions());
                    Log.i("Basis", "N4 detach cap=" + cap + " step=" + i + " clean=1 retired="
                            + old.retired + " feedback=" + old.pulses);
                    h.observeInsets();
                    viewport(h, 0, 47, 0, 34, 0);
                    list = null;
                    live = drawer = null;
                    mounted = 17;
                    removals = 0;
                    break;
                }
                case -16:
                    stale.onBackInvoked();
                    assertFalse(h.back(oldGeneration, h.top().page, ArticleDetail.COMMIT, id, 0));
                    break;
                case DocumentToolbar.BACKGROUND:
                    h.top().interrupt();
                    assertNull(gesture.target.get());
                    gesture.onBackInvoked();
                    gesture = (ArticleDetail.PredictiveBack) h.top().system;
                    assertTrue(h.documentInput(op));
                    break;
                case DocumentToolbar.FOREGROUND:
                    assertTrue(h.documentInput(op));
                    break;
                case 0:
                    h.generation = h.open(390, 844, h.scale);
                    h.observeInsets();
                    viewport(h, 0, 47, 0, 34, 0);
                    break;
                case 1:
                    assertEquals(id, third.key);
                    if (value == 0) {
                        assertTrue(third.requestFocus());
                        third.setSelection(0);
                    } else {
                        third.setSelection(0, third.length());
                        InputConnection input = third.onCreateInputConnection(new EditorInfo());
                        assertNotNull(input);
                        assertTrue(input.commitText(excerpt, 1));
                        third.setSelection(1, 3);
                    }
                    break;
                case 2:
                    assertEquals(id, third.key);
                    assertTrue(h.moveEditor(third, value));
                    System.arraycopy(rows, editedIndex + 1, rows, editedIndex, value - editedIndex);
                    rows[editedIndex = value] = third;
                    break;
                case -12: case -10:
                    assertTrue(h.top().begin());
                    assertTrue(op == -10 ? h.top().move(value / 100.0) : h.top().end(false));
                    break;
                case -8:
                    h.refuse = id;
                    assertTrue(h.top().end(true));
                    break;
                case -4: case -5: case -6: case -7: case -9: case -11: {
                    int target = op == -5 || op == -11 ? 1 : op == -9 ? 2 : h.top().page;
                    int phase = op == -4 || op == -7 || op == -11 ? ArticleDetail.PROGRESS : ArticleDetail.COMMIT;
                    assertFalse(h.back(h.generation + (op == -6 ? 1 : 0), target, phase, id,
                            value / 100.0, op == -4 ? h.stat(h.generation, 1) : 0));
                    break;
                }
                case 4: case 5: case 6:
                    touch(root, op == 4 ? MotionEvent.ACTION_DOWN :
                            op == 5 ? MotionEvent.ACTION_CANCEL : MotionEvent.ACTION_UP,
                            h.toolbar.preview.getLeft() + 8, h.toolbar.preview.getTop() + 8);
                    break;
                case 3:
                    h.column.scrollTo(0, (int) Math.round(journey[i][2] * h.scale));
                    break;
                case DocumentToolbar.ACTIVATE:
                    assertTrue(h.toolbar.preview.performAccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK, null));
                    break;
                case ArticleDetail.OPEN_DRAWER:
                    assertTrue(live.openDrawer.performAccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK, null));
                    break;
                case -3:
                    assertTrue(h.top().back.performAccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK, null));
                    break;
                case ArticleDetail.START:
                case ArticleDetail.PROGRESS:
                case ArticleDetail.CANCEL:
                case ArticleDetail.COMMIT:
                    if (editing && op != ArticleDetail.START && id != h.top().transaction) {
                        assertTrue(h.back(h.generation, h.top().page, op, id, value / 100.0,
                                h.stat(h.generation, 1) + 1));
                    } else if (editing) {
                        assertTrue(switch (op) {
                            case ArticleDetail.START -> h.top().begin();
                            case ArticleDetail.PROGRESS -> h.top().move(value / 100.0);
                            default -> h.top().end(op == ArticleDetail.COMMIT);
                        });
                    } else if (vertical) {
                        int action = op == ArticleDetail.START ? MotionEvent.ACTION_DOWN :
                                op == ArticleDetail.PROGRESS ? MotionEvent.ACTION_MOVE :
                                op == ArticleDetail.CANCEL ? MotionEvent.ACTION_CANCEL : MotionEvent.ACTION_UP;
                        int percent = journey[action == MotionEvent.ACTION_UP ? i-1 : i][2];
                        touch(root, action, 390, 1080 + 640 * percent / 100f);
                    } else {
                        ArticleDetail.PredictiveBack system = (ArticleDetail.PredictiveBack) h.top().system;
                        if (op == ArticleDetail.START)
                            system.onBackStarted(new BackEvent(0, 200, 0, BackEvent.EDGE_LEFT));
                        else if (op == ArticleDetail.PROGRESS)
                            system.onBackProgressed(new BackEvent(390, 200, journey[i][2] / 100f, BackEvent.EDGE_LEFT));
                        else if (op == ArticleDetail.CANCEL) {
                            system.onBackCancelled();
                            assertNull(system.target.get());
                            assertNotSame(system, h.top().system);
                            system.onBackInvoked();
                            if (h.drawer == null) gesture = (ArticleDetail.PredictiveBack) h.detail.system;
                        }
                        else system.onBackInvoked();
                    }
                    break;
                case -1: break;
                default: fail("Unknown input " + op);
            }
            assertEquals(op != -8, h.flush());
            assertEquals(0, h.refuse);
            layout(root);
            if (list == null) {
                list = h.editors;
                for (int j = 0; j < mounted; j++) rows[j] = list.getChildAt(j);
                assertNotSame(third, rows[editedIndex]);
                third = (EditorColumn.Field) rows[editedIndex];
            }
            if (op == 3) {
                assertEquals(1, ((EditorViewport) h.column).scrolls);
                rows[mounted] = list.getChildAt(mounted);
                mounted++;
            }
            if (op == -13) {
                mounted = 9;
                removals += 8;
            }
            if (op == -14) {
                while (mounted < 17) {
                    rows[mounted] = list.getChildAt(mounted);
                    mounted++;
                }
            }
            assertSame(list, h.editors);
            assertEquals(mounted, list.getChildCount());
            assertEquals(mounted + removals, list.mounts);
            assertEquals(removals, list.removals);
            for (int j = 0; j < mounted; j++) assertSame(rows[j], list.getChildAt(j));
            assertEquals("行1·5", ((EditorColumn.Field) rows[0]).getText().toString());
            assertEquals(h.feedbackRequests, h.pulses);
            assertEquals(h.commits, h.stat(h.generation, 10));
            assertSame(h.column, root.getChildAt(0));
            assertSame(h.toolbar.title, root.getChildAt(1));
            assertSame(h.toolbar.preview, root.getChildAt(2));
            assertSame(h.toolbar.indicator, root.getChildAt(3));
            assertEquals(op == -13 ? 96 : 190, h.column.getTop());
            assertEquals(op == -13 ? 0 : 94, h.toolbar.preview.getTop());
            assertTrue(h.toolbar.preview.hasOnClickListeners());
            ArticleDetail d = h.detail;
            if (d != null) {
                assertEquals(op == -13 ? 126 : 32, d.sheet.getPaddingRight());
                assertEquals(op == -13 ? 0 : 94, d.sheet.getPaddingTop());
                if (live == null) {
                    live = d;
                    gesture = (ArticleDetail.PredictiveBack) d.system;
                }
                assertSame(live, d);
                assertEquals(h.drawer == null ? 5 : 6, root.getChildCount());
                assertSame(d, root.getChildAt(4));
                assertSame(root.findOnBackInvokedDispatcher(), d.findOnBackInvokedDispatcher());
                assertSame(d.sheet, d.getChildAt(0));
                assertEquals(1, d.getChildCount());
                assertEquals(3, d.sheet.getChildCount());
                assertSame(d.back, d.sheet.getChildAt(0));
                assertSame(d.openDrawer, d.sheet.getChildAt(1));
                assertSame(d.excerpt, d.sheet.getChildAt(2));
                assertTrue(d.openDrawer.hasOnClickListeners());
                assertEquals(d.back.getId(), d.openDrawer.getAccessibilityTraversalAfter());
                assertEquals(d.openDrawer.getId(), d.excerpt.getAccessibilityTraversalAfter());
                assertEquals("文章信息", d.openDrawer.getText().toString());
                assertTrue(d.back.hasOnClickListeners());
                assertTrue(d.back.isShown());
                assertEquals("返回列表", d.back.getText().toString());
                assertEquals(excerpt, d.excerpt.getText().toString());
                assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                        h.column.getImportantForAccessibility());
                assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                        h.toolbar.preview.getImportantForAccessibility());
                assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                        h.toolbar.title.getImportantForAccessibility());
                if (h.drawer != null) {
                    assertNull(d.system);
                    if (gesture != null) assertNull(gesture.target.get());
                    else assertEquals(2, restoredLayers);
                    if (drawer == null) drawer = h.drawer;
                    assertSame(drawer, h.drawer);
                    assertSame(drawer, root.getChildAt(5));
                    assertSame(drawer, drawer.system.target.get());
                    assertSame(drawer.sheet, drawer.getChildAt(0));
                    assertEquals(1, drawer.getChildCount());
                    assertEquals(2, drawer.sheet.getChildCount());
                    assertSame(drawer.back, drawer.sheet.getChildAt(0));
                    assertSame(drawer.excerpt, drawer.sheet.getChildAt(1));
                    assertEquals(drawer.back.getId(), drawer.excerpt.getAccessibilityTraversalAfter());
                    assertTrue(drawer.back.hasOnClickListeners() && drawer.back.isShown() && drawer.back.isEnabled());
                    assertEquals(640, drawer.sheet.getHeight());
                    assertEquals("关闭抽屉", drawer.back.getText().toString());
                    assertEquals("文章信息\n" + excerpt, drawer.excerpt.getText().toString());
                    assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                            d.getImportantForAccessibility());
                    assertFalse(d.openDrawer.isEnabled() || d.back.isEnabled() || d.begin());
                    assertSame(drawer.back, h.focusTarget);
                    if (gesture != null) gesture.onBackInvoked();
                } else {
                    if (drawer != null) {
                        assertNull(drawer.owner.get());
                        assertNull(drawer.system);
                        assertNull(drawer.getParent());
                        assertFalse(drawer.back.hasOnClickListeners() || drawer.begin());
                        assertNotSame(gesture, d.system);
                        if (gesture != null) gesture.onBackInvoked();
                        gesture = (ArticleDetail.PredictiveBack) d.system;
                        drawer = null;
                    }
                    assertSame(gesture, d.system);
                    assertSame(d, gesture.target.get());
                    assertSame(h.stat(h.generation, 50) < d.page ? d.back : d.openDrawer, h.focusTarget);
                    assertTrue(d.back.isEnabled() && d.openDrawer.isEnabled());
                    assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_YES, d.getImportantForAccessibility());
                }
                assertEquals(h.top().transaction, h.stat(h.generation, 54));
                assertFalse(h.documentInput(DocumentToolbar.ACTIVATE));
                // A fresh DOWN would cancel the drag already held by the root.
                // Probe background hits only between complete touch streams.
                if (!vertical || h.top().transaction == 0) {
                    touch(root, MotionEvent.ACTION_DOWN, 80, 228);
                    touch(root, MotionEvent.ACTION_CANCEL, 80, 228);
                }
                assertEquals(op == -8, h.pending);
            } else {
                assertEquals(4, root.getChildCount());
                assertEquals(View.IMPORTANT_FOR_ACCESSIBILITY_NO, h.column.getImportantForAccessibility());
                if (live != null) {
                    assertSame(h.toolbar.preview, h.focusTarget);
                    assertFalse(live.openDrawer.hasOnClickListeners());
                    assertNull(live.getParent());
                    assertNull(live.owner.get());
                    assertNull(gesture.target.get());
                    assertFalse(live.back.hasOnClickListeners());
                    assertFalse(live.back.performClick());
                    gesture.onBackInvoked();
                    assertFalse(h.pending);
                    live = null;
                }
            }
            assertEquals(h.stat(h.generation, 48) + h.stat(h.generation, 50) - (restoredLayers == 2 ? 1 : 0), h.announcements);
            String page = d == null ? "0,0,0,0,0" : d.page + "," + h.top().transaction + "," +
                    Math.round(h.top().progress * 100) + "," + Math.round(d.sheet.getX() / h.scale) + "," + d.excerpt.length();
            if (modal) page += drawer == null ? " drawer=0,0" :
                    " drawer=" + drawer.page + "," + Math.round((drawer.sheet.getY() - 1048) / h.scale);
            String edit = "";
            if (editing) {
                assertSame(third, rows[editedIndex]);
                assertEquals(3, third.key);
                assertEquals(h.generation, third.generation);
                int stat = 1000 + editedIndex * 512;
                assertEquals(third.tag, h.stat(h.generation, stat + 1));
                assertEquals(third.version(), h.stat(h.generation, stat + 6));
                assertEquals(third.getSelectionStart(), h.stat(h.generation, stat + 7));
                assertEquals(third.getSelectionEnd(), h.stat(h.generation, stat + 8));
                assertEquals(third.isFocused() ? 1 : 0, h.stat(h.generation, stat + 11));
                assertEquals(4, third.length());
                for (int j = 0; j < third.length(); ++j)
                    assertEquals(third.getText().charAt(j), h.stat(h.generation, stat + 13 + j));
                int offset = h.column.getScrollY(), index = 0;
                while (rows[index].getBottom() <= offset) ++index;
                EditorColumn.Field anchor = (EditorColumn.Field) rows[index];
                edit = " anchor=" + anchor.key + "," + Math.round((offset - anchor.getTop()) / h.scale)
                        + " edit=" + Math.round(third.getTop() / h.scale) + "," + h.stats(stat, 17);
            }
            Log.i("Basis", group + " frame cap=" + cap + " step=" + i + " op=" + op + " calls=" + h.calls
                    + " mask=" + h.mask + " flags=" + h.toolbar.flags() + " page=" + page
                    + " feedback=" + h.pulses + " offset=" + Math.round(h.column.getScrollY() / h.scale)
                    + edit + " row=" + h.stats(1000, 13) + " work=" + h.stats(0, modal ? 59 : 57)
                    + " native=" + h.measured + "," + list.frameWrites + "," + list.updates + ","
                    + h.backDecisions + "," + (list.measures + h.toolbar.measures())
                    + "," + (list.layouts + h.toolbar.layouts())
                    + (editing ? "," + list.decisions + "," + list.snapshots : ""));
        }
        } finally {
            if (h.generation != 0) h.stop();
            if (root.getParent() == app.screen) app.screen.removeView(root);
        }
    }

    private static void overlay(Host app, boolean modal, int dock, boolean reverse) {
        boolean horizontal = dock == 0;
        FrameLayout root = new FrameLayout(app.screen.getContext());
        app.screen.addView(root, 780, 600);
        int width = horizontal && !reverse ? 390 : 430;
        int height = !horizontal && reverse ? 280 + dock : 300;
        size(root, width, height);
        Replay h = new Replay(root, 1);
        h.generation = h.open(width, height, h.scale);
        h.observeInsets();
        viewport(h, 0, 10, width - 390, 20, reverse ? dock : 0);
        assertTrue(h.flush());
        layout(root);
        EditorColumn list = h.editors;
        EditorColumn.Field first = (EditorColumn.Field) list.getChildAt(0);
        assertTrue(first.requestFocus());
        first.setSelection(1, 3);
        assertTrue(h.flush());
        assertTrue(h.toolbar.preview.performClick() && h.flush());
        ArticleDetail detail = h.detail;
        if (modal) assertTrue(detail.openDrawer.performClick() && h.flush());
        layout(root);
        ArticleDetail top = h.top();
        assertTrue(top.begin() && top.move(0.5) && h.flush());
        int tx = top.transaction, commits = h.commits;
        int mounts = list.mounts, frames = list.frameWrites, values = list.updates;
        // Initial, changed, restored, and changed again in a navigation-only batch.
        for (int i = 0; i < 4; i++) {
            boolean changed = (i % 2 == 1) != reverse;
            int w = horizontal && !changed ? 390 : 430;
            int ime = changed ? dock : 0;
            int ht = ime == 0 ? 300 : 280 + ime;
            if (i == 3) assertTrue(top.move(0.25));
            size(root, w, ht);
            viewport(h, 0, 10, w - 390, 20, ime);
            h.calls = h.mask = 0;
            assertTrue(h.flush());
            layout(root);
            assertEquals(i == 3 ? 1 : 0, h.calls);
            assertEquals(i == 3 ? 128 : 0, h.mask);
            assertEquals(commits + h.calls, h.commits);
            assertEquals(mounts, list.mounts);
            assertEquals(frames, list.frameWrites);
            assertEquals(values, list.updates);
            assertSame(list, h.editors);
            assertSame(first, list.getChildAt(0));
            assertSame(top, h.top());
            assertSame(detail, h.detail);
            assertEquals(tx, top.transaction);
            assertEquals(2 * (w - 390 + 16), top.sheet.getPaddingRight());
            assertEquals(748, detail.openDrawer.getRight());
            double progress = i == 3 ? 0.25 : 0.5;
            if (modal) {
                int extent = ime == 0 ? 580 : 540;
                assertEquals(extent, top.sheet.getHeight());
                assertEquals(2 * (ht - ime), top.sheet.getBottom());
                assertEquals(extent * progress, top.sheet.getTranslationY(), 0.5);
            } else {
                assertEquals(2 * w * progress, top.sheet.getTranslationX(), 0.5);
            }
            assertEquals(0, h.pulses);
            assertEquals(0, h.stat(h.generation, 49));
        }
        assertTrue(top.end(false) && h.flush());
        layout(root);
        assertEquals(0, top.sheet.getTranslationX(), 0);
        assertEquals(0, top.sheet.getTranslationY(), 0);
        // Verify that the resized surface receives a real drag, then that a
        // touch on the visible close control reaches the button, not the drag.
        float x = modal ? root.getWidth() / 2f : 2;
        float y = top.sheet.getY() + 80;
        float dx = modal ? 0 : root.getWidth() / 2f;
        float dy = modal ? top.sheet.getHeight() / 2f : 0;
        touch(root, MotionEvent.ACTION_DOWN, x, y);
        touch(root, MotionEvent.ACTION_MOVE, x + dx, y + dy);
        assertTrue(h.flush());
        assertEquals(0.5, top.progress, 0.0001);
        touch(root, MotionEvent.ACTION_CANCEL, x + dx, y + dy);
        assertTrue(h.flush());
        assertEquals(0, top.transaction);
        assertEquals(0, h.pulses);
        x = top.back.getX() + top.back.getWidth() / 2f;
        y = top.sheet.getY() + top.back.getY() + top.back.getHeight() / 2f;
        assertTrue(top.sheet.getY() + top.back.getBottom() <= (reverse || horizontal ? 600 : 560));
        boolean[] hit = {false};
        top.back.setOnTouchListener((v, event) -> {
            if (event.getActionMasked() == MotionEvent.ACTION_DOWN) hit[0] = true;
            return false;
        });
        touch(root, MotionEvent.ACTION_DOWN, x, y);
        touch(root, MotionEvent.ACTION_CANCEL, x, y);
        top.back.setOnTouchListener(null);
        assertTrue(hit[0]);
        assertTrue(top.back.performClick() && h.flush());
        if (modal) {
            assertSame(detail, h.top());
            assertTrue(detail.openDrawer.isEnabled());
            assertEquals(748, detail.openDrawer.getRight());
            assertTrue(detail.back.performClick() && h.flush());
        }
        assertNull(h.top());
        assertEquals(modal ? 2 : 1, h.pulses);
        assertEquals(h.pulses, h.stat(h.generation, 49));
        assertSame(first, list.getChildAt(0));
        assertTrue(first.isFocused());
        assertEquals("行1·5", first.getText().toString());
        assertEquals(1, first.getSelectionStart());
        assertEquals(3, first.getSelectionEnd());
        h.stop();
        assertEquals(1, app.sessions());
        assertEquals(0, root.getChildCount());
        app.screen.removeView(root);
    }

    @Test public void overlayGeometry() {
        withArticle(host -> {
            for (boolean reverse : new boolean[]{false, true}) {
                overlay(host, false, 0, reverse);
                for (int dock : new int[]{0, 40, 280}) overlay(host, true, dock, reverse);
            }
        });
    }

    private static void withArticle(java.util.function.Consumer<Host> test) {
        try (ActivityScenario<CounterActivity> app = ActivityScenario.launch(CounterActivity.class)) {
            boolean[] ready = {false};
            long until = SystemClock.uptimeMillis() + 10000;
            do {
                app.onActivity(a -> ready[0] = a.host != null && a.host.shownImage != null && a.hasWindowFocus());
                if (!ready[0]) SystemClock.sleep(25);
            } while (!ready[0] && SystemClock.uptimeMillis() < until);
            assertTrue(ready[0]);
            app.onActivity(a -> test.accept(a.host));
        }
    }

    @Test public void navigation() {
        withArticle(host -> {
            for (int[][] trace : new int[][][]{N1, N2, N3, N4, N4_HALF, N4_REFUSED, N4_REPLACE, N4_REPEAT}) {
                run(host, 0, trace);
                run(host, 1, trace);
            }
        });
    }
}
