package lab.fluxion.basis.ui;

import static org.junit.Assert.*;

import android.graphics.Bitmap;
import android.os.SystemClock;
import android.text.StaticLayout;
import android.util.Base64;
import android.util.Log;
import android.view.MotionEvent;
import android.view.accessibility.AccessibilityNodeInfo;

import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;

import org.junit.Test;
import org.junit.runner.RunWith;

import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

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
}
