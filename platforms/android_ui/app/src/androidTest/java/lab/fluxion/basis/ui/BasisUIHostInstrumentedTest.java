package lab.fluxion.basis.ui;

import static org.junit.Assert.*;

import android.graphics.Bitmap;
import android.os.SystemClock;
import android.text.StaticLayout;
import android.util.Base64;
import android.util.Log;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;

import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;

import org.junit.Test;
import org.junit.runner.RunWith;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.zip.GZIPOutputStream;

@RunWith(AndroidJUnit4.class)
public final class BasisUIHostInstrumentedTest {
    private static final String LOG_TAG = "BasisUI";

    private static void awaitMounted(ActivityScenario<BasisUIActivity> scenario) {
        long deadline = SystemClock.uptimeMillis() + 10000L;
        boolean[] ready = { false };
        do {
            scenario.onActivity(a -> ready[0] = a.mounted && a.uiHost != null && a.uiHost.getAcceptedFrames() > 0);
            if (ready[0]) {
                return;
            }
            SystemClock.sleep(16);
        } while (SystemClock.uptimeMillis() < deadline);
        fail("Timed out waiting for BasisUIActivity to mount");
    }

    private static void emitGoldenJsonBase64(String json) {
        byte[] utf8 = json.getBytes(StandardCharsets.UTF_8);
        String b64 = Base64.encodeToString(utf8, Base64.NO_WRAP);
        Log.i(LOG_TAG, "BASIS_UI_ANDROID_GOLDEN_BEGIN");
        int chunkSize = 2048;
        int pos = 0;
        while (pos < b64.length()) {
            int end = Math.min(b64.length(), pos + chunkSize);
            Log.i(LOG_TAG, "BASIS_UI_ANDROID_GOLDEN_B64 " + b64.substring(pos, end));
            pos = end;
            SystemClock.sleep(2);
        }
        Log.i(LOG_TAG, "BASIS_UI_ANDROID_GOLDEN_END len=" + utf8.length);
    }

    private static void emitListEditorGoldenJsonGzipBase64(String json) {
        byte[] utf8 = json.getBytes(StandardCharsets.UTF_8);
        byte[] gz;
        try {
            ByteArrayOutputStream baos = new ByteArrayOutputStream(16384);
            try (GZIPOutputStream gzos = new GZIPOutputStream(baos)) {
                gzos.write(utf8);
            }
            gz = baos.toByteArray();
        } catch (IOException e) {
            throw new RuntimeException("Failed to gzip Q-02 golden JSON", e);
        }
        String b64 = Base64.encodeToString(gz, Base64.NO_WRAP);
        Log.i(LOG_TAG, "BASIS_UI_ANDROID_LIST_EDITOR_GOLDEN_BEGIN");
        int chunkSize = 2048;
        int pos = 0;
        while (pos < b64.length()) {
            int end = Math.min(b64.length(), pos + chunkSize);
            Log.i(LOG_TAG, "BASIS_UI_ANDROID_LIST_EDITOR_GOLDEN_GZB64 " + b64.substring(pos, end));
            pos = end;
            SystemClock.sleep(4);
        }
        Log.i(LOG_TAG, "BASIS_UI_ANDROID_LIST_EDITOR_GOLDEN_END len=" + utf8.length);
    }

    private static int countBasisNodeViewsInSubtree(ViewGroup parent) {
        int count = 0;
        for (int i = 0; i < parent.getChildCount(); i++) {
            View sub = parent.getChildAt(i);
            if (sub instanceof BasisUIViews.NodeView) {
                BasisUIViews.NodeView node = (BasisUIViews.NodeView) sub;
                count += 1;
                count += countBasisNodeViewsInSubtree(node.getChildContainer());
            } else if (sub instanceof ViewGroup) {
                count += countBasisNodeViewsInSubtree((ViewGroup) sub);
            }
        }
        return count;
    }

    private static void initDownlinkHeader(
            byte[] buf,
            int totalBytes,
            int hostGen,
            int frameSeq,
            int baseSeq,
            int opCount,
            int flags) {
        BasisUIGeometry.putI32LE(buf, 0, BasisUIGeometry.DOWNLINK_MAGIC);
        BasisUIGeometry.putI32LE(buf, 4, BasisUIGeometry.PROTOCOL_VERSION);
        BasisUIGeometry.putI32LE(buf, 8, totalBytes);
        BasisUIGeometry.putI32LE(buf, 12, hostGen);
        BasisUIGeometry.putI32LE(buf, 16, frameSeq);
        BasisUIGeometry.putI32LE(buf, 20, baseSeq);
        BasisUIGeometry.putI32LE(buf, 24, opCount);
        BasisUIGeometry.putI32LE(buf, 28, flags);
    }

    private static int appendCreateView(byte[] buf, int off, int viewId, int kind) {
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_CREATE_VIEW);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, 16);
        BasisUIGeometry.putI32LE(buf, off + 8, viewId);
        BasisUIGeometry.putI32LE(buf, off + 12, kind);
        return 16;
    }

    private static int appendInsertChild(byte[] buf, int off, int parentId, int childId, int index) {
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_INSERT_CHILD);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, 24);
        BasisUIGeometry.putI32LE(buf, off + 8, parentId);
        BasisUIGeometry.putI32LE(buf, off + 12, childId);
        BasisUIGeometry.putI32LE(buf, off + 16, index);
        BasisUIGeometry.putI32LE(buf, off + 20, 0);
        return 24;
    }

    private static int appendRemoveChild(byte[] buf, int off, int parentId, int childId) {
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_REMOVE_CHILD);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, 16);
        BasisUIGeometry.putI32LE(buf, off + 8, parentId);
        BasisUIGeometry.putI32LE(buf, off + 12, childId);
        return 16;
    }

    private static int appendReorderChildren(byte[] buf, int off, int parentId, int[] children) {
        int raw = 16 + children.length * 4;
        int recLen = BasisUIGeometry.align8(raw);
        Arrays.fill(buf, off, off + recLen, (byte) 0);
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_REORDER_CHILDREN);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, recLen);
        BasisUIGeometry.putI32LE(buf, off + 8, parentId);
        BasisUIGeometry.putI32LE(buf, off + 12, children.length);
        for (int i = 0; i < children.length; i++) {
            BasisUIGeometry.putI32LE(buf, off + 16 + i * 4, children[i]);
        }
        return recLen;
    }

    private static int appendSetLayoutFrame(
            byte[] buf, int off, int viewId, double x, double y, double w, double h) {
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_SET_LAYOUT_FRAME);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, 48);
        BasisUIGeometry.putI32LE(buf, off + 8, viewId);
        BasisUIGeometry.putI32LE(buf, off + 12, 0);
        BasisUIGeometry.putF64LE(buf, off + 16, x);
        BasisUIGeometry.putF64LE(buf, off + 24, y);
        BasisUIGeometry.putF64LE(buf, off + 32, w);
        BasisUIGeometry.putF64LE(buf, off + 40, h);
        return 48;
    }

    private static int appendSetBoxStyle(
            byte[] buf, int off, int viewId, int bgRgba, int a11yRole, String label) {
        int units = label.length();
        int raw = 56 + units * 2;
        int recLen = BasisUIGeometry.align8(raw);
        Arrays.fill(buf, off, off + recLen, (byte) 0);
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_SET_BOX_STYLE);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, recLen);
        BasisUIGeometry.putI32LE(buf, off + 8, viewId);
        BasisUIGeometry.putI32LE(buf, off + 12, bgRgba);
        BasisUIGeometry.putI32LE(buf, off + 16, 0);
        BasisUIGeometry.putI32LE(buf, off + 20, a11yRole);
        BasisUIGeometry.putF64LE(buf, off + 24, 0.0);
        BasisUIGeometry.putF64LE(buf, off + 32, 0.0);
        BasisUIGeometry.putF64LE(buf, off + 40, 1.0);
        BasisUIGeometry.putI32LE(buf, off + 48, units);
        BasisUIGeometry.putI32LE(buf, off + 52, 0);
        for (int i = 0; i < units; i++) {
            BasisUIGeometry.putU16LE(buf, off + 56 + i * 2, label.charAt(i));
        }
        return recLen;
    }

    private static int appendSetShapedText(
            byte[] buf, int off, int viewId, int shapedId, int textRgba, double fontSize, String text) {
        int units = text.length();
        int raw = 32 + units * 2;
        int recLen = BasisUIGeometry.align8(raw);
        Arrays.fill(buf, off, off + recLen, (byte) 0);
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_SET_SHAPED_TEXT);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, recLen);
        BasisUIGeometry.putI32LE(buf, off + 8, viewId);
        BasisUIGeometry.putI32LE(buf, off + 12, shapedId);
        BasisUIGeometry.putI32LE(buf, off + 16, textRgba);
        BasisUIGeometry.putI32LE(buf, off + 20, units);
        BasisUIGeometry.putF64LE(buf, off + 24, fontSize);
        for (int i = 0; i < units; i++) {
            BasisUIGeometry.putU16LE(buf, off + 32 + i * 2, text.charAt(i));
        }
        return recLen;
    }

    private static int appendDestroyView(byte[] buf, int off, int viewId) {
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_DESTROY_VIEW);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, 16);
        BasisUIGeometry.putI32LE(buf, off + 8, viewId);
        BasisUIGeometry.putI32LE(buf, off + 12, 0);
        return 16;
    }

    private static int appendSetScrollProps(
            byte[] buf,
            int off,
            int viewId,
            int scrollFlags,
            double contentW,
            double contentH,
            double offsetX,
            double offsetY) {
        Arrays.fill(buf, off, off + 48, (byte) 0);
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_SET_SCROLL_PROPS);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, 48);
        BasisUIGeometry.putI32LE(buf, off + 8, viewId);
        BasisUIGeometry.putI32LE(buf, off + 12, scrollFlags);
        BasisUIGeometry.putF64LE(buf, off + 16, contentW);
        BasisUIGeometry.putF64LE(buf, off + 24, contentH);
        BasisUIGeometry.putF64LE(buf, off + 32, offsetX);
        BasisUIGeometry.putF64LE(buf, off + 40, offsetY);
        return 48;
    }

    private static int appendSetTextInputProps(
            byte[] buf,
            int off,
            int viewId,
            int basisVersion,
            int selStart,
            int selEnd,
            int markedStart,
            int markedEnd,
            int inputFlags,
            int autofillKind,
            String text,
            String placeholder) {
        String safeText = (text != null) ? text : "";
        String safePh = (placeholder != null) ? placeholder : "";
        int u1 = safeText.length();
        int u2 = safePh.length();
        int raw = 64 + (u1 + u2) * 2;
        int recLen = BasisUIGeometry.align8(raw);
        Arrays.fill(buf, off, off + recLen, (byte) 0);
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_SET_TEXT_INPUT_PROPS);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, recLen);
        BasisUIGeometry.putI32LE(buf, off + 8, viewId);
        BasisUIGeometry.putI32LE(buf, off + 12, basisVersion);
        BasisUIGeometry.putI32LE(buf, off + 16, selStart);
        BasisUIGeometry.putI32LE(buf, off + 20, selEnd);
        BasisUIGeometry.putI32LE(buf, off + 24, markedStart);
        BasisUIGeometry.putI32LE(buf, off + 28, markedEnd);
        BasisUIGeometry.putI32LE(buf, off + 32, inputFlags);
        BasisUIGeometry.putI32LE(buf, off + 36, autofillKind);
        BasisUIGeometry.putI32LE(buf, off + 40, 0x0f172aff);
        BasisUIGeometry.putI32LE(buf, off + 44, 0);
        BasisUIGeometry.putF64LE(buf, off + 48, 15.0);
        BasisUIGeometry.putI32LE(buf, off + 56, u1);
        BasisUIGeometry.putI32LE(buf, off + 60, u2);
        for (int i = 0; i < u1; i++) {
            BasisUIGeometry.putU16LE(buf, off + 64 + i * 2, safeText.charAt(i));
        }
        for (int i = 0; i < u2; i++) {
            BasisUIGeometry.putU16LE(buf, off + 64 + (u1 + i) * 2, safePh.charAt(i));
        }
        return recLen;
    }

    @Test
    public void liveActivityMountAndInteractiveViews() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                assertTrue(activity.mounted);
                BasisUIHost host = activity.uiHost;
                assertNotNull(host);
                int inst = activity.instanceId;
                assertTrue(inst > 0);

                // Verify 5-level nested real Android ViewGroup hierarchy.
                BasisUIViews.NodeView rootView = host.viewWithAccessibilityLabel("Showcase Root");
                BasisUIViews.NodeView cardView = host.viewWithAccessibilityLabel("Profile Card");
                BasisUIViews.NodeView headerRow = host.viewWithAccessibilityLabel("Header Row");
                BasisUIViews.NodeView badgeStack = host.viewWithAccessibilityLabel("Badge Stack");
                BasisUIViews.NodeView onlineDot = host.viewWithAccessibilityLabel("Online Dot");
                BasisUIViews.TextNodeView counterTitle =
                        (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("Counter Title");
                BasisUIViews.ButtonNodeView btnColor =
                        (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Toggle Color");
                BasisUIViews.ButtonNodeView btnInc =
                        (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Increment");
                BasisUIViews.ImageNodeView avatar =
                        (BasisUIViews.ImageNodeView) host.viewWithAccessibilityLabel("User Avatar");

                assertNotNull(rootView);
                assertSame(activity.rootContainer, rootView.getParent());
                assertSame(rootView, cardView.getParent());
                assertSame(cardView, headerRow.getParent());
                assertSame(headerRow, badgeStack.getParent());
                assertSame(badgeStack, onlineDot.getParent());
                assertEquals("Count: 0", counterTitle.renderedText);
                assertEquals(12.0, cardView.getCornerRadiusPx() / host.getScale(), 0.05);
                assertEquals(1.0, cardView.getBorderWidthPx() / host.getScale(), 0.05);

                // Verify Android AccessibilityNodeInfo role mapping.
                AccessibilityNodeInfo btnInfo = AccessibilityNodeInfo.obtain();
                btnColor.onInitializeAccessibilityNodeInfo(btnInfo);
                assertEquals("android.widget.Button", btnInfo.getClassName().toString());
                btnInfo.recycle();

                AccessibilityNodeInfo imgInfo = AccessibilityNodeInfo.obtain();
                avatar.onInitializeAccessibilityNodeInfo(imgInfo);
                assertEquals("android.widget.ImageView", imgInfo.getClassName().toString());
                imgInfo.recycle();

                // Force real Canvas + StaticLayout drawing pass with 0 re-shaping.
                Bitmap bmp = host.renderTreeForStaticLayoutVerification();
                assertNotNull(bmp);
                bmp.recycle();
                assertTrue(host.getStaticLayoutDrawCount() > 0);
                assertTrue(counterTitle.drawCount > 0);
                assertEquals(0, host.getReShapeDuringDrawCount());

                // Click Toggle Color -> 0 layout solves, 0 StaticLayout measures, 1 op.
                int allocsBeforeColor = host.getStaticLayoutAllocCount();
                assertTrue(btnColor.performClick());
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_LAYOUT_SOLVES));
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_TEXT_MEASURES));
                assertEquals(1, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_OPS));
                assertEquals(allocsBeforeColor, host.getStaticLayoutAllocCount());
                assertEquals(0xdbeafeff, BasisUIGeometry.argbToRgba(cardView.getBgArgb()));

                // Click Increment -> text updates and draws with StaticLayout without re-shaping.
                int drawsBefore = host.getStaticLayoutDrawCount();
                assertTrue(btnInc.performClick());
                assertEquals("Count: 1", counterTitle.renderedText);
                Bitmap bmp2 = host.renderTreeForStaticLayoutVerification();
                bmp2.recycle();
                assertTrue(host.getStaticLayoutDrawCount() > drawsBefore);
                assertEquals(0, host.getReShapeDuringDrawCount());

                // Exercise real Android MotionEvent touch path (DOWN -> UP triggers posted click).
                long now = SystemClock.uptimeMillis();
                MotionEvent down = MotionEvent.obtain(now, now, MotionEvent.ACTION_DOWN, 4f, 4f, 0);
                MotionEvent up = MotionEvent.obtain(now, now + 10, MotionEvent.ACTION_UP, 4f, 4f, 0);
                btnInc.dispatchTouchEvent(down);
                btnInc.dispatchTouchEvent(up);
                down.recycle();
                up.recycle();
            });

            // Wait for Android View.onTouchEvent's posted PerformClick runnable on main Looper.
            long clickDeadline = SystemClock.uptimeMillis() + 5000L;
            boolean[] clicked = { false };
            while (!clicked[0] && SystemClock.uptimeMillis() < clickDeadline) {
                scenario.onActivity(activity -> {
                    BasisUIViews.TextNodeView counterTitle =
                            (BasisUIViews.TextNodeView) activity.uiHost.viewWithAccessibilityLabel("Counter Title");
                    clicked[0] = counterTitle != null && "Count: 2".equals(counterTitle.renderedText);
                });
                if (!clicked[0]) {
                    SystemClock.sleep(16);
                }
            }
            assertTrue("Expected real MotionEvent ACTION_UP to increment counter to Count: 2", clicked[0]);

            scenario.onActivity(activity -> {
                BasisUIHost host = activity.uiHost;
                BasisUIViews.ButtonNodeView btnInc =
                        (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Increment");
                BasisUIViews.TextNodeView counterTitle =
                        (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("Counter Title");
                long now = SystemClock.uptimeMillis();
                MotionEvent down2 = MotionEvent.obtain(now, now, MotionEvent.ACTION_DOWN, 4f, 4f, 0);
                MotionEvent cancel = MotionEvent.obtain(now, now + 10, MotionEvent.ACTION_CANCEL, 4f, 4f, 0);
                btnInc.dispatchTouchEvent(down2);
                btnInc.dispatchTouchEvent(cancel);
                down2.recycle();
                cancel.recycle();
                assertEquals("Count: 2", counterTitle.renderedText);

                // Clean idempotent teardown.
                assertTrue(activity.closeHost());
                assertTrue(activity.closeHost());
            });
        }
    }

    @Test
    public void showcase15StepGoldenReconciliationFromViewHierarchy() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);

                BasisUIHost host = new BasisUIHost(1, 1, 2.0, stage);
                host.deterministicMeasure = true;

                int inst = host.mountShowcase(390.0, 844.0, false, 0.0, 0.0, 0.0, 0.0);
                assertTrue(inst > 0);

                List<String> stepJsons = new ArrayList<>(15);

                // Step 1: initial_mount
                int ok1 = host.tickInstance(inst);
                assertEquals(1, ok1);
                Bitmap bmp1 = host.renderTreeForStaticLayoutVerification();
                bmp1.recycle();
                assertTrue(host.getStaticLayoutDrawCount() > 0);
                assertEquals(0, host.getReShapeDuringDrawCount());
                stepJsons.add(recordStep(host, inst, "initial_mount", ok1));

                // Step 2: idle_frame
                int ok2 = host.tickInstance(inst);
                assertEquals(1, ok2);
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_LAYOUT_SOLVES));
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_TEXT_MEASURES));
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_OPS));
                stepJsons.add(recordStep(host, inst, "idle_frame", ok2));

                // Step 3: toggle_color
                BasisUIViews.NodeView btnColor = host.viewWithAccessibilityLabel("Toggle Color");
                assertNotNull(btnColor);
                assertEquals(1, host.enqueuePress(btnColor.viewId, inst));
                int ok3 = host.tickInstance(inst);
                assertEquals(1, ok3);
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_LAYOUT_SOLVES));
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_TEXT_MEASURES));
                assertEquals(1, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_OPS));
                stepJsons.add(recordStep(host, inst, "toggle_color", ok3));

                // Step 4: increment_count
                BasisUIViews.NodeView btnInc = host.viewWithAccessibilityLabel("Increment");
                assertNotNull(btnInc);
                int btnIncId = btnInc.viewId;
                assertEquals(1, host.enqueuePress(btnIncId, inst));
                int ok4 = host.tickInstance(inst);
                assertEquals(1, ok4);
                stepJsons.add(recordStep(host, inst, "increment_count", ok4));

                // Step 5: stale_image_ignored
                BasisUIViews.ImageNodeView avatar =
                        (BasisUIViews.ImageNodeView) host.viewWithAccessibilityLabel("User Avatar");
                assertNotNull(avatar);
                int avatarId = avatar.viewId;
                int avatarReq = avatar.imageRequestId;
                assertEquals(1, host.enqueueImageLoaded(avatarId, avatarReq + 99, 500.0, 500.0, inst));
                int ok5 = host.tickInstance(inst);
                assertEquals(1, ok5);
                assertEquals(1, host.stat(inst, BasisUIGeometry.STAT_STALE_IMAGE_EVENTS_IGNORED));
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_OPS));
                stepJsons.add(recordStep(host, inst, "stale_image_ignored", ok5));

                // Step 6: avatar_image_loaded
                assertEquals(1, host.enqueueImageLoaded(avatarId, avatarReq, 48.0, 48.0, inst));
                int ok6 = host.tickInstance(inst);
                assertEquals(1, ok6);
                stepJsons.add(recordStep(host, inst, "avatar_image_loaded", ok6));

                // Step 7: show_details
                BasisUIViews.NodeView btnDetails = host.viewWithAccessibilityLabel("Toggle Details");
                assertNotNull(btnDetails);
                int btnDetailsId = btnDetails.viewId;
                assertEquals(1, host.enqueuePress(btnDetailsId, inst));
                int ok7 = host.tickInstance(inst);
                assertEquals(1, ok7);
                stepJsons.add(recordStep(host, inst, "show_details", ok7));

                // Step 8: ping_details
                BasisUIViews.NodeView btnPing = host.viewWithAccessibilityLabel("Ping Details");
                assertNotNull(btnPing);
                assertEquals(1, host.enqueuePress(btnPing.viewId, inst));
                int ok8 = host.tickInstance(inst);
                assertEquals(1, ok8);
                stepJsons.add(recordStep(host, inst, "ping_details", ok8));

                // Step 9: hide_details
                assertEquals(1, host.enqueuePress(btnDetailsId, inst));
                int ok9 = host.tickInstance(inst);
                assertEquals(1, ok9);
                stepJsons.add(recordStep(host, inst, "hide_details", ok9));

                // Step 10: reshow_details
                assertEquals(1, host.enqueuePress(btnDetailsId, inst));
                int ok10 = host.tickInstance(inst);
                assertEquals(1, ok10);
                stepJsons.add(recordStep(host, inst, "reshow_details", ok10));

                // Step 11: env_dark_safe_area
                assertEquals(
                        1,
                        host.enqueueEnvironment(true, 390.0, 844.0, 2.0, 47.0, 0.0, 34.0, 0.0, inst));
                int ok11 = host.tickInstance(inst);
                assertEquals(1, ok11);
                stepJsons.add(recordStep(host, inst, "env_dark_safe_area", ok11));

                // Step 12: reject_increment
                host.setRejectNextFrame(true);
                assertEquals(1, host.enqueuePress(btnIncId, inst));
                int ok12 = host.tickInstance(inst);
                assertEquals(0, ok12);
                stepJsons.add(recordStep(host, inst, "reject_increment", ok12));

                // Step 13: resync_after_reject
                int ok13 = host.tickInstance(inst);
                assertEquals(1, ok13);
                stepJsons.add(recordStep(host, inst, "resync_after_reject", ok13));

                // Step 14: reconnect_host2 (drain old pool strictly before creating host2)
                int reconnected = host.reconnectInstance(
                        inst, 2, 430.0, 932.0, 3.0, true, 59.0, 0.0, 34.0, 0.0);
                assertEquals(1, reconnected);
                boolean oldPoolClean = host.isPoolClean() && host.getActiveViewCount() == 0;
                assertTrue(oldPoolClean);
                assertEquals(host.getStaticLayoutAllocCount(), host.getStaticLayoutReleaseCount());
                assertEquals(0, host.getPoolStats()[6]); // premature_release_count == 0

                BasisUIViews.RootContainerView stage2 = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage2);
                BasisUIHost host2 = new BasisUIHost(2, 5000, 3.0, stage2);
                host2.deterministicMeasure = true;
                int ok14 = host2.tickInstance(inst);
                assertEquals(1, ok14);
                Bitmap bmp2 = host2.renderTreeForStaticLayoutVerification();
                bmp2.recycle();
                assertTrue(host2.getStaticLayoutDrawCount() > 0);
                assertEquals(0, host2.getReShapeDuringDrawCount());

                BasisUIViews.TextNodeView title2 =
                        (BasisUIViews.TextNodeView) host2.viewWithAccessibilityLabel("Counter Title");
                assertNotNull(title2);
                assertTrue(title2.shapedTextId >= 5000);
                assertTrue(host2.isShapedTextIdLive(title2.shapedTextId));
                stepJsons.add(recordStep(host2, inst, "reconnect_host2", ok14));

                // Step 15: dispose_clean
                int staleFinal = host2.stat(inst, BasisUIGeometry.STAT_STALE_IMAGE_EVENTS_IGNORED);
                int appClean = host2.disposeInstance(inst);
                assertEquals(1, appClean);
                boolean newPoolClean = host2.isPoolClean() && host2.getActiveViewCount() == 0;
                assertTrue(newPoolClean);
                assertEquals(host2.getStaticLayoutAllocCount(), host2.getStaticLayoutReleaseCount());
                assertEquals(0, host2.getPoolStats()[6]);

                stepJsons.add(host2.goldenStepJson("dispose_clean", appClean == 1, 0, 0, 0, staleFinal));

                StringBuilder fullJson = new StringBuilder(72000);
                fullJson.append("{\"final_app_clean\":").append(appClean == 1 ? "true" : "false")
                        .append(",\"final_old_pool_clean\":").append(oldPoolClean ? "true" : "false")
                        .append(",\"final_new_pool_clean\":").append(newPoolClean ? "true" : "false")
                        .append(",\"steps\":[\n");
                for (int i = 0; i < stepJsons.size(); i++) {
                    if (i > 0) {
                        fullJson.append(",\n");
                    }
                    fullJson.append(stepJsons.get(i));
                }
                fullJson.append("\n]}");
                emitGoldenJsonBase64(fullJson.toString());

                assertEquals(0, host.destroyHost());
                assertEquals(0, host2.destroyHost());
                activity.screen.removeView(stage);
                activity.screen.removeView(stage2);
            });
        }
    }

    private static String recordStep(BasisUIHost host, int inst, String name, int accepted) {
        return host.goldenStepJson(
                name,
                accepted == 1,
                host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_LAYOUT_SOLVES),
                host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_TEXT_MEASURES),
                host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_OPS),
                host.stat(inst, BasisUIGeometry.STAT_STALE_IMAGE_EVENTS_IGNORED));
    }

    @Test
    public void showcaseTrajectoryWithRealStaticLayoutAndDraw() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);

                BasisUIHost host = new BasisUIHost(1, 1, 2.0, stage);
                host.deterministicMeasure = false; // Real Android StaticLayout measurement + Canvas draw.

                int inst = host.mountShowcase(390.0, 844.0, false, 0.0, 0.0, 0.0, 0.0);
                assertTrue(inst > 0);

                // Step 1: initial_mount
                assertEquals(1, host.tickInstance(inst));
                assertTrue(host.getStaticLayoutAllocCount() > 0);
                assertTrue(host.getStaticLayoutMeasureCount() > 0);
                BasisUIViews.NodeView rootView = host.viewWithAccessibilityLabel("Showcase Root");
                BasisUIViews.NodeView cardView = host.viewWithAccessibilityLabel("Profile Card");
                BasisUIViews.TextNodeView titleView =
                        (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("Counter Title");
                BasisUIViews.TextNodeView subtitleView =
                        (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("Status Subtitle");
                BasisUIViews.ImageNodeView avatarView =
                        (BasisUIViews.ImageNodeView) host.viewWithAccessibilityLabel("User Avatar");
                BasisUIViews.NodeView btnColor = host.viewWithAccessibilityLabel("Toggle Color");
                BasisUIViews.NodeView btnInc = host.viewWithAccessibilityLabel("Increment");
                BasisUIViews.NodeView btnDetails = host.viewWithAccessibilityLabel("Toggle Details");
                assertNotNull(rootView);
                assertNotNull(cardView);
                assertEquals("Count: 0", titleView.renderedText);
                assertTrue(titleView.getWidth() > 0);
                assertTrue(titleView.getHeight() > 0);
                assertEquals(16.0, BasisUIGeometry.pixelToLogical(cardView.getTop(), 2.0), 0.5);

                Bitmap bmp = host.renderTreeForStaticLayoutVerification();
                bmp.recycle();
                assertTrue(host.getStaticLayoutDrawCount() > 0);
                assertTrue(titleView.drawCount > 0);
                assertEquals(0, host.getReShapeDuringDrawCount());

                // Step 2: idle_frame -> 0 layout solves, 0 StaticLayout measures, 0 ops.
                int measuresAfterInit = host.getStaticLayoutMeasureCount();
                assertEquals(1, host.tickInstance(inst));
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_LAYOUT_SOLVES));
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_TEXT_MEASURES));
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_OPS));
                assertEquals(measuresAfterInit, host.getStaticLayoutMeasureCount());

                // Step 3: toggle_color -> 0 layout solves, 0 measures, 1 op.
                int allocsBeforeColor = host.getStaticLayoutAllocCount();
                assertEquals(1, host.enqueuePress(btnColor.viewId, inst));
                assertEquals(1, host.tickInstance(inst));
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_LAYOUT_SOLVES));
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_TEXT_MEASURES));
                assertEquals(1, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_OPS));
                assertEquals(allocsBeforeColor, host.getStaticLayoutAllocCount());
                assertEquals(0xdbeafeff, BasisUIGeometry.argbToRgba(cardView.getBgArgb()));

                // Step 4: increment_count -> text updates & old StaticLayout physically released.
                int oldTitleShapedId = titleView.shapedTextId;
                int releasesBeforeInc = host.getStaticLayoutReleaseCount();
                assertEquals(1, host.enqueuePress(btnInc.viewId, inst));
                assertEquals(1, host.tickInstance(inst));
                assertEquals("Count: 1", titleView.renderedText);
                assertNotEquals(oldTitleShapedId, titleView.shapedTextId);
                assertFalse(host.isShapedTextIdLive(oldTitleShapedId));
                assertNull(host.getStaticLayout(oldTitleShapedId));
                assertTrue(host.getStaticLayoutReleaseCount() > releasesBeforeInc);

                // Step 5 & 6: stale image ignored, then valid 48x48 backfill updates avatar bounds.
                int avatarWBefore = avatarView.getWidth();
                int avatarHBefore = avatarView.getHeight();
                int avatarReq = avatarView.imageRequestId;
                assertEquals(1, host.enqueueImageLoaded(avatarView.viewId, avatarReq + 99, 500.0, 500.0, inst));
                assertEquals(1, host.tickInstance(inst));
                assertEquals(1, host.stat(inst, BasisUIGeometry.STAT_STALE_IMAGE_EVENTS_IGNORED));
                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_OPS));
                assertEquals(avatarWBefore, avatarView.getWidth());
                assertEquals(avatarHBefore, avatarView.getHeight());

                assertEquals(1, host.enqueueImageLoaded(avatarView.viewId, avatarReq, 48.0, 48.0, inst));
                assertEquals(1, host.tickInstance(inst));
                assertEquals(48.0, BasisUIGeometry.pixelToLogical(avatarView.getWidth(), 2.0), 0.5);
                assertEquals(48.0, BasisUIGeometry.pixelToLogical(avatarView.getHeight(), 2.0), 0.5);
                assertEquals("Theme: Light | Avatar: 48x48", subtitleView.renderedText);

                // Step 7-10: mount_dynamic show -> ping -> hide -> reshow preserves sibling order before Footer.
                BasisUIViews.NodeView footerView = host.viewWithAccessibilityLabel("Footer");
                assertNotNull(footerView);
                assertEquals(3, cardView.getChildCount());
                assertSame(footerView, cardView.getChildAt(2));

                assertEquals(1, host.enqueuePress(btnDetails.viewId, inst));
                assertEquals(1, host.tickInstance(inst));
                assertEquals(4, cardView.getChildCount());
                BasisUIViews.NodeView detailsPanel = host.viewWithAccessibilityLabel("Details Panel");
                assertNotNull(detailsPanel);
                assertSame(detailsPanel, cardView.getChildAt(2));
                assertSame(footerView, cardView.getChildAt(3));

                BasisUIViews.NodeView btnPing = host.viewWithAccessibilityLabel("Ping Details");
                assertNotNull(btnPing);
                assertEquals(1, host.enqueuePress(btnPing.viewId, inst));
                assertEquals(1, host.tickInstance(inst));
                BasisUIViews.TextNodeView detailsText =
                        (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("Details Text");
                assertEquals("Details #1 (pings: 1)", detailsText.renderedText);

                int releasesBeforeHide = host.getStaticLayoutReleaseCount();
                assertEquals(1, host.enqueuePress(btnDetails.viewId, inst));
                assertEquals(1, host.tickInstance(inst));
                assertEquals(3, cardView.getChildCount());
                assertSame(footerView, cardView.getChildAt(2));
                assertNull(host.viewWithAccessibilityLabel("Details Panel"));
                assertTrue(host.getStaticLayoutReleaseCount() > releasesBeforeHide);

                assertEquals(1, host.enqueuePress(btnDetails.viewId, inst));
                assertEquals(1, host.tickInstance(inst));
                assertEquals(4, cardView.getChildCount());
                BasisUIViews.NodeView detailsPanel2 = host.viewWithAccessibilityLabel("Details Panel");
                assertNotNull(detailsPanel2);
                assertSame(detailsPanel2, cardView.getChildAt(2));
                assertSame(footerView, cardView.getChildAt(3));

                // Step 11: Dark mode + safe area shifts card Y by +47 and updates dark background.
                assertEquals(
                        1,
                        host.enqueueEnvironment(true, 390.0, 844.0, 2.0, 47.0, 0.0, 34.0, 0.0, inst));
                assertEquals(1, host.tickInstance(inst));
                assertEquals(0x0f172aff, BasisUIGeometry.argbToRgba(rootView.getBgArgb()));
                assertEquals(63.0, BasisUIGeometry.pixelToLogical(cardView.getTop(), 2.0), 0.5);
                assertEquals("Theme: Dark | Avatar: 48x48", subtitleView.renderedText);

                // Step 12 & 13: Host reject preserves Views & view_or_scene_held, next tick resyncs.
                host.setRejectNextFrame(true);
                assertEquals(1, host.enqueuePress(btnInc.viewId, inst));
                assertEquals(0, host.tickInstance(inst));
                assertEquals("Count: 1", titleView.renderedText);
                assertEquals(0, host.getPoolStats()[5]); // violation_count == 0
                int[] holders = host.getHolderCounts(titleView.shapedTextId);
                assertEquals(1, holders[0]); // live
                assertEquals(1, holders[2]); // view_or_scene_held == 1
                assertEquals(0, holders[3]); // candidate_held == 0

                assertEquals(1, host.tickInstance(inst));
                titleView = (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("Counter Title");
                assertEquals("Count: 2", titleView.renderedText);

                // Step 14: Reconnect drains host1 strictly before host2.
                assertEquals(
                        1,
                        host.reconnectInstance(inst, 2, 430.0, 932.0, 3.0, true, 59.0, 0.0, 34.0, 0.0));
                assertTrue(host.isPoolClean());
                assertEquals(0, host.getActiveViewCount());
                assertEquals(host.getStaticLayoutAllocCount(), host.getStaticLayoutReleaseCount());
                assertEquals(0, host.getPoolStats()[6]);

                BasisUIViews.RootContainerView stage2 = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage2);
                BasisUIHost host2 = new BasisUIHost(2, 5000, 3.0, stage2);
                host2.deterministicMeasure = false;
                assertEquals(1, host2.tickInstance(inst));
                BasisUIViews.TextNodeView title2 =
                        (BasisUIViews.TextNodeView) host2.viewWithAccessibilityLabel("Counter Title");
                assertEquals("Count: 2", title2.renderedText);
                assertTrue(title2.shapedTextId >= 5000);
                assertNotNull(host2.viewWithAccessibilityLabel("Details Panel"));
                Bitmap bmp2 = host2.renderTreeForStaticLayoutVerification();
                bmp2.recycle();
                assertTrue(host2.getStaticLayoutDrawCount() > 0);
                assertEquals(0, host2.getReShapeDuringDrawCount());

                // Step 15: Direct dispose without next frame -> strict zero residue.
                assertEquals(1, host2.disposeInstance(inst));
                assertTrue(host2.isPoolClean());
                assertEquals(0, host2.getActiveViewCount());
                assertEquals(host2.getStaticLayoutAllocCount(), host2.getStaticLayoutReleaseCount());
                assertEquals(0, host2.getPoolStats()[6]);

                assertEquals(0, host.destroyHost());
                assertEquals(0, host2.destroyHost());
                activity.screen.removeView(stage);
                activity.screen.removeView(stage2);
            });
        }
    }

    @Test
    public void fourPartyStaggeredDeleteSameFrameABAAndDrawFlight() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);

                BasisUIHost host = new BasisUIHost(7, 100, 2.0, stage);
                host.deterministicMeasure = false;

                int idA = host.measureDirect("Alpha", 16.0, false, 0.0);
                int idB = host.measureDirect("Beta", 16.0, false, 0.0);
                assertEquals(100, idA);
                assertEquals(101, idB);
                assertEquals(2, host.getStaticLayoutAllocCount());
                assertEquals(0, host.getStaticLayoutReleaseCount());
                assertNotNull(host.getStaticLayout(idA));
                assertNotNull(host.getStaticLayout(idB));

                // Frame 1: Create container (1) + children (10=Text, 11=Text, 12=Box), 10 & 11 share A.
                byte[] frame = new byte[1024];
                int off = BasisUIGeometry.HEADER_BYTES;
                off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_COLUMN);
                off += appendCreateView(frame, off, 10, BasisUIGeometry.VIEW_TEXT);
                off += appendCreateView(frame, off, 11, BasisUIGeometry.VIEW_TEXT);
                off += appendCreateView(frame, off, 12, BasisUIGeometry.VIEW_BOX);
                off += appendInsertChild(frame, off, 0, 1, 0);
                off += appendInsertChild(frame, off, 1, 10, 0);
                off += appendInsertChild(frame, off, 1, 11, 1);
                off += appendInsertChild(frame, off, 1, 12, 2);
                off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 320.0, 240.0);
                off += appendSetLayoutFrame(frame, off, 10, 0.0, 0.0, 100.0, 24.0);
                off += appendSetLayoutFrame(frame, off, 11, 0.0, 28.0, 100.0, 24.0);
                off += appendSetLayoutFrame(frame, off, 12, 0.0, 56.0, 100.0, 24.0);
                off += appendSetBoxStyle(frame, off, 12, 0x336699ff, BasisUIGeometry.A11Y_HEADER, "Header Box");
                off += appendSetShapedText(frame, off, 10, idA, 0x112233ff, 16.0, "Alpha");
                off += appendSetShapedText(frame, off, 11, idA, 0x112233ff, 16.0, "Alpha");
                initDownlinkHeader(frame, off, 7, 1, 0, 15, BasisUIGeometry.FLAG_FULL_SYNC);
                assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                // Verify A11Y_HEADER heading mapping on real Android AccessibilityNodeInfo.
                BasisUIViews.NodeView hdrBox = host.viewForId(12);
                AccessibilityNodeInfo hdrInfo = AccessibilityNodeInfo.obtain();
                hdrBox.onInitializeAccessibilityNodeInfo(hdrInfo);
                assertTrue(hdrInfo.isHeading());
                hdrInfo.recycle();
                assertEquals("Header Box", hdrBox.getContentDescription().toString());

                // Layout retires A -> still held by 2 views (view_or_scene_held == 2), 0 physical releases.
                host.releaseLayout(idA);
                assertEquals(0, host.getStaticLayoutReleaseCount());
                int[] hA = host.getHolderCounts(idA);
                assertEquals(1, hA[0]);
                assertEquals(0, hA[1]); // layout_held == 0
                assertEquals(2, hA[2]); // view_or_scene_held == 2

                // Frame 2: ReorderChildren [12, 10, 11] + Same-frame A -> B -> A on view 10!
                off = BasisUIGeometry.HEADER_BYTES;
                off += appendReorderChildren(frame, off, 1, new int[] { 12, 10, 11 });
                off += appendSetShapedText(frame, off, 10, idB, 0x112233ff, 16.0, "Beta");
                off += appendSetShapedText(frame, off, 10, idA, 0x112233ff, 16.0, "Alpha");
                initDownlinkHeader(frame, off, 7, 2, 1, 3, 0);
                assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                assertEquals(0, host.getPoolStats()[6]); // premature_release_count == 0
                assertEquals(0, host.getPoolStats()[5]); // violation_count == 0
                assertTrue(host.isShapedTextIdLive(idA));

                // Verify real Android ViewGroup child order matches [12, 10, 11].
                BasisUIViews.NodeView col = host.viewForId(1);
                assertEquals(3, col.getChildCount());
                assertEquals(12, ((BasisUIViews.NodeView) col.getChildAt(0)).viewId);
                assertEquals(10, ((BasisUIViews.NodeView) col.getChildAt(1)).viewId);
                assertEquals(11, ((BasisUIViews.NodeView) col.getChildAt(2)).viewId);

                // Release layout hold on B -> 0 view holds -> immediately physically released!
                host.releaseLayout(idB);
                assertEquals(1, host.getStaticLayoutReleaseCount());
                assertFalse(host.isShapedTextIdLive(idB));
                assertNull(host.getStaticLayout(idB));

                // Draw view 10 & 11 with real Canvas/StaticLayout to prove A survived A -> B -> A.
                Bitmap bmp = host.renderTreeForStaticLayoutVerification();
                bmp.recycle();
                assertTrue(host.getStaticLayoutDrawCount() >= 2);
                assertEquals(0, host.getReShapeDuringDrawCount());

                // Frame 3 (FULL_SYNC): rebuild tree reusing A while layout_held == 0 -> 0 premature releases.
                off = BasisUIGeometry.HEADER_BYTES;
                off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_COLUMN);
                off += appendCreateView(frame, off, 10, BasisUIGeometry.VIEW_TEXT);
                off += appendCreateView(frame, off, 11, BasisUIGeometry.VIEW_TEXT);
                off += appendCreateView(frame, off, 12, BasisUIGeometry.VIEW_BOX);
                off += appendInsertChild(frame, off, 0, 1, 0);
                off += appendInsertChild(frame, off, 1, 12, 0);
                off += appendInsertChild(frame, off, 1, 10, 1);
                off += appendInsertChild(frame, off, 1, 11, 2);
                off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 320.0, 240.0);
                off += appendSetLayoutFrame(frame, off, 10, 0.0, 0.0, 100.0, 24.0);
                off += appendSetLayoutFrame(frame, off, 11, 0.0, 28.0, 100.0, 24.0);
                off += appendSetLayoutFrame(frame, off, 12, 0.0, 56.0, 100.0, 24.0);
                off += appendSetShapedText(frame, off, 10, idA, 0x112233ff, 16.0, "Alpha");
                off += appendSetShapedText(frame, off, 11, idA, 0x112233ff, 16.0, "Alpha");
                initDownlinkHeader(frame, off, 7, 3, 0, 14, BasisUIGeometry.FLAG_FULL_SYNC);
                assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                assertEquals(0, host.getPoolStats()[6]);
                assertEquals(0, host.getPoolStats()[5]);
                assertTrue(host.isShapedTextIdLive(idA));
                col = host.viewForId(1);
                assertEquals(3, col.getChildCount());

                // Reject malformed / wrong-gen / stale-seq frames without mutating live Views.
                assertEquals(0, host.submitFrame(Arrays.copyOf(frame, 16)));
                byte[] wrongGen = Arrays.copyOf(frame, off);
                initDownlinkHeader(wrongGen, off, 99, 4, 3, 14, 0);
                assertEquals(0, host.submitFrame(wrongGen));
                byte[] staleSeq = Arrays.copyOf(frame, off);
                initDownlinkHeader(staleSeq, off, 7, 3, 2, 14, 0);
                assertEquals(0, host.submitFrame(staleSeq));
                assertEquals(3, col.getChildCount());

                // Staggered delete Frame 4: destroy view 10 -> A still held by view 11 -> 0 new releases.
                off = BasisUIGeometry.HEADER_BYTES;
                off += appendRemoveChild(frame, off, 1, 10);
                off += appendDestroyView(frame, off, 10);
                initDownlinkHeader(frame, off, 7, 4, 3, 2, 0);
                assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                assertEquals(2, col.getChildCount());
                assertTrue(host.isShapedTextIdLive(idA));
                assertEquals(1, host.getStaticLayoutReleaseCount());

                // Acquire async draw flight ticket on A BEFORE destroying final view 11.
                int ticketId = host.acquireDrawTicket(new int[] { idA });
                assertTrue(ticketId > 0);

                // Staggered delete Frame 5: destroy final view 11 -> draw_in_flight keeps A alive!
                off = BasisUIGeometry.HEADER_BYTES;
                off += appendRemoveChild(frame, off, 1, 11);
                off += appendDestroyView(frame, off, 11);
                initDownlinkHeader(frame, off, 7, 5, 4, 2, 0);
                assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                assertTrue(host.isShapedTextIdLive(idA));
                assertNotNull(host.getStaticLayout(idA));
                assertEquals(1, host.getStaticLayoutReleaseCount());

                // Finishing async draw ticket physically destroys A -> pool strictly clean!
                assertEquals(0, host.finishDrawTicket(ticketId));
                assertFalse(host.isShapedTextIdLive(idA));
                assertNull(host.getStaticLayout(idA));
                assertEquals(2, host.getStaticLayoutReleaseCount());
                assertEquals(host.getStaticLayoutAllocCount(), host.getStaticLayoutReleaseCount());
                assertTrue(host.isPoolClean());

                host.destroyAllViews();
                assertEquals(0, host.getActiveViewCount());
                assertEquals(0, host.destroyHost());
                activity.screen.removeView(stage);
            });
        }
    }

    @Test
    public void borrowUplinkPointerImageFailedWrapAndDirectDispose() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);

                BasisUIHost host = new BasisUIHost(1, 1, 2.0, stage);
                host.deterministicMeasure = false;

                // Verify real StaticLayout multi-line wrapping, empty string, and Unicode/emoji surrogate pairs.
                int wrapId = host.measureDirect(
                        "The quick brown fox jumps over the lazy dog across multiple wrapped lines",
                        16.0,
                        true,
                        90.0);
                assertTrue(wrapId > 0);
                StaticLayout wrapLayout = host.getStaticLayout(wrapId);
                assertNotNull(wrapLayout);
                assertTrue(wrapLayout.getLineCount() >= 2);
                host.releaseLayout(wrapId);

                int emptyId = host.measureDirect("", 14.0, false, 0.0);
                assertTrue(emptyId > 0);
                StaticLayout emptyLayout = host.getStaticLayout(emptyId);
                assertNotNull(emptyLayout);
                assertEquals(1, emptyLayout.getLineCount());
                host.releaseLayout(emptyId);

                int uniId = host.measureDirect("中文测试 🚀", 16.0, false, 0.0);
                assertTrue(uniId > 0);
                StaticLayout uniLayout = host.getStaticLayout(uniId);
                assertNotNull(uniLayout);
                assertTrue(uniLayout.getWidth() > 0);
                host.releaseLayout(uniId);
                assertTrue(host.isPoolClean());

                int inst = host.mountShowcase(390.0, 844.0, false, 0.0, 0.0, 0.0, 0.0);
                assertTrue(inst > 0);
                assertEquals(1, host.tickInstance(inst));

                BasisUIViews.NodeView btnInc = host.viewWithAccessibilityLabel("Increment");
                BasisUIViews.ImageNodeView avatar =
                        (BasisUIViews.ImageNodeView) host.viewWithAccessibilityLabel("User Avatar");
                assertNotNull(btnInc);
                assertNotNull(avatar);

                // Verify C11 #borrow(event) RC stays 1 and zeroing/decref before flush succeeds.
                assertTrue(host.verifyBorrowEnqueue(inst, btnInc.viewId));

                // Enqueue PointerDown / PointerUp / PointerCancel and ImageFailed uplink events.
                assertEquals(1, host.enqueuePointer(BasisUIGeometry.UPLINK_POINTER_DOWN, btnInc.viewId, 4.0, 4.0, inst));
                assertEquals(1, host.enqueuePointer(BasisUIGeometry.UPLINK_POINTER_UP, btnInc.viewId, 4.0, 4.0, inst));
                assertEquals(1, host.enqueuePointer(BasisUIGeometry.UPLINK_POINTER_CANCEL, btnInc.viewId, 4.0, 4.0, inst));
                assertEquals(1, host.enqueueImageFailed(avatar.viewId, avatar.imageRequestId, inst));

                assertEquals(1, host.tickInstance(inst));
                BasisUIViews.TextNodeView title =
                        (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("Counter Title");
                assertEquals("Count: 1", title.renderedText);

                // Direct dispose without any subsequent frame -> strict zero residue.
                assertEquals(1, host.disposeInstance(inst));
                assertTrue(host.isPoolClean());
                assertEquals(0, host.getActiveViewCount());
                assertEquals(host.getStaticLayoutAllocCount(), host.getStaticLayoutReleaseCount());
                assertEquals(0, host.destroyHost());
                activity.screen.removeView(stage);
            });
        }
    }

    @Test
    public void listEditor18StepGoldenReconciliationFromViewHierarchy() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);
                stage.requestFocus();

                BasisUIHost host1 = new BasisUIHost(1, 1, 2.0, stage);
                host1.deterministicMeasure = true;
                BasisUIViews.RootContainerView stage2 = null;
                BasisUIHost host2 = null;
                try {
                    int inst = host1.mountRoot(
                            BasisUIGeometry.ROOT_LIST_EDITOR_GOLDEN,
                            390.0,
                            600.0,
                            false,
                            0.0,
                            0.0,
                            0.0,
                            0.0);
                    assertTrue(inst > 0);
                    host1.setActiveInstance(inst);

                    List<String> stepJsons = new ArrayList<>(18);

                    // Step 1: initial_mount (1,000 mixed-card rows, bounded window)
                    int ok1 = host1.tickInstance(inst);
                    assertEquals(1, ok1);
                    assertTrue(host1.getActiveViewCount() > 0 && host1.getActiveViewCount() < 160);
                    assertEquals(host1.getActiveViewCount(), countBasisNodeViewsInSubtree(stage));
                    assertTrue(host1.stat(inst, BasisUIGeometry.STAT_VL_MOUNTED_ROWS) <= 14);
                    Bitmap bmp1 = host1.renderTreeForStaticLayoutVerification();
                    bmp1.recycle();
                    assertTrue(host1.getStaticLayoutDrawCount() > 0);
                    assertEquals(0, host1.getReShapeDuringDrawCount());
                    stepJsons.add(recordStep(host1, inst, "initial_mount", ok1));

                    // Step 2: idle_frame — K-1 threshold #2: 0 layoutTree, 0 EditText requestLayout/onMeasure
                    int ltBeforeIdle = host1.getLayoutTreeCount();
                    int reqBeforeIdle = host1.getEditTextRequestLayoutCount();
                    int measBeforeIdle = host1.getEditTextMeasureCount();
                    int ok2 = host1.tickInstance(inst);
                    assertEquals(1, ok2);
                    assertEquals(0, host1.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_LAYOUT_SOLVES));
                    assertEquals(0, host1.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_TEXT_MEASURES));
                    assertEquals(0, host1.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_OPS));
                    assertEquals(ltBeforeIdle, host1.getLayoutTreeCount());
                    assertEquals(reqBeforeIdle, host1.getEditTextRequestLayoutCount());
                    assertEquals(measBeforeIdle, host1.getEditTextMeasureCount());
                    stepJsons.add(recordStep(host1, inst, "idle_frame", ok2));

                    BasisUIViews.ScrollNodeView vl =
                            (BasisUIViews.ScrollNodeView)
                                    host1.viewWithAccessibilityLabel("Main Virtual List");
                    BasisUIViews.EditTextNodeView inp1 =
                            (BasisUIViews.EditTextNodeView)
                                    host1.viewWithAccessibilityLabel("Input 1");
                    BasisUIViews.EditTextNodeView inp2 =
                            (BasisUIViews.EditTextNodeView)
                                    host1.viewWithAccessibilityLabel("Input 2");
                    BasisUIViews.EditTextNodeView inp3 =
                            (BasisUIViews.EditTextNodeView)
                                    host1.viewWithAccessibilityLabel("Input 3");
                    BasisUIViews.ButtonNodeView btnSwap =
                            (BasisUIViews.ButtonNodeView)
                                    host1.viewWithAccessibilityLabel("Btn Reorder Top");
                    BasisUIViews.ButtonNodeView btnGrow =
                            (BasisUIViews.ButtonNodeView)
                                    host1.viewWithAccessibilityLabel("Btn Grow Row 0");
                    BasisUIViews.ButtonNodeView btnExt =
                            (BasisUIViews.ButtonNodeView)
                                    host1.viewWithAccessibilityLabel("Btn External Write");
                    BasisUIViews.ButtonNodeView btnHead =
                            (BasisUIViews.ButtonNodeView)
                                    host1.viewWithAccessibilityLabel("Btn Head Insert");

                    assertNotNull(vl);
                    assertNotNull(inp1);
                    assertNotNull(inp2);
                    assertNotNull(inp3);
                    assertNotNull(btnSwap);
                    assertNotNull(btnGrow);
                    assertNotNull(btnExt);
                    assertNotNull(btnHead);
                    assertEquals(BasisUIGeometry.VIEW_MULTILINE_TEXT_FIELD, inp3.viewKind);
                    assertEquals(BasisUIGeometry.AUTOFILL_ONE_TIME_CODE, inp2.liveAutofillKind());
                    assertEquals(BasisUIGeometry.AUTOFILL_NONE, inp1.liveAutofillKind());

                    // Verify Android AccessibilityNodeInfo for ScrollArea & TextField.
                    AccessibilityNodeInfo scrollInfo = AccessibilityNodeInfo.obtain();
                    vl.onInitializeAccessibilityNodeInfo(scrollInfo);
                    assertTrue(scrollInfo.isScrollable());
                    assertEquals("android.widget.ScrollView", scrollInfo.getClassName().toString());
                    scrollInfo.recycle();

                    AccessibilityNodeInfo inputInfo = AccessibilityNodeInfo.obtain();
                    inp1.onInitializeAccessibilityNodeInfo(inputInfo);
                    assertEquals("android.widget.EditText", inputInfo.getClassName().toString());
                    inputInfo.recycle();

                    int inp1Id = inp1.viewId;
                    int inp2Id = inp2.viewId;

                    // Step 3: pinyin_composing_start ("你好ni'hao", marked=[2, 8], v=1) via real EditText + InputConnection
                    // K-1 threshold #3: non-resizing text/composing frame -> 0 layoutTree, 0 EditText onMeasure
                    int ltBeforeType = host1.getLayoutTreeCount();
                    int measBeforeType = host1.getEditTextMeasureCount();
                    assertTrue(inp1.getEditText().requestFocus());
                    assertTrue(inp1.getEditText().isFocused());
                    InputConnection ic1 = inp1.getEditText().onCreateInputConnection(new EditorInfo());
                    assertNotNull(ic1);
                    inp1.getEditText().setSelection(0, inp1.getEditText().getText().length());
                    assertTrue(ic1.commitText("你好", 1));
                    assertTrue(ic1.setComposingText("ni'hao", 1));
                    assertEquals("你好ni'hao", inp1.getEditText().getText().toString());
                    assertTrue(inp1.hasLiveComposingSpan());
                    int ok3 = host1.tickInstance(inst);
                    assertEquals(1, ok3);
                    assertEquals(1, inp1.getLocalVersion());
                    assertTrue(inp1.getEditText().isFocused());
                    assertTrue(inp1.hasLiveComposingSpan());
                    assertEquals(ltBeforeType, host1.getLayoutTreeCount());
                    assertEquals(measBeforeType, host1.getEditTextMeasureCount());
                    stepJsons.add(recordStep(host1, inst, "pinyin_composing_start", ok3));

                    // Step 4: reorder_while_composing — must preserve View identity, focus & ComposingSpan
                    assertTrue(btnSwap.triggerPress());
                    int ok4 = host1.tickInstance(inst);
                    assertEquals(1, ok4);
                    assertSame(inp1, host1.viewForId(inp1Id));
                    assertTrue(inp1.getEditText().isFocused());
                    assertTrue(inp1.hasLiveComposingSpan());
                    assertEquals("你好ni'hao", inp1.getEditText().getText().toString());
                    stepJsons.add(recordStep(host1, inst, "reorder_while_composing", ok4));

                    // Step 5: grow_row0_above_composing — K-1 threshold #4: layoutTree <= 1, EditText req/measure <= activeEditors
                    int ltBeforeGrow = host1.getLayoutTreeCount();
                    int reqBeforeGrow = host1.getEditTextRequestLayoutCount();
                    int measBeforeGrow = host1.getEditTextMeasureCount();
                    assertTrue(btnGrow.triggerPress());
                    int ok5 = host1.tickInstance(inst);
                    assertEquals(1, ok5);
                    int activeEditorsGrow = host1.getActiveEditorCount();
                    assertTrue(host1.getLayoutTreeCount() - ltBeforeGrow <= 1);
                    assertTrue(host1.getEditTextRequestLayoutCount() - reqBeforeGrow <= activeEditorsGrow);
                    assertTrue(host1.getEditTextMeasureCount() - measBeforeGrow <= activeEditorsGrow);
                    assertSame(inp1, host1.viewForId(inp1Id));
                    assertTrue(inp1.getEditText().isFocused());
                    assertTrue(inp1.hasLiveComposingSpan());
                    stepJsons.add(recordStep(host1, inst, "grow_row0_above_composing", ok5));

                    // Step 6: external_write_while_composing — stashed, zero overwrite, zero echo
                    assertTrue(btnExt.triggerPress());
                    int ok6 = host1.tickInstance(inst);
                    assertEquals(1, ok6);
                    assertTrue(inp1.getEditText().isFocused());
                    assertTrue(inp1.hasLiveComposingSpan());
                    assertEquals("你好ni'hao", inp1.getEditText().getText().toString());
                    assertEquals(0, inp1.getAppliedWriteCount());
                    stepJsons.add(recordStep(host1, inst, "external_write_while_composing", ok6));

                    // Step 7: scroll_offscreen_pinned (y = 4000.0) — K-1 threshold #4
                    int correctionsBeforeScroll = vl.getOffsetCorrectionCount();
                    int ltBeforeScroll = host1.getLayoutTreeCount();
                    int reqBeforeScroll = host1.getEditTextRequestLayoutCount();
                    int measBeforeScroll = host1.getEditTextMeasureCount();
                    vl.setScrollOffset(0.0, 4000.0, true, false);
                    int ok7 = host1.tickInstance(inst);
                    assertEquals(1, ok7);
                    int activeEditorsScroll = host1.getActiveEditorCount();
                    assertTrue(host1.getLayoutTreeCount() - ltBeforeScroll <= 1);
                    assertTrue(host1.getEditTextRequestLayoutCount() - reqBeforeScroll <= activeEditorsScroll);
                    assertTrue(host1.getEditTextMeasureCount() - measBeforeScroll <= activeEditorsScroll);
                    assertEquals(1, host1.stat(inst, BasisUIGeometry.STAT_VL_PINNED_ROWS));
                    assertSame(inp1, host1.viewForId(inp1Id));
                    assertTrue(inp1.getEditText().isFocused());
                    assertTrue(inp1.hasLiveComposingSpan());
                    assertEquals(
                            4000.0,
                            BasisUIGeometry.pixelToLogical(vl.getInnerScrollView().getScrollY(), 2.0),
                            0.01);
                    assertEquals(correctionsBeforeScroll, vl.getOffsetCorrectionCount());
                    assertTrue(host1.getActiveViewCount() < 160);
                    assertEquals(host1.getActiveViewCount(), countBasisNodeViewsInSubtree(stage));
                    stepJsons.add(recordStep(host1, inst, "scroll_offscreen_pinned", ok7));

                    // Step 8: head_insert_anchor_compensate — explicit offset correction > 4000
                    assertTrue(btnHead.triggerPress());
                    int ok8 = host1.tickInstance(inst);
                    assertEquals(1, ok8);
                    assertTrue(
                            BasisUIGeometry.pixelToLogical(vl.getInnerScrollView().getScrollY(), 2.0)
                                    > 4000.0);
                    assertEquals(correctionsBeforeScroll + 1, vl.getOffsetCorrectionCount());
                    assertTrue(inp1.getEditText().isFocused());
                    assertTrue(inp1.hasLiveComposingSpan());
                    stepJsons.add(recordStep(host1, inst, "head_insert_anchor_compensate", ok8));

                    // Step 9: scroll_back_to_top (y = 0.0) — Input 1 returns with intact ComposingSpan
                    vl.setScrollOffset(0.0, 0.0, false, false);
                    int ok9 = host1.tickInstance(inst);
                    assertEquals(1, ok9);
                    assertSame(inp1, host1.viewForId(inp1Id));
                    assertTrue(inp1.getEditText().isFocused());
                    assertTrue(inp1.hasLiveComposingSpan());
                    BasisUIViews.TextInputSnapshot snap9 = inp1.captureLiveSnapshot();
                    assertEquals("你好ni'hao", snap9.text);
                    assertEquals(2, snap9.markedStart);
                    assertEquals(8, snap9.markedEnd);
                    assertEquals(8, snap9.selStart);
                    assertEquals(8, snap9.selEnd);
                    stepJsons.add(recordStep(host1, inst, "scroll_back_to_top", ok9));

                    // Step 10: pinyin_commit_discard_stale — commit "世界", stale v=1 discarded
                    assertTrue(ic1.commitText("世界", 1));
                    assertEquals("你好世界", inp1.getEditText().getText().toString());
                    assertFalse(inp1.hasLiveComposingSpan());
                    int ok10 = host1.tickInstance(inst);
                    assertEquals(1, ok10);
                    assertEquals(2, inp1.getLocalVersion());
                    assertTrue(host1.stat(inst, BasisUIGeometry.STAT_STALE_TEXT_WRITES_IGNORED) >= 1);
                    assertEquals("你好世界", inp1.getEditText().getText().toString());
                    assertEquals(0, inp1.getAppliedWriteCount());
                    stepJsons.add(recordStep(host1, inst, "pinyin_commit_discard_stale", ok10));

                    // Step 11: otp_input_verified — blur Input 1, focus & type "482910" into Input 2
                    BasisUIViews.EditTextNodeView inp2Cur =
                            (BasisUIViews.EditTextNodeView)
                                    host1.viewWithAccessibilityLabel("Input 2");
                    assertNotNull(inp2Cur);
                    inp2Id = inp2Cur.viewId;
                    assertEquals(BasisUIGeometry.AUTOFILL_ONE_TIME_CODE, inp2Cur.liveAutofillKind());
                    assertTrue(inp2Cur.getEditText().requestFocus());
                    assertFalse(inp1.getEditText().isFocused());
                    assertTrue(inp2Cur.getEditText().isFocused());
                    InputConnection ic2 =
                            inp2Cur.getEditText().onCreateInputConnection(new EditorInfo());
                    assertNotNull(ic2);
                    assertTrue(ic2.commitText("482910", 1));
                    int ok11 = host1.tickInstance(inst);
                    assertEquals(1, ok11);
                    assertEquals(2, inp1.getLocalVersion());
                    assertEquals(1, inp2Cur.getLocalVersion());
                    assertEquals("482910", inp2Cur.getEditText().getText().toString());
                    stepJsons.add(recordStep(host1, inst, "otp_input_verified", ok11));

                    // Step 12: scroll_to_mid (y = 1500.0) — Input 2 pinned offscreen, Input 1 recycled
                    vl.setScrollOffset(0.0, 1500.0, false, false);
                    int ok12 = host1.tickInstance(inst);
                    assertEquals(1, ok12);
                    assertSame(inp2Cur, host1.viewForId(inp2Id));
                    assertTrue(inp2Cur.getEditText().isFocused());
                    assertNull(host1.viewForId(inp1Id));
                    assertEquals(
                            1500.0,
                            BasisUIGeometry.pixelToLogical(vl.getInnerScrollView().getScrollY(), 2.0),
                            0.01);
                    stepJsons.add(recordStep(host1, inst, "scroll_to_mid", ok12));

                    // Step 13: reject_head_insert — same-host rejection preserves scroll offset & views
                    host1.setRejectNextFrame(true);
                    assertTrue(btnHead.triggerPress());
                    int ok13 = host1.tickInstance(inst);
                    assertEquals(0, ok13);
                    assertEquals(
                            1500.0,
                            BasisUIGeometry.pixelToLogical(vl.getInnerScrollView().getScrollY(), 2.0),
                            0.01);
                    assertSame(inp2Cur, host1.viewForId(inp2Id));
                    stepJsons.add(recordStep(host1, inst, "reject_head_insert", ok13));

                    // Step 14: resync_after_reject — FLAG_FULL_SYNC restores compensated scroll & Input 2 v=1
                    int ok14 = host1.tickInstance(inst);
                    assertEquals(1, ok14);
                    BasisUIViews.ScrollNodeView vl14 =
                            (BasisUIViews.ScrollNodeView)
                                    host1.viewWithAccessibilityLabel("Main Virtual List");
                    BasisUIViews.EditTextNodeView inp2AfterResync =
                            (BasisUIViews.EditTextNodeView) host1.viewForId(inp2Id);
                    assertNotNull(vl14);
                    assertNotNull(inp2AfterResync);
                    assertTrue(
                            BasisUIGeometry.pixelToLogical(
                                            vl14.getInnerScrollView().getScrollY(), 2.0)
                                    > 1500.0);
                    assertTrue(inp2AfterResync.getEditText().isFocused());
                    assertEquals(1, inp2AfterResync.getLocalVersion());
                    assertEquals("482910", inp2AfterResync.getEditText().getText().toString());
                    assertEquals(
                            BasisUIGeometry.AUTOFILL_ONE_TIME_CODE,
                            inp2AfterResync.liveAutofillKind());
                    stepJsons.add(recordStep(host1, inst, "resync_after_reject", ok14));

                    // Step 15: edit_after_reject_same_host — Input 2 v=1 -> v=2 ("4829109")
                    InputConnection ic2After =
                            inp2AfterResync.getEditText().onCreateInputConnection(new EditorInfo());
                    assertNotNull(ic2After);
                    assertTrue(ic2After.commitText("9", 1));
                    int ok15 = host1.tickInstance(inst);
                    assertEquals(1, ok15);
                    assertEquals(2, inp2AfterResync.getLocalVersion());
                    assertEquals("4829109", inp2AfterResync.getEditText().getText().toString());
                    stepJsons.add(recordStep(host1, inst, "edit_after_reject_same_host", ok15));

                    // Step 16: reconnect_host2 — drain host1 strictly before creating host2
                    int reconnected = host1.reconnectInstance(
                            inst, 2, 430.0, 640.0, 3.0, true, 47.0, 0.0, 34.0, 0.0);
                    assertEquals(1, reconnected);
                    boolean oldPoolClean = host1.isPoolClean() && host1.getActiveViewCount() == 0;
                    assertTrue(oldPoolClean);
                    assertEquals(
                            host1.getStaticLayoutAllocCount(), host1.getStaticLayoutReleaseCount());
                    assertEquals(0, host1.getPoolStats()[6]);

                    stage2 = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage2);
                    stage2.requestFocus();
                    host2 = new BasisUIHost(2, 5000, 3.0, stage2);
                    host2.deterministicMeasure = true;
                    host2.setActiveInstance(inst);
                    int ok16 = host2.tickInstance(inst);
                    assertEquals(1, ok16);
                    Bitmap bmp2 = host2.renderTreeForStaticLayoutVerification();
                    bmp2.recycle();
                    assertTrue(host2.getStaticLayoutDrawCount() > 0);
                    assertEquals(0, host2.getReShapeDuringDrawCount());
                    BasisUIViews.EditTextNodeView inp2H2 =
                            (BasisUIViews.EditTextNodeView) host2.viewForId(inp2Id);
                    assertNotNull(inp2H2);
                    assertEquals(0, inp2H2.getLocalVersion());
                    assertTrue(inp2H2.getEditText().isFocused());
                    assertEquals("4829109", inp2H2.getEditText().getText().toString());
                    assertEquals(
                            BasisUIGeometry.AUTOFILL_ONE_TIME_CODE, inp2H2.liveAutofillKind());
                    stepJsons.add(recordStep(host2, inst, "reconnect_host2", ok16));

                    // Step 17: post_reconnect_input_v1 — replace with "998877" (v=0 -> v=1)
                    InputConnection ic2H2 =
                            inp2H2.getEditText().onCreateInputConnection(new EditorInfo());
                    assertNotNull(ic2H2);
                    inp2H2.getEditText().setSelection(0, inp2H2.getEditText().getText().length());
                    assertTrue(ic2H2.commitText("998877", 1));
                    int ok17 = host2.tickInstance(inst);
                    assertEquals(1, ok17);
                    assertEquals(1, inp2H2.getLocalVersion());
                    assertEquals("998877", inp2H2.getEditText().getText().toString());
                    stepJsons.add(recordStep(host2, inst, "post_reconnect_input_v1", ok17));

                    // Step 18: dispose_clean — direct teardown without next frame
                    int staleFinal = host2.stat(inst, BasisUIGeometry.STAT_STALE_IMAGE_EVENTS_IGNORED);
                    int appClean = host2.disposeInstance(inst);
                    assertEquals(1, appClean);
                    boolean newPoolClean = host2.isPoolClean() && host2.getActiveViewCount() == 0;
                    assertTrue(newPoolClean);
                    assertEquals(
                            host2.getStaticLayoutAllocCount(), host2.getStaticLayoutReleaseCount());
                    assertEquals(0, host2.getPoolStats()[6]);

                    stepJsons.add(
                            host2.goldenStepJson(
                                    "dispose_clean", appClean == 1, 0, 0, 0, staleFinal));

                    StringBuilder fullJson = new StringBuilder(440000);
                    fullJson.append("{\"final_app_clean\":")
                            .append(appClean == 1 ? "true" : "false")
                            .append(",\"final_old_pool_clean\":")
                            .append(oldPoolClean ? "true" : "false")
                            .append(",\"final_new_pool_clean\":")
                            .append(newPoolClean ? "true" : "false")
                            .append(",\"steps\":[\n");
                    for (int i = 0; i < stepJsons.size(); i++) {
                        if (i > 0) {
                            fullJson.append(",\n");
                        }
                        fullJson.append(stepJsons.get(i));
                    }
                    fullJson.append("\n]}");
                    emitListEditorGoldenJsonGzipBase64(fullJson.toString());
                } finally {
                    host1.selectRoot(BasisUIGeometry.ROOT_SHOWCASE);
                    assertEquals(0, host1.destroyHost());
                    if (host2 != null) {
                        assertEquals(0, host2.destroyHost());
                    }
                    activity.screen.removeView(stage);
                    if (stage2 != null) {
                        activity.screen.removeView(stage2);
                    }
                }
            });
        }
    }

    @Test
    public void listEditorScale50kWindowBoundsMeasureAndRealStaticLayout() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);
                stage.requestFocus();

                BasisUIHost host = new BasisUIHost(1, 1, 2.0, stage);
                host.deterministicMeasure = false; // Real Android StaticLayout on 50,000 rows.
                try {
                    int inst = host.mountRoot(
                            BasisUIGeometry.ROOT_LIST_EDITOR_SCALE_50K,
                            390.0,
                            600.0,
                            false,
                            0.0,
                            0.0,
                            0.0,
                            0.0);
                    assertTrue(inst > 0);
                    host.setActiveInstance(inst);

                    Runnable assert50kBounds = () -> {
                        int scopes = host.stat(inst, BasisUIGeometry.STAT_ACTIVE_SCOPES);
                        int layoutNodes = host.stat(inst, BasisUIGeometry.STAT_ACTIVE_LAYOUT_NODES);
                        int mounted = host.stat(inst, BasisUIGeometry.STAT_VL_MOUNTED_ROWS);
                        int pinned = host.stat(inst, BasisUIGeometry.STAT_VL_PINNED_ROWS);
                        int departing = host.stat(inst, BasisUIGeometry.STAT_VL_DEPARTING_ROWS);
                        int peakMounted = host.stat(inst, BasisUIGeometry.STAT_PEAK_VL_MOUNTED_ROWS);
                        int peakLayout = host.stat(inst, BasisUIGeometry.STAT_PEAK_VL_LAYOUT_NODES);
                        assertTrue(host.getActiveViewCount() > 0 && host.getActiveViewCount() < 160);
                        assertEquals(host.getActiveViewCount(), countBasisNodeViewsInSubtree(stage));
                        assertTrue(scopes > 0 && scopes < 400);
                        assertTrue(layoutNodes > 0 && layoutNodes < 200);
                        assertTrue(mounted > 0 && mounted <= 16);
                        assertTrue(pinned >= 0 && pinned <= 2);
                        assertEquals(0, departing);
                        assertTrue(peakMounted > 0 && peakMounted <= 24);
                        assertTrue(peakLayout > 0 && peakLayout <= 320);
                    };

                    assertEquals(1, host.tickInstance(inst));
                    assert50kBounds.run();

                    // Idle frame on 50,000-row list -> 0 layoutTree, 0 EditText requestLayout/onMeasure.
                    int ltIdle = host.getLayoutTreeCount();
                    int reqIdle = host.getEditTextRequestLayoutCount();
                    int measIdle = host.getEditTextMeasureCount();
                    assertEquals(1, host.tickInstance(inst));
                    assertEquals(ltIdle, host.getLayoutTreeCount());
                    assertEquals(reqIdle, host.getEditTextRequestLayoutCount());
                    assertEquals(measIdle, host.getEditTextMeasureCount());

                    BasisUIViews.ScrollNodeView vl =
                            (BasisUIViews.ScrollNodeView)
                                    host.viewWithAccessibilityLabel("Main Virtual List");
                    BasisUIViews.EditTextNodeView inp1 =
                            (BasisUIViews.EditTextNodeView)
                                    host.viewWithAccessibilityLabel("Input 1");
                    BasisUIViews.ButtonNodeView btnSwap =
                            (BasisUIViews.ButtonNodeView)
                                    host.viewWithAccessibilityLabel("Btn Reorder Top");
                    BasisUIViews.ButtonNodeView btnGrow =
                            (BasisUIViews.ButtonNodeView)
                                    host.viewWithAccessibilityLabel("Btn Grow Row 0");
                    BasisUIViews.ButtonNodeView btnHead =
                            (BasisUIViews.ButtonNodeView)
                                    host.viewWithAccessibilityLabel("Btn Head Insert");
                    assertNotNull(vl);
                    assertNotNull(inp1);
                    assertNotNull(btnSwap);
                    assertNotNull(btnGrow);
                    assertNotNull(btnHead);
                    assertTrue(
                            BasisUIGeometry.pixelToLogical(vl.getContentContainer().getHeight(), 2.0)
                                    > 5000000.0);
                    int inp1Id = inp1.viewId;

                    // Start Pinyin composition on Input 1 -> reorder -> grow row 0 above it.
                    assertTrue(inp1.getEditText().requestFocus());
                    InputConnection ic1 =
                            inp1.getEditText().onCreateInputConnection(new EditorInfo());
                    assertNotNull(ic1);
                    inp1.getEditText().setSelection(0, inp1.getEditText().getText().length());
                    assertTrue(ic1.commitText("你好", 1));
                    assertTrue(ic1.setComposingText("ni'hao", 1));
                    assertEquals(1, host.tickInstance(inst));
                    assert50kBounds.run();
                    assertTrue(inp1.getEditText().isFocused());
                    assertTrue(inp1.hasLiveComposingSpan());

                    assertTrue(btnSwap.triggerPress());
                    assertEquals(1, host.tickInstance(inst));
                    assert50kBounds.run();
                    assertSame(inp1, host.viewForId(inp1Id));
                    assertTrue(inp1.getEditText().isFocused());
                    assertTrue(inp1.hasLiveComposingSpan());

                    int ltGrow = host.getLayoutTreeCount();
                    int reqGrow = host.getEditTextRequestLayoutCount();
                    int measGrow = host.getEditTextMeasureCount();
                    assertTrue(btnGrow.triggerPress());
                    assertEquals(1, host.tickInstance(inst));
                    assert50kBounds.run();
                    int editorsGrow = host.getActiveEditorCount();
                    assertTrue(host.getLayoutTreeCount() - ltGrow <= 1);
                    assertTrue(host.getEditTextRequestLayoutCount() - reqGrow <= editorsGrow);
                    assertTrue(host.getEditTextMeasureCount() - measGrow <= editorsGrow);
                    assertSame(inp1, host.viewForId(inp1Id));
                    assertTrue(inp1.getEditText().isFocused());
                    assertTrue(inp1.hasLiveComposingSpan());

                    // Single-step incremental scroll + deep jumps to y = 2,500,000 and y = 5,000,000.
                    int correctionsBeforeJump = vl.getOffsetCorrectionCount();
                    double[] scrollTargets = { 250.0, 2500000.0, 5000000.0 };
                    for (double targetY : scrollTargets) {
                        int ltS = host.getLayoutTreeCount();
                        int reqS = host.getEditTextRequestLayoutCount();
                        int measS = host.getEditTextMeasureCount();
                        vl.setScrollOffset(0.0, targetY, true, false);
                        assertEquals(1, host.tickInstance(inst));
                        assert50kBounds.run();
                        int activeEd = host.getActiveEditorCount();
                        assertTrue(host.getLayoutTreeCount() - ltS <= 1);
                        assertTrue(host.getEditTextRequestLayoutCount() - reqS <= activeEd);
                        assertTrue(host.getEditTextMeasureCount() - measS <= activeEd);
                        assertEquals(
                                targetY,
                                BasisUIGeometry.pixelToLogical(
                                        vl.getInnerScrollView().getScrollY(), 2.0),
                                0.5);
                        assertEquals(correctionsBeforeJump, vl.getOffsetCorrectionCount());
                        assertSame(inp1, host.viewForId(inp1Id));
                        assertTrue(inp1.getEditText().isFocused());
                        assertTrue(inp1.hasLiveComposingSpan());
                    }
                    assertEquals(1, host.stat(inst, BasisUIGeometry.STAT_VL_PINNED_ROWS));

                    // Head insert at y = 5,000,000 -> explicit anchor compensation moves offset > 5,000,000.
                    assertTrue(btnHead.triggerPress());
                    assertEquals(1, host.tickInstance(inst));
                    assert50kBounds.run();
                    assertTrue(
                            BasisUIGeometry.pixelToLogical(vl.getInnerScrollView().getScrollY(), 2.0)
                                    > 5000000.0);
                    assertEquals(correctionsBeforeJump + 1, vl.getOffsetCorrectionCount());
                    assertTrue(inp1.getEditText().isFocused());
                    assertTrue(inp1.hasLiveComposingSpan());

                    // Scroll back to top -> Input 1 still holds same identity, focus, and ComposingSpan.
                    vl.setScrollOffset(0.0, 0.0, false, false);
                    assertEquals(1, host.tickInstance(inst));
                    assert50kBounds.run();
                    assertSame(inp1, host.viewForId(inp1Id));
                    assertTrue(inp1.getEditText().isFocused());
                    assertTrue(inp1.hasLiveComposingSpan());
                    assertEquals("你好ni'hao", inp1.getEditText().getText().toString());

                    // Real StaticLayout draw pass with 0 re-shaping during draw.
                    Bitmap bmp = host.renderTreeForStaticLayoutVerification();
                    bmp.recycle();
                    assertTrue(host.getStaticLayoutDrawCount() > 0);
                    assertEquals(0, host.getReShapeDuringDrawCount());

                    // Direct dispose without next frame -> zero residue.
                    assertEquals(1, host.disposeInstance(inst));
                    assertTrue(host.isPoolClean());
                    assertEquals(0, host.getActiveViewCount());
                    assertEquals(host.getStaticLayoutAllocCount(), host.getStaticLayoutReleaseCount());
                    assertEquals(0, host.getPoolStats()[6]);
                } finally {
                    host.selectRoot(BasisUIGeometry.ROOT_SHOWCASE);
                    assertEquals(0, host.destroyHost());
                    activity.screen.removeView(stage);
                }
            });
        }
    }

    @Test
    public void nestedScrollViewMultilineComposingVersionFenceAndExactMeasure() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);
                stage.requestFocus();

                BasisUIHost host = new BasisUIHost(9, 200, 2.0, stage);
                try {
                    // Frame 1: Column(1) -> ScrollView(2) -> Box(3) -> ScrollView(4) -> [TextField(5), MultilineTextField(6)]
                    byte[] frame = new byte[2048];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_COLUMN);
                    off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_SCROLL_VIEW);
                    off += appendCreateView(frame, off, 3, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 4, BasisUIGeometry.VIEW_SCROLL_VIEW);
                    off += appendCreateView(frame, off, 5, BasisUIGeometry.VIEW_TEXT_FIELD);
                    off += appendCreateView(frame, off, 6, BasisUIGeometry.VIEW_MULTILINE_TEXT_FIELD);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendInsertChild(frame, off, 1, 2, 0);
                    off += appendInsertChild(frame, off, 2, 3, 0);
                    off += appendInsertChild(frame, off, 3, 4, 0);
                    off += appendInsertChild(frame, off, 4, 5, 0);
                    off += appendInsertChild(frame, off, 4, 6, 1);
                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 3, 0.0, 0.0, 390.0, 1200.0);
                    off += appendSetLayoutFrame(frame, off, 4, 10.0, 10.0, 370.0, 400.0);
                    off += appendSetLayoutFrame(frame, off, 5, 0.0, 0.0, 350.0, 36.0);
                    off += appendSetLayoutFrame(frame, off, 6, 0.0, 44.0, 350.0, 88.0);
                    off += appendSetScrollProps(
                            frame, off, 2, BasisUIGeometry.SCROLL_FLAG_VERTICAL_ENABLED, 390.0, 2000.0, 0.0, 0.0);
                    off += appendSetScrollProps(
                            frame, off, 4, BasisUIGeometry.SCROLL_FLAG_VERTICAL_ENABLED, 370.0, 3000.0, 0.0, 0.0);
                    off += appendSetTextInputProps(
                            frame,
                            off,
                            5,
                            0,
                            5,
                            5,
                            -1,
                            -1,
                            BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE,
                            BasisUIGeometry.AUTOFILL_ONE_TIME_CODE,
                            "hello",
                            "OTP");
                    off += appendSetTextInputProps(
                            frame,
                            off,
                            6,
                            0,
                            4,
                            4,
                            -1,
                            -1,
                            BasisUIGeometry.TEXT_INPUT_FLAG_MULTILINE
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE,
                            BasisUIGeometry.AUTOFILL_NONE,
                            "note",
                            "Multiline");
                    initDownlinkHeader(frame, off, 9, 1, 0, 22, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.ScrollNodeView outerSV =
                            (BasisUIViews.ScrollNodeView) host.viewForId(2);
                    BasisUIViews.NodeView midBox = host.viewForId(3);
                    BasisUIViews.ScrollNodeView innerSV =
                            (BasisUIViews.ScrollNodeView) host.viewForId(4);
                    BasisUIViews.EditTextNodeView tf =
                            (BasisUIViews.EditTextNodeView) host.viewForId(5);
                    BasisUIViews.EditTextNodeView ml =
                            (BasisUIViews.EditTextNodeView) host.viewForId(6);
                    assertSame(outerSV.getChildContainer(), midBox.getParent());
                    assertSame(midBox.getChildContainer(), innerSV.getParent());
                    assertSame(innerSV.getChildContainer(), tf.getParent());
                    assertSame(innerSV.getChildContainer(), ml.getParent());
                    assertEquals(6, countBasisNodeViewsInSubtree(stage));
                    assertEquals(BasisUIGeometry.AUTOFILL_ONE_TIME_CODE, tf.liveAutofillKind());

                    // Verify BasisUIEditText strictly rejects non-EXACTLY MeasureSpec.
                    boolean threwOnAtMost = false;
                    try {
                        tf.getEditText().measure(
                                View.MeasureSpec.makeMeasureSpec(100, View.MeasureSpec.AT_MOST),
                                View.MeasureSpec.makeMeasureSpec(40, View.MeasureSpec.EXACTLY));
                    } catch (IllegalStateException expected) {
                        threwOnAtMost = true;
                    }
                    assertTrue("BasisUIEditText must reject AT_MOST MeasureSpec", threwOnAtMost);

                    // Frame 2: SetBoxStyle-only frame -> K-1 threshold #2: 0 layoutTree, 0 EditText req/measure.
                    int ltBeforeStyle = host.getLayoutTreeCount();
                    int reqBeforeStyle = host.getEditTextRequestLayoutCount();
                    int measBeforeStyle = host.getEditTextMeasureCount();
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetBoxStyle(frame, off, 3, 0xe2e8f0ff, BasisUIGeometry.A11Y_GROUP, "Mid Box");
                    off += appendSetBoxStyle(frame, off, 5, 0xf8fafcff, BasisUIGeometry.A11Y_TEXT_FIELD, "OTP Box");
                    initDownlinkHeader(frame, off, 9, 2, 1, 2, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(ltBeforeStyle, host.getLayoutTreeCount());
                    assertEquals(reqBeforeStyle, host.getEditTextRequestLayoutCount());
                    assertEquals(measBeforeStyle, host.getEditTextMeasureCount());

                    // Scroll innerSV to y = 320.0; start Pinyin ComposingSpan on multiline EditText(6).
                    innerSV.getInnerScrollView().scrollTo(0, BasisUIGeometry.snapPixels(320.0, 2.0));
                    assertEquals(
                            320.0,
                            BasisUIGeometry.pixelToLogical(innerSV.getInnerScrollView().getScrollY(), 2.0),
                            0.01);
                    assertEquals(0, innerSV.getOffsetCorrectionCount());

                    assertTrue(ml.getEditText().requestFocus());
                    InputConnection mlIc = ml.getEditText().onCreateInputConnection(new EditorInfo());
                    assertNotNull(mlIc);
                    assertTrue(mlIc.setComposingText("zhong'wen", 1));
                    assertTrue(ml.getEditText().isFocused());
                    assertTrue(ml.hasLiveComposingSpan());
                    assertTrue(ml.synchronizeDirtyState());
                    assertEquals(1, ml.getLocalVersion());

                    // Frame 3: Reorder [6, 5] + resize innerSV + grow contentSize WITHOUT offset correction
                    // + stale basis_version=0 write & equal basis_version=1 write while composing -> both blocked!
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendReorderChildren(frame, off, 4, new int[] { 6, 5 });
                    off += appendSetLayoutFrame(frame, off, 4, 10.0, 10.0, 370.0, 410.0);
                    off += appendSetScrollProps(
                            frame, off, 4, BasisUIGeometry.SCROLL_FLAG_VERTICAL_ENABLED, 370.0, 3500.0, 0.0, 0.0);
                    off += appendSetTextInputProps(
                            frame,
                            off,
                            6,
                            0, // stale version < localVersion(1)
                            0,
                            0,
                            -1,
                            -1,
                            BasisUIGeometry.TEXT_INPUT_FLAG_MULTILINE
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE,
                            BasisUIGeometry.AUTOFILL_NONE,
                            "stale",
                            "Multiline");
                    off += appendSetTextInputProps(
                            frame,
                            off,
                            6,
                            1, // equal version while ComposingSpan active
                            0,
                            0,
                            -1,
                            -1,
                            BasisUIGeometry.TEXT_INPUT_FLAG_FOCUSED
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_MULTILINE
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE,
                            BasisUIGeometry.AUTOFILL_NONE,
                            "blocked_by_composing",
                            "Multiline");
                    initDownlinkHeader(frame, off, 9, 3, 2, 5, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    assertEquals(
                            320.0,
                            BasisUIGeometry.pixelToLogical(innerSV.getInnerScrollView().getScrollY(), 2.0),
                            0.01);
                    assertEquals(0, innerSV.getOffsetCorrectionCount());
                    assertSame(ml, innerSV.getChildContainer().getChildAt(0));
                    assertSame(tf, innerSV.getChildContainer().getChildAt(1));
                    assertTrue(ml.getEditText().isFocused());
                    assertTrue(ml.hasLiveComposingSpan());
                    assertEquals(2, ml.getIgnoredStaleWriteCount());
                    assertEquals(0, ml.getAppliedWriteCount());

                    // Verify SpanWatcher detects span-only finishComposingText (no text/selection change).
                    assertFalse(host.isInputDirty(ml));
                    assertTrue(mlIc.finishComposingText());
                    assertFalse(ml.hasLiveComposingSpan());
                    assertTrue(host.isInputDirty(ml));
                    assertTrue(ml.synchronizeDirtyState());
                    assertEquals(2, ml.getLocalVersion());

                    // Frame 4: Explicit offset correction to 420.0 + identical text "hello" with new sel=[1,4] & OTP off.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetScrollProps(
                            frame,
                            off,
                            4,
                            BasisUIGeometry.SCROLL_FLAG_APPLY_OFFSET_CORRECTION
                                    | BasisUIGeometry.SCROLL_FLAG_VERTICAL_ENABLED,
                            370.0,
                            3600.0,
                            0.0,
                            420.0);
                    off += appendSetTextInputProps(
                            frame,
                            off,
                            5,
                            0,
                            1,
                            4,
                            -1,
                            -1,
                            BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE,
                            BasisUIGeometry.AUTOFILL_NONE,
                            "hello",
                            "Normal");
                    initDownlinkHeader(frame, off, 9, 4, 3, 2, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    assertEquals(
                            420.0,
                            BasisUIGeometry.pixelToLogical(innerSV.getInnerScrollView().getScrollY(), 2.0),
                            0.01);
                    assertEquals(1, innerSV.getOffsetCorrectionCount());
                    assertEquals(BasisUIGeometry.AUTOFILL_NONE, tf.liveAutofillKind());
                    assertEquals(0, tf.getAppliedWriteCount());
                    BasisUIViews.TextInputSnapshot tfSnap = tf.captureLiveSnapshot();
                    assertEquals(1, tfSnap.selStart);
                    assertEquals(4, tfSnap.selEnd);

                    // Frame 5: Non-resizing SetTextInputProps update -> K-1 threshold #3: 0 layoutTree, 0 EditText onMeasure.
                    int ltBeforeTxt = host.getLayoutTreeCount();
                    int measBeforeTxt = host.getEditTextMeasureCount();
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetTextInputProps(
                            frame,
                            off,
                            5,
                            0,
                            7,
                            7,
                            -1,
                            -1,
                            BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE,
                            BasisUIGeometry.AUTOFILL_NONE,
                            "updated",
                            "Normal");
                    initDownlinkHeader(frame, off, 9, 5, 4, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(ltBeforeTxt, host.getLayoutTreeCount());
                    assertEquals(measBeforeTxt, host.getEditTextMeasureCount());
                    assertEquals("updated", tf.getEditText().getText().toString());
                    assertEquals(1, tf.getAppliedWriteCount());

                    // Verify negative scroll clamping in golden readback & ScrollChanged.
                    int scrollEventsBefore = innerSV.getScrollEventCount();
                    innerSV.setScrollOffset(-0.0, -12.5, false, false);
                    assertTrue(innerSV.getScrollEventCount() > scrollEventsBefore);
                    String stepJson = host.goldenStepJson("nested_check", true, 0, 0, 0, 0);
                    assertTrue(stepJson.contains("\"scroll_offset_x\":0.00"));
                    assertTrue(stepJson.contains("\"scroll_offset_y\":0.00"));
                    assertTrue(stepJson.contains("\"children\":[6,5]"));

                    // Frame 6 (FULL_SYNC): restore active UTF-16 emoji surrogate pair + Pinyin ComposingSpan
                    // ("你好🚀ni'hao", 10 UTF-16 units, marked=[4, 10], sel=[10, 10]) while scrolled offscreen!
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_COLUMN);
                    off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_SCROLL_VIEW);
                    off += appendCreateView(frame, off, 5, BasisUIGeometry.VIEW_TEXT_FIELD);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendInsertChild(frame, off, 1, 2, 0);
                    off += appendInsertChild(frame, off, 2, 5, 0);
                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 5, 10.0, 20.0, 350.0, 36.0);
                    off += appendSetScrollProps(
                            frame,
                            off,
                            2,
                            BasisUIGeometry.SCROLL_FLAG_APPLY_OFFSET_CORRECTION
                                    | BasisUIGeometry.SCROLL_FLAG_VERTICAL_ENABLED,
                            390.0,
                            4000.0,
                            0.0,
                            1800.0);
                    off += appendSetTextInputProps(
                            frame,
                            off,
                            5,
                            0,
                            10,
                            10,
                            4,
                            10,
                            BasisUIGeometry.TEXT_INPUT_FLAG_FOCUSED
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE,
                            BasisUIGeometry.AUTOFILL_NONE,
                            "你好🚀ni'hao",
                            "Emoji IME");
                    initDownlinkHeader(frame, off, 9, 6, 0, 11, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.ScrollNodeView sv6 =
                            (BasisUIViews.ScrollNodeView) host.viewForId(2);
                    BasisUIViews.EditTextNodeView tf6 =
                            (BasisUIViews.EditTextNodeView) host.viewForId(5);
                    assertEquals(
                            1800.0,
                            BasisUIGeometry.pixelToLogical(sv6.getInnerScrollView().getScrollY(), 2.0),
                            0.01);
                    assertTrue(tf6.getEditText().isFocused());
                    assertTrue(tf6.hasLiveComposingSpan());
                    BasisUIViews.TextInputSnapshot snap6 = tf6.captureLiveSnapshot();
                    assertEquals("你好🚀ni'hao", snap6.text);
                    assertEquals(10, snap6.selStart);
                    assertEquals(10, snap6.selEnd);
                    assertEquals(4, snap6.markedStart);
                    assertEquals(10, snap6.markedEnd);
                    assertTrue(snap6.focused);

                    host.destroyAllViews();
                    assertEquals(0, host.getActiveViewCount());
                } finally {
                    assertEquals(0, host.destroyHost());
                    activity.screen.removeView(stage);
                }
            });
        }
    }
}
