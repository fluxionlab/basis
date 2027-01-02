package lab.fluxion.basis.ui;

import static org.junit.Assert.*;

import android.content.ComponentName;
import android.content.pm.ActivityInfo;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Insets;
import android.os.Build;
import android.os.SystemClock;
import android.text.InputType;
import android.text.StaticLayout;
import android.text.method.PasswordTransformationMethod;
import android.util.Base64;
import android.util.Log;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityNodeProvider;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.widget.FrameLayout;
import android.widget.ScrollView;

import androidx.lifecycle.Lifecycle;
import androidx.test.core.app.ActivityScenario;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;

import org.junit.Test;
import org.junit.runner.RunWith;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.zip.CRC32;
import java.util.zip.Deflater;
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

    private static void emitNavCanvasGoldenJsonGzipBase64(String json) {
        byte[] utf8 = json.getBytes(StandardCharsets.UTF_8);
        byte[] gz;
        try {
            ByteArrayOutputStream baos = new ByteArrayOutputStream(24576);
            try (GZIPOutputStream gzos = new GZIPOutputStream(baos)) {
                gzos.write(utf8);
            }
            gz = baos.toByteArray();
        } catch (IOException e) {
            throw new RuntimeException("Failed to gzip Q-03 golden JSON", e);
        }
        String b64 = Base64.encodeToString(gz, Base64.NO_WRAP);
        Log.i(LOG_TAG, "BASIS_UI_ANDROID_NAV_CANVAS_GOLDEN_BEGIN");
        int chunkSize = 2048;
        int pos = 0;
        while (pos < b64.length()) {
            int end = Math.min(b64.length(), pos + chunkSize);
            Log.i(LOG_TAG, "BASIS_UI_ANDROID_NAV_CANVAS_GOLDEN_GZB64 " + b64.substring(pos, end));
            pos = end;
            SystemClock.sleep(4);
        }
        Log.i(LOG_TAG, "BASIS_UI_ANDROID_NAV_CANVAS_GOLDEN_END len=" + utf8.length);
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
        return appendSetBoxStyle(buf, off, viewId, bgRgba, a11yRole, label, 0);
    }

    private static int appendSetBoxStyle(
            byte[] buf,
            int off,
            int viewId,
            int bgRgba,
            int a11yRole,
            String label,
            int boxStyleFlags) {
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
        BasisUIGeometry.putI32LE(buf, off + 52, boxStyleFlags);
        for (int i = 0; i < units; i++) {
            BasisUIGeometry.putU16LE(buf, off + 56 + i * 2, label.charAt(i));
        }
        return recLen;
    }

    private static int appendSetBoxStyleExt(
            byte[] buf,
            int off,
            int viewId,
            int bgRgba,
            double opacity,
            int a11yRole,
            String label,
            int boxStyleFlags,
            double hitSlopTop,
            double hitSlopLeft,
            double hitSlopBottom,
            double hitSlopRight,
            double pressedOpacity,
            String testId) {
        String safeLabel = (label != null) ? label : "";
        String safeTestId = (testId != null) ? testId : "";
        int labelUnits = safeLabel.length();
        int testIdUnits = safeTestId.length();
        boolean needExt =
                hitSlopTop > 0.0
                        || hitSlopLeft > 0.0
                        || hitSlopBottom > 0.0
                        || hitSlopRight > 0.0
                        || Math.abs(pressedOpacity - 1.0) > 0.0
                        || testIdUnits > 0;
        int effFlags = boxStyleFlags & ~BasisUIGeometry.BOX_STYLE_FLAG_HAS_EXT;
        if (needExt) {
            effFlags |= BasisUIGeometry.BOX_STYLE_FLAG_HAS_EXT;
        }
        int labelAligned = BasisUIGeometry.align8(labelUnits * 2);
        int extOff = 56 + labelAligned;
        int recLen = needExt ? (extOff + 48 + BasisUIGeometry.align8(testIdUnits * 2)) : extOff;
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
        BasisUIGeometry.putF64LE(buf, off + 40, opacity);
        BasisUIGeometry.putI32LE(buf, off + 48, labelUnits);
        BasisUIGeometry.putI32LE(buf, off + 52, effFlags);
        for (int i = 0; i < labelUnits; i++) {
            BasisUIGeometry.putU16LE(buf, off + 56 + i * 2, safeLabel.charAt(i));
        }
        if (needExt) {
            BasisUIGeometry.putF64LE(buf, off + extOff, hitSlopTop);
            BasisUIGeometry.putF64LE(buf, off + extOff + 8, hitSlopLeft);
            BasisUIGeometry.putF64LE(buf, off + extOff + 16, hitSlopBottom);
            BasisUIGeometry.putF64LE(buf, off + extOff + 24, hitSlopRight);
            BasisUIGeometry.putF64LE(buf, off + extOff + 32, pressedOpacity);
            BasisUIGeometry.putI32LE(buf, off + extOff + 40, testIdUnits);
            BasisUIGeometry.putI32LE(buf, off + extOff + 44, 0);
            for (int i = 0; i < testIdUnits; i++) {
                BasisUIGeometry.putU16LE(buf, off + extOff + 48 + i * 2, safeTestId.charAt(i));
            }
        }
        return recLen;
    }

    private static final class RecordingHostSink implements BasisUIViews.HostSink {
        final double scale;
        final List<String> pointerEvents = new ArrayList<>();
        final List<Integer> pressViewIds = new ArrayList<>();
        final List<String> scrollEvents = new ArrayList<>();
        final List<String> focusEvents = new ArrayList<>();

        RecordingHostSink(double scale) {
            this.scale = scale;
        }

        void reset() {
            pointerEvents.clear();
            pressViewIds.clear();
            scrollEvents.clear();
            focusEvents.clear();
        }

        @Override
        public boolean drawShapedText(
                int shapedTextId,
                Canvas canvas,
                int widthPx,
                int heightPx,
                int textArgb,
                boolean centered) {
            return false;
        }

        @Override
        public boolean drawCanvasShapedText(
                int shapedTextId,
                Canvas canvas,
                float x,
                float y,
                float w,
                float h,
                int textArgb,
                double targetScale) {
            return false;
        }

        @Override
        public boolean dispatchPress(int viewId) {
            pressViewIds.add(viewId);
            return true;
        }

        @Override
        public boolean dispatchPointer(int kind, int viewId, double logicalX, double logicalY) {
            pointerEvents.add(
                    String.format(Locale.ROOT, "%d:%d:%.2f:%.2f", viewId, kind, logicalX, logicalY));
            return true;
        }

        @Override
        public boolean dispatchScroll(
                int viewId,
                double offsetX,
                double offsetY,
                double viewportW,
                double viewportH,
                boolean dragging,
                boolean decelerating) {
            scrollEvents.add(
                    String.format(Locale.ROOT, "%d:%.2f:%.2f", viewId, offsetX, offsetY));
            return true;
        }

        @Override
        public void noteTextInputDirty(BasisUIViews.EditTextNodeView inputView) {}

        @Override
        public boolean dispatchTextInputSnapshot(
                int viewId,
                int version,
                String text,
                int selStart,
                int selEnd,
                int markedStart,
                int markedEnd,
                boolean focused) {
            return true;
        }

        @Override
        public boolean dispatchTextInputFocus(int viewId, boolean focused) {
            focusEvents.add(viewId + ":" + (focused ? 1 : 0));
            return true;
        }

        @Override
        public boolean dispatchTextInputSubmit(int viewId) {
            return true;
        }

        @Override
        public Bitmap getRegisteredImageBitmap(int imageId) {
            return null;
        }

        @Override
        public boolean dispatchNavTransaction(
                int viewId, int phase, int transactionId, double progress) {
            return true;
        }

        @Override
        public int nextNavTransactionId(int viewId) {
            return 1;
        }

        @Override
        public void noteObservedNavTransactionId(int viewId, int transactionId) {}

        @Override
        public int dispatchCanvasPointer(
                int viewId, int pointerId, int kind, double logicalX, double logicalY) {
            return 0;
        }

        @Override
        public boolean dispatchCanvasA11yAction(int viewId, int action, int itemId) {
            return true;
        }

        @Override
        public boolean dispatchCanvasBackingLost(int viewId) {
            return true;
        }

        @Override
        public int[] computeCanvasBackingSize(
                double logicalWidth, double logicalHeight, double scale) {
            return new int[] { 1, 1 };
        }

        @Override
        public boolean decodeLocusWire(
                int viewId,
                byte[] frameBytes,
                int wireOffset,
                int wireLen,
                double scale,
                int backingW,
                int backingH) {
            return false;
        }

        @Override
        public void noteCanvasBackingAllocated() {}

        @Override
        public void noteCanvasBackingReleased() {}

        @Override
        public void onEditTextRequestLayout() {}

        @Override
        public void onEditTextMeasure() {}

        @Override
        public void focusFallbackContainer() {}

        @Override
        public boolean hasActiveInstance() {
            return true;
        }

        @Override
        public boolean isApplyingDownlinkFrame() {
            return false;
        }

        @Override
        public double getScale() {
            return scale;
        }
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

    private static int appendSetNavOverlayProps(
            byte[] buf,
            int off,
            int viewId,
            int activePageViewId,
            int transactionId,
            int navFlags,
            double progress) {
        Arrays.fill(buf, off, off + 32, (byte) 0);
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_SET_NAV_OVERLAY_PROPS);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, 32);
        BasisUIGeometry.putI32LE(buf, off + 8, viewId);
        BasisUIGeometry.putI32LE(buf, off + 12, activePageViewId);
        BasisUIGeometry.putI32LE(buf, off + 16, transactionId);
        BasisUIGeometry.putI32LE(buf, off + 20, navFlags);
        BasisUIGeometry.putF64LE(buf, off + 24, progress);
        return 32;
    }

    private static int appendSetCanvasFrame(
            byte[] buf,
            int off,
            int viewId,
            int canvasFlags,
            double logicalW,
            double logicalH,
            double scale,
            int[] activeTextIds,
            byte[] wireBytes,
            int wireLen) {
        int idCount = (activeTextIds != null) ? activeTextIds.length : 0;
        int idsPadded = BasisUIGeometry.align8(48 + idCount * 4);
        int recLen = idsPadded + wireLen;
        Arrays.fill(buf, off, off + recLen, (byte) 0);
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_SET_CANVAS_FRAME);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, recLen);
        BasisUIGeometry.putI32LE(buf, off + 8, viewId);
        BasisUIGeometry.putI32LE(buf, off + 12, canvasFlags);
        BasisUIGeometry.putF64LE(buf, off + 16, logicalW);
        BasisUIGeometry.putF64LE(buf, off + 24, logicalH);
        BasisUIGeometry.putF64LE(buf, off + 32, scale);
        BasisUIGeometry.putI32LE(buf, off + 40, idCount);
        BasisUIGeometry.putI32LE(buf, off + 44, wireLen);
        for (int i = 0; i < idCount; i++) {
            BasisUIGeometry.putI32LE(buf, off + 48 + i * 4, activeTextIds[i]);
        }
        if (wireBytes != null && wireLen > 0) {
            System.arraycopy(wireBytes, 0, buf, off + idsPadded, wireLen);
        }
        return recLen;
    }

    private static int appendTriggerHaptic(
            byte[] buf, int off, int viewId, int hapticKind, int hapticSeq) {
        Arrays.fill(buf, off, off + 24, (byte) 0);
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_TRIGGER_HAPTIC);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, 24);
        BasisUIGeometry.putI32LE(buf, off + 8, viewId);
        BasisUIGeometry.putI32LE(buf, off + 12, hapticKind);
        BasisUIGeometry.putI32LE(buf, off + 16, hapticSeq);
        BasisUIGeometry.putI32LE(buf, off + 20, 0);
        return 24;
    }

    private static void writeLocusHeader(
            byte[] buf, int damageCount, int commandCount, int byteLength, int flags) {
        BasisUIGeometry.putI32LE(buf, 0, 0x5344434C);
        BasisUIGeometry.putI32LE(buf, 4, 1);
        BasisUIGeometry.putI32LE(buf, 8, damageCount);
        BasisUIGeometry.putI32LE(buf, 12, commandCount);
        BasisUIGeometry.putI32LE(buf, 16, byteLength);
        BasisUIGeometry.putI32LE(buf, 20, flags);
    }

    private static int writeLocusRect(byte[] buf, int off, double x, double y, double w, double h) {
        BasisUIGeometry.putF64LE(buf, off, x);
        BasisUIGeometry.putF64LE(buf, off + 8, y);
        BasisUIGeometry.putF64LE(buf, off + 16, w);
        BasisUIGeometry.putF64LE(buf, off + 24, h);
        return 32;
    }

    private static int writeLocusDrawRectFill(
            byte[] buf,
            int off,
            double x,
            double y,
            double w,
            double h,
            double r,
            double g,
            double b,
            double a) {
        BasisUIGeometry.putI32LE(buf, off, BasisUIGeometry.LOCUS_OP_DRAW_RECT_FILL);
        BasisUIGeometry.putI32LE(buf, off + 4, 80);
        writeLocusRect(buf, off + 8, x, y, w, h);
        BasisUIGeometry.putI32LE(buf, off + 40, 1); // Paint::Solid
        BasisUIGeometry.putI32LE(buf, off + 44, 0);
        BasisUIGeometry.putF64LE(buf, off + 48, r);
        BasisUIGeometry.putF64LE(buf, off + 56, g);
        BasisUIGeometry.putF64LE(buf, off + 64, b);
        BasisUIGeometry.putF64LE(buf, off + 72, a);
        return 80;
    }

    private static int writeLocusDrawTextRun(
            byte[] buf,
            int off,
            int shapedTextId,
            double x,
            double y,
            double w,
            double h,
            double r,
            double g,
            double b,
            double a) {
        Arrays.fill(buf, off, off + 136, (byte) 0);
        BasisUIGeometry.putI32LE(buf, off, BasisUIGeometry.LOCUS_OP_DRAW_TEXT_RUN);
        BasisUIGeometry.putI32LE(buf, off + 4, 136);
        BasisUIGeometry.putI32LE(buf, off + 8, shapedTextId);
        BasisUIGeometry.putI32LE(buf, off + 12, 0);
        BasisUIGeometry.putF64LE(buf, off + 16, 0.0);
        writeLocusRect(buf, off + 24, x, y, w, h);
        BasisUIGeometry.putF64LE(buf, off + 56, r);
        BasisUIGeometry.putF64LE(buf, off + 64, g);
        BasisUIGeometry.putF64LE(buf, off + 72, b);
        BasisUIGeometry.putF64LE(buf, off + 80, a);
        return 136;
    }

    private static String recordNavCanvasStep(
            BasisUIHost host,
            BasisUIHost refHost,
            int inst,
            String name,
            int accepted,
            int[] arbitrations) {
        return host.navCanvasGoldenStepJson(
                name,
                refHost,
                accepted == 1,
                host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_LAYOUT_SOLVES),
                host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_TEXT_MEASURES),
                host.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_OPS),
                arbitrations);
    }

    private static MotionEvent makeMultiTouchEvent(
            long downTime, long eventTime, int action, int[] ids, float[] xs, float[] ys) {
        int n = ids.length;
        MotionEvent.PointerProperties[] props = new MotionEvent.PointerProperties[n];
        MotionEvent.PointerCoords[] coords = new MotionEvent.PointerCoords[n];
        for (int i = 0; i < n; i++) {
            props[i] = new MotionEvent.PointerProperties();
            props[i].id = ids[i];
            props[i].toolType = MotionEvent.TOOL_TYPE_FINGER;
            coords[i] = new MotionEvent.PointerCoords();
            coords[i].x = xs[i];
            coords[i].y = ys[i];
            coords[i].pressure = 1.0f;
            coords[i].size = 1.0f;
        }
        return MotionEvent.obtain(
                downTime, eventTime, action, n, props, coords, 0, 0, 1.0f, 1.0f, 0, 0, 0, 0);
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

    @Test
    public void navCanvas19StepGoldenReconciliationFromViewHierarchy() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);
                // Keep reference host off-window so its EditTexts never steal window focus from host1.
                BasisUIViews.RootContainerView refStage = new BasisUIViews.RootContainerView(activity);

                BasisUIHost host1 = new BasisUIHost(1, 1, 2.0, stage);
                host1.deterministicMeasure = true;
                BasisUIHost refHost1 = new BasisUIHost(1, 1, 2.0, refStage);
                refHost1.deterministicMeasure = true;

                BasisUIViews.RootContainerView stage2 = null;
                BasisUIHost host2 = null;
                BasisUIHost refHost2 = null;

                try {
                    assertEquals(1, host1.selectRoot(BasisUIGeometry.ROOT_NAV_CANVAS_GOLDEN));
                    int inst = host1.mountNavCanvasGolden(390.0, 600.0, false, 0.0, 0.0, 0.0, 0.0);
                    int refInst = refHost1.mountNavCanvasGolden(390.0, 600.0, false, 0.0, 0.0, 0.0, 0.0);
                    assertTrue(inst > 0);
                    assertTrue(refInst > 0);
                    assertNotEquals(inst, refInst);
                    host1.setActiveInstance(inst);
                    refHost1.setActiveInstance(refInst);

                    List<String> stepJsons = new ArrayList<>(19);

                    // Step 1: initial_mount
                    int ok1 = host1.tickInstance(inst);
                    assertEquals(1, ok1);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    stepJsons.add(recordNavCanvasStep(host1, refHost1, inst, "initial_mount", ok1, null));

                    BasisUIViews.NavStackNodeView navView =
                            (BasisUIViews.NavStackNodeView) host1.viewWithAccessibilityLabel("Main NavStack");
                    BasisUIViews.EditTextNodeView searchView =
                            (BasisUIViews.EditTextNodeView) host1.viewWithAccessibilityLabel("Search Input");
                    BasisUIViews.ScrollNodeView listView =
                            (BasisUIViews.ScrollNodeView) host1.viewWithAccessibilityLabel("Main Card List");
                    assertNotNull(navView);
                    assertNotNull(searchView);
                    assertNotNull(listView);
                    int navId = navView.viewId;
                    int searchId = searchView.viewId;
                    int listId = listView.viewId;

                    // Step 2: search_edit via real EditText
                    assertTrue(searchView.getEditText().requestFocus());
                    assertTrue(searchView.getEditText().isFocused());
                    InputConnection icSearch =
                            searchView.getEditText().onCreateInputConnection(new EditorInfo());
                    assertNotNull(icSearch);
                    searchView.getEditText().setSelection(0, searchView.getEditText().getText().length());
                    assertTrue(icSearch.commitText("Chart", 1));
                    assertEquals(
                            1,
                            refHost1.enqueueTextInputSnapshot(
                                    searchId, 1, "Chart", 5, 5, -1, -1, true, refInst));
                    int ok2 = host1.tickInstance(inst);
                    assertEquals(1, ok2);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    assertEquals("Chart", searchView.getEditText().getText().toString());
                    assertEquals(1, searchView.getLocalVersion());
                    stepJsons.add(recordNavCanvasStep(host1, refHost1, inst, "search_edit", ok2, null));

                    // Step 3: scroll_main_list via real ScrollNodeView
                    listView.setScrollOffset(0.0, 240.0, true, false);
                    assertEquals(
                            1,
                            refHost1.enqueueScroll(
                                    listId, 0.0, 240.0, 0.0, 0.0, true, false, refInst));
                    int ok3 = host1.tickInstance(inst);
                    assertEquals(1, ok3);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    stepJsons.add(recordNavCanvasStep(host1, refHost1, inst, "scroll_main_list", ok3, null));

                    // Step 4: push_detail_page via real ButtonNodeView
                    BasisUIViews.ButtonNodeView open4Btn =
                            (BasisUIViews.ButtonNodeView) host1.viewWithAccessibilityLabel("Open Item 4");
                    assertNotNull(open4Btn);
                    int open4Id = open4Btn.viewId;
                    assertTrue(open4Btn.triggerPress());
                    assertEquals(1, refHost1.enqueuePress(open4Id, refInst));
                    int ok4 = host1.tickInstance(inst);
                    assertEquals(1, ok4);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    assertEquals(2, host1.stat(inst, BasisUIGeometry.STAT_ACTIVE_CANVASES));

                    BasisUIViews.NodeView homePage = host1.viewWithAccessibilityLabel("home");
                    assertNotNull(homePage);
                    assertTrue(homePage.isA11yIsolated());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                            homePage.getImportantForAccessibility());
                    assertEquals(1, host1.getHapticCount());
                    assertEquals(BasisUIGeometry.HAPTIC_LIGHT, host1.getLastHapticKind());

                    BasisUIViews.EditTextNodeView noteView =
                            (BasisUIViews.EditTextNodeView) host1.viewWithAccessibilityLabel("Detail Note Input");
                    BasisUIViews.ButtonNodeView openSheetBtn =
                            (BasisUIViews.ButtonNodeView) host1.viewWithAccessibilityLabel("Open Sheet");
                    BasisUIViews.BottomSheetNodeView sheetView =
                            (BasisUIViews.BottomSheetNodeView)
                                    host1.viewWithAccessibilityLabel("Detail Action Sheet");
                    BasisUIViews.ScrollNodeView detailScroll =
                            (BasisUIViews.ScrollNodeView)
                                    host1.viewWithAccessibilityLabel("Detail Scroll View");
                    BasisUIViews.CanvasNodeView chartCanvas =
                            (BasisUIViews.CanvasNodeView) host1.viewWithAccessibilityLabel("Chart Canvas");
                    BasisUIViews.CanvasNodeView sparkCanvas =
                            (BasisUIViews.CanvasNodeView)
                                    host1.viewWithAccessibilityLabel("Mini Sparkline Canvas");
                    assertNotNull(noteView);
                    assertNotNull(openSheetBtn);
                    assertNotNull(sheetView);
                    assertNotNull(detailScroll);
                    assertNotNull(chartCanvas);
                    assertNotNull(sparkCanvas);
                    assertTrue(chartCanvas.hasBacking());
                    assertTrue(sparkCanvas.hasBacking());
                    assertTrue(host1.getStaticLayoutDrawCount() > 0);
                    assertEquals(0, host1.getReShapeDuringDrawCount());
                    assertEquals(0x2563ebff, chartCanvas.sampleLogicalRgba(40.0, 70.0));
                    assertEquals(0x7c3aedff, sparkCanvas.sampleLogicalRgba(36.0, 28.0));
                    assertEquals(2, chartCanvas.getCanvasA11yNodes().size());
                    assertEquals(1, sparkCanvas.getCanvasA11yNodes().size());
                    stepJsons.add(recordNavCanvasStep(host1, refHost1, inst, "push_detail_page", ok4, null));

                    int noteId = noteView.viewId;
                    int openSheetId = openSheetBtn.viewId;
                    int sheetId = sheetView.viewId;
                    int detailScrollId = detailScroll.viewId;
                    int chartId = chartCanvas.viewId;

                    // Step 5: detail_note_edit via real EditText
                    assertTrue(noteView.getEditText().requestFocus());
                    assertTrue(noteView.getEditText().isFocused());
                    InputConnection icNote =
                            noteView.getEditText().onCreateInputConnection(new EditorInfo());
                    assertNotNull(icNote);
                    noteView.getEditText().setSelection(0, noteView.getEditText().getText().length());
                    assertTrue(icNote.commitText("Keep draft 42", 1));
                    assertEquals(
                            1,
                            refHost1.enqueueTextInputSnapshot(
                                    noteId, 1, "Keep draft 42", 13, 13, -1, -1, true, refInst));
                    int ok5 = host1.tickInstance(inst);
                    assertEquals(1, ok5);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    assertEquals("Keep draft 42", noteView.getEditText().getText().toString());
                    assertEquals(1, noteView.getLocalVersion());
                    stepJsons.add(recordNavCanvasStep(host1, refHost1, inst, "detail_note_edit", ok5, null));

                    // Step 6: sheet_open + Sheet Bump
                    assertTrue(openSheetBtn.triggerPress());
                    assertEquals(1, refHost1.enqueuePress(openSheetId, refInst));
                    int ok6a = host1.tickInstance(inst);
                    assertEquals(1, ok6a);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    BasisUIViews.NodeView detailContent =
                            host1.viewWithAccessibilityLabel("Detail Content Layer");
                    assertNotNull(detailContent);
                    assertTrue(detailContent.isA11yIsolated());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                            detailContent.getImportantForAccessibility());

                    BasisUIViews.ButtonNodeView bumpBtn =
                            (BasisUIViews.ButtonNodeView) host1.viewWithAccessibilityLabel("Sheet Bump");
                    assertNotNull(bumpBtn);
                    int bumpId = bumpBtn.viewId;
                    assertTrue(bumpBtn.triggerPress());
                    assertEquals(1, refHost1.enqueuePress(bumpId, refInst));
                    int ok6 = (ok6a == 1 && host1.tickInstance(inst) == 1) ? 1 : 0;
                    assertEquals(1, ok6);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    stepJsons.add(recordNavCanvasStep(host1, refHost1, inst, "sheet_open", ok6, null));

                    // Step 7: sheet_drag_cancel
                    assertEquals(1, sheetView.beginInteractiveTransaction());
                    assertTrue(sheetView.updateInteractiveTransactionProgress(0.45));
                    assertEquals(
                            1,
                            refHost1.enqueueNavTransaction(
                                    sheetId, BasisUIGeometry.NAV_TX_START, 1, 0.0, refInst));
                    assertEquals(
                            1,
                            refHost1.enqueueNavTransaction(
                                    sheetId, BasisUIGeometry.NAV_TX_PROGRESS, 1, 0.45, refInst));
                    int ok7a = host1.tickInstance(inst);
                    assertEquals(1, ok7a);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    int ok7ProgZero =
                            (host1.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_LAYOUT_SOLVES) == 0
                                            && host1.stat(
                                                            inst,
                                                            BasisUIGeometry.STAT_LAST_FRAME_TEXT_MEASURES)
                                                    == 0)
                                    ? 1
                                    : 0;
                    assertEquals(1, ok7ProgZero);
                    assertEquals(0.45, sheetView.navProgress, 0.001);
                    assertTrue(sheetView.cancelInteractiveTransaction());
                    assertEquals(
                            1,
                            refHost1.enqueueNavTransaction(
                                    sheetId, BasisUIGeometry.NAV_TX_CANCEL, 1, 0.0, refInst));
                    int ok7 =
                            (ok7a == 1 && ok7ProgZero == 1 && host1.tickInstance(inst) == 1) ? 1 : 0;
                    assertEquals(1, ok7);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    assertTrue(sheetView.isSheetOpen());
                    stepJsons.add(recordNavCanvasStep(host1, refHost1, inst, "sheet_drag_cancel", ok7, null));

                    // Duplicate finalized Cancel(tx=1) queued ahead of Step 8 must be silently discarded.
                    assertEquals(
                            1,
                            host1.enqueueNavTransaction(
                                    sheetId, BasisUIGeometry.NAV_TX_CANCEL, 1, 0.0, inst));

                    // Step 8: sheet_drag_commit (tx=2)
                    assertEquals(2, sheetView.beginInteractiveTransaction());
                    assertTrue(sheetView.updateInteractiveTransactionProgress(0.85));
                    assertTrue(sheetView.commitInteractiveTransaction());
                    assertEquals(
                            1,
                            refHost1.enqueueNavTransaction(
                                    sheetId, BasisUIGeometry.NAV_TX_START, 2, 0.0, refInst));
                    assertEquals(
                            1,
                            refHost1.enqueueNavTransaction(
                                    sheetId, BasisUIGeometry.NAV_TX_PROGRESS, 2, 0.85, refInst));
                    assertEquals(
                            1,
                            refHost1.enqueueNavTransaction(
                                    sheetId, BasisUIGeometry.NAV_TX_COMMIT, 2, 0.0, refInst));
                    int ok8 = host1.tickInstance(inst);
                    assertEquals(1, ok8);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    assertFalse(detailContent.isA11yIsolated());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_YES,
                            detailContent.getImportantForAccessibility());
                    assertFalse(sheetView.isSheetOpen());
                    assertEquals(1, sheetView.focusRestoreCount);
                    stepJsons.add(recordNavCanvasStep(host1, refHost1, inst, "sheet_drag_commit", ok8, null));

                    // Step 9: nav_swipe_cancel (tx=1)
                    assertEquals(1, navView.beginInteractiveTransaction());
                    assertTrue(navView.updateInteractiveTransactionProgress(0.40));
                    assertEquals(
                            1,
                            refHost1.enqueueNavTransaction(
                                    navId, BasisUIGeometry.NAV_TX_START, 1, 0.0, refInst));
                    assertEquals(
                            1,
                            refHost1.enqueueNavTransaction(
                                    navId, BasisUIGeometry.NAV_TX_PROGRESS, 1, 0.40, refInst));
                    int ok9a = host1.tickInstance(inst);
                    assertEquals(1, ok9a);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    int ok9ProgZero =
                            (host1.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_LAYOUT_SOLVES) == 0
                                            && host1.stat(
                                                            inst,
                                                            BasisUIGeometry.STAT_LAST_FRAME_TEXT_MEASURES)
                                                    == 0)
                                    ? 1
                                    : 0;
                    assertEquals(1, ok9ProgZero);
                    assertEquals(0.40, navView.navProgress, 0.001);
                    assertTrue(navView.cancelInteractiveTransaction());
                    assertEquals(
                            1,
                            refHost1.enqueueNavTransaction(
                                    navId, BasisUIGeometry.NAV_TX_CANCEL, 1, 0.0, refInst));
                    int ok9 =
                            (ok9a == 1 && ok9ProgZero == 1 && host1.tickInstance(inst) == 1) ? 1 : 0;
                    assertEquals(1, ok9);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    assertEquals("Keep draft 42", noteView.getEditText().getText().toString());
                    assertTrue(homePage.isA11yIsolated());
                    stepJsons.add(recordNavCanvasStep(host1, refHost1, inst, "nav_swipe_cancel", ok9, null));

                    // Stale finalized Commit(tx=1) queued ahead of Step 10 must be silently discarded.
                    assertEquals(
                            1,
                            host1.enqueueNavTransaction(
                                    navId, BasisUIGeometry.NAV_TX_COMMIT, 1, 0.0, inst));

                    // Step 10: canvas_multitouch_drag via synchronous arbitration + parent ScrollView preemption
                    assertFalse(detailScroll.isScrollPreemptedByCanvas());
                    int a0 =
                            chartCanvas.dispatchSyncPointer(
                                    1, BasisUIGeometry.CANVAS_POINTER_DOWN, 40.0, 70.0);
                    assertEquals(7, a0);
                    assertTrue(detailScroll.isScrollPreemptedByCanvas());
                    int a1 =
                            chartCanvas.dispatchSyncPointer(
                                    1, BasisUIGeometry.CANVAS_POINTER_MOVE, 88.0, 70.0);
                    assertEquals(7, a1);
                    assertTrue(detailScroll.isScrollPreemptedByCanvas());
                    int a2 =
                            chartCanvas.dispatchSyncPointer(
                                    2, BasisUIGeometry.CANVAS_POINTER_DOWN, 120.0, 70.0);
                    assertEquals(5, a2);
                    assertTrue(detailScroll.isScrollPreemptedByCanvas());
                    int a3 =
                            chartCanvas.dispatchSyncPointer(
                                    1, BasisUIGeometry.CANVAS_POINTER_UP, 88.0, 70.0);
                    assertEquals(5, a3);
                    assertTrue(detailScroll.isScrollPreemptedByCanvas());
                    int a4 =
                            chartCanvas.dispatchSyncPointer(
                                    2, BasisUIGeometry.CANVAS_POINTER_UP, 120.0, 70.0);
                    assertEquals(1, a4);
                    assertFalse(detailScroll.isScrollPreemptedByCanvas());

                    assertEquals(
                            7,
                            refHost1.dispatchCanvasPointer(
                                    chartId, 1, BasisUIGeometry.CANVAS_POINTER_DOWN, 40.0, 70.0, refInst));
                    assertEquals(
                            7,
                            refHost1.dispatchCanvasPointer(
                                    chartId, 1, BasisUIGeometry.CANVAS_POINTER_MOVE, 88.0, 70.0, refInst));
                    assertEquals(
                            5,
                            refHost1.dispatchCanvasPointer(
                                    chartId, 2, BasisUIGeometry.CANVAS_POINTER_DOWN, 120.0, 70.0, refInst));
                    assertEquals(
                            5,
                            refHost1.dispatchCanvasPointer(
                                    chartId, 1, BasisUIGeometry.CANVAS_POINTER_UP, 88.0, 70.0, refInst));
                    assertEquals(
                            1,
                            refHost1.dispatchCanvasPointer(
                                    chartId, 2, BasisUIGeometry.CANVAS_POINTER_UP, 120.0, 70.0, refInst));
                    int ok10 = host1.tickInstance(inst);
                    assertEquals(1, ok10);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    assertEquals(0x00000000, chartCanvas.sampleLogicalRgba(40.0, 70.0));
                    assertEquals(0x2563ebff, chartCanvas.sampleLogicalRgba(88.0, 70.0));
                    stepJsons.add(
                            recordNavCanvasStep(
                                    host1,
                                    refHost1,
                                    inst,
                                    "canvas_multitouch_drag",
                                    ok10,
                                    new int[] { a0, a1, a2, a3, a4 }));

                    // Step 11: canvas_blank_parent_scroll
                    int b0 =
                            chartCanvas.dispatchSyncPointer(
                                    3, BasisUIGeometry.CANVAS_POINTER_DOWN, 280.0, 110.0);
                    assertEquals(0, b0);
                    assertFalse(detailScroll.isScrollPreemptedByCanvas());
                    int b1 =
                            chartCanvas.dispatchSyncPointer(
                                    3, BasisUIGeometry.CANVAS_POINTER_UP, 280.0, 110.0);
                    assertEquals(0, b1);
                    assertFalse(detailScroll.isScrollPreemptedByCanvas());
                    detailScroll.setScrollOffset(0.0, 64.0, true, false);

                    assertEquals(
                            0,
                            refHost1.dispatchCanvasPointer(
                                    chartId, 3, BasisUIGeometry.CANVAS_POINTER_DOWN, 280.0, 110.0, refInst));
                    assertEquals(
                            0,
                            refHost1.dispatchCanvasPointer(
                                    chartId, 3, BasisUIGeometry.CANVAS_POINTER_UP, 280.0, 110.0, refInst));
                    assertEquals(
                            1,
                            refHost1.enqueueScroll(
                                    detailScrollId, 0.0, 64.0, 0.0, 0.0, true, false, refInst));
                    int ok11 = host1.tickInstance(inst);
                    assertEquals(1, ok11);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    stepJsons.add(
                            recordNavCanvasStep(
                                    host1,
                                    refHost1,
                                    inst,
                                    "canvas_blank_parent_scroll",
                                    ok11,
                                    new int[] { b0, b1 }));

                    // Step 12: canvas_a11y_increment via REAL AccessibilityNodeProvider!
                    AccessibilityNodeProvider provider = chartCanvas.getAccessibilityNodeProvider();
                    assertNotNull(provider);
                    AccessibilityNodeInfo bar1Info = provider.createAccessibilityNodeInfo(1);
                    assertNotNull(bar1Info);
                    assertEquals("Primary Bar", bar1Info.getContentDescription().toString());
                    assertEquals("android.widget.SeekBar", bar1Info.getClassName().toString());
                    bar1Info.recycle();
                    BasisUIViews.CanvasA11yNode bar1NodeBefore = chartCanvas.getCanvasA11yNodes().get(0);
                    assertTrue(provider.performAction(1, AccessibilityNodeInfo.ACTION_SCROLL_FORWARD, null));
                    assertEquals(
                            1,
                            refHost1.enqueueCanvasA11yAction(
                                    chartId, BasisUIGeometry.CANVAS_ACTION_INCREMENT, 1, refInst));
                    int ok12 = host1.tickInstance(inst);
                    assertEquals(1, ok12);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    // Virtual node object identity preserved across updates!
                    assertSame(bar1NodeBefore, chartCanvas.getCanvasA11yNodes().get(0));
                    AccessibilityNodeInfo bar1After = provider.createAccessibilityNodeInfo(1);
                    assertNotNull(bar1After);
                    assertEquals("value=70", bar1After.getStateDescription().toString());
                    bar1After.recycle();
                    assertEquals(0x2563ebff, chartCanvas.sampleLogicalRgba(124.0, 70.0));
                    stepJsons.add(
                            recordNavCanvasStep(host1, refHost1, inst, "canvas_a11y_increment", ok12, null));

                    // Step 13: canvas_idle_noop
                    int chartFramesBeforeIdle = chartCanvas.canvasFrameCount;
                    int ok13 = host1.tickInstance(inst);
                    assertEquals(1, ok13);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    assertEquals(0, host1.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_OPS));
                    assertEquals(chartFramesBeforeIdle, chartCanvas.canvasFrameCount);
                    stepJsons.add(recordNavCanvasStep(host1, refHost1, inst, "canvas_idle_noop", ok13, null));

                    // Step 14: canvas_delete_last_clear via REAL AccessibilityNodeProvider ACTION_DISMISS!
                    assertTrue(provider.performAction(1, AccessibilityNodeInfo.ACTION_DISMISS, null));
                    assertEquals(
                            1,
                            refHost1.enqueueCanvasA11yAction(
                                    chartId, BasisUIGeometry.CANVAS_ACTION_DELETE, 1, refInst));
                    int ok14 = host1.tickInstance(inst);
                    assertEquals(1, ok14);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    assertEquals(0, chartCanvas.getCanvasA11yNodes().size());
                    assertNull(provider.createAccessibilityNodeInfo(1));
                    assertEquals(0x00000000, chartCanvas.sampleLogicalRgba(124.0, 70.0));
                    assertEquals(0x00000000, chartCanvas.sampleLogicalRgba(200.0, 70.0));
                    assertEquals(0x7c3aedff, sparkCanvas.sampleLogicalRgba(36.0, 28.0));
                    stepJsons.add(
                            recordNavCanvasStep(host1, refHost1, inst, "canvas_delete_last_clear", ok14, null));

                    // Step 15: env_rotate_keyboard_font_scale
                    assertEquals(
                            1,
                            host1.enqueueEnvironment(
                                    true, 600.0, 390.0, 2.0, 0.0, 44.0, 21.0, 44.0, 120.0, 1.5, inst));
                    assertEquals(
                            1,
                            refHost1.enqueueEnvironment(
                                    true, 600.0, 390.0, 2.0, 0.0, 44.0, 21.0, 44.0, 120.0, 1.5, refInst));
                    int ok15 = host1.tickInstance(inst);
                    assertEquals(1, ok15);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    assertTrue(host1.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_TEXT_MEASURES) > 0);
                    stepJsons.add(
                            recordNavCanvasStep(
                                    host1, refHost1, inst, "env_rotate_keyboard_font_scale", ok15, null));

                    // Step 16: canvas_backing_lost_recover
                    assertTrue(sparkCanvas.notifyBackingLost());
                    assertFalse(sparkCanvas.hasBacking());
                    int ok16 = host1.tickInstance(inst);
                    assertEquals(1, ok16);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    assertTrue(sparkCanvas.hasBacking());
                    assertEquals(0, host1.stat(inst, BasisUIGeometry.STAT_LAST_FRAME_LAYOUT_SOLVES));
                    assertEquals(0x7c3aedff, sparkCanvas.sampleLogicalRgba(36.0, 28.0));
                    assertEquals(0x06b6d4ff, sparkCanvas.sampleLogicalRgba(96.0, 30.0));
                    stepJsons.add(
                            recordNavCanvasStep(
                                    host1, refHost1, inst, "canvas_backing_lost_recover", ok16, null));

                    // Step 17: nav_commit_reject_resync (tx=2, reject -> departing preserved -> resync destroys once)
                    assertEquals(2, navView.beginInteractiveTransaction());
                    assertTrue(navView.updateInteractiveTransactionProgress(0.90));
                    assertTrue(navView.commitInteractiveTransaction());
                    assertEquals(
                            1,
                            refHost1.enqueueNavTransaction(
                                    navId, BasisUIGeometry.NAV_TX_START, 2, 0.0, refInst));
                    assertEquals(
                            1,
                            refHost1.enqueueNavTransaction(
                                    navId, BasisUIGeometry.NAV_TX_PROGRESS, 2, 0.90, refInst));
                    assertEquals(
                            1,
                            refHost1.enqueueNavTransaction(
                                    navId, BasisUIGeometry.NAV_TX_COMMIT, 2, 0.0, refInst));
                    host1.setRejectNextFrame(true);
                    int ok17Rej = host1.tickInstance(inst);
                    assertEquals(0, ok17Rej);
                    assertEquals(2, host1.stat(inst, BasisUIGeometry.STAT_ACTIVE_CANVASES));
                    assertEquals(2, host1.stat(inst, BasisUIGeometry.STAT_ACTIVE_NAV_OVERLAYS));
                    int ok17Resync = host1.tickInstance(inst);
                    assertEquals(1, ok17Resync);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));
                    assertEquals(0, host1.stat(inst, BasisUIGeometry.STAT_ACTIVE_CANVASES));
                    assertEquals(1, host1.stat(inst, BasisUIGeometry.STAT_ACTIVE_NAV_OVERLAYS));

                    BasisUIViews.NavStackNodeView navAfterResync =
                            (BasisUIViews.NavStackNodeView) host1.viewWithAccessibilityLabel("Main NavStack");
                    BasisUIViews.NodeView homeAfterResync = host1.viewWithAccessibilityLabel("home");
                    BasisUIViews.EditTextNodeView searchAfterResync =
                            (BasisUIViews.EditTextNodeView) host1.viewWithAccessibilityLabel("Search Input");
                    assertNotNull(navAfterResync);
                    assertNotNull(homeAfterResync);
                    assertNotNull(searchAfterResync);
                    assertFalse(homeAfterResync.isA11yIsolated());
                    assertTrue(searchAfterResync.getEditText().isFocused());
                    assertEquals(1, navAfterResync.focusRestoreCount);
                    int ok17 = (ok17Rej == 0 && ok17Resync == 1) ? 1 : 0;
                    stepJsons.add(
                            recordNavCanvasStep(host1, refHost1, inst, "nav_commit_reject_resync", ok17, null));

                    // Step 18: repush_and_reconnect_host2
                    BasisUIViews.ButtonNodeView open4Again =
                            (BasisUIViews.ButtonNodeView) host1.viewWithAccessibilityLabel("Open Item 4");
                    assertNotNull(open4Again);
                    int open4AgainId = open4Again.viewId;
                    assertTrue(open4Again.triggerPress());
                    assertEquals(1, refHost1.enqueuePress(open4AgainId, refInst));
                    int ok18a = host1.tickInstance(inst);
                    assertEquals(1, ok18a);
                    refHost1.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost1.tickInstance(refInst));

                    int reconnected =
                            host1.reconnectInstance(
                                    inst, 2, 390.0, 600.0, 2.0, false, 20.0, 0.0, 16.0, 0.0);
                    assertEquals(1, reconnected);
                    boolean oldPoolClean = host1.isPoolClean() && host1.getActiveViewCount() == 0;
                    assertTrue(oldPoolClean);
                    assertEquals(host1.getStaticLayoutAllocCount(), host1.getStaticLayoutReleaseCount());
                    assertEquals(host1.getCanvasBackingAllocCount(), host1.getCanvasBackingReleaseCount());
                    assertEquals(0, host1.getActiveCanvasBackingCount());

                    assertEquals(
                            1,
                            refHost1.reconnectInstance(
                                    refInst, 2, 390.0, 600.0, 2.0, false, 20.0, 0.0, 16.0, 0.0));
                    assertTrue(refHost1.isPoolClean() && refHost1.getActiveViewCount() == 0);

                    stage2 = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage2);
                    BasisUIViews.RootContainerView refStage2 =
                            new BasisUIViews.RootContainerView(activity);
                    host2 = new BasisUIHost(2, 5000, 2.0, stage2);
                    host2.deterministicMeasure = true;
                    host2.setActiveInstance(inst);
                    refHost2 = new BasisUIHost(2, 5000, 2.0, refStage2);
                    refHost2.deterministicMeasure = true;
                    refHost2.setActiveInstance(refInst);

                    int ok18Tick = host2.tickInstance(inst);
                    assertEquals(1, ok18Tick);
                    refHost2.forceFullRedrawAllCanvases(refInst);
                    assertEquals(1, refHost2.tickInstance(refInst));

                    BasisUIViews.CanvasNodeView chart2 =
                            (BasisUIViews.CanvasNodeView) host2.viewWithAccessibilityLabel("Chart Canvas");
                    BasisUIViews.CanvasNodeView spark2 =
                            (BasisUIViews.CanvasNodeView)
                                    host2.viewWithAccessibilityLabel("Mini Sparkline Canvas");
                    assertNotNull(chart2);
                    assertNotNull(spark2);
                    boolean host2IdsFresh = true;
                    for (int tid : chart2.getHeldTextIds()) {
                        if (tid < 5000 || !host2.isShapedTextIdLive(tid)) {
                            host2IdsFresh = false;
                        }
                    }
                    for (int tid : spark2.getHeldTextIds()) {
                        if (tid < 5000 || !host2.isShapedTextIdLive(tid)) {
                            host2IdsFresh = false;
                        }
                    }
                    assertTrue(host2IdsFresh);
                    int ok18 = (ok18a == 1 && reconnected == 1 && ok18Tick == 1 && host2IdsFresh) ? 1 : 0;
                    stepJsons.add(
                            recordNavCanvasStep(
                                    host2, refHost2, inst, "repush_and_reconnect_host2", ok18, null));

                    // Step 19: dispose_active_multitouch_and_sheet (direct dispose without next frame -> strictly clean!)
                    BasisUIViews.ButtonNodeView openSheet2 =
                            (BasisUIViews.ButtonNodeView) host2.viewWithAccessibilityLabel("Open Sheet");
                    assertNotNull(openSheet2);
                    assertTrue(openSheet2.triggerPress());
                    int ok19a = host2.tickInstance(inst);
                    assertEquals(1, ok19a);

                    BasisUIViews.ScrollNodeView detailScroll2 =
                            (BasisUIViews.ScrollNodeView)
                                    host2.viewWithAccessibilityLabel("Detail Scroll View");
                    assertNotNull(detailScroll2);
                    int c0 = chart2.dispatchSyncPointer(1, BasisUIGeometry.CANVAS_POINTER_DOWN, 40.0, 70.0);
                    int c1 = chart2.dispatchSyncPointer(2, BasisUIGeometry.CANVAS_POINTER_DOWN, 120.0, 70.0);
                    assertEquals(7, c0);
                    assertEquals(5, c1);
                    assertTrue(detailScroll2.isScrollPreemptedByCanvas());

                    int disposedStrictlyClean = host2.disposeInstance(inst);
                    assertEquals(1, disposedStrictlyClean);
                    boolean newPoolClean = host2.isPoolClean() && host2.getActiveViewCount() == 0;
                    assertTrue(newPoolClean);
                    assertEquals(host2.getStaticLayoutAllocCount(), host2.getStaticLayoutReleaseCount());
                    assertEquals(host2.getCanvasBackingAllocCount(), host2.getCanvasBackingReleaseCount());
                    assertEquals(0, host2.getActiveCanvasBackingCount());
                    assertEquals(0, host2.getPoolStats()[5]);
                    assertEquals(0, host2.getPoolStats()[6]);
                    assertEquals(0, host2.getReShapeDuringDrawCount());

                    assertEquals(1, refHost2.disposeInstance(refInst));
                    assertTrue(refHost2.isPoolClean() && refHost2.getActiveViewCount() == 0);

                    stepJsons.add(
                            host2.navCanvasGoldenStepJson(
                                    "dispose_active_multitouch_and_sheet",
                                    null,
                                    ok19a == 1 && disposedStrictlyClean == 1,
                                    0,
                                    0,
                                    0,
                                    new int[] { c0, c1 }));

                    StringBuilder fullJson = new StringBuilder(560000);
                    fullJson.append("{\"final_app_clean\":")
                            .append(disposedStrictlyClean == 1 ? "true" : "false")
                            .append(",\"final_strictly_clean\":")
                            .append(disposedStrictlyClean == 1 ? "true" : "false")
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
                    emitNavCanvasGoldenJsonGzipBase64(fullJson.toString());
                } finally {
                    assertEquals(0, host1.destroyHost());
                    assertEquals(0, refHost1.destroyHost());
                    if (host2 != null) {
                        assertEquals(0, host2.destroyHost());
                    }
                    if (refHost2 != null) {
                        assertEquals(0, refHost2.destroyHost());
                    }
                    activity.screen.removeView(stage);
                    if (stage2 != null) {
                        activity.screen.removeView(stage2);
                    }
                    assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                }
            });
        }
    }

    @Test
    public void canvasBackingIncrementalDamageUnionBitExactWithTranslucentOverlapAndLastErase() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stageInc = new BasisUIViews.RootContainerView(activity);
                BasisUIViews.RootContainerView stageRef = new BasisUIViews.RootContainerView(activity);
                BasisUIHost hostInc = new BasisUIHost(21, 1, 2.0, stageInc);
                BasisUIHost hostRef = new BasisUIHost(21, 1, 2.0, stageRef);

                try {
                    int mIncId = hostInc.measureDirect("Q03 SK", 12.0, true, 100.0);
                    int mRefId = hostRef.measureDirect("Q03 SK", 12.0, true, 100.0);
                    assertTrue(mIncId > 0);
                    assertEquals(mIncId, mRefId);
                    int[] textIds = new int[] { mIncId };

                    byte[] locus = new byte[2048];
                    byte[] frame = new byte[4096];

                    // Frame 1 (FULL_SYNC): opaque base + translucent hole shape + StaticLayout caption
                    int lo = 24;
                    lo += writeLocusRect(locus, lo, 0.0, 0.0, 120.0, 80.0);
                    lo += writeLocusDrawRectFill(locus, lo, 10.0, 20.0, 100.0, 40.0, 0.2, 0.4, 0.8, 1.0);
                    lo += writeLocusDrawRectFill(locus, lo, 40.0, 20.0, 40.0, 40.0, 1.0, 0.5, 0.0, 0.5);
                    lo += writeLocusDrawTextRun(locus, lo, mIncId, 8.0, 2.0, 100.0, 16.0, 0.0, 0.0, 0.0, 1.0);
                    writeLocusHeader(locus, 1, 3, lo, BasisUIGeometry.LOCUS_WIRE_FLAG_PIXEL_SNAPPED);

                    int pos = BasisUIGeometry.HEADER_BYTES;
                    pos += appendCreateView(frame, pos, 1, BasisUIGeometry.VIEW_CANVAS_VIEW);
                    pos += appendInsertChild(frame, pos, 0, 1, 0);
                    pos += appendSetLayoutFrame(frame, pos, 1, 0.0, 0.0, 120.0, 80.0);
                    pos += appendSetCanvasFrame(
                            frame, pos, 1, BasisUIGeometry.CANVAS_FLAG_FULL_REDRAW,
                            120.0, 80.0, 2.0, textIds, locus, lo);
                    initDownlinkHeader(frame, pos, 21, 1, 0, 4, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, hostInc.submitFrame(Arrays.copyOf(frame, pos)));
                    assertEquals(1, hostRef.submitFrame(Arrays.copyOf(frame, pos)));

                    BasisUIViews.CanvasNodeView incCv = (BasisUIViews.CanvasNodeView) hostInc.viewForId(1);
                    BasisUIViews.CanvasNodeView refCv = (BasisUIViews.CanvasNodeView) hostRef.viewForId(1);
                    assertNotNull(incCv);
                    assertNotNull(refCv);
                    assertEquals(0, incCv.diffPixelsAgainstCanvas(refCv));
                    assertTrue(hostInc.getStaticLayoutDrawCount() > 0);
                    assertEquals(0, hostInc.getReShapeDuringDrawCount());

                    // Frame 2: Two DISJOINT damage rects around untouched translucent shape in [40..80]
                    lo = 24;
                    lo += writeLocusRect(locus, lo, 10.0, 20.0, 20.0, 40.0);
                    lo += writeLocusRect(locus, lo, 90.0, 20.0, 20.0, 40.0);
                    lo += writeLocusDrawRectFill(locus, lo, 10.0, 20.0, 100.0, 40.0, 0.2, 0.4, 0.8, 1.0);
                    lo += writeLocusDrawRectFill(locus, lo, 10.0, 20.0, 20.0, 40.0, 0.9, 0.1, 0.2, 0.5);
                    lo += writeLocusDrawRectFill(locus, lo, 90.0, 20.0, 20.0, 40.0, 0.1, 0.9, 0.2, 0.5);
                    writeLocusHeader(locus, 2, 3, lo, BasisUIGeometry.LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
                    pos = BasisUIGeometry.HEADER_BYTES;
                    pos += appendSetCanvasFrame(frame, pos, 1, 0, 120.0, 80.0, 2.0, textIds, locus, lo);
                    initDownlinkHeader(frame, pos, 21, 2, 1, 1, 0);
                    assertEquals(1, hostInc.submitFrame(Arrays.copyOf(frame, pos)));

                    // Full-redraw reference for Frame 2
                    lo = 24;
                    lo += writeLocusRect(locus, lo, 0.0, 0.0, 120.0, 80.0);
                    lo += writeLocusDrawRectFill(locus, lo, 10.0, 20.0, 100.0, 40.0, 0.2, 0.4, 0.8, 1.0);
                    lo += writeLocusDrawRectFill(locus, lo, 40.0, 20.0, 40.0, 40.0, 1.0, 0.5, 0.0, 0.5);
                    lo += writeLocusDrawTextRun(locus, lo, mRefId, 8.0, 2.0, 100.0, 16.0, 0.0, 0.0, 0.0, 1.0);
                    lo += writeLocusDrawRectFill(locus, lo, 10.0, 20.0, 20.0, 40.0, 0.9, 0.1, 0.2, 0.5);
                    lo += writeLocusDrawRectFill(locus, lo, 90.0, 20.0, 20.0, 40.0, 0.1, 0.9, 0.2, 0.5);
                    writeLocusHeader(locus, 1, 5, lo, BasisUIGeometry.LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
                    pos = BasisUIGeometry.HEADER_BYTES;
                    pos += appendSetCanvasFrame(
                            frame, pos, 1, BasisUIGeometry.CANVAS_FLAG_FULL_REDRAW,
                            120.0, 80.0, 2.0, textIds, locus, lo);
                    initDownlinkHeader(frame, pos, 21, 2, 1, 1, 0);
                    assertEquals(1, hostRef.submitFrame(Arrays.copyOf(frame, pos)));
                    assertEquals(0, incCv.diffPixelsAgainstCanvas(refCv));

                    // Frame 3: Overlapping damage rects with translucent fill -> zero double-blend!
                    lo = 24;
                    lo += writeLocusRect(locus, lo, 30.0, 20.0, 40.0, 40.0);
                    lo += writeLocusRect(locus, lo, 50.0, 20.0, 40.0, 40.0);
                    lo += writeLocusDrawRectFill(locus, lo, 10.0, 20.0, 100.0, 40.0, 0.2, 0.4, 0.8, 1.0);
                    lo += writeLocusDrawRectFill(locus, lo, 40.0, 20.0, 40.0, 40.0, 1.0, 0.5, 0.0, 0.5);
                    writeLocusHeader(locus, 2, 2, lo, BasisUIGeometry.LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
                    pos = BasisUIGeometry.HEADER_BYTES;
                    pos += appendSetCanvasFrame(frame, pos, 1, 0, 120.0, 80.0, 2.0, textIds, locus, lo);
                    initDownlinkHeader(frame, pos, 21, 3, 2, 1, 0);
                    assertEquals(1, hostInc.submitFrame(Arrays.copyOf(frame, pos)));
                    assertEquals(0, incCv.diffPixelsAgainstCanvas(refCv));

                    // Frame 4: has_damage() && !has_ops() -> last primitive erased + text retired
                    lo = 24;
                    lo += writeLocusRect(locus, lo, 0.0, 0.0, 120.0, 80.0);
                    writeLocusHeader(locus, 1, 0, lo, BasisUIGeometry.LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
                    pos = BasisUIGeometry.HEADER_BYTES;
                    pos += appendSetCanvasFrame(frame, pos, 1, 0, 120.0, 80.0, 2.0, null, locus, lo);
                    initDownlinkHeader(frame, pos, 21, 4, 3, 1, 0);
                    assertEquals(1, hostInc.submitFrame(Arrays.copyOf(frame, pos)));
                    initDownlinkHeader(frame, pos, 21, 3, 2, 1, 0);
                    assertEquals(1, hostRef.submitFrame(Arrays.copyOf(frame, pos)));
                    assertEquals(0, incCv.diffPixelsAgainstCanvas(refCv));
                    assertEquals(0x00000000, incCv.sampleLogicalRgba(60.0, 40.0));
                    assertEquals(0, incCv.getHeldTextCount());

                    // Frame 5: oversized canvas (1e12 * 2.0) safely declines without UB or Bitmap leak
                    pos = BasisUIGeometry.HEADER_BYTES;
                    pos += appendSetCanvasFrame(
                            frame, pos, 1, BasisUIGeometry.CANVAS_FLAG_FULL_REDRAW,
                            1e12, 80.0, 2.0, null, locus, lo);
                    initDownlinkHeader(frame, pos, 21, 5, 4, 1, 0);
                    assertEquals(1, hostInc.submitFrame(Arrays.copyOf(frame, pos)));
                    assertFalse(incCv.hasBacking());
                    assertEquals(0, hostInc.getActiveCanvasBackingCount());

                    hostInc.releaseLayout(mIncId);
                    hostRef.releaseLayout(mRefId);
                    hostInc.destroyAllViews();
                    hostRef.destroyAllViews();
                    assertTrue(hostInc.isPoolClean());
                    assertTrue(hostRef.isPoolClean());
                    assertEquals(hostInc.getStaticLayoutAllocCount(), hostInc.getStaticLayoutReleaseCount());
                    assertEquals(hostRef.getStaticLayoutAllocCount(), hostRef.getStaticLayoutReleaseCount());
                    assertEquals(hostInc.getCanvasBackingAllocCount(), hostInc.getCanvasBackingReleaseCount());
                    assertEquals(hostRef.getCanvasBackingAllocCount(), hostRef.getCanvasBackingReleaseCount());
                    assertEquals(0, hostInc.getActiveCanvasBackingCount());
                    assertEquals(0, hostRef.getActiveCanvasBackingCount());
                } finally {
                    assertEquals(0, hostInc.destroyHost());
                    assertEquals(0, hostRef.destroyHost());
                }
            });
        }
    }

    @Test
    public void navCanvasRealStaticLayoutFontScaleHapticDedupAndMultiTouchMotionEvent() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);
                BasisUIHost host = new BasisUIHost(31, 1, 2.0, stage);
                host.deterministicMeasure = false; // Real Android StaticLayout metrics.
                int inst = 0;
                boolean disposed = false;
                boolean bodyCompleted = false;

                try {
                    inst = host.mountNavCanvasGolden(390.0, 600.0, false, 0.0, 0.0, 0.0, 0.0);
                    assertTrue(inst > 0);
                    host.setActiveInstance(inst);
                    assertEquals(1, host.tickInstance(inst));

                    BasisUIViews.TextNodeView envBar =
                            (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("Env Status Bar");
                    assertNotNull(envBar);
                    int baseEnvHeightPx = envBar.getHeight();
                    assertTrue(baseEnvHeightPx > 0);

                    // Dynamic font_scale 1.0 -> 1.5 triggers real StaticLayout re-measurement & taller row.
                    int measuresBefore = host.getStaticLayoutMeasureCount();
                    assertEquals(
                            1,
                            host.enqueueEnvironment(
                                    false, 390.0, 600.0, 2.0, 0.0, 0.0, 0.0, 0.0, 80.0, 1.5, inst));
                    assertEquals(1, host.tickInstance(inst));
                    assertTrue(host.getStaticLayoutMeasureCount() > measuresBefore);
                    assertTrue(envBar.getHeight() > baseEnvHeightPx);

                    // Push detail page & verify TriggerHaptic reject + duplicate haptic_seq dedup.
                    BasisUIViews.ButtonNodeView open1 =
                            (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Open Item 1");
                    assertNotNull(open1);
                    assertTrue(open1.triggerPress());
                    host.setRejectNextFrame(true);
                    assertEquals(0, host.tickInstance(inst));
                    assertEquals(0, host.getHapticCount());
                    assertEquals(1, host.tickInstance(inst));
                    assertEquals(1, host.getHapticCount());
                    int seqAfterFirst = host.getLastHapticSeq();

                    byte[] dupFrame = new byte[64];
                    int pos = BasisUIGeometry.HEADER_BYTES;
                    pos += appendTriggerHaptic(dupFrame, pos, 0, BasisUIGeometry.HAPTIC_LIGHT, seqAfterFirst);
                    initDownlinkHeader(dupFrame, pos, 31, host.getLastSeq() + 1, host.getLastSeq(), 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(dupFrame, pos)));
                    assertEquals(1, host.getHapticCount());

                    // Real multi-touch MotionEvent on CanvasNodeView inside ScrollNodeView.
                    BasisUIViews.ScrollNodeView detailScroll =
                            (BasisUIViews.ScrollNodeView)
                                    host.viewWithAccessibilityLabel("Detail Scroll View");
                    BasisUIViews.CanvasNodeView chart =
                            (BasisUIViews.CanvasNodeView) host.viewWithAccessibilityLabel("Chart Canvas");
                    assertNotNull(detailScroll);
                    assertNotNull(chart);
                    assertFalse(detailScroll.isScrollPreemptedByCanvas());

                    long t0 = SystemClock.uptimeMillis();
                    // Blank area ACTION_DOWN -> onTouchEvent returns false, parent ScrollView not preempted.
                    MotionEvent blankDown =
                            makeMultiTouchEvent(t0, t0, MotionEvent.ACTION_DOWN, new int[] { 0 }, new float[] { 560f }, new float[] { 220f });
                    assertFalse(chart.onTouchEvent(blankDown));
                    blankDown.recycle();
                    assertFalse(detailScroll.isScrollPreemptedByCanvas());

                    // Bar1 hit ACTION_DOWN (logical 40, 70 -> px 80, 140) -> returns true & preempts ScrollView!
                    MotionEvent barDown =
                            makeMultiTouchEvent(t0, t0 + 10, MotionEvent.ACTION_DOWN, new int[] { 0 }, new float[] { 80f }, new float[] { 140f });
                    assertTrue(chart.onTouchEvent(barDown));
                    barDown.recycle();
                    assertTrue(detailScroll.isScrollPreemptedByCanvas());

                    // Secondary finger ACTION_POINTER_DOWN + primary ACTION_POINTER_UP -> still preempted!
                    int ptrDown = MotionEvent.ACTION_POINTER_DOWN | (1 << MotionEvent.ACTION_POINTER_INDEX_SHIFT);
                    MotionEvent secondDown =
                            makeMultiTouchEvent(
                                    t0, t0 + 20, ptrDown, new int[] { 0, 1 }, new float[] { 80f, 240f }, new float[] { 140f, 140f });
                    assertTrue(chart.onTouchEvent(secondDown));
                    secondDown.recycle();
                    assertTrue(detailScroll.isScrollPreemptedByCanvas());

                    int ptrUp0 = MotionEvent.ACTION_POINTER_UP | (0 << MotionEvent.ACTION_POINTER_INDEX_SHIFT);
                    MotionEvent firstUp =
                            makeMultiTouchEvent(
                                    t0, t0 + 30, ptrUp0, new int[] { 0, 1 }, new float[] { 80f, 240f }, new float[] { 140f, 140f });
                    assertTrue(chart.onTouchEvent(firstUp));
                    firstUp.recycle();
                    assertTrue(detailScroll.isScrollPreemptedByCanvas());

                    // Mid-drag OP_DESTROY_VIEW on canvas must release ScrollView preemption & recycle Bitmap!
                    byte[] destroyFrame = new byte[64];
                    int dpos = BasisUIGeometry.HEADER_BYTES;
                    dpos += appendDestroyView(destroyFrame, dpos, chart.viewId);
                    initDownlinkHeader(destroyFrame, dpos, 31, host.getLastSeq() + 1, host.getLastSeq(), 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(destroyFrame, dpos)));
                    assertFalse(detailScroll.isScrollPreemptedByCanvas());
                    assertFalse(chart.hasBacking());

                    Bitmap bmp = host.renderTreeForStaticLayoutVerification();
                    bmp.recycle();
                    assertEquals(0, host.getReShapeDuringDrawCount());

                    assertEquals(1, host.disposeInstance(inst));
                    disposed = true;
                    assertTrue(host.isPoolClean());
                    assertEquals(0, host.getActiveViewCount());
                    assertEquals(host.getStaticLayoutAllocCount(), host.getStaticLayoutReleaseCount());
                    assertEquals(host.getCanvasBackingAllocCount(), host.getCanvasBackingReleaseCount());
                    assertEquals(0, host.getActiveCanvasBackingCount());
                    bodyCompleted = true;
                } finally {
                    if (inst > 0 && !disposed) {
                        host.disposeInstance(inst);
                    }
                    int leaked = host.destroyHost();
                    activity.screen.removeView(stage);
                    int restored = activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE);
                    if (bodyCompleted) {
                        assertEquals(0, leaked);
                        assertEquals(1, restored);
                    }
                }
            });
        }
    }

    @Test
    public void def07NavAndSheetMonotonicTxIdSurvivesSameHostGenFullSync() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);
                BasisUIHost host1 = new BasisUIHost(1, 1, 2.0, stage);
                host1.deterministicMeasure = true;
                BasisUIViews.RootContainerView stage2 = null;
                BasisUIHost host2 = null;

                try {
                    int inst = host1.mountNavCanvasGolden(390.0, 600.0, false, 0.0, 0.0, 0.0, 0.0);
                    assertTrue(inst > 0);
                    host1.setActiveInstance(inst);
                    assertEquals(1, host1.tickInstance(inst));

                    BasisUIViews.ButtonNodeView open1 =
                            (BasisUIViews.ButtonNodeView) host1.viewWithAccessibilityLabel("Open Item 1");
                    assertTrue(open1.triggerPress());
                    assertEquals(1, host1.tickInstance(inst));

                    BasisUIViews.ButtonNodeView openSheet =
                            (BasisUIViews.ButtonNodeView) host1.viewWithAccessibilityLabel("Open Sheet");
                    BasisUIViews.BottomSheetNodeView sheet =
                            (BasisUIViews.BottomSheetNodeView)
                                    host1.viewWithAccessibilityLabel("Detail Action Sheet");
                    assertTrue(openSheet.triggerPress());
                    assertEquals(1, host1.tickInstance(inst));

                    assertEquals(1, sheet.beginInteractiveTransaction());
                    assertTrue(sheet.updateInteractiveTransactionProgress(0.40));
                    assertEquals(1, host1.tickInstance(inst));
                    assertTrue(sheet.cancelInteractiveTransaction());
                    assertEquals(1, host1.tickInstance(inst));

                    assertEquals(2, sheet.beginInteractiveTransaction());
                    assertTrue(sheet.updateInteractiveTransactionProgress(0.60));
                    assertEquals(1, host1.tickInstance(inst));
                    assertTrue(sheet.cancelInteractiveTransaction());
                    assertEquals(1, host1.tickInstance(inst));

                    // Trigger rejectNextFrame + FLAG_FULL_SYNC on SAME host_gen=1.
                    BasisUIViews.ButtonNodeView bumpBtn =
                            (BasisUIViews.ButtonNodeView) host1.viewWithAccessibilityLabel("Sheet Bump");
                    assertTrue(bumpBtn.triggerPress());
                    host1.setRejectNextFrame(true);
                    assertEquals(0, host1.tickInstance(inst));
                    assertEquals(1, host1.tickInstance(inst));

                    // Recreated BottomSheet on SAME host_gen=1 MUST emit tx > 2 and succeed!
                    BasisUIViews.BottomSheetNodeView sheetAfterSync =
                            (BasisUIViews.BottomSheetNodeView)
                                    host1.viewWithAccessibilityLabel("Detail Action Sheet");
                    assertNotNull(sheetAfterSync);
                    assertNotSame(sheet, sheetAfterSync);
                    int nextSheetTx = sheetAfterSync.beginInteractiveTransaction();
                    assertTrue(nextSheetTx > 2);
                    assertTrue(sheetAfterSync.updateInteractiveTransactionProgress(0.50));
                    assertEquals(1, host1.tickInstance(inst));
                    assertEquals(0.50, sheetAfterSync.navProgress, 0.001);
                    assertTrue(sheetAfterSync.commitInteractiveTransaction());
                    assertEquals(1, host1.tickInstance(inst));
                    assertFalse(sheetAfterSync.isSheetOpen());

                    // Same test for NavStackNodeView across FLAG_FULL_SYNC on SAME host_gen=1.
                    BasisUIViews.NavStackNodeView nav =
                            (BasisUIViews.NavStackNodeView) host1.viewWithAccessibilityLabel("Main NavStack");
                    assertEquals(1, nav.beginInteractiveTransaction());
                    assertTrue(nav.cancelInteractiveTransaction());
                    assertEquals(1, host1.tickInstance(inst));
                    assertEquals(2, nav.beginInteractiveTransaction());
                    assertTrue(nav.commitInteractiveTransaction());
                    host1.setRejectNextFrame(true);
                    assertEquals(0, host1.tickInstance(inst));
                    assertEquals(1, host1.tickInstance(inst));
                    assertEquals(0, host1.stat(inst, BasisUIGeometry.STAT_ACTIVE_CANVASES));

                    BasisUIViews.ButtonNodeView open1Again =
                            (BasisUIViews.ButtonNodeView) host1.viewWithAccessibilityLabel("Open Item 1");
                    assertTrue(open1Again.triggerPress());
                    assertEquals(1, host1.tickInstance(inst));
                    assertEquals(2, host1.stat(inst, BasisUIGeometry.STAT_ACTIVE_CANVASES));

                    BasisUIViews.NavStackNodeView navAfterSync =
                            (BasisUIViews.NavStackNodeView) host1.viewWithAccessibilityLabel("Main NavStack");
                    int nextNavTx = navAfterSync.beginInteractiveTransaction();
                    assertTrue(nextNavTx > 2);
                    assertTrue(navAfterSync.updateInteractiveTransactionProgress(0.50));
                    assertEquals(1, host1.tickInstance(inst));
                    assertEquals(0.50, navAfterSync.navProgress, 0.001);
                    assertTrue(navAfterSync.commitInteractiveTransaction());
                    assertEquals(1, host1.tickInstance(inst));
                    assertEquals(0, host1.stat(inst, BasisUIGeometry.STAT_ACTIVE_CANVASES));

                    // Reconnect to new host_gen=2 -> new host_gen starts independently at tx=1!
                    BasisUIViews.ButtonNodeView open1Host2 =
                            (BasisUIViews.ButtonNodeView) host1.viewWithAccessibilityLabel("Open Item 1");
                    assertTrue(open1Host2.triggerPress());
                    assertEquals(1, host1.tickInstance(inst));
                    assertEquals(
                            1,
                            host1.reconnectInstance(
                                    inst, 2, 390.0, 600.0, 2.0, false, 0.0, 0.0, 0.0, 0.0));
                    assertTrue(host1.isPoolClean());

                    stage2 = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage2);
                    host2 = new BasisUIHost(2, 5000, 2.0, stage2);
                    host2.deterministicMeasure = true;
                    host2.setActiveInstance(inst);
                    assertEquals(1, host2.tickInstance(inst));

                    BasisUIViews.NavStackNodeView navHost2 =
                            (BasisUIViews.NavStackNodeView) host2.viewWithAccessibilityLabel("Main NavStack");
                    assertEquals(1, navHost2.beginInteractiveTransaction());
                    assertTrue(navHost2.commitInteractiveTransaction());
                    assertEquals(1, host2.tickInstance(inst));
                    assertEquals(0, host2.stat(inst, BasisUIGeometry.STAT_ACTIVE_CANVASES));

                    assertEquals(1, host2.disposeInstance(inst));
                    assertTrue(host2.isPoolClean());
                } finally {
                    assertEquals(0, host1.destroyHost());
                    if (host2 != null) {
                        assertEquals(0, host2.destroyHost());
                    }
                    activity.screen.removeView(stage);
                    if (stage2 != null) {
                        activity.screen.removeView(stage2);
                    }
                    assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                }
            });
        }
    }

    @Test
    public void def08OpenBottomSheetRemoveAndDestroyRestoresSiblingA11yAndInputAndHandlesDualSheets() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);
                BasisUIHost host = new BasisUIHost(41, 1, 2.0, stage);

                try {
                    byte[] frame = new byte[2048];
                    // Part A: Stack(1) -> [ContentBox(2) -> TextField(3), BottomSheet(4)]
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_STACK);
                    off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 3, BasisUIGeometry.VIEW_TEXT_FIELD);
                    off += appendCreateView(frame, off, 4, BasisUIGeometry.VIEW_BOTTOM_SHEET);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendInsertChild(frame, off, 1, 2, 0);
                    off += appendInsertChild(frame, off, 2, 3, 0);
                    off += appendInsertChild(frame, off, 1, 4, 1);
                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 3, 12.0, 20.0, 360.0, 36.0);
                    off += appendSetLayoutFrame(frame, off, 4, 0.0, 300.0, 390.0, 300.0);
                    off += appendSetTextInputProps(
                            frame,
                            off,
                            3,
                            0,
                            0,
                            0,
                            -1,
                            -1,
                            BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE,
                            BasisUIGeometry.AUTOFILL_NONE,
                            "",
                            "Input");
                    off += appendSetNavOverlayProps(
                            frame,
                            off,
                            4,
                            0,
                            0,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                    | BasisUIGeometry.NAV_FLAG_SHEET_OPEN,
                            0.0);
                    initDownlinkHeader(frame, off, 41, 1, 0, 14, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.NodeView contentBox = host.viewForId(2);
                    BasisUIViews.EditTextNodeView tf = (BasisUIViews.EditTextNodeView) host.viewForId(3);
                    assertTrue(contentBox.isA11yIsolated());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                            contentBox.getImportantForAccessibility());

                    // Frame 2: Standard RemoveChild(1, 4) + DestroyView(4) while sheet is still open!
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendRemoveChild(frame, off, 1, 4);
                    off += appendDestroyView(frame, off, 4);
                    initDownlinkHeader(frame, off, 41, 2, 1, 2, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    // Surviving sibling MUST immediately restore accessibility & EditText editability!
                    assertFalse(contentBox.isA11yIsolated());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_YES,
                            contentBox.getImportantForAccessibility());
                    assertTrue(tf.getEditText().requestFocus());
                    InputConnection ic = tf.getEditText().onCreateInputConnection(new EditorInfo());
                    assertNotNull(ic);
                    assertTrue(ic.commitText("restored", 1));
                    BasisUIViews.TextInputSnapshot restoredSnap = tf.captureLiveSnapshot();
                    assertTrue(restoredSnap.focused);
                    assertEquals("restored", restoredSnap.text);
                    assertTrue(tf.synchronizeDirtyState());
                    assertEquals(1, tf.getLocalVersion());

                    // Part B: Dual BottomSheets (10 & 11) under same parent Stack(1).
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 10, BasisUIGeometry.VIEW_BOTTOM_SHEET);
                    off += appendCreateView(frame, off, 11, BasisUIGeometry.VIEW_BOTTOM_SHEET);
                    off += appendInsertChild(frame, off, 1, 10, 1);
                    off += appendInsertChild(frame, off, 1, 11, 2);
                    off += appendSetNavOverlayProps(
                            frame,
                            off,
                            10,
                            0,
                            0,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                    | BasisUIGeometry.NAV_FLAG_SHEET_OPEN,
                            0.0);
                    off += appendSetNavOverlayProps(
                            frame,
                            off,
                            11,
                            0,
                            0,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                    | BasisUIGeometry.NAV_FLAG_SHEET_OPEN,
                            0.0);
                    initDownlinkHeader(frame, off, 41, 3, 2, 6, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertTrue(contentBox.isA11yIsolated());

                    // Unload Sheet 10 while Sheet 11 stays open -> sibling MUST stay isolated!
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendRemoveChild(frame, off, 1, 10);
                    off += appendDestroyView(frame, off, 10);
                    initDownlinkHeader(frame, off, 41, 4, 3, 2, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertTrue(contentBox.isA11yIsolated());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                            contentBox.getImportantForAccessibility());

                    // Unload last open Sheet 11 (direct DestroyView) -> sibling MUST immediately restore!
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendDestroyView(frame, off, 11);
                    initDownlinkHeader(frame, off, 41, 5, 4, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertFalse(contentBox.isA11yIsolated());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_YES,
                            contentBox.getImportantForAccessibility());

                    host.destroyAllViews();
                    assertEquals(0, host.getActiveViewCount());
                } finally {
                    assertEquals(0, host.destroyHost());
                    activity.screen.removeView(stage);
                }
            });
        }
    }

    @Test
    public void def09NavOverlayTransitionTransformSyncsAcrossPhase2OrderAndResizeWithoutExtraFocusRestore() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                BasisUIHost host = new BasisUIHost(42, 1, 2.0, stage);

                try {
                    byte[] frame = new byte[2048];
                    // Frame 1 (FULL_SYNC): SetNavOverlayProps BEFORE SetLayoutFrame (exact Phase 2 order!).
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_NAVIGATION_STACK);
                    off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_STACK);
                    off += appendCreateView(frame, off, 3, BasisUIGeometry.VIEW_BOTTOM_SHEET);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendInsertChild(frame, off, 1, 2, 0);
                    off += appendInsertChild(frame, off, 2, 3, 0);
                    off += appendSetNavOverlayProps(
                            frame, off, 1, 2, 1, BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS, 0.50);
                    off += appendSetNavOverlayProps(
                            frame,
                            off,
                            3,
                            0,
                            1,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                    | BasisUIGeometry.NAV_FLAG_SHEET_OPEN
                                    | BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS,
                            0.50);
                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 3, 0.0, 200.0, 390.0, 400.0);
                    initDownlinkHeader(frame, off, 42, 1, 0, 11, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.NavStackNodeView nav =
                            (BasisUIViews.NavStackNodeView) host.viewForId(1);
                    BasisUIViews.NodeView page2 = host.viewForId(2);
                    BasisUIViews.BottomSheetNodeView sheet =
                            (BasisUIViews.BottomSheetNodeView) host.viewForId(3);
                    // At scale=2.0: 390 * 2 * 0.5 = 390 px (195 logical), 400 * 2 * 0.5 = 400 px (200 logical).
                    assertEquals(390.0f, page2.getTranslationX(), 0.01f);
                    assertEquals(400.0f, sheet.getTranslationY(), 0.01f);
                    assertEquals(1, nav.focusRestoreCount);
                    assertEquals(1, sheet.focusRestoreCount);

                    // Frame 2 (rotation during active transition): ONLY SetLayoutFrame changes dimensions!
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 600.0, 390.0);
                    off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 600.0, 390.0);
                    off += appendSetLayoutFrame(frame, off, 3, 0.0, 130.0, 600.0, 260.0);
                    initDownlinkHeader(frame, off, 42, 2, 1, 3, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    // At scale=2.0: 600 * 2 * 0.5 = 600 px (300 logical), 260 * 2 * 0.5 = 260 px (130 logical).
                    assertEquals(600.0f, page2.getTranslationX(), 0.01f);
                    assertEquals(260.0f, sheet.getTranslationY(), 0.01f);
                    assertEquals(1, nav.focusRestoreCount);
                    assertEquals(1, sheet.focusRestoreCount);

                    host.destroyAllViews();
                    assertEquals(0, host.getActiveViewCount());
                } finally {
                    assertEquals(0, host.destroyHost());
                }
            });
        }
    }

    @Test
    public void endurance200RoundsRealViewsStaticLayoutJniAndZeroLeaks() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);
                stage.requestFocus();

                int[] jniBaseline = activity.uiHost.getJniDiagnostics();
                assertTrue("baseline live hosts must be >= 1", jniBaseline[0] >= 1);
                assertEquals("baseline weak global refs must match live hosts", jniBaseline[0], jniBaseline[1]);
                assertEquals("baseline JNI local refs must be 0", 0, jniBaseline[2]);

                int normalTeardowns = 0;
                int abruptTeardowns = 0;
                long startMs = SystemClock.elapsedRealtime();
                boolean bodyCompleted = false;

                try {
                    for (int round = 0; round < 200; round++) {
                        BasisUIHost host = new BasisUIHost(1, 1, 2.0, stage);
                        host.deterministicMeasure = false; // Real StaticLayout shaping & drawing.
                        host.enableSystemHaptics = false;
                        int inst = 0;
                        boolean disposed = false;

                        try {
                            boolean dark = (round & 1) == 1;
                            inst = host.mountEnduranceComposite(
                                    390.0, 700.0, dark, 20.0, 0.0, 16.0, 0.0);
                            assertTrue("round " + round + " mount failed", inst > 0);
                            host.setActiveInstance(inst);

                            assertEquals("round " + round + " initial tick", 1, host.tickInstance(inst));
                            assertTrue(host.stat(inst, BasisUIGeometry.STAT_ACTIVE_CALLBACKS) > 0);
                            assertEquals(1, host.stat(inst, BasisUIGeometry.STAT_ACTIVE_NAV_OVERLAYS));
                            assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_ACTIVE_CANVASES));
                            assertTrue(host.stat(inst, BasisUIGeometry.STAT_VL_MOUNTED_ROWS) <= 14);
                            assertTrue(host.getActiveViewCount() > 0);
                            assertEquals(host.getActiveViewCount(), countBasisNodeViewsInSubtree(stage));

                            BasisUIViews.ScrollNodeView vl =
                                    (BasisUIViews.ScrollNodeView)
                                            host.viewWithAccessibilityLabel("Endurance Virtual List");
                            BasisUIViews.ButtonNodeView cardBtn =
                                    (BasisUIViews.ButtonNodeView)
                                            host.viewWithAccessibilityLabel("Endurance Card Action");
                            BasisUIViews.EditTextNodeView row1In =
                                    (BasisUIViews.EditTextNodeView)
                                            host.viewWithAccessibilityLabel("Endurance Row Input 1");
                            assertNotNull(vl);
                            assertNotNull(cardBtn);
                            assertNotNull(row1In);

                            // Home interactions: card press + real EditText edit + 50,000-row scroll.
                            assertTrue(cardBtn.triggerPress());
                            assertTrue(row1In.getEditText().requestFocus());
                            InputConnection ic =
                                    row1In.getEditText().onCreateInputConnection(new EditorInfo());
                            assertNotNull(ic);
                            row1In.getEditText().setSelection(0, row1In.getEditText().getText().length());
                            assertTrue(ic.commitText("R" + round, 1));
                            host.synchronizeDirtyInputs(inst);
                            double scrollY = 600.0 + (double) (round % 20) * 120.0;
                            vl.setScrollOffset(0.0, scrollY, true, false);
                            assertEquals("round " + round + " home tick", 1, host.tickInstance(inst));
                            assertTrue(host.stat(inst, BasisUIGeometry.STAT_VL_MOUNTED_ROWS) <= 14);
                            int homeCallbacks = host.stat(inst, BasisUIGeometry.STAT_ACTIVE_CALLBACKS);
                            assertTrue(homeCallbacks > 0);

                            // Reject-next-frame + push detail page -> recovery mounts detail & @locus canvas.
                            BasisUIViews.ButtonNodeView pushBtn =
                                    (BasisUIViews.ButtonNodeView)
                                            host.viewWithAccessibilityLabel("Endurance Push Detail");
                            assertNotNull(pushBtn);
                            host.setRejectNextFrame(true);
                            assertTrue(pushBtn.triggerPress());
                            assertEquals("round " + round + " reject tick", 0, host.tickInstance(inst));
                            assertEquals(1, host.getRejectedFrames());
                            assertEquals("round " + round + " recovery tick", 1, host.tickInstance(inst));
                            assertEquals(1, host.stat(inst, BasisUIGeometry.STAT_ACTIVE_CANVASES));
                            assertEquals(2, host.stat(inst, BasisUIGeometry.STAT_ACTIVE_NAV_OVERLAYS));

                            // Open bottom sheet and invoke sheet button callback (with RC cycle bait).
                            BasisUIViews.ButtonNodeView openSheet =
                                    (BasisUIViews.ButtonNodeView)
                                            host.viewWithAccessibilityLabel("Endurance Open Sheet");
                            assertNotNull(openSheet);
                            assertTrue(openSheet.triggerPress());
                            assertEquals(1, host.tickInstance(inst));

                            BasisUIViews.ButtonNodeView sheetAct =
                                    (BasisUIViews.ButtonNodeView)
                                            host.viewWithAccessibilityLabel("Endurance Sheet Action");
                            assertNotNull(sheetAct);
                            assertTrue(sheetAct.triggerPress());
                            assertEquals(1, host.tickInstance(inst));

                            // Synchronous @locus canvas pointer capture + drag + dirty-rect redraw.
                            BasisUIViews.CanvasNodeView canvasView =
                                    (BasisUIViews.CanvasNodeView)
                                            host.viewWithAccessibilityLabel("Endurance Canvas");
                            assertNotNull(canvasView);
                            assertTrue(canvasView.hasBacking());
                            assertEquals(
                                    7,
                                    canvasView.dispatchSyncPointer(
                                            1, BasisUIGeometry.CANVAS_POINTER_DOWN, 40.0, 60.0));
                            assertEquals(
                                    7,
                                    canvasView.dispatchSyncPointer(
                                            1, BasisUIGeometry.CANVAS_POINTER_MOVE, 96.0, 60.0));
                            assertEquals(1, host.tickInstance(inst));

                            // Real StaticLayout draw pass with 0 re-shaping during draw.
                            if (round == 0 || round == 199 || (round % 20) == 0) {
                                Bitmap bmp = host.renderTreeForStaticLayoutVerification();
                                bmp.recycle();
                            }
                            assertTrue(host.getStaticLayoutDrawCount() > 0);
                            assertEquals(0, host.getReShapeDuringDrawCount());

                            // Alternate normal teardown (even rounds) and abrupt mid-sheet/mid-capture teardown (odd rounds).
                            if ((round % 2) == 0) {
                                assertTrue(
                                        canvasView.dispatchSyncPointer(
                                                        1, BasisUIGeometry.CANVAS_POINTER_UP, 96.0, 60.0)
                                                >= 1);
                                BasisUIViews.ButtonNodeView closeBtn =
                                        (BasisUIViews.ButtonNodeView)
                                                host.viewWithAccessibilityLabel("Endurance Sheet Close");
                                assertNotNull(closeBtn);
                                assertTrue(closeBtn.triggerPress());
                                assertEquals(1, host.tickInstance(inst));

                                BasisUIViews.ButtonNodeView popBtn =
                                        (BasisUIViews.ButtonNodeView)
                                                host.viewWithAccessibilityLabel("Endurance Pop Detail");
                                assertNotNull(popBtn);
                                assertTrue(popBtn.triggerPress());
                                assertEquals(1, host.tickInstance(inst));
                                assertEquals(0, host.stat(inst, BasisUIGeometry.STAT_ACTIVE_CANVASES));
                                assertEquals(1, host.stat(inst, BasisUIGeometry.STAT_ACTIVE_NAV_OVERLAYS));
                                assertEquals(
                                        homeCallbacks,
                                        host.stat(inst, BasisUIGeometry.STAT_ACTIVE_CALLBACKS));
                                normalTeardowns += 1;
                            } else {
                                assertEquals(
                                        7,
                                        canvasView.dispatchSyncPointer(
                                                1, BasisUIGeometry.CANVAS_POINTER_MOVE, 116.0, 60.0));
                                abruptTeardowns += 1;
                            }

                            // Strict cleanliness check: nativeDispose verifies is_clean() && is_strictly_clean()
                            // && 0 active views / canvases / nav overlays / callback slots.
                            assertEquals("round " + round + " dispose not strictly clean", 1, host.disposeInstance(inst));
                            disposed = true;

                            int[] poolStats = host.getPoolStats();
                            assertEquals("round " + round + " pool clean flag", 1, poolStats[0]);
                            assertEquals("round " + round + " pool active_count", 0, poolStats[1]);
                            assertEquals("round " + round + " pool violation_count", 0, poolStats[5]);
                            assertEquals("round " + round + " pool premature_release_count", 0, poolStats[6]);
                            assertTrue(host.isPoolClean());
                            assertEquals(0, host.getActiveViewCount());
                            assertEquals(0, countBasisNodeViewsInSubtree(stage));
                            assertEquals(0, host.getLiveStaticLayoutCount());
                            assertEquals(host.getStaticLayoutAllocCount(), host.getStaticLayoutReleaseCount());
                            assertEquals(host.getCanvasBackingAllocCount(), host.getCanvasBackingReleaseCount());
                            assertEquals(0, host.getActiveCanvasBackingCount());
                            assertEquals(0, host.getReShapeDuringDrawCount());
                        } finally {
                            if (inst > 0 && !disposed) {
                                host.disposeInstance(inst);
                            }
                            int leaked = host.destroyHost();
                            if (disposed) {
                                assertEquals("round " + round + " destroyHost pool leak", 0, leaked);
                            }
                        }

                        int[] jniAfter = activity.uiHost.getJniDiagnostics();
                        assertEquals("round " + round + " JNI live hosts delta", jniBaseline[0], jniAfter[0]);
                        assertEquals("round " + round + " JNI weak global refs delta", jniBaseline[1], jniAfter[1]);
                        assertEquals("round " + round + " JNI local refs leaked", 0, jniAfter[2]);
                    }

                    assertEquals(100, normalTeardowns);
                    assertEquals(100, abruptTeardowns);
                    int[] jniFinal = activity.uiHost.getJniDiagnostics();
                    int jniLeaks =
                            Math.abs(jniFinal[0] - jniBaseline[0])
                                    + Math.abs(jniFinal[1] - jniBaseline[1])
                                    + Math.abs(jniFinal[2]);
                    assertEquals(0, jniLeaks);

                    long elapsedMs = SystemClock.elapsedRealtime() - startMs;
                    Log.i(
                            LOG_TAG,
                            "BASIS_UI_ANDROID_ENDURANCE rounds=200 normal="
                                    + normalTeardowns
                                    + " abrupt="
                                    + abruptTeardowns
                                    + " jni_leaks="
                                    + jniLeaks
                                    + " elapsed_ms="
                                    + elapsedMs
                                    + " clean=1");
                    bodyCompleted = true;
                } finally {
                    activity.screen.removeView(stage);
                    int restored = activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE);
                    if (bodyCompleted) {
                        assertEquals(1, restored);
                    }
                }
            });
        }
    }

    @Test
    public void activityLaunchPreservesPreselectedDefaultRoot() {
        boolean bodyCompleted = false;
        boolean needRestore = false;
        try {
            try (ActivityScenario<BasisUIActivity> setup =
                    ActivityScenario.launch(BasisUIActivity.class)) {
                awaitMounted(setup);
                setup.onActivity(activity -> {
                    assertNotNull(activity.uiHost);
                    assertEquals(
                            1,
                            activity.uiHost.selectRoot(BasisUIGeometry.ROOT_NAV_CANVAS_GOLDEN));
                });
                needRestore = true;
            }
            try (ActivityScenario<BasisUIActivity> launched =
                    ActivityScenario.launch(BasisUIActivity.class)) {
                awaitMounted(launched);
                launched.onActivity(activity -> {
                    assertNotNull(activity.uiHost);
                    assertTrue(activity.instanceId > 0);
                    assertNotNull(
                            "BasisUIActivity should mount preselected NavCanvas root via mountDefaultRoot",
                            activity.uiHost.viewWithAccessibilityLabel("Main NavStack"));
                    assertNull(
                            "BasisUIActivity must not reset active_root to Showcase",
                            activity.uiHost.viewWithAccessibilityLabel("Counter Title"));
                    assertEquals(
                            1,
                            activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                });
                needRestore = false;
            }
            bodyCompleted = true;
        } finally {
            if (needRestore) {
                final boolean assertRestore = bodyCompleted;
                try (ActivityScenario<BasisUIActivity> restore =
                        ActivityScenario.launch(BasisUIActivity.class)) {
                    awaitMounted(restore);
                    restore.onActivity(activity -> {
                        int restored = activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE);
                        if (assertRestore) {
                            assertEquals(1, restored);
                        }
                    });
                }
            }
        }
    }

    @Test
    public void nonButtonBoxPointerEventsMotionEventAndContainerPassthrough() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            final BasisUIViews.RootContainerView[] stageHolder = new BasisUIViews.RootContainerView[1];
            final BasisUIHost[] hostHolder = new BasisUIHost[1];
            final RecordingHostSink spy = new RecordingHostSink(2.0);
            final long[] t0Holder = new long[1];

            try {
                scenario.onActivity(activity -> {
                    BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage);
                    BasisUIHost host = new BasisUIHost(51, 1, 2.0, stage);
                    stageHolder[0] = stage;
                    hostHolder[0] = host;

                    byte[] frame = new byte[2048];
                    // Negative control: unknown SetBoxStyle flag bit (64) MUST be rejected.
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_BOX);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendSetBoxStyle(
                            frame, off, 1, 0x2563ebff, BasisUIGeometry.A11Y_GROUP, "Bad", 64);
                    initDownlinkHeader(frame, off, 51, 1, 0, 3, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(0, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(0, host.getActiveViewCount());

                    // Frame 1: Stack(1) -> [Box(2, pointer_events=1), Box(3, pointer_events=0 overlapping on top), Button(4, pointer_events=1)]
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_STACK);
                    off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 3, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 4, BasisUIGeometry.VIEW_BUTTON);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendInsertChild(frame, off, 1, 2, 0);
                    off += appendInsertChild(frame, off, 1, 3, 1);
                    off += appendInsertChild(frame, off, 1, 4, 2);
                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 300.0, 200.0);
                    off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 200.0, 100.0);
                    off += appendSetLayoutFrame(frame, off, 3, 0.0, 0.0, 200.0, 100.0);
                    off += appendSetLayoutFrame(frame, off, 4, 0.0, 110.0, 200.0, 50.0);
                    off += appendSetBoxStyle(
                            frame, off, 1, 0, BasisUIGeometry.A11Y_GROUP, "RootStack", 0);
                    off += appendSetBoxStyle(
                            frame,
                            off,
                            2,
                            0x2563ebff,
                            BasisUIGeometry.A11Y_GROUP,
                            "PointerBox",
                            BasisUIGeometry.BOX_STYLE_FLAG_POINTER_EVENTS);
                    off += appendSetBoxStyle(
                            frame, off, 3, 0, BasisUIGeometry.A11Y_GROUP, "OverlayBox", 0);
                    off += appendSetBoxStyle(
                            frame,
                            off,
                            4,
                            0x16a34aff,
                            BasisUIGeometry.A11Y_BUTTON,
                            "PointerButton",
                            BasisUIGeometry.BOX_STYLE_FLAG_POINTER_EVENTS);
                    initDownlinkHeader(frame, off, 51, 1, 0, 16, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.NodeView stack = host.viewForId(1);
                    BasisUIViews.NodeView box2 = host.viewForId(2);
                    BasisUIViews.NodeView box3 = host.viewForId(3);
                    BasisUIViews.ButtonNodeView btn4 =
                            (BasisUIViews.ButtonNodeView) host.viewForId(4);
                    assertNotNull(stack);
                    assertNotNull(box2);
                    assertNotNull(box3);
                    assertNotNull(btn4);
                    assertFalse(stack.isPointerEventsEnabled());
                    assertTrue(box2.isPointerEventsEnabled());
                    assertFalse(box3.isPointerEventsEnabled());
                    assertTrue(btn4.isPointerEventsEnabled());

                    box2.hostSink = spy;
                    box3.hostSink = spy;
                    btn4.hostSink = spy;

                    // Real MotionEvent dispatched to stack at pixel (100, 60) = logical (50, 30):
                    // non-listening box3 on top passes through to pointer-listening box2 underneath!
                    long t0 = SystemClock.uptimeMillis();
                    t0Holder[0] = t0;
                    MotionEvent down = MotionEvent.obtain(t0, t0, MotionEvent.ACTION_DOWN, 100f, 60f, 0);
                    MotionEvent move = MotionEvent.obtain(t0, t0 + 10, MotionEvent.ACTION_MOVE, 110f, 70f, 0);
                    MotionEvent up = MotionEvent.obtain(t0, t0 + 20, MotionEvent.ACTION_UP, 120f, 80f, 0);
                    try {
                        assertTrue(stack.dispatchTouchEvent(down));
                        assertTrue(stack.dispatchTouchEvent(move));
                        assertTrue(stack.dispatchTouchEvent(up));
                    } finally {
                        down.recycle();
                        move.recycle();
                        up.recycle();
                    }

                    MotionEvent down2 = MotionEvent.obtain(t0 + 40, t0 + 40, MotionEvent.ACTION_DOWN, 80f, 40f, 0);
                    MotionEvent cancel2 = MotionEvent.obtain(t0 + 40, t0 + 50, MotionEvent.ACTION_CANCEL, 80f, 40f, 0);
                    try {
                        assertTrue(stack.dispatchTouchEvent(down2));
                        assertTrue(stack.dispatchTouchEvent(cancel2));
                    } finally {
                        down2.recycle();
                        cancel2.recycle();
                    }

                    assertEquals(4, spy.pointerEvents.size());
                    assertEquals("2:2:50.00:30.00", spy.pointerEvents.get(0));
                    assertEquals("2:3:60.00:40.00", spy.pointerEvents.get(1));
                    assertEquals("2:2:40.00:20.00", spy.pointerEvents.get(2));
                    assertEquals("2:4:40.00:20.00", spy.pointerEvents.get(3));
                    assertTrue(spy.pressViewIds.isEmpty());

                    // Button4 with pointerEventsEnabled=true emits DOWN/UP once each + 1 posted press (no double dispatch).
                    spy.reset();
                    MotionEvent bDown = MotionEvent.obtain(t0 + 80, t0 + 80, MotionEvent.ACTION_DOWN, 100f, 250f, 0);
                    MotionEvent bUp = MotionEvent.obtain(t0 + 80, t0 + 90, MotionEvent.ACTION_UP, 100f, 250f, 0);
                    try {
                        assertTrue(stack.dispatchTouchEvent(bDown));
                        assertTrue(stack.dispatchTouchEvent(bUp));
                    } finally {
                        bDown.recycle();
                        bUp.recycle();
                    }
                    assertEquals(2, spy.pointerEvents.size());
                    assertEquals("4:2:50.00:15.00", spy.pointerEvents.get(0));
                    assertEquals("4:3:50.00:15.00", spy.pointerEvents.get(1));
                });

                // Wait for Android View.onTouchEvent's posted PerformClick runnable on main Looper.
                long deadline = SystemClock.uptimeMillis() + 3000L;
                int[] pressCount = { 0 };
                do {
                    scenario.onActivity(activity -> pressCount[0] = spy.pressViewIds.size());
                    if (pressCount[0] >= 1) {
                        break;
                    }
                    SystemClock.sleep(16);
                } while (SystemClock.uptimeMillis() < deadline);

                scenario.onActivity(activity -> {
                    BasisUIHost host = hostHolder[0];
                    BasisUIViews.NodeView stack = host.viewForId(1);
                    BasisUIViews.NodeView box2 = host.viewForId(2);
                    BasisUIViews.NodeView box3 = host.viewForId(3);
                    BasisUIViews.ButtonNodeView btn4 =
                            (BasisUIViews.ButtonNodeView) host.viewForId(4);
                    assertEquals(1, spy.pressViewIds.size());
                    assertEquals(Integer.valueOf(4), spy.pressViewIds.get(0));

                    // Frame 2: Toggle pointer_events OFF on box2 -> complete passthrough (dispatchTouchEvent == false).
                    box2.hostSink = host;
                    box3.hostSink = host;
                    btn4.hostSink = host;
                    byte[] frame = new byte[512];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetBoxStyle(
                            frame, off, 2, 0x2563ebff, BasisUIGeometry.A11Y_GROUP, "PointerBox", 0);
                    initDownlinkHeader(frame, off, 51, 2, 1, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertFalse(box2.isPointerEventsEnabled());

                    spy.reset();
                    box2.hostSink = spy;
                    long t1 = t0Holder[0] + 120;
                    MotionEvent passDown = MotionEvent.obtain(t1, t1, MotionEvent.ACTION_DOWN, 100f, 60f, 0);
                    try {
                        assertFalse(stack.dispatchTouchEvent(passDown));
                    } finally {
                        passDown.recycle();
                    }
                    assertTrue(spy.pointerEvents.isEmpty());

                    box2.hostSink = host;
                    host.destroyAllViews();
                    assertEquals(0, host.getActiveViewCount());
                });
            } finally {
                scenario.onActivity(activity -> {
                    if (hostHolder[0] != null) {
                        assertEquals(0, hostHolder[0].destroyHost());
                        hostHolder[0] = null;
                    }
                    if (stageHolder[0] != null && stageHolder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stageHolder[0].getParent()).removeView(stageHolder[0]);
                    }
                });
            }
        }
    }

    @Test
    public void scrollNodeViewHorizontalTouchDraggingDisabledAxisLockAndClamping() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);
                BasisUIHost host = new BasisUIHost(52, 1, 2.0, stage);

                try {
                    byte[] frame = new byte[2048];
                    // Frame 1: Horizontal-only ScrollNodeView (viewport 300x200 = 600x400px, content 1000x800 = 2000x1600px).
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_COLUMN);
                    off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_SCROLL_VIEW);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendInsertChild(frame, off, 1, 2, 0);
                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 300.0, 200.0);
                    off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 300.0, 200.0);
                    off += appendSetScrollProps(
                            frame,
                            off,
                            2,
                            BasisUIGeometry.SCROLL_FLAG_APPLY_OFFSET_CORRECTION
                                    | BasisUIGeometry.SCROLL_FLAG_HORIZONTAL_ENABLED,
                            1000.0,
                            800.0,
                            120.0,
                            90.0);
                    initDownlinkHeader(frame, off, 52, 1, 0, 7, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.ScrollNodeView sv =
                            (BasisUIViews.ScrollNodeView) host.viewForId(2);
                    assertNotNull(sv);
                    // Preserve ScrollView return type contract (D-02).
                    ScrollView inner = sv.getInnerScrollView();
                    assertNotNull(inner);
                    // Horizontal enabled -> x=240px (120 logical); vertical disabled -> y locked to 0!
                    assertEquals(240, inner.getScrollX());
                    assertEquals(0, inner.getScrollY());

                    RecordingHostSink spy = new RecordingHostSink(2.0);
                    sv.hostSink = spy;

                    // Native horizontal touch drag via real MotionEvent: drag left 200px & up 80px ->
                    // X advances by 200px to 440px (220 logical), disabled Y stays 0px!
                    int eventsBeforeDrag = sv.getScrollEventCount();
                    long t0 = SystemClock.uptimeMillis();
                    MotionEvent down = MotionEvent.obtain(t0, t0, MotionEvent.ACTION_DOWN, 400f, 200f, 0);
                    MotionEvent move = MotionEvent.obtain(t0, t0 + 16, MotionEvent.ACTION_MOVE, 200f, 120f, 0);
                    MotionEvent up = MotionEvent.obtain(t0, t0 + 32, MotionEvent.ACTION_UP, 200f, 120f, 0);
                    try {
                        assertTrue(sv.dispatchTouchEvent(down));
                        assertTrue(sv.dispatchTouchEvent(move));
                        assertTrue(sv.dispatchTouchEvent(up));
                    } finally {
                        down.recycle();
                        move.recycle();
                        up.recycle();
                    }
                    assertEquals(440, inner.getScrollX());
                    assertEquals(0, inner.getScrollY());
                    assertTrue(sv.getScrollEventCount() > eventsBeforeDrag);
                    assertEquals("2:220.00:0.00", spy.scrollEvents.get(spy.scrollEvents.size() - 1));

                    // Canvas preemption must block horizontal touch dragging.
                    sv.setCanvasPreemptingScroll(true);
                    MotionEvent pDown = MotionEvent.obtain(t0 + 60, t0 + 60, MotionEvent.ACTION_DOWN, 400f, 200f, 0);
                    MotionEvent pMove = MotionEvent.obtain(t0 + 60, t0 + 76, MotionEvent.ACTION_MOVE, 200f, 200f, 0);
                    MotionEvent pUp = MotionEvent.obtain(t0 + 60, t0 + 92, MotionEvent.ACTION_UP, 200f, 200f, 0);
                    try {
                        sv.dispatchTouchEvent(pDown);
                        sv.dispatchTouchEvent(pMove);
                        sv.dispatchTouchEvent(pUp);
                    } finally {
                        pDown.recycle();
                        pMove.recycle();
                        pUp.recycle();
                    }
                    assertEquals(440, inner.getScrollX());
                    sv.setCanvasPreemptingScroll(false);

                    // Frame 2: Out-of-bounds SetScrollProps correction clamps X to max (1000-300=700 logical = 1400px) & Y=0.
                    sv.hostSink = host;
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetScrollProps(
                            frame,
                            off,
                            2,
                            BasisUIGeometry.SCROLL_FLAG_APPLY_OFFSET_CORRECTION
                                    | BasisUIGeometry.SCROLL_FLAG_HORIZONTAL_ENABLED,
                            1000.0,
                            800.0,
                            9999.0,
                            500.0);
                    initDownlinkHeader(frame, off, 52, 2, 1, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(1400, inner.getScrollX());
                    assertEquals(0, inner.getScrollY());

                    // Frame 3: Switch to Vertical-only WITHOUT APPLY_OFFSET_CORRECTION -> disabled X resets to 0!
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetScrollProps(
                            frame,
                            off,
                            2,
                            BasisUIGeometry.SCROLL_FLAG_VERTICAL_ENABLED,
                            1000.0,
                            800.0,
                            0.0,
                            0.0);
                    initDownlinkHeader(frame, off, 52, 3, 2, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(0, inner.getScrollX());
                    assertEquals(0, inner.getScrollY());

                    // Out-of-bounds setScrollOffset in vertical-only clamps X=0, Y=max (800-200=600 logical = 1200px).
                    sv.hostSink = spy;
                    spy.reset();
                    sv.setScrollOffset(250.0, 9999.0, false, false);
                    assertEquals(0, inner.getScrollX());
                    assertEquals(1200, inner.getScrollY());
                    assertEquals("2:0.00:600.00", spy.scrollEvents.get(spy.scrollEvents.size() - 1));

                    sv.hostSink = host;
                    host.destroyAllViews();
                    assertEquals(0, host.getActiveViewCount());
                } finally {
                    assertEquals(0, host.destroyHost());
                    activity.screen.removeView(stage);
                }
            });
        }
    }

    @Test
    public void focusFailureAndFullSyncCorrectionUnpinsVirtualListRow() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            final BasisUIViews.RootContainerView[] stageHolder = new BasisUIViews.RootContainerView[1];
            final BasisUIHost[] hostHolder = new BasisUIHost[1];
            final int[] instHolder = new int[1];

            try {
                // Part A1: Real MoonBit ROOT_LIST_EDITOR_GOLDEN end-to-end (manual tick mode).
                scenario.onActivity(activity -> {
                    BasisUIViews.RootContainerView stage1 = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage1);
                    BasisUIHost host1 = new BasisUIHost(1, 1, 2.0, stage1);
                    host1.deterministicMeasure = true;
                    stageHolder[0] = stage1;
                    hostHolder[0] = host1;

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
                    instHolder[0] = inst;
                    host1.setActiveInstance(inst);
                    assertEquals(1, host1.tickInstance(inst));

                    BasisUIViews.ScrollNodeView vl =
                            (BasisUIViews.ScrollNodeView)
                                    host1.viewWithAccessibilityLabel("Main Virtual List");
                    BasisUIViews.EditTextNodeView inp1 =
                            (BasisUIViews.EditTextNodeView)
                                    host1.viewWithAccessibilityLabel("Input 1");
                    assertNotNull(vl);
                    assertNotNull(inp1);
                    assertTrue(inp1.getEditText().requestFocus());
                    host1.synchronizeDirtyInputs(inst);
                    assertEquals(1, host1.tickInstance(inst));

                    vl.setScrollOffset(0.0, 2000.0, true, false);
                    assertEquals(1, host1.tickInstance(inst));
                    assertEquals(1, host1.stat(inst, BasisUIGeometry.STAT_VL_PINNED_ROWS));

                    // Reconnect to hostGen=2 on focus-blocked stage2 (requestFocus genuinely fails on Android
                    // via FOCUS_BLOCK_DESCENDANTS without marking stage2 as an isolated NodeView):
                    // host2 emits TextInputFocus(false) during FLAG_FULL_SYNC -> next tick unpins row!
                    assertEquals(
                            1,
                            host1.reconnectInstance(
                                    inst, 2, 390.0, 600.0, 2.0, false, 0.0, 0.0, 0.0, 0.0));
                    assertTrue(host1.isPoolClean());
                    assertEquals(0, host1.destroyHost());
                    activity.screen.removeView(stage1);
                    stageHolder[0] = null;
                    hostHolder[0] = null;

                    BasisUIViews.RootContainerView stage2 = new BasisUIViews.RootContainerView(activity);
                    stage2.setDescendantFocusability(ViewGroup.FOCUS_BLOCK_DESCENDANTS);
                    BasisUIHost host2 = new BasisUIHost(2, 5000, 2.0, stage2);
                    host2.deterministicMeasure = true;
                    host2.setActiveInstance(inst);
                    stageHolder[0] = stage2;
                    hostHolder[0] = host2;

                    assertEquals(1, host2.stat(inst, BasisUIGeometry.STAT_VL_PINNED_ROWS));
                    assertEquals(1, host2.tickInstance(inst));
                    BasisUIViews.EditTextNodeView inp1After =
                            (BasisUIViews.EditTextNodeView)
                                    host2.viewWithAccessibilityLabel("Input 1");
                    assertNotNull(inp1After);
                    assertFalse(inp1After.isInIsolatedSubtree());
                    assertFalse(inp1After.getEditText().isFocused());
                    assertEquals(1, inp1After.getFocusCorrectionCount());
                    assertEquals(1, host2.stat(inst, BasisUIGeometry.STAT_VL_PINNED_ROWS));

                    assertEquals(1, host2.tickInstance(inst));
                    assertEquals(0, host2.stat(inst, BasisUIGeometry.STAT_VL_PINNED_ROWS));

                    // Part A2 (N-01): Unblock & attach stage2, focus, scroll to pin, reconnect to
                    // focus-blocked stage3 with autoFlushInteractiveEvents=true -> auto-unpins row!
                    stage2.setDescendantFocusability(ViewGroup.FOCUS_BEFORE_DESCENDANTS);
                    activity.screen.addView(stage2);
                    BasisUIViews.ScrollNodeView vl2 =
                            (BasisUIViews.ScrollNodeView)
                                    host2.viewWithAccessibilityLabel("Main Virtual List");
                    assertNotNull(vl2);
                    vl2.setScrollOffset(0.0, 0.0, false, false);
                    assertEquals(1, host2.tickInstance(inst));
                    BasisUIViews.EditTextNodeView inp1Again =
                            (BasisUIViews.EditTextNodeView)
                                    host2.viewWithAccessibilityLabel("Input 1");
                    assertNotNull(inp1Again);
                    assertTrue(inp1Again.getEditText().requestFocus());
                    host2.synchronizeDirtyInputs(inst);
                    assertEquals(1, host2.tickInstance(inst));
                    vl2.setScrollOffset(0.0, 2000.0, true, false);
                    assertEquals(1, host2.tickInstance(inst));
                    assertEquals(1, host2.stat(inst, BasisUIGeometry.STAT_VL_PINNED_ROWS));

                    assertEquals(
                            1,
                            host2.reconnectInstance(
                                    inst, 3, 390.0, 600.0, 2.0, false, 0.0, 0.0, 0.0, 0.0));
                    assertTrue(host2.isPoolClean());
                    assertEquals(0, host2.destroyHost());
                    activity.screen.removeView(stage2);
                    stageHolder[0] = null;
                    hostHolder[0] = null;

                    BasisUIViews.RootContainerView stage3 = new BasisUIViews.RootContainerView(activity);
                    stage3.setDescendantFocusability(ViewGroup.FOCUS_BLOCK_DESCENDANTS);
                    BasisUIHost host3 = new BasisUIHost(3, 9000, 2.0, stage3);
                    host3.deterministicMeasure = true;
                    host3.setActiveInstance(inst);
                    host3.autoFlushInteractiveEvents = true;
                    stageHolder[0] = stage3;
                    hostHolder[0] = host3;

                    assertEquals(1, host3.tickInstance(inst));
                });

                // Wait for autoFlushInteractiveEvents mainHandler runnable to unpin row automatically.
                long deadline = SystemClock.uptimeMillis() + 3000L;
                int[] pinnedBox = { -1 };
                do {
                    scenario.onActivity(activity -> {
                        BasisUIHost host = hostHolder[0];
                        int inst = instHolder[0];
                        pinnedBox[0] = host.stat(inst, BasisUIGeometry.STAT_VL_PINNED_ROWS);
                    });
                    if (pinnedBox[0] == 0) {
                        break;
                    }
                    SystemClock.sleep(16);
                } while (SystemClock.uptimeMillis() < deadline);
                assertEquals(0, pinnedBox[0]);

                // Part B: Non-editable wantFocused=true emits correction; isolated subtree NEVER emits correction.
                scenario.onActivity(activity -> {
                    BasisUIHost host = hostHolder[0];
                    int inst = instHolder[0];
                    host.autoFlushInteractiveEvents = false;
                    assertEquals(1, host.disposeInstance(inst));
                    assertTrue(host.isPoolClean());
                    instHolder[0] = 0;

                    BasisUIViews.RootContainerView stageB = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stageB);
                    BasisUIHost hostB = new BasisUIHost(53, 1, 2.0, stageB);
                    try {
                        byte[] frame = new byte[2048];
                        // Frame 1: Non-isolated, editable=false, wantFocused=true -> requestFocus fails -> focusCorrectionCount=1.
                        int off = BasisUIGeometry.HEADER_BYTES;
                        off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_STACK);
                        off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_BOX);
                        off += appendCreateView(frame, off, 3, BasisUIGeometry.VIEW_TEXT_FIELD);
                        off += appendCreateView(frame, off, 4, BasisUIGeometry.VIEW_BOTTOM_SHEET);
                        off += appendInsertChild(frame, off, 0, 1, 0);
                        off += appendInsertChild(frame, off, 1, 2, 0);
                        off += appendInsertChild(frame, off, 2, 3, 0);
                        off += appendInsertChild(frame, off, 1, 4, 1);
                        off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 390.0, 600.0);
                        off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 390.0, 600.0);
                        off += appendSetLayoutFrame(frame, off, 3, 12.0, 20.0, 360.0, 36.0);
                        off += appendSetLayoutFrame(frame, off, 4, 0.0, 300.0, 390.0, 300.0);
                        off += appendSetTextInputProps(
                                frame,
                                off,
                                3,
                                0,
                                0,
                                0,
                                -1,
                                -1,
                                BasisUIGeometry.TEXT_INPUT_FLAG_FOCUSED
                                        | BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION,
                                BasisUIGeometry.AUTOFILL_NONE,
                                "locked",
                                "Disabled");
                        off += appendSetNavOverlayProps(frame, off, 4, 0, 0, 0, 0.0);
                        initDownlinkHeader(frame, off, 53, 1, 0, 14, BasisUIGeometry.FLAG_FULL_SYNC);
                        assertEquals(1, hostB.submitFrame(Arrays.copyOf(frame, off)));
                        BasisUIViews.EditTextNodeView tfNonIso =
                                (BasisUIViews.EditTextNodeView) hostB.viewForId(3);
                        assertNotNull(tfNonIso);
                        assertFalse(tfNonIso.getEditText().isFocused());
                        assertEquals(1, tfNonIso.getFocusCorrectionCount());

                        // Frame 2 (FULL_SYNC): Same non-editable TextField(3) with wantFocused=true,
                        // BUT BottomSheet(4) opens & isolates Box(2) in same frame -> 0 correction, focused=true preserved!
                        off = BasisUIGeometry.HEADER_BYTES;
                        off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_STACK);
                        off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_BOX);
                        off += appendCreateView(frame, off, 3, BasisUIGeometry.VIEW_TEXT_FIELD);
                        off += appendCreateView(frame, off, 4, BasisUIGeometry.VIEW_BOTTOM_SHEET);
                        off += appendInsertChild(frame, off, 0, 1, 0);
                        off += appendInsertChild(frame, off, 1, 2, 0);
                        off += appendInsertChild(frame, off, 2, 3, 0);
                        off += appendInsertChild(frame, off, 1, 4, 1);
                        off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 390.0, 600.0);
                        off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 390.0, 600.0);
                        off += appendSetLayoutFrame(frame, off, 3, 12.0, 20.0, 360.0, 36.0);
                        off += appendSetLayoutFrame(frame, off, 4, 0.0, 300.0, 390.0, 300.0);
                        off += appendSetTextInputProps(
                                frame,
                                off,
                                3,
                                0,
                                0,
                                0,
                                -1,
                                -1,
                                BasisUIGeometry.TEXT_INPUT_FLAG_FOCUSED
                                        | BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION,
                                BasisUIGeometry.AUTOFILL_NONE,
                                "locked",
                                "Disabled");
                        off += appendSetNavOverlayProps(
                                frame,
                                off,
                                4,
                                0,
                                0,
                                BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                        | BasisUIGeometry.NAV_FLAG_SHEET_OPEN,
                                0.0);
                        initDownlinkHeader(frame, off, 53, 2, 0, 14, BasisUIGeometry.FLAG_FULL_SYNC);
                        assertEquals(1, hostB.submitFrame(Arrays.copyOf(frame, off)));
                        BasisUIViews.EditTextNodeView tfIso =
                                (BasisUIViews.EditTextNodeView) hostB.viewForId(3);
                        assertNotNull(tfIso);
                        assertEquals(0, tfIso.getFocusCorrectionCount());
                        assertTrue(tfIso.captureLiveSnapshot().focused);

                        hostB.destroyAllViews();
                        assertEquals(0, hostB.getActiveViewCount());
                    } finally {
                        assertEquals(0, hostB.destroyHost());
                        activity.screen.removeView(stageB);
                    }
                });
            } finally {
                scenario.onActivity(activity -> {
                    BasisUIHost host = hostHolder[0];
                    if (host != null) {
                        if (instHolder[0] > 0) {
                            host.disposeInstance(instHolder[0]);
                            instHolder[0] = 0;
                        }
                        assertEquals(0, host.destroyHost());
                        hostHolder[0] = null;
                    }
                    BasisUIViews.RootContainerView stage = stageHolder[0];
                    if (stage != null && stage.getParent() instanceof ViewGroup) {
                        ((ViewGroup) stage.getParent()).removeView(stage);
                    }
                    assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                });
            }
        }
    }

    @Test
    public void a11yIsolationBlocksTouchFocusAndReleasesActiveEditTextWithRestore() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);
                BasisUIHost host = new BasisUIHost(61, 1, 2.0, stage);
                try {
                    byte[] frame = new byte[2048];
                    // Part A: BottomSheet isolation blocks touch dispatch, sets FOCUS_BLOCK_DESCENDANTS,
                    // releases active EditText focus while preserving logical focused=true + selection,
                    // then restores on close with RESTORE_FOCUS.
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_STACK);
                    off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 3, BasisUIGeometry.VIEW_TEXT_FIELD);
                    off += appendCreateView(frame, off, 4, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 5, BasisUIGeometry.VIEW_BOTTOM_SHEET);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendInsertChild(frame, off, 1, 2, 0);
                    off += appendInsertChild(frame, off, 2, 3, 0);
                    off += appendInsertChild(frame, off, 2, 4, 1);
                    off += appendInsertChild(frame, off, 1, 5, 1);
                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 3, 12.0, 20.0, 360.0, 36.0);
                    off += appendSetLayoutFrame(frame, off, 4, 12.0, 80.0, 200.0, 50.0);
                    off += appendSetLayoutFrame(frame, off, 5, 0.0, 300.0, 390.0, 300.0);
                    off += appendSetBoxStyle(
                            frame,
                            off,
                            4,
                            0x3b82f6ff,
                            BasisUIGeometry.A11Y_GROUP,
                            "BG Pointer Box",
                            BasisUIGeometry.BOX_STYLE_FLAG_POINTER_EVENTS);
                    off += appendSetTextInputProps(
                            frame,
                            off,
                            3,
                            0,
                            1,
                            4,
                            -1,
                            -1,
                            BasisUIGeometry.TEXT_INPUT_FLAG_FOCUSED
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE,
                            BasisUIGeometry.AUTOFILL_NONE,
                            "hello",
                            "Type");
                    off += appendSetNavOverlayProps(frame, off, 5, 0, 0, 0, 0.0);
                    initDownlinkHeader(frame, off, 61, 1, 0, 18, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.NodeView bgBox = host.viewForId(2);
                    BasisUIViews.EditTextNodeView tf = (BasisUIViews.EditTextNodeView) host.viewForId(3);
                    assertNotNull(bgBox);
                    assertNotNull(tf);
                    assertFalse(bgBox.isA11yIsolated());
                    assertEquals(ViewGroup.FOCUS_AFTER_DESCENDANTS, bgBox.getDescendantFocusability());
                    assertTrue(tf.getEditText().isFocused());
                    BasisUIViews.TextInputSnapshot preSnap = tf.captureLiveSnapshot();
                    assertTrue(preSnap.focused);
                    assertEquals(1, preSnap.selStart);
                    assertEquals(4, preSnap.selEnd);

                    long downTime = SystemClock.uptimeMillis();
                    MotionEvent preTouch =
                            MotionEvent.obtain(downTime, downTime, MotionEvent.ACTION_DOWN, 100f, 200f, 0);
                    try {
                        assertTrue(bgBox.dispatchTouchEvent(preTouch));
                    } finally {
                        preTouch.recycle();
                    }

                    // Frame 2: Open BottomSheet -> background touch blocked, FOCUS_BLOCK_DESCENDANTS,
                    // active EditText focus released while preserving logical focused=true + selection.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame,
                            off,
                            5,
                            0,
                            0,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                    | BasisUIGeometry.NAV_FLAG_SHEET_OPEN,
                            0.0);
                    initDownlinkHeader(frame, off, 61, 2, 1, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    assertTrue(bgBox.isA11yIsolated());
                    assertEquals(ViewGroup.FOCUS_BLOCK_DESCENDANTS, bgBox.getDescendantFocusability());
                    MotionEvent isoTouch =
                            MotionEvent.obtain(downTime + 10, downTime + 10, MotionEvent.ACTION_DOWN, 100f, 200f, 0);
                    try {
                        assertFalse(bgBox.dispatchTouchEvent(isoTouch));
                    } finally {
                        isoTouch.recycle();
                    }
                    assertFalse(tf.getEditText().isFocused());
                    assertFalse(tf.getEditText().requestFocus());
                    assertFalse(tf.getEditText().isFocused());
                    BasisUIViews.TextInputSnapshot isoSnap = tf.captureLiveSnapshot();
                    assertTrue(isoSnap.focused);
                    assertEquals(1, isoSnap.selStart);
                    assertEquals(4, isoSnap.selEnd);

                    // Frame 3: Close BottomSheet with RESTORE_FOCUS -> touch, focusability, and EditText focus restored.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame, off, 5, 0, 0, BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS, 0.0);
                    initDownlinkHeader(frame, off, 61, 3, 2, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    assertFalse(bgBox.isA11yIsolated());
                    assertEquals(ViewGroup.FOCUS_AFTER_DESCENDANTS, bgBox.getDescendantFocusability());
                    assertTrue(tf.getEditText().isFocused());
                    BasisUIViews.TextInputSnapshot postSnap = tf.captureLiveSnapshot();
                    assertTrue(postSnap.focused);
                    assertEquals(1, postSnap.selStart);
                    assertEquals(4, postSnap.selEnd);

                    // Part B: NavigationStack pushing page 2 isolates page 1 and releases EditText focus,
                    // popping back with RESTORE_FOCUS restores native EditText focus.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 20, BasisUIGeometry.VIEW_NAVIGATION_STACK);
                    off += appendCreateView(frame, off, 21, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 22, BasisUIGeometry.VIEW_TEXT_FIELD);
                    off += appendCreateView(frame, off, 23, BasisUIGeometry.VIEW_BOX);
                    off += appendInsertChild(frame, off, 0, 20, 0);
                    off += appendInsertChild(frame, off, 20, 21, 0);
                    off += appendInsertChild(frame, off, 21, 22, 0);
                    off += appendSetLayoutFrame(frame, off, 20, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 21, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 22, 12.0, 20.0, 360.0, 36.0);
                    off += appendSetLayoutFrame(frame, off, 23, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetTextInputProps(
                            frame,
                            off,
                            22,
                            0,
                            2,
                            5,
                            -1,
                            -1,
                            BasisUIGeometry.TEXT_INPUT_FLAG_FOCUSED
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE,
                            BasisUIGeometry.AUTOFILL_NONE,
                            "world",
                            "Nav");
                    off += appendSetNavOverlayProps(
                            frame, off, 20, 21, 0, BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE, 0.0);
                    initDownlinkHeader(frame, off, 61, 4, 0, 13, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.NodeView page1 = host.viewForId(21);
                    BasisUIViews.EditTextNodeView navTf =
                            (BasisUIViews.EditTextNodeView) host.viewForId(22);
                    assertFalse(page1.isA11yIsolated());
                    assertTrue(navTf.getEditText().isFocused());

                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendInsertChild(frame, off, 20, 23, 1);
                    off += appendSetNavOverlayProps(
                            frame, off, 20, 23, 0, BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE, 0.0);
                    initDownlinkHeader(frame, off, 61, 5, 4, 2, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertTrue(page1.isA11yIsolated());
                    assertEquals(ViewGroup.FOCUS_BLOCK_DESCENDANTS, page1.getDescendantFocusability());
                    assertFalse(navTf.getEditText().isFocused());
                    assertTrue(navTf.captureLiveSnapshot().focused);

                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendRemoveChild(frame, off, 20, 23);
                    off += appendSetNavOverlayProps(
                            frame,
                            off,
                            20,
                            21,
                            0,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                    | BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS,
                            0.0);
                    initDownlinkHeader(frame, off, 61, 6, 5, 2, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertFalse(page1.isA11yIsolated());
                    assertEquals(ViewGroup.FOCUS_AFTER_DESCENDANTS, page1.getDescendantFocusability());
                    assertTrue(navTf.getEditText().isFocused());

                    host.destroyAllViews();
                    assertEquals(0, host.getActiveViewCount());
                } finally {
                    assertEquals(0, host.destroyHost());
                    activity.screen.removeView(stage);
                }
            });
        }
    }

    @Test
    public void predictiveBackCallbackRegistersOnDemandAndFiltersIsolatedAndRootTargets() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                // On initial Showcase launch (no open sheet, no poppable NavStack), callback is NOT registered.
                assertNull(BasisUIActivity.findInteractiveBackTarget(activity.rootContainer));
                assertFalse(activity.isPredictiveBackRegistered());

                BasisUIHost host = activity.uiHost;
                assertNotNull(host);
                host.autoFlushInteractiveEvents = false;
                int hostGen = host.getHostGen();
                int seq = host.getLastSeq();
                byte[] frame = new byte[2048];

                // Frame 1: Root Stack(1) -> [NavStack(2, depth=1) -> Page1(3), closed BottomSheet(4)].
                int off = BasisUIGeometry.HEADER_BYTES;
                off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_STACK);
                off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_NAVIGATION_STACK);
                off += appendCreateView(frame, off, 3, BasisUIGeometry.VIEW_BOX);
                off += appendCreateView(frame, off, 4, BasisUIGeometry.VIEW_BOTTOM_SHEET);
                off += appendInsertChild(frame, off, 0, 1, 0);
                off += appendInsertChild(frame, off, 1, 2, 0);
                off += appendInsertChild(frame, off, 2, 3, 0);
                off += appendInsertChild(frame, off, 1, 4, 1);
                off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 390.0, 600.0);
                off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 390.0, 600.0);
                off += appendSetLayoutFrame(frame, off, 3, 0.0, 0.0, 390.0, 600.0);
                off += appendSetLayoutFrame(frame, off, 4, 0.0, 300.0, 390.0, 300.0);
                off += appendSetNavOverlayProps(
                        frame, off, 2, 3, 0, BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE, 0.0);
                off += appendSetNavOverlayProps(frame, off, 4, 0, 0, 0, 0.0);
                seq += 1;
                initDownlinkHeader(frame, off, hostGen, seq, 0, 14, BasisUIGeometry.FLAG_FULL_SYNC);
                assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                BasisUIViews.NavStackNodeView outerNav =
                        (BasisUIViews.NavStackNodeView) host.viewForId(2);
                BasisUIViews.BottomSheetNodeView sheet =
                        (BasisUIViews.BottomSheetNodeView) host.viewForId(4);
                assertNotNull(outerNav);
                assertNotNull(sheet);
                assertFalse(outerNav.canPop());
                assertFalse(sheet.isSheetOpen());
                assertNull(BasisUIActivity.findInteractiveBackTarget(activity.rootContainer));
                assertFalse(activity.isPredictiveBackRegistered());

                // Frame 2: Push Page2(5) onto NavStack(2) -> depth=2 (canPop=true) -> callback registered!
                off = BasisUIGeometry.HEADER_BYTES;
                off += appendCreateView(frame, off, 5, BasisUIGeometry.VIEW_BOX);
                off += appendInsertChild(frame, off, 2, 5, 1);
                off += appendSetLayoutFrame(frame, off, 5, 0.0, 0.0, 390.0, 600.0);
                off += appendSetNavOverlayProps(
                        frame, off, 2, 5, 0, BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE, 0.0);
                seq += 1;
                initDownlinkHeader(frame, off, hostGen, seq, seq - 1, 4, 0);
                assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                assertTrue(outerNav.canPop());
                assertSame(outerNav, BasisUIActivity.findInteractiveBackTarget(activity.rootContainer));
                if (Build.VERSION.SDK_INT >= 34) {
                    assertTrue(activity.isPredictiveBackRegistered());
                }

                // Frame 3: Add a poppable inner NavStack(6, depth=2) inside ISOLATED lower Page1(3):
                // findInteractiveBackTarget MUST skip isolated Page1(3) and keep outerNav(2)!
                off = BasisUIGeometry.HEADER_BYTES;
                off += appendCreateView(frame, off, 6, BasisUIGeometry.VIEW_NAVIGATION_STACK);
                off += appendCreateView(frame, off, 7, BasisUIGeometry.VIEW_BOX);
                off += appendCreateView(frame, off, 8, BasisUIGeometry.VIEW_BOX);
                off += appendInsertChild(frame, off, 3, 6, 0);
                off += appendInsertChild(frame, off, 6, 7, 0);
                off += appendInsertChild(frame, off, 6, 8, 1);
                off += appendSetNavOverlayProps(
                        frame, off, 6, 8, 0, BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE, 0.0);
                seq += 1;
                initDownlinkHeader(frame, off, hostGen, seq, seq - 1, 7, 0);
                assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                BasisUIViews.NodeView page1 = host.viewForId(3);
                BasisUIViews.NavStackNodeView innerNav =
                        (BasisUIViews.NavStackNodeView) host.viewForId(6);
                assertTrue(page1.isA11yIsolated());
                assertTrue(innerNav.canPop());
                assertSame(outerNav, BasisUIActivity.findInteractiveBackTarget(activity.rootContainer));

                // Frame 4: Open BottomSheet(4) -> isolates outerNav(2), selects sheet(4), stays registered!
                off = BasisUIGeometry.HEADER_BYTES;
                off += appendSetNavOverlayProps(
                        frame,
                        off,
                        4,
                        0,
                        0,
                        BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                | BasisUIGeometry.NAV_FLAG_SHEET_OPEN,
                        0.0);
                seq += 1;
                initDownlinkHeader(frame, off, hostGen, seq, seq - 1, 1, 0);
                assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                assertTrue(outerNav.isA11yIsolated());
                assertSame(sheet, BasisUIActivity.findInteractiveBackTarget(activity.rootContainer));
                if (Build.VERSION.SDK_INT >= 34) {
                    assertTrue(activity.isPredictiveBackRegistered());
                }

                // Frame 5: Close BottomSheet(4), remove isolated innerNav(6), and pop Page2(5) back to root:
                // target becomes null and OnBackAnimationCallback automatically unregisters!
                off = BasisUIGeometry.HEADER_BYTES;
                off += appendRemoveChild(frame, off, 3, 6);
                off += appendRemoveChild(frame, off, 2, 5);
                off += appendSetNavOverlayProps(
                        frame, off, 4, 0, 0, BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS, 0.0);
                off += appendSetNavOverlayProps(
                        frame,
                        off,
                        2,
                        3,
                        0,
                        BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                | BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS,
                        0.0);
                seq += 1;
                initDownlinkHeader(frame, off, hostGen, seq, seq - 1, 4, 0);
                assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                assertFalse(outerNav.canPop());
                assertFalse(sheet.isSheetOpen());
                assertNull(BasisUIActivity.findInteractiveBackTarget(activity.rootContainer));
                assertFalse(activity.isPredictiveBackRegistered());
                assertTrue(activity.closeHost());
                assertFalse(activity.isPredictiveBackRegistered());
            });
        }
    }

    @Test
    public void multiBottomSheetAggregateIsolationDynamicInsertReorderAndAllSiblingsFocusRestore() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage);
                BasisUIHost host = new BasisUIHost(62, 1, 2.0, stage);
                try {
                    byte[] frame = new byte[2048];
                    // Stack(1) -> [BranchA(2, lower viewId, no input), BranchB(5, higher viewId -> EditText(6)),
                    //              Sheet1(10), Sheet2(11)]
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_STACK);
                    off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 5, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 6, BasisUIGeometry.VIEW_TEXT_FIELD);
                    off += appendCreateView(frame, off, 10, BasisUIGeometry.VIEW_BOTTOM_SHEET);
                    off += appendCreateView(frame, off, 11, BasisUIGeometry.VIEW_BOTTOM_SHEET);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendInsertChild(frame, off, 1, 2, 0);
                    off += appendInsertChild(frame, off, 1, 5, 1);
                    off += appendInsertChild(frame, off, 5, 6, 0);
                    off += appendInsertChild(frame, off, 1, 10, 2);
                    off += appendInsertChild(frame, off, 1, 11, 3);
                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 390.0, 100.0);
                    off += appendSetLayoutFrame(frame, off, 5, 0.0, 100.0, 390.0, 100.0);
                    off += appendSetLayoutFrame(frame, off, 6, 12.0, 12.0, 360.0, 36.0);
                    off += appendSetLayoutFrame(frame, off, 10, 0.0, 300.0, 390.0, 300.0);
                    off += appendSetLayoutFrame(frame, off, 11, 0.0, 360.0, 390.0, 240.0);
                    off += appendSetTextInputProps(
                            frame,
                            off,
                            6,
                            0,
                            0,
                            3,
                            -1,
                            -1,
                            BasisUIGeometry.TEXT_INPUT_FLAG_FOCUSED
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE,
                            BasisUIGeometry.AUTOFILL_NONE,
                            "abc",
                            "Sibling B");
                    off += appendSetNavOverlayProps(frame, off, 10, 0, 0, 0, 0.0);
                    off += appendSetNavOverlayProps(frame, off, 11, 0, 0, 0, 0.0);
                    initDownlinkHeader(frame, off, 62, 1, 0, 21, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.NodeView branchA = host.viewForId(2);
                    BasisUIViews.NodeView branchB = host.viewForId(5);
                    BasisUIViews.EditTextNodeView tfB =
                            (BasisUIViews.EditTextNodeView) host.viewForId(6);
                    BasisUIViews.BottomSheetNodeView sheet1 =
                            (BasisUIViews.BottomSheetNodeView) host.viewForId(10);
                    BasisUIViews.BottomSheetNodeView sheet2 =
                            (BasisUIViews.BottomSheetNodeView) host.viewForId(11);
                    assertTrue(tfB.getEditText().isFocused());

                    // Frame 2: Open Sheet1 -> isolates BranchA, BranchB, closed Sheet2; releases tfB focus.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame,
                            off,
                            10,
                            0,
                            0,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                    | BasisUIGeometry.NAV_FLAG_SHEET_OPEN,
                            0.0);
                    initDownlinkHeader(frame, off, 62, 2, 1, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    assertTrue(branchA.isA11yIsolated());
                    assertTrue(branchB.isA11yIsolated());
                    assertFalse(sheet1.isA11yIsolated());
                    assertTrue(sheet2.isA11yIsolated());
                    assertFalse(tfB.getEditText().isFocused());
                    assertTrue(tfB.captureLiveSnapshot().focused);

                    // Frame 3: Dynamic InsertChild BranchC(7) while Sheet1 open -> immediately isolated!
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 7, BasisUIGeometry.VIEW_BOX);
                    off += appendInsertChild(frame, off, 1, 7, 2);
                    off += appendSetLayoutFrame(frame, off, 7, 0.0, 200.0, 390.0, 60.0);
                    initDownlinkHeader(frame, off, 62, 3, 2, 3, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.NodeView branchC = host.viewForId(7);
                    assertNotNull(branchC);
                    assertTrue(branchC.isA11yIsolated());
                    assertEquals(ViewGroup.FOCUS_BLOCK_DESCENDANTS, branchC.getDescendantFocusability());

                    // Frame 4: Dynamic ReorderChildren introduces BranchD(8) & detaches BranchC(7).
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 8, BasisUIGeometry.VIEW_BOX);
                    off += appendReorderChildren(frame, off, 1, new int[] { 2, 5, 8, 10, 11 });
                    off += appendSetLayoutFrame(frame, off, 8, 0.0, 200.0, 390.0, 60.0);
                    initDownlinkHeader(frame, off, 62, 4, 3, 3, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.NodeView branchD = host.viewForId(8);
                    assertNotNull(branchD);
                    assertTrue(branchD.isA11yIsolated());
                    assertFalse(branchC.isA11yIsolated());

                    // Frame 5: Open Sheet2 too -> both sheets unisolated, siblings stay isolated.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame,
                            off,
                            11,
                            0,
                            0,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                    | BasisUIGeometry.NAV_FLAG_SHEET_OPEN,
                            0.0);
                    initDownlinkHeader(frame, off, 62, 5, 4, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    assertFalse(sheet1.isA11yIsolated());
                    assertFalse(sheet2.isA11yIsolated());
                    assertTrue(branchA.isA11yIsolated());
                    assertTrue(branchB.isA11yIsolated());
                    assertTrue(branchD.isA11yIsolated());

                    // Frame 6: Close Sheet1 with RESTORE_FOCUS while Sheet2 remains open -> siblings stay isolated!
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame, off, 10, 0, 0, BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS, 0.0);
                    initDownlinkHeader(frame, off, 62, 6, 5, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    assertTrue(sheet1.isA11yIsolated());
                    assertFalse(sheet2.isA11yIsolated());
                    assertTrue(branchA.isA11yIsolated());
                    assertTrue(branchB.isA11yIsolated());
                    assertTrue(branchD.isA11yIsolated());
                    assertFalse(tfB.getEditText().isFocused());

                    // Frame 7: Close last open Sheet2 with RESTORE_FOCUS -> ALL siblings unisolated AND
                    // higher-viewId BranchB(5) restores tfB native focus!
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame, off, 11, 0, 0, BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS, 0.0);
                    initDownlinkHeader(frame, off, 62, 7, 6, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    assertFalse(branchA.isA11yIsolated());
                    assertFalse(branchB.isA11yIsolated());
                    assertFalse(branchD.isA11yIsolated());
                    assertFalse(sheet1.isA11yIsolated());
                    assertFalse(sheet2.isA11yIsolated());
                    assertTrue(tfB.getEditText().isFocused());

                    // Frame 8 & 9: Open Sheet1 then direct DestroyView(10) -> siblings immediately unisolated.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame,
                            off,
                            10,
                            0,
                            0,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                    | BasisUIGeometry.NAV_FLAG_SHEET_OPEN,
                            0.0);
                    initDownlinkHeader(frame, off, 62, 8, 7, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertTrue(branchA.isA11yIsolated());

                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendDestroyView(frame, off, 10);
                    initDownlinkHeader(frame, off, 62, 9, 8, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertFalse(branchA.isA11yIsolated());
                    assertFalse(branchB.isA11yIsolated());
                    assertFalse(branchD.isA11yIsolated());

                    host.destroyAllViews();
                    assertEquals(0, host.getActiveViewCount());
                } finally {
                    assertEquals(0, host.destroyHost());
                    activity.screen.removeView(stage);
                }
            });
        }
    }

    @Test
    public void reconnectInstanceExtAndDynamicScaleSync() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage1 = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage1);
                BasisUIHost host1 = new BasisUIHost(1, 1, 2.0, stage1);
                BasisUIViews.RootContainerView stage2 = null;
                BasisUIHost host2 = null;
                int inst = 0;
                try {
                    inst = host1.mountNavCanvasGolden(390.0, 600.0, false, 0.0, 0.0, 0.0, 0.0);
                    assertTrue(inst > 0);
                    host1.setActiveInstance(inst);
                    assertEquals(1, host1.tickInstance(inst));

                    BasisUIViews.TextNodeView envBar1 =
                            (BasisUIViews.TextNodeView) host1.viewWithAccessibilityLabel("Env Status Bar");
                    assertNotNull(envBar1);
                    assertTrue(envBar1.renderedText.contains("FS:1.0"));
                    assertTrue(envBar1.renderedText.contains("KB:0"));
                    assertEquals(2.0, host1.getScale(), 0.001);
                    int widthPxAt2x = envBar1.pixelWidth();
                    assertTrue(widthPxAt2x > 0);

                    // Dynamic density scale update (2.0 -> 3.0) via enqueueEnvironment updates host1.getScale()
                    // and rescales existing view pixel geometry without recreating the host!
                    assertEquals(
                            1,
                            host1.enqueueEnvironment(
                                    false, 390.0, 600.0, 3.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, inst));
                    assertEquals(3.0, host1.getScale(), 0.001);
                    assertEquals(1, host1.tickInstance(inst));
                    assertTrue(envBar1.pixelWidth() > widthPxAt2x);

                    // Reconnect via nativeReconnectExt with keyboardInset=140.0, fontScale=1.5, scale=2.5!
                    assertEquals(
                            1,
                            host1.reconnectInstanceExt(
                                    inst,
                                    2,
                                    390.0,
                                    600.0,
                                    2.5,
                                    true,
                                    20.0,
                                    0.0,
                                    16.0,
                                    0.0,
                                    140.0,
                                    1.5));
                    assertEquals(2.5, host1.getScale(), 0.001);
                    assertTrue(host1.isPoolClean());
                    assertEquals(0, host1.destroyHost());
                    activity.screen.removeView(stage1);
                    host1 = null;

                    stage2 = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage2);
                    host2 = new BasisUIHost(2, 4000, 2.5, stage2);
                    host2.setActiveInstance(inst);
                    assertEquals(1, host2.tickInstance(inst));

                    BasisUIViews.TextNodeView envBar2 =
                            (BasisUIViews.TextNodeView) host2.viewWithAccessibilityLabel("Env Status Bar");
                    assertNotNull(envBar2);
                    assertTrue(envBar2.renderedText.contains("Env:Dark"));
                    assertTrue(envBar2.renderedText.contains("FS:1.5"));
                    assertTrue(envBar2.renderedText.contains("KB:140"));
                    assertTrue(envBar2.renderedText.contains("SA:20/16"));

                    assertEquals(1, host2.disposeInstance(inst));
                    inst = 0;
                    assertTrue(host2.isPoolClean());
                } finally {
                    if (host2 != null) {
                        if (inst > 0) {
                            host2.disposeInstance(inst);
                            inst = 0;
                        }
                        assertEquals(0, host2.destroyHost());
                    }
                    if (host1 != null) {
                        if (inst > 0) {
                            host1.disposeInstance(inst);
                        }
                        assertEquals(0, host1.destroyHost());
                    }
                    if (stage2 != null && stage2.getParent() instanceof ViewGroup) {
                        ((ViewGroup) stage2.getParent()).removeView(stage2);
                    }
                    if (stage1.getParent() instanceof ViewGroup) {
                        ((ViewGroup) stage1.getParent()).removeView(stage1);
                    }
                    assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                }
            });
        }
    }

    private static float[] centerRelativeToAncestor(View child, ViewGroup ancestor) {
        float x = child.getWidth() * 0.5f;
        float y = child.getHeight() * 0.5f;
        View cur = child;
        while (cur != null && cur != ancestor) {
            x += cur.getLeft();
            y += cur.getTop();
            if (!(cur.getParent() instanceof View)) {
                break;
            }
            cur = (View) cur.getParent();
        }
        return new float[] { x, y };
    }

    private static void dispatchDragSequence(
            View target, float startX, float startY, float endX, float endY, int steps, long stepMs) {
        long downTime = SystemClock.uptimeMillis();
        MotionEvent down =
                MotionEvent.obtain(downTime, downTime, MotionEvent.ACTION_DOWN, startX, startY, 0);
        try {
            target.dispatchTouchEvent(down);
        } finally {
            down.recycle();
        }
        int safeSteps = Math.max(1, steps);
        for (int i = 1; i <= safeSteps; i++) {
            float t = (float) i / (float) safeSteps;
            float cx = startX + (endX - startX) * t;
            float cy = startY + (endY - startY) * t;
            long eventTime = downTime + stepMs * i;
            MotionEvent move =
                    MotionEvent.obtain(downTime, eventTime, MotionEvent.ACTION_MOVE, cx, cy, 0);
            try {
                target.dispatchTouchEvent(move);
            } finally {
                move.recycle();
            }
        }
        long upTime = downTime + stepMs * (safeSteps + 1);
        MotionEvent up = MotionEvent.obtain(downTime, upTime, MotionEvent.ACTION_UP, endX, endY, 0);
        try {
            target.dispatchTouchEvent(up);
        } finally {
            up.recycle();
        }
    }

    @Test
    public void canvasTouchAutoFlushRedrawsWithoutManualTick() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);

            final BasisUIViews.RootContainerView[] stageHolder = new BasisUIViews.RootContainerView[1];
            final BasisUIHost[] hostHolder = new BasisUIHost[1];
            final BasisUIViews.CanvasNodeView[] canvasHolder = new BasisUIViews.CanvasNodeView[1];
            final int[] instHolder = new int[1];
            final int[] framesBeforeManualOff = new int[1];
            final int[] framesBeforeAutoOn = new int[1];

            try {
                // Control A: autoFlushInteractiveEvents = false MUST NOT auto-flush on canvas touch.
                scenario.onActivity(activity -> {
                    BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage);
                    stageHolder[0] = stage;
                    BasisUIHost host = new BasisUIHost(71, 1, 2.0, stage);
                    host.deterministicMeasure = true;
                    host.autoFlushInteractiveEvents = false;
                    hostHolder[0] = host;

                    int inst = host.mountNavCanvasGolden(390.0, 600.0, false, 0.0, 0.0, 0.0, 0.0);
                    assertTrue(inst > 0);
                    instHolder[0] = inst;
                    host.setActiveInstance(inst);
                    assertEquals(1, host.tickInstance(inst));

                    BasisUIViews.ButtonNodeView open4Btn =
                            (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Open Item 4");
                    assertNotNull(open4Btn);
                    assertTrue(open4Btn.triggerPress());
                    assertEquals(1, host.tickInstance(inst));

                    BasisUIViews.CanvasNodeView chart =
                            (BasisUIViews.CanvasNodeView) host.viewWithAccessibilityLabel("Chart Canvas");
                    assertNotNull(chart);
                    assertTrue(chart.hasBacking());
                    assertEquals(0x2563ebff, chart.sampleLogicalRgba(40.0, 70.0));
                    assertEquals(0x00000000, chart.sampleLogicalRgba(88.0, 70.0));
                    canvasHolder[0] = chart;

                    framesBeforeManualOff[0] = host.getAcceptedFrames();
                    float s = (float) host.getScale();
                    dispatchDragSequence(chart, 40f * s, 70f * s, 88f * s, 70f * s, 2, 10L);
                });

                SystemClock.sleep(100);

                scenario.onActivity(activity -> {
                    BasisUIHost host = hostHolder[0];
                    BasisUIViews.CanvasNodeView chart = canvasHolder[0];
                    assertEquals(
                            "autoFlushInteractiveEvents=false must not auto-flush canvas pointer",
                            framesBeforeManualOff[0],
                            host.getAcceptedFrames());
                    assertEquals(0x00000000, chart.sampleLogicalRgba(88.0, 70.0));
                    assertEquals(1, host.disposeInstance(instHolder[0]));
                    instHolder[0] = 0;
                    assertTrue(host.isPoolClean());
                    assertEquals(0, host.destroyHost());
                    hostHolder[0] = null;
                    activity.screen.removeView(stageHolder[0]);
                    stageHolder[0] = null;
                });

                // Experiment B: autoFlushInteractiveEvents = true redraws canvas pixels WITHOUT manual tickInstance.
                scenario.onActivity(activity -> {
                    BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage);
                    stageHolder[0] = stage;
                    BasisUIHost host = new BasisUIHost(72, 1, 2.0, stage);
                    host.deterministicMeasure = true;
                    host.autoFlushInteractiveEvents = true;
                    hostHolder[0] = host;

                    int inst = host.mountNavCanvasGolden(390.0, 600.0, false, 0.0, 0.0, 0.0, 0.0);
                    assertTrue(inst > 0);
                    instHolder[0] = inst;
                    host.setActiveInstance(inst);
                    assertEquals(1, host.tickInstance(inst));

                    BasisUIViews.ButtonNodeView open4Btn =
                            (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Open Item 4");
                    assertNotNull(open4Btn);
                    assertTrue(open4Btn.triggerPress());

                    BasisUIViews.CanvasNodeView chart =
                            (BasisUIViews.CanvasNodeView) host.viewWithAccessibilityLabel("Chart Canvas");
                    assertNotNull(chart);
                    assertTrue(chart.hasBacking());
                    assertEquals(0x2563ebff, chart.sampleLogicalRgba(40.0, 70.0));
                    assertEquals(0x00000000, chart.sampleLogicalRgba(88.0, 70.0));
                    canvasHolder[0] = chart;

                    framesBeforeAutoOn[0] = host.getAcceptedFrames();
                    float s = (float) host.getScale();
                    // Dispatch real Android MotionEvents only; DO NOT call host.tickInstance().
                    dispatchDragSequence(chart, 40f * s, 70f * s, 88f * s, 70f * s, 3, 12L);
                });

                long deadline = SystemClock.uptimeMillis() + 3000L;
                boolean[] redrawn = { false };
                while (!redrawn[0] && SystemClock.uptimeMillis() < deadline) {
                    scenario.onActivity(activity -> {
                        BasisUIHost host = hostHolder[0];
                        BasisUIViews.CanvasNodeView chart = canvasHolder[0];
                        if (host.getAcceptedFrames() > framesBeforeAutoOn[0]
                                && chart.sampleLogicalRgba(88.0, 70.0) == 0x2563ebff
                                && chart.sampleLogicalRgba(40.0, 70.0) == 0x00000000) {
                            redrawn[0] = true;
                        }
                    });
                    if (!redrawn[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue(
                        "Expected real MotionEvent drag on CanvasNodeView to auto-flush and redraw pixels without manual tickInstance",
                        redrawn[0]);
            } finally {
                scenario.onActivity(activity -> {
                    if (hostHolder[0] != null) {
                        if (instHolder[0] > 0) {
                            assertEquals(1, hostHolder[0].disposeInstance(instHolder[0]));
                            instHolder[0] = 0;
                            assertTrue(hostHolder[0].isPoolClean());
                        }
                        assertEquals(0, hostHolder[0].destroyHost());
                        hostHolder[0] = null;
                    }
                    if (stageHolder[0] != null && stageHolder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stageHolder[0].getParent()).removeView(stageHolder[0]);
                    }
                    assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                });
            }
        }
    }

    @Test
    public void asyncWakeCoalescesConcurrentThreadsAndSafeAfterDisposeAndReconnect() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);

            final BasisUIViews.RootContainerView[] stage1Holder = new BasisUIViews.RootContainerView[1];
            final BasisUIViews.RootContainerView[] stage2Holder = new BasisUIViews.RootContainerView[1];
            final BasisUIHost[] host1Holder = new BasisUIHost[1];
            final BasisUIHost[] host2Holder = new BasisUIHost[1];
            final int[] instHolder = new int[1];
            final int[] jniBaseline = new int[3];

            try {
                // Phase 1: 4 concurrent background threads call requestFrame 50x each while main thread
                // joins them -> all 200 wakes must coalesce into strictly 1 main-thread flush!
                scenario.onActivity(activity -> {
                    int[] diag = activity.uiHost.getJniDiagnostics();
                    System.arraycopy(diag, 0, jniBaseline, 0, 3);

                    BasisUIViews.RootContainerView stage1 = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage1);
                    stage1Holder[0] = stage1;

                    BasisUIHost host1 = new BasisUIHost(73, 1, 2.0, stage1);
                    host1.autoFlushInteractiveEvents = false;
                    host1Holder[0] = host1;

                    int inst = host1.mountShowcase(390.0, 600.0, false, 0.0, 0.0, 0.0, 0.0);
                    assertTrue(inst > 0);
                    instHolder[0] = inst;
                    host1.setActiveInstance(inst);
                    assertEquals(1, host1.tickInstance(inst));
                    assertEquals(0, host1.getWakeCount());
                    assertEquals(0, host1.getWakeFlushCount());

                    final int threadCount = 4;
                    final int perThread = 50;
                    CountDownLatch startLatch = new CountDownLatch(1);
                    AtomicInteger dispatched = new AtomicInteger(0);
                    Thread[] threads = new Thread[threadCount];
                    for (int t = 0; t < threadCount; t++) {
                        threads[t] =
                                new Thread(() -> {
                                    try {
                                        assertTrue(startLatch.await(5, TimeUnit.SECONDS));
                                    } catch (InterruptedException e) {
                                        Thread.currentThread().interrupt();
                                        throw new AssertionError(e);
                                    }
                                    for (int i = 0; i < perThread; i++) {
                                        if (host1.requestFrame(inst) == 1) {
                                            dispatched.incrementAndGet();
                                        }
                                    }
                                });
                        threads[t].start();
                    }
                    startLatch.countDown();
                    for (Thread th : threads) {
                        try {
                            th.join(5000L);
                            assertFalse("Background wake thread hung", th.isAlive());
                        } catch (InterruptedException e) {
                            Thread.currentThread().interrupt();
                            throw new AssertionError(e);
                        }
                    }
                    assertEquals(threadCount * perThread, dispatched.get());
                    assertEquals(threadCount * perThread, host1.getWakeCount());
                    // Main thread has not returned to Looper yet -> 0 flushes executed so far.
                    assertEquals(0, host1.getWakeFlushCount());
                });

                long deadline = SystemClock.uptimeMillis() + 3000L;
                boolean[] flushed = { false };
                while (!flushed[0] && SystemClock.uptimeMillis() < deadline) {
                    scenario.onActivity(activity -> flushed[0] = host1Holder[0].getWakeFlushCount() >= 1);
                    if (!flushed[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue("Expected coalesced wake flush on main thread", flushed[0]);

                // Idle check: confirm zero 60Hz polling timer keeps firing wakes or frames.
                SystemClock.sleep(150);
                scenario.onActivity(activity -> {
                    BasisUIHost host1 = host1Holder[0];
                    assertEquals(1, host1.getWakeFlushCount());
                    assertEquals(200, host1.getWakeCount());
                });

                // Phase 2: Reconnect ownership guard -> destroying old host1 must NOT unregister host2 wake.
                scenario.onActivity(activity -> {
                    BasisUIHost host1 = host1Holder[0];
                    int inst = instHolder[0];
                    assertEquals(
                            1,
                            host1.reconnectInstanceExt(
                                    inst, 74, 390.0, 600.0, 2.0, false, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0));
                    assertTrue(host1.isPoolClean());

                    BasisUIViews.RootContainerView stage2 = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage2);
                    stage2Holder[0] = stage2;

                    BasisUIHost host2 = new BasisUIHost(74, 2000, 2.0, stage2);
                    host2Holder[0] = host2;
                    host2.setActiveInstance(inst);
                    assertEquals(1, host2.tickInstance(inst));

                    // Destroying old host1 after host2 took ownership must leave host2 wake intact.
                    assertEquals(0, host1.destroyHost());
                    host1Holder[0] = null;
                    activity.screen.removeView(stage1Holder[0]);
                    stage1Holder[0] = null;

                    AtomicInteger rc = new AtomicInteger(0);
                    Thread bg = new Thread(() -> rc.set(host2.requestFrame(inst)));
                    bg.start();
                    try {
                        bg.join(5000L);
                    } catch (InterruptedException e) {
                        Thread.currentThread().interrupt();
                        throw new AssertionError(e);
                    }
                    assertEquals(1, rc.get());
                    assertEquals(1, host2.getWakeCount());
                });

                long deadline2 = SystemClock.uptimeMillis() + 3000L;
                boolean[] host2Flushed = { false };
                while (!host2Flushed[0] && SystemClock.uptimeMillis() < deadline2) {
                    scenario.onActivity(activity -> host2Flushed[0] = host2Holder[0].getWakeFlushCount() >= 1);
                    if (!host2Flushed[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue("Expected host2 wake flush after old host1 destruction", host2Flushed[0]);

                // Phase 3: Late wake after disposeInstance must safely return 0 and leak 0 JNI refs.
                scenario.onActivity(activity -> {
                    BasisUIHost host2 = host2Holder[0];
                    int inst = instHolder[0];
                    assertEquals(1, host2.getWakeFlushCount());
                    assertEquals(1, host2.disposeInstance(inst));
                    instHolder[0] = 0;
                    assertTrue(host2.isPoolClean());

                    AtomicInteger lateDispatched = new AtomicInteger(0);
                    Thread late =
                            new Thread(() -> {
                                for (int i = 0; i < 20; i++) {
                                    lateDispatched.addAndGet(host2.requestFrame(inst));
                                }
                            });
                    late.start();
                    try {
                        late.join(5000L);
                    } catch (InterruptedException e) {
                        Thread.currentThread().interrupt();
                        throw new AssertionError(e);
                    }
                    assertEquals(0, lateDispatched.get());
                    assertEquals(0, host2.destroyHost());
                    host2Holder[0] = null;
                    activity.screen.removeView(stage2Holder[0]);
                    stage2Holder[0] = null;

                    int[] jniAfter = activity.uiHost.getJniDiagnostics();
                    assertEquals(jniBaseline[0], jniAfter[0]);
                    assertEquals(jniBaseline[1], jniAfter[1]);
                    assertEquals(0, jniAfter[2]);
                });
            } finally {
                scenario.onActivity(activity -> {
                    if (host2Holder[0] != null) {
                        if (instHolder[0] > 0) {
                            host2Holder[0].disposeInstance(instHolder[0]);
                            instHolder[0] = 0;
                        }
                        host2Holder[0].destroyHost();
                        host2Holder[0] = null;
                    }
                    if (host1Holder[0] != null) {
                        if (instHolder[0] > 0) {
                            host1Holder[0].disposeInstance(instHolder[0]);
                            instHolder[0] = 0;
                        }
                        host1Holder[0].destroyHost();
                        host1Holder[0] = null;
                    }
                    if (stage2Holder[0] != null && stage2Holder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stage2Holder[0].getParent()).removeView(stage2Holder[0]);
                    }
                    if (stage1Holder[0] != null && stage1Holder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stage1Holder[0].getParent()).removeView(stage1Holder[0]);
                    }
                });
            }
        }
    }

    @Test
    public void realSystemBackPopsNavStackAndDismissesSheetWithoutFinishingActivity() {
        boolean needRestore = false;
        try {
            try (ActivityScenario<BasisUIActivity> setup =
                    ActivityScenario.launch(BasisUIActivity.class)) {
                awaitMounted(setup);
                setup.onActivity(activity -> {
                    // Verify Manifest configChanges and adaptive non-hardcoded theme.
                    try {
                        ActivityInfo info =
                                activity.getPackageManager()
                                        .getActivityInfo(
                                                new ComponentName(activity, BasisUIActivity.class), 0);
                        int requiredChanges =
                                ActivityInfo.CONFIG_ORIENTATION
                                        | ActivityInfo.CONFIG_SCREEN_SIZE
                                        | ActivityInfo.CONFIG_SMALLEST_SCREEN_SIZE
                                        | ActivityInfo.CONFIG_SCREEN_LAYOUT
                                        | ActivityInfo.CONFIG_UI_MODE
                                        | ActivityInfo.CONFIG_FONT_SCALE
                                        | ActivityInfo.CONFIG_DENSITY
                                        | ActivityInfo.CONFIG_KEYBOARD
                                        | ActivityInfo.CONFIG_KEYBOARD_HIDDEN
                                        | ActivityInfo.CONFIG_NAVIGATION
                                        | ActivityInfo.CONFIG_LOCALE
                                        | ActivityInfo.CONFIG_LAYOUT_DIRECTION;
                        assertEquals(requiredChanges, info.configChanges & requiredChanges);
                    } catch (PackageManager.NameNotFoundException e) {
                        throw new AssertionError(e);
                    }
                    assertEquals(R.style.Theme_BasisUI, activity.getApplicationInfo().theme);
                    assertEquals(
                            1,
                            activity.uiHost.selectRoot(BasisUIGeometry.ROOT_NAV_CANVAS_GOLDEN));
                });
                needRestore = true;
            }

            try (ActivityScenario<BasisUIActivity> scenario =
                    ActivityScenario.launch(BasisUIActivity.class)) {
                awaitMounted(scenario);

                scenario.onActivity(activity -> {
                    BasisUIViews.NavStackNodeView nav =
                            (BasisUIViews.NavStackNodeView)
                                    activity.uiHost.viewWithAccessibilityLabel("Main NavStack");
                    assertNotNull(nav);
                    assertFalse(nav.canPop());
                    assertNull(BasisUIActivity.findInteractiveBackTarget(activity.rootContainer));
                    assertFalse(activity.isPredictiveBackRegistered());
                    // API 30-33 fallback returns false at root so system handles default back.
                    assertFalse(activity.handleLegacyBackPressed());

                    BasisUIViews.ButtonNodeView open4Btn =
                            (BasisUIViews.ButtonNodeView)
                                    activity.uiHost.viewWithAccessibilityLabel("Open Item 4");
                    assertNotNull(open4Btn);
                    assertTrue(open4Btn.performClick());
                    assertTrue(nav.canPop());
                    if (Build.VERSION.SDK_INT >= 34) {
                        assertTrue(activity.isPredictiveBackRegistered());
                    }

                    BasisUIViews.ButtonNodeView openSheetBtn =
                            (BasisUIViews.ButtonNodeView)
                                    activity.uiHost.viewWithAccessibilityLabel("Open Sheet");
                    assertNotNull(openSheetBtn);
                    assertTrue(openSheetBtn.performClick());
                    BasisUIViews.BottomSheetNodeView sheet =
                            (BasisUIViews.BottomSheetNodeView)
                                    activity.uiHost.viewWithAccessibilityLabel("Detail Action Sheet");
                    assertNotNull(sheet);
                    assertTrue(sheet.isSheetOpen());
                });

                // Real system Back #1: dismisses BottomSheet without finishing Activity.
                InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK);
                long d1 = SystemClock.uptimeMillis() + 3000L;
                boolean[] sheetClosed = { false };
                while (!sheetClosed[0] && SystemClock.uptimeMillis() < d1) {
                    scenario.onActivity(activity -> {
                        assertFalse(activity.isFinishing());
                        BasisUIViews.BottomSheetNodeView sheet =
                                (BasisUIViews.BottomSheetNodeView)
                                        activity.uiHost.viewWithAccessibilityLabel("Detail Action Sheet");
                        BasisUIViews.NavStackNodeView nav =
                                (BasisUIViews.NavStackNodeView)
                                        activity.uiHost.viewWithAccessibilityLabel("Main NavStack");
                        sheetClosed[0] = (sheet != null && !sheet.isSheetOpen() && nav != null && nav.canPop());
                    });
                    if (!sheetClosed[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue("Real system back #1 must dismiss BottomSheet and keep Detail page", sheetClosed[0]);
                assertEquals(Lifecycle.State.RESUMED, scenario.getState());

                // Real system Back #2: pops Detail page back to Home without finishing Activity.
                InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK);
                long d2 = SystemClock.uptimeMillis() + 3000L;
                boolean[] poppedToRoot = { false };
                while (!poppedToRoot[0] && SystemClock.uptimeMillis() < d2) {
                    scenario.onActivity(activity -> {
                        assertFalse(activity.isFinishing());
                        BasisUIViews.NavStackNodeView nav =
                                (BasisUIViews.NavStackNodeView)
                                        activity.uiHost.viewWithAccessibilityLabel("Main NavStack");
                        poppedToRoot[0] =
                                (nav != null
                                        && !nav.canPop()
                                        && BasisUIActivity.findInteractiveBackTarget(activity.rootContainer) == null
                                        && !activity.isPredictiveBackRegistered());
                    });
                    if (!poppedToRoot[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue("Real system back #2 must pop NavStack back to Home", poppedToRoot[0]);
                assertEquals(Lifecycle.State.RESUMED, scenario.getState());

                // Verify API 30-33 legacy back fallback handles Sheet -> NavStack -> root passthrough.
                scenario.onActivity(activity -> {
                    BasisUIViews.ButtonNodeView open4Btn =
                            (BasisUIViews.ButtonNodeView)
                                    activity.uiHost.viewWithAccessibilityLabel("Open Item 4");
                    assertNotNull(open4Btn);
                    assertTrue(open4Btn.performClick());
                    BasisUIViews.ButtonNodeView openSheetBtn =
                            (BasisUIViews.ButtonNodeView)
                                    activity.uiHost.viewWithAccessibilityLabel("Open Sheet");
                    assertNotNull(openSheetBtn);
                    assertTrue(openSheetBtn.performClick());

                    assertTrue(activity.handleLegacyBackPressed());
                    BasisUIViews.BottomSheetNodeView sheet =
                            (BasisUIViews.BottomSheetNodeView)
                                    activity.uiHost.viewWithAccessibilityLabel("Detail Action Sheet");
                    assertNotNull(sheet);
                    assertFalse(sheet.isSheetOpen());

                    assertTrue(activity.handleLegacyBackPressed());
                    BasisUIViews.NavStackNodeView nav =
                            (BasisUIViews.NavStackNodeView)
                                    activity.uiHost.viewWithAccessibilityLabel("Main NavStack");
                    assertNotNull(nav);
                    assertFalse(nav.canPop());
                    assertFalse(activity.handleLegacyBackPressed());
                });

                // Real system Back #3 at root with no open overlay: must NOT intercept; system takes over.
                InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK);
                long d3 = SystemClock.uptimeMillis() + 3000L;
                while (scenario.getState() == Lifecycle.State.RESUMED && SystemClock.uptimeMillis() < d3) {
                    SystemClock.sleep(20);
                }
                assertNotEquals(
                        "System back at root with no overlay must pass through to system default back",
                        Lifecycle.State.RESUMED,
                        scenario.getState());
            }
        } finally {
            if (needRestore) {
                try (ActivityScenario<BasisUIActivity> restore =
                        ActivityScenario.launch(BasisUIActivity.class)) {
                    awaitMounted(restore);
                    restore.onActivity(activity -> {
                        assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                    });
                }
            }
        }
    }

    @Test
    public void edgeToEdgeAndSoftInputAdjustNothingPreventDoubleInsets() {
        boolean needRestore = false;
        try {
            try (ActivityScenario<BasisUIActivity> setup =
                    ActivityScenario.launch(BasisUIActivity.class)) {
                awaitMounted(setup);
                setup.onActivity(activity -> {
                    assertEquals(
                            1,
                            activity.uiHost.selectRoot(BasisUIGeometry.ROOT_NAV_CANVAS_GOLDEN));
                });
                needRestore = true;
            }

            try (ActivityScenario<BasisUIActivity> scenario =
                    ActivityScenario.launch(BasisUIActivity.class)) {
                awaitMounted(scenario);
                scenario.onActivity(activity -> {
                    assertTrue(activity.isEdgeToEdgeConfigured());
                    int adjustMode =
                            activity.getWindow().getAttributes().softInputMode
                                    & WindowManager.LayoutParams.SOFT_INPUT_MASK_ADJUST;
                    assertEquals(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_NOTHING, adjustMode);
                    assertEquals(0, activity.screen.getPaddingTop());
                    assertEquals(0, activity.screen.getPaddingBottom());
                    assertEquals(0, activity.rootContainer.getPaddingTop());
                    assertEquals(0, activity.rootContainer.getPaddingBottom());

                    int heightBefore = activity.rootContainer.getHeight();
                    assertTrue(heightBefore > 0);
                    double density = Math.max(1.0, activity.getResources().getDisplayMetrics().density);
                    int topPx = (int) Math.round(24.0 * density);
                    int bottomPx = (int) Math.round(18.0 * density);
                    int imePx = (int) Math.round(160.0 * density);
                    WindowInsets syntheticInsets =
                            new WindowInsets.Builder()
                                    .setInsets(
                                            WindowInsets.Type.systemBars(),
                                            Insets.of(0, topPx, 0, bottomPx))
                                    .setInsets(
                                            WindowInsets.Type.ime(),
                                            Insets.of(0, 0, 0, imePx))
                                    .build();
                    activity.screen.dispatchApplyWindowInsets(syntheticInsets);

                    // No system padding/resize double-counting on rootContainer.
                    assertEquals(0, activity.screen.getPaddingTop());
                    assertEquals(0, activity.screen.getPaddingBottom());
                    assertEquals(heightBefore, activity.rootContainer.getHeight());

                    // MoonBit environment receives the exact logical safe_area and keyboard_inset once.
                    BasisUIViews.TextNodeView envBar =
                            (BasisUIViews.TextNodeView)
                                    activity.uiHost.viewWithAccessibilityLabel("Env Status Bar");
                    assertNotNull(envBar);
                    assertTrue(
                            "Expected SA:24/18 in " + envBar.renderedText,
                            envBar.renderedText.contains("SA:24/18"));
                    assertTrue(
                            "Expected KB:160 in " + envBar.renderedText,
                            envBar.renderedText.contains("KB:160"));
                });
            }
        } finally {
            if (needRestore) {
                try (ActivityScenario<BasisUIActivity> restore =
                        ActivityScenario.launch(BasisUIActivity.class)) {
                    awaitMounted(restore);
                    restore.onActivity(activity -> {
                        assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                    });
                }
            }
        }
    }

    @Test
    public void bottomSheetInterceptsChildDragDismissesAndTapBlankEmitsNoSpuriousTx() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);

            final BasisUIViews.RootContainerView[] stageHolder = new BasisUIViews.RootContainerView[1];
            final BasisUIHost[] hostHolder = new BasisUIHost[1];
            final int[] instHolder = new int[1];
            final int[] framesBeforeChildTap = new int[1];

            try {
                // Part A: Tap on blank sheet background emits 0 NAV_TX_START/CANCEL;
                // Part B: Tap on child Sheet Bump button still triggers normal button press.
                scenario.onActivity(activity -> {
                    BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage);
                    stageHolder[0] = stage;
                    BasisUIHost host = new BasisUIHost(75, 1, 2.0, stage);
                    host.autoFlushInteractiveEvents = true;
                    hostHolder[0] = host;

                    int inst = host.mountNavCanvasGolden(390.0, 600.0, false, 0.0, 0.0, 0.0, 0.0);
                    assertTrue(inst > 0);
                    instHolder[0] = inst;
                    host.setActiveInstance(inst);
                    assertEquals(1, host.tickInstance(inst));

                    BasisUIViews.ButtonNodeView open4Btn =
                            (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Open Item 4");
                    assertNotNull(open4Btn);
                    assertTrue(open4Btn.triggerPress());
                    BasisUIViews.ButtonNodeView openSheetBtn =
                            (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Open Sheet");
                    assertNotNull(openSheetBtn);
                    assertTrue(openSheetBtn.triggerPress());
                    host.layoutTree();

                    BasisUIViews.BottomSheetNodeView sheet =
                            (BasisUIViews.BottomSheetNodeView)
                                    host.viewWithAccessibilityLabel("Detail Action Sheet");
                    BasisUIViews.ButtonNodeView bumpBtn =
                            (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Sheet Bump");
                    assertNotNull(sheet);
                    assertNotNull(bumpBtn);
                    assertTrue(sheet.isSheetOpen());

                    // Part A: Tap on blank corner (2, 2) with tiny jitter < touchSlop -> ZERO spurious tx!
                    int framesBeforeTap = host.getAcceptedFrames();
                    int submittedBeforeTap = host.stat(inst, BasisUIGeometry.STAT_SUBMITTED_FRAMES);
                    float jitter = Math.max(1f, sheet.getTouchSlop() * 0.25f);
                    dispatchDragSequence(sheet, 2f, 2f, 2f, 2f + jitter, 1, 10L);
                    assertTrue(sheet.isSheetOpen());
                    assertEquals(0, sheet.getActiveGestureTransactionId());
                    assertEquals(framesBeforeTap, host.getAcceptedFrames());
                    assertEquals(submittedBeforeTap, host.stat(inst, BasisUIGeometry.STAT_SUBMITTED_FRAMES));

                    // Part B: Plain tap on child Sheet Bump button must still work cleanly.
                    BasisUIViews.TextNodeView sheetTitle =
                            (BasisUIViews.TextNodeView)
                                    host.viewWithAccessibilityLabel("Action Sheet Title");
                    assertNotNull(sheetTitle);
                    assertTrue(sheetTitle.renderedText.contains("(taps:0)"));
                    framesBeforeChildTap[0] = host.getAcceptedFrames();
                    float[] btnCenter = centerRelativeToAncestor(bumpBtn, sheet);
                    long tapNow = SystemClock.uptimeMillis();
                    MotionEvent tapDown =
                            MotionEvent.obtain(
                                    tapNow, tapNow, MotionEvent.ACTION_DOWN, btnCenter[0], btnCenter[1], 0);
                    MotionEvent tapUp =
                            MotionEvent.obtain(
                                    tapNow, tapNow + 10L, MotionEvent.ACTION_UP, btnCenter[0], btnCenter[1], 0);
                    try {
                        sheet.dispatchTouchEvent(tapDown);
                        sheet.dispatchTouchEvent(tapUp);
                    } finally {
                        tapDown.recycle();
                        tapUp.recycle();
                    }
                });

                long tapDeadline = SystemClock.uptimeMillis() + 3000L;
                boolean[] childClicked = { false };
                while (!childClicked[0] && SystemClock.uptimeMillis() < tapDeadline) {
                    scenario.onActivity(activity -> {
                        BasisUIViews.TextNodeView title =
                                (BasisUIViews.TextNodeView)
                                        hostHolder[0].viewWithAccessibilityLabel("Action Sheet Title");
                        childClicked[0] =
                                title != null
                                        && title.renderedText.contains("(taps:1)")
                                        && hostHolder[0].getAcceptedFrames() > framesBeforeChildTap[0];
                    });
                    if (!childClicked[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue("Tapping child button inside BottomSheet must invoke on_press and update taps:1", childClicked[0]);

                // Part C: Dragging downward starting ON child button >= 45% height intercepts & dismisses sheet.
                // Part D: Fast downward fling starting ON child button (< 45% distance, high velocity) dismisses sheet.
                // Part E: Slow short drag (< 45% distance, low velocity) cancels and keeps sheet open.
                scenario.onActivity(activity -> {
                    BasisUIHost host = hostHolder[0];
                    BasisUIViews.BottomSheetNodeView sheet =
                            (BasisUIViews.BottomSheetNodeView)
                                    host.viewWithAccessibilityLabel("Detail Action Sheet");
                    BasisUIViews.ButtonNodeView bumpBtn =
                            (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Sheet Bump");
                    assertNotNull(sheet);
                    assertNotNull(bumpBtn);
                    assertTrue(sheet.isSheetOpen());

                    float hPx = Math.max(100f, (float) sheet.pixelHeight());
                    float[] btnCenter = centerRelativeToAncestor(bumpBtn, sheet);

                    // Part C: distance >= 45% (60%) starting on child button.
                    dispatchDragSequence(
                            sheet,
                            btnCenter[0],
                            btnCenter[1],
                            btnCenter[0],
                            btnCenter[1] + hPx * 0.60f,
                            4,
                            40L);
                    assertFalse(
                            "Downward drag >= 45% starting on child button must intercept and dismiss BottomSheet",
                            sheet.isSheetOpen());
                    assertEquals(0, sheet.getActiveGestureTransactionId());

                    // Re-open sheet for Part D (fast downward velocity fling < 45% distance).
                    BasisUIViews.ButtonNodeView openSheetBtn =
                            (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Open Sheet");
                    assertNotNull(openSheetBtn);
                    assertTrue(openSheetBtn.triggerPress());
                    host.layoutTree();
                    assertTrue(sheet.isSheetOpen());

                    bumpBtn = (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Sheet Bump");
                    assertNotNull(bumpBtn);
                    btnCenter = centerRelativeToAncestor(bumpBtn, sheet);
                    float shortFlingDist = Math.min(hPx * 0.30f, Math.max(sheet.getTouchSlop() + 36f, hPx * 0.22f));
                    // Fast 20ms total -> > 2500 px/s >> minDismissVelocityPxPerSec.
                    dispatchDragSequence(
                            sheet,
                            btnCenter[0],
                            btnCenter[1],
                            btnCenter[0],
                            btnCenter[1] + shortFlingDist,
                            2,
                            8L);
                    assertFalse(
                            "Fast downward fling starting on child button must dismiss BottomSheet by velocity",
                            sheet.isSheetOpen());

                    // Re-open sheet for Part E (slow short drag < 45% distance -> cancel and stay open).
                    assertTrue(openSheetBtn.triggerPress());
                    host.layoutTree();
                    assertTrue(sheet.isSheetOpen());
                    bumpBtn = (BasisUIViews.ButtonNodeView) host.viewWithAccessibilityLabel("Sheet Bump");
                    assertNotNull(bumpBtn);
                    btnCenter = centerRelativeToAncestor(bumpBtn, sheet);
                    float slowShortDist = Math.min(hPx * 0.22f, sheet.getTouchSlop() + 24f);
                    // Slow 600ms drag -> velocity ~50 px/s << minDismissVelocityPxPerSec, progress < 0.45.
                    dispatchDragSequence(
                            sheet,
                            btnCenter[0],
                            btnCenter[1],
                            btnCenter[0],
                            btnCenter[1] + slowShortDist,
                            3,
                            200L);
                    assertTrue(
                            "Slow short downward drag (< 45% & low velocity) must cancel and keep BottomSheet open",
                            sheet.isSheetOpen());
                });
            } finally {
                scenario.onActivity(activity -> {
                    if (hostHolder[0] != null) {
                        if (instHolder[0] > 0) {
                            assertEquals(1, hostHolder[0].disposeInstance(instHolder[0]));
                            instHolder[0] = 0;
                            assertTrue(hostHolder[0].isPoolClean());
                        }
                        assertEquals(0, hostHolder[0].destroyHost());
                        hostHolder[0] = null;
                    }
                    if (stageHolder[0] != null && stageHolder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stageHolder[0].getParent()).removeView(stageHolder[0]);
                    }
                    assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                });
            }
        }
    }

    @Test
    public void activityConfigChangeRecreatePreservesStateViaReconnectInstanceExt() {
        final int[] origInstanceId = new int[1];
        final int[] origHostGen = new int[1];
        final int[] jniBaseline = new int[3];

        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                int[] diag = activity.uiHost.getJniDiagnostics();
                System.arraycopy(diag, 0, jniBaseline, 0, 3);
                origInstanceId[0] = activity.instanceId;
                origHostGen[0] = activity.getHostGen();
                assertTrue(origInstanceId[0] > 0);
                assertEquals(1, origHostGen[0]);
                assertEquals(0, activity.getConfigChangeReconnectCount());
                assertEquals(
                        0,
                        activity.uiHost.stat(origInstanceId[0], BasisUIGeometry.STAT_RECONNECT_COUNT));

                BasisUIViews.ButtonNodeView btnInc =
                        (BasisUIViews.ButtonNodeView)
                                activity.uiHost.viewWithAccessibilityLabel("Increment");
                BasisUIViews.ButtonNodeView btnColor =
                        (BasisUIViews.ButtonNodeView)
                                activity.uiHost.viewWithAccessibilityLabel("Toggle Color");
                BasisUIViews.TextNodeView counterTitle =
                        (BasisUIViews.TextNodeView)
                                activity.uiHost.viewWithAccessibilityLabel("Counter Title");
                BasisUIViews.NodeView cardView =
                        activity.uiHost.viewWithAccessibilityLabel("Profile Card");
                assertNotNull(btnInc);
                assertNotNull(btnColor);
                assertNotNull(counterTitle);
                assertNotNull(cardView);

                assertTrue(btnInc.performClick());
                assertTrue(btnInc.performClick());
                assertTrue(btnColor.performClick());
                assertEquals("Count: 2", counterTitle.renderedText);
                assertEquals(0xdbeafeff, BasisUIGeometry.argbToRgba(cardView.getBgArgb()));
            });

            // Trigger real Android Activity configuration-change recreation.
            scenario.recreate();
            awaitMounted(scenario);

            scenario.onActivity(activity -> {
                assertEquals(
                        "Activity recreate must retain the exact MoonBit instanceId",
                        origInstanceId[0],
                        activity.instanceId);
                assertEquals(origHostGen[0] + 1, activity.getHostGen());
                assertEquals(1, activity.getConfigChangeReconnectCount());
                assertEquals(
                        1,
                        activity.uiHost.stat(activity.instanceId, BasisUIGeometry.STAT_RECONNECT_COUNT));

                BasisUIViews.TextNodeView counterTitle =
                        (BasisUIViews.TextNodeView)
                                activity.uiHost.viewWithAccessibilityLabel("Counter Title");
                BasisUIViews.NodeView cardView =
                        activity.uiHost.viewWithAccessibilityLabel("Profile Card");
                BasisUIViews.ButtonNodeView btnInc =
                        (BasisUIViews.ButtonNodeView)
                                activity.uiHost.viewWithAccessibilityLabel("Increment");
                assertNotNull(counterTitle);
                assertNotNull(cardView);
                assertNotNull(btnInc);
                assertEquals(
                        "Counter state must survive Activity recreate via reconnectInstanceExt",
                        "Count: 2",
                        counterTitle.renderedText);
                assertEquals(
                        "Card color state must survive Activity recreate via reconnectInstanceExt",
                        0xdbeafeff,
                        BasisUIGeometry.argbToRgba(cardView.getBgArgb()));

                // Interactive events and async wake continue working on the recreated host.
                assertTrue(btnInc.performClick());
                assertEquals("Count: 3", counterTitle.renderedText);

                AtomicInteger wakeRc = new AtomicInteger(0);
                Thread bg = new Thread(() -> wakeRc.set(activity.uiHost.requestFrame(activity.instanceId)));
                bg.start();
                try {
                    bg.join(5000L);
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                    throw new AssertionError(e);
                }
                assertEquals(1, wakeRc.get());

                // Old host and text pool must be destroyed with 0 leaked hosts/refs.
                int[] jniAfterRecreate = activity.uiHost.getJniDiagnostics();
                assertEquals(jniBaseline[0], jniAfterRecreate[0]);
                assertEquals(jniBaseline[1], jniAfterRecreate[1]);
                assertEquals(0, jniAfterRecreate[2]);
            });

            long wakeDeadline = SystemClock.uptimeMillis() + 3000L;
            boolean[] wakeFlushed = { false };
            while (!wakeFlushed[0] && SystemClock.uptimeMillis() < wakeDeadline) {
                scenario.onActivity(activity -> wakeFlushed[0] = activity.uiHost.getWakeFlushCount() >= 1);
                if (!wakeFlushed[0]) {
                    SystemClock.sleep(16);
                }
            }
            assertTrue("Recreated host must receive and flush async wake", wakeFlushed[0]);
        }

        // After real ActivityScenario close (!isChangingConfigurations), old instance & host are disposed with 0 leaks.
        try (ActivityScenario<BasisUIActivity> verifyClean =
                ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(verifyClean);
            verifyClean.onActivity(activity -> {
                assertNotEquals(origInstanceId[0], activity.instanceId);
                int[] diag = activity.uiHost.getJniDiagnostics();
                assertEquals(jniBaseline[0], diag[0]);
                assertEquals(jniBaseline[1], diag[1]);
                assertEquals(0, diag[2]);
            });
        }
    }

    private static int appendSetImage(
            byte[] buf, int off, int viewId, int requestId, int tintRgba, String source) {
        int units = source.length();
        int raw = 24 + units * 2;
        int recLen = BasisUIGeometry.align8(raw);
        Arrays.fill(buf, off, off + recLen, (byte) 0);
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_SET_IMAGE);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, recLen);
        BasisUIGeometry.putI32LE(buf, off + 8, viewId);
        BasisUIGeometry.putI32LE(buf, off + 12, requestId);
        BasisUIGeometry.putI32LE(buf, off + 16, tintRgba);
        BasisUIGeometry.putI32LE(buf, off + 20, units);
        for (int i = 0; i < units; i++) {
            BasisUIGeometry.putU16LE(buf, off + 24 + i * 2, source.charAt(i));
        }
        return recLen;
    }

    private static int appendRegisterImageRgba8(
            byte[] buf, int off, int imageId, int width, int height, byte[] rgbaPixels) {
        int byteLen = rgbaPixels.length;
        int recLen = BasisUIGeometry.align8(32 + byteLen);
        Arrays.fill(buf, off, off + recLen, (byte) 0);
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_REGISTER_IMAGE);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, recLen);
        BasisUIGeometry.putI32LE(buf, off + 8, imageId);
        BasisUIGeometry.putI32LE(buf, off + 12, BasisUIGeometry.IMAGE_FORMAT_RGBA8);
        BasisUIGeometry.putI32LE(buf, off + 16, width);
        BasisUIGeometry.putI32LE(buf, off + 20, height);
        BasisUIGeometry.putI32LE(buf, off + 24, byteLen);
        BasisUIGeometry.putI32LE(buf, off + 28, 0);
        System.arraycopy(rgbaPixels, 0, buf, off + 32, byteLen);
        return recLen;
    }

    private static int appendRegisterImagePng(byte[] buf, int off, int imageId, byte[] pngBytes) {
        int byteLen = pngBytes.length;
        int recLen = BasisUIGeometry.align8(32 + byteLen);
        Arrays.fill(buf, off, off + recLen, (byte) 0);
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_REGISTER_IMAGE);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, recLen);
        BasisUIGeometry.putI32LE(buf, off + 8, imageId);
        BasisUIGeometry.putI32LE(buf, off + 12, BasisUIGeometry.IMAGE_FORMAT_PNG);
        BasisUIGeometry.putI32LE(buf, off + 16, 0);
        BasisUIGeometry.putI32LE(buf, off + 20, 0);
        BasisUIGeometry.putI32LE(buf, off + 24, byteLen);
        BasisUIGeometry.putI32LE(buf, off + 28, 0);
        System.arraycopy(pngBytes, 0, buf, off + 32, byteLen);
        return recLen;
    }

    private static void writeU32BE(ByteArrayOutputStream out, int v) {
        out.write((v >>> 24) & 0xFF);
        out.write((v >>> 16) & 0xFF);
        out.write((v >>> 8) & 0xFF);
        out.write(v & 0xFF);
    }

    private static void writePngChunk(ByteArrayOutputStream out, String type, byte[] data) {
        byte[] typeBytes = type.getBytes(StandardCharsets.US_ASCII);
        writeU32BE(out, data.length);
        out.write(typeBytes, 0, 4);
        if (data.length > 0) {
            out.write(data, 0, data.length);
        }
        CRC32 crc = new CRC32();
        crc.update(typeBytes, 0, 4);
        if (data.length > 0) {
            crc.update(data, 0, data.length);
        }
        writeU32BE(out, (int) crc.getValue());
    }

    private static byte[] createSolidGrayscalePng(int width, int height) {
        ByteArrayOutputStream out = new ByteArrayOutputStream(4096);
        byte[] sig = new byte[] {
            (byte) 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A
        };
        out.write(sig, 0, sig.length);

        ByteArrayOutputStream ihdr = new ByteArrayOutputStream(13);
        writeU32BE(ihdr, width);
        writeU32BE(ihdr, height);
        ihdr.write(1); // 1-bit depth
        ihdr.write(0); // grayscale
        ihdr.write(0); // deflate compression
        ihdr.write(0); // default filter
        ihdr.write(0); // no interlace
        writePngChunk(out, "IHDR", ihdr.toByteArray());

        int rowBytes = 1 + ((width + 7) / 8);
        byte[] raw = new byte[height * rowBytes];
        Deflater deflater = new Deflater();
        deflater.setInput(raw, 0, raw.length);
        deflater.finish();
        ByteArrayOutputStream idat = new ByteArrayOutputStream(4096);
        byte[] buf = new byte[4096];
        while (!deflater.finished()) {
            int n = deflater.deflate(buf);
            if (n <= 0) {
                break;
            }
            idat.write(buf, 0, n);
        }
        deflater.end();
        writePngChunk(out, "IDAT", idat.toByteArray());
        writePngChunk(out, "IEND", new byte[0]);
        return out.toByteArray();
    }

    private static int appendUnregisterImage(byte[] buf, int off, int imageId) {
        Arrays.fill(buf, off, off + 16, (byte) 0);
        BasisUIGeometry.putU16LE(buf, off, BasisUIGeometry.OP_UNREGISTER_IMAGE);
        BasisUIGeometry.putU16LE(buf, off + 2, 0);
        BasisUIGeometry.putI32LE(buf, off + 4, 16);
        BasisUIGeometry.putI32LE(buf, off + 8, imageId);
        BasisUIGeometry.putI32LE(buf, off + 12, 0);
        return 16;
    }

    private static Bitmap renderViewToBitmap(View view, int w, int h) {
        Bitmap bmp = Bitmap.createBitmap(Math.max(1, w), Math.max(1, h), Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(bmp);
        view.draw(canvas);
        return bmp;
    }

    private static double horizontalAlphaCentroidX(Bitmap bmp) {
        return horizontalAlphaCentroidXInYRange(bmp, 0, bmp.getHeight());
    }

    private static double horizontalAlphaCentroidXInYRange(Bitmap bmp, int yStart, int yEnd) {
        int w = bmp.getWidth();
        int h = bmp.getHeight();
        int y0 = Math.max(0, yStart);
        int y1 = Math.min(h, yEnd);
        double weightedSum = 0.0;
        double alphaSum = 0.0;
        for (int y = y0; y < y1; y++) {
            for (int x = 0; x < w; x++) {
                int alpha = (bmp.getPixel(x, y) >>> 24) & 0xFF;
                if (alpha > 0) {
                    weightedSum += ((double) x + 0.5) * (double) alpha;
                    alphaSum += (double) alpha;
                }
            }
        }
        return (alphaSum > 0.0) ? (weightedSum / alphaSum) : -1.0;
    }

    @Test
    public void staticLayoutTypographyWeightAlignMaxLinesAndEllipsis() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage, new FrameLayout.LayoutParams(400, 200));
                BasisUIHost host = new BasisUIHost(70, 1, 2.0, stage);
                host.deterministicMeasure = false;
                try {
                    // 1. Bold (700) width must strictly exceed Regular (400).
                    double[] reg = host.onMeasure(1, "TypographySample", 16.0, false, 0.0, 400, 0, 0, 0);
                    double[] bold = host.onMeasure(2, "TypographySample", 16.0, false, 0.0, 700, 0, 0, 0);
                    assertTrue("Bold width must strictly exceed Regular width", bold[0] > reg[0]);

                    // 2. max_lines=2 truncation height < unclamped height & ellipsis applied on line 2.
                    String longCopy =
                            "Long multi-line copy designed to exceed two lines inside a 120px box so max_lines truncation and ellipsis are observable.";
                    double[] unclamped =
                            host.onMeasure(3, longCopy, 16.0, true, 120.0, 400, 0, 0, 0);
                    double[] clamped =
                            host.onMeasure(4, longCopy, 16.0, true, 120.0, 400, 0, 2, 1);
                    assertTrue(unclamped[4] > 2.0);
                    assertEquals(2.0, clamped[4], 0.001);
                    assertTrue(clamped[1] < unclamped[1]);
                    StaticLayout clampedLayout = host.getStaticLayout(4);
                    assertNotNull(clampedLayout);
                    assertEquals(2, clampedLayout.getLineCount());
                    assertTrue(
                            "Ellipsized max_lines=2 StaticLayout must report ellipsisCount > 0 on last line",
                            clampedLayout.getEllipsisCount(1) > 0);

                    // 3. Hard newline count ("A\nB\n" -> 3 lines in both constrained & unconstrained modes).
                    double[] nlNoMax = host.onMeasure(5, "A\nB\n", 16.0, false, 0.0, 400, 0, 0, 0);
                    double[] nlWithMax = host.onMeasure(6, "A\nB\n", 16.0, true, 200.0, 400, 0, 0, 0);
                    assertEquals(3.0, nlNoMax[4], 0.001);
                    assertEquals(3.0, nlWithMax[4], 0.001);

                    // 4. Clean up direct measure entries before pool check.
                    for (int id = 1; id <= 6; id++) {
                        host.onPhysicalDestroy(id);
                    }
                    assertTrue(host.isPoolClean());
                } finally {
                    assertEquals(0, host.destroyHost());
                    activity.screen.removeView(stage);
                }
            });
        }
    }

    @Test
    public void mediaFormsEndToEndImagesCanvasDrawImageFormsClippingAndKeyboardAvoidance() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);

            final BasisUIViews.RootContainerView[] stageHolder = new BasisUIViews.RootContainerView[1];
            final BasisUIHost[] hostHolder = new BasisUIHost[1];
            final int[] instHolder = new int[1];
            final int[] jniBaseline = new int[3];

            try {
                scenario.onActivity(activity -> {
                    // Verify Article.png is packaged into APK assets.
                    try (InputStream is = activity.getAssets().open("Article.png")) {
                        assertTrue("Article.png asset must be non-empty", is.read() >= 0);
                    } catch (IOException e) {
                        throw new AssertionError("Missing bundled asset Article.png", e);
                    }

                    int[] diag = activity.uiHost.getJniDiagnostics();
                    System.arraycopy(diag, 0, jniBaseline, 0, 3);

                    BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage, new FrameLayout.LayoutParams(780, 1600));
                    stageHolder[0] = stage;

                    BasisUIHost host = new BasisUIHost(71, 1, 2.0, stage);
                    host.deterministicMeasure = false;
                    host.autoFlushInteractiveEvents = true;
                    host.enableSystemHaptics = false;
                    assertTrue(host.isAutoLoadImages());
                    hostHolder[0] = host;

                    int inst = host.mountMediaForms(390.0, 800.0, false, 0.0, 0.0, 0.0, 0.0);
                    assertTrue(inst > 0);
                    instHolder[0] = inst;
                    host.setActiveInstance(inst);

                    // Initial mount frame; subsequent async image callbacks auto-flush without manual tickInstance!
                    assertEquals(1, host.tickInstance(inst));
                    assertEquals(3, host.getActiveRegisteredImageCount());
                    assertEquals(
                            3, host.stat(inst, BasisUIGeometry.STAT_ACTIVE_REGISTERED_IMAGES));
                });

                // Poll main thread WITHOUT calling manual tickInstance for async BitmapFactory/memory decodes & failures.
                long deadline = SystemClock.uptimeMillis() + 5000L;
                final boolean[] settled = { false };
                final String[] lastStatus = { "" };
                while (!settled[0] && SystemClock.uptimeMillis() < deadline) {
                    scenario.onActivity(activity -> {
                        BasisUIViews.TextNodeView st =
                                (BasisUIViews.TextNodeView)
                                        hostHolder[0].viewWithAccessibilityLabel("MediaFormsStatus");
                        BasisUIViews.ImageNodeView tinted =
                                (BasisUIViews.ImageNodeView)
                                        hostHolder[0].viewWithAccessibilityLabel("TintedMemoryImage");
                        if (st != null) {
                            lastStatus[0] = st.renderedText;
                            settled[0] =
                                    st.renderedText.contains("loaded=3")
                                            && st.renderedText.contains("failed=2")
                                            && st.renderedText.contains("asset=288x96")
                                            && tinted != null
                                            && tinted.loadedBitmap != null;
                        }
                    });
                    if (!settled[0]) {
                        SystemClock.sleep(20);
                    }
                }
                assertTrue(
                        "Async image callbacks did not auto-flush; status=" + lastStatus[0],
                        settled[0]);

                scenario.onActivity(activity -> {
                    BasisUIHost host = hostHolder[0];
                    int inst = instHolder[0];
                    host.layoutTree();

                    // 1. Intrinsic size backfill & loadedBitmap on memory RGBA8, memory PNG, asset://Article.png.
                    BasisUIViews.ImageNodeView memRgba =
                            (BasisUIViews.ImageNodeView)
                                    host.viewWithAccessibilityLabel("MemoryRgbaImage");
                    BasisUIViews.ImageNodeView memPng =
                            (BasisUIViews.ImageNodeView)
                                    host.viewWithAccessibilityLabel("MemoryPngImage");
                    BasisUIViews.ImageNodeView assetImg =
                            (BasisUIViews.ImageNodeView)
                                    host.viewWithAccessibilityLabel("AssetImage");
                    BasisUIViews.ImageNodeView tintedImg =
                            (BasisUIViews.ImageNodeView)
                                    host.viewWithAccessibilityLabel("TintedMemoryImage");
                    BasisUIViews.ImageNodeView invalidImg =
                            (BasisUIViews.ImageNodeView)
                                    host.viewWithAccessibilityLabel("InvalidAssetImage");
                    BasisUIViews.ImageNodeView blockedHttp =
                            (BasisUIViews.ImageNodeView)
                                    host.viewWithAccessibilityLabel("BlockedHttpImage");
                    assertNotNull(memRgba);
                    assertNotNull(memPng);
                    assertNotNull(assetImg);
                    assertNotNull(tintedImg);
                    assertNotNull(invalidImg);
                    assertNotNull(blockedHttp);

                    assertNotNull(memRgba.loadedBitmap);
                    assertNotNull(memPng.loadedBitmap);
                    assertNotNull(assetImg.loadedBitmap);
                    assertNotNull(tintedImg.loadedBitmap);
                    assertNull(invalidImg.loadedBitmap);
                    assertNull(blockedHttp.loadedBitmap);

                    assertEquals(288.0, BasisUIGeometry.pixelToLogical(assetImg.getWidth(), 2.0), 0.5);
                    assertEquals(96.0, BasisUIGeometry.pixelToLogical(assetImg.getHeight(), 2.0), 0.5);
                    assertEquals(2.0, BasisUIGeometry.pixelToLogical(memRgba.getWidth(), 2.0), 0.5);
                    assertEquals(2.0, BasisUIGeometry.pixelToLogical(memRgba.getHeight(), 2.0), 0.5);
                    assertEquals(2.0, BasisUIGeometry.pixelToLogical(memPng.getWidth(), 2.0), 0.5);
                    assertEquals(2.0, BasisUIGeometry.pixelToLogical(memPng.getHeight(), 2.0), 0.5);

                    // Unified unloaded & tint drawing readback:
                    // - TintedMemoryImage (loaded, tint=0x0080ffff) -> blue tint (R=0, G~128, B=255, A=255).
                    Bitmap tintedBmp = renderViewToBitmap(tintedImg, tintedImg.getWidth(), tintedImg.getHeight());
                    try {
                        int px = BasisUIGeometry.argbToRgba(
                                tintedBmp.getPixel(tintedBmp.getWidth() / 2, tintedBmp.getHeight() / 2));
                        assertEquals(0, (px >>> 24) & 0xFF);
                        assertTrue(Math.abs(((px >>> 16) & 0xFF) - 128) <= 2);
                        assertEquals(255, (px >>> 8) & 0xFF);
                        assertEquals(255, px & 0xFF);
                    } finally {
                        tintedBmp.recycle();
                    }

                    // - InvalidAssetImage (unloaded, tint=Red 0xff0000ff) -> MUST stay transparent (not solid red).
                    Bitmap invalidBmp =
                            renderViewToBitmap(invalidImg, invalidImg.getWidth(), invalidImg.getHeight());
                    try {
                        int px = BasisUIGeometry.argbToRgba(
                                invalidBmp.getPixel(invalidBmp.getWidth() / 2, invalidBmp.getHeight() / 2));
                        assertEquals(0x00000000, px);
                    } finally {
                        invalidBmp.recycle();
                    }

                    // 2. @locus.RenderOp::DrawImage Android Canvas pixel readback (all 10 probes).
                    BasisUIViews.CanvasNodeView canvas =
                            (BasisUIViews.CanvasNodeView)
                                    host.viewWithAccessibilityLabel("DrawImageCanvas");
                    assertNotNull(canvas);
                    assertTrue(canvas.hasBacking());
                    assertEquals(0xff0000ff, canvas.sampleLogicalRgba(10.0, 10.0));
                    assertEquals(0x00ff00ff, canvas.sampleLogicalRgba(30.0, 10.0));
                    assertEquals(0x0000ffff, canvas.sampleLogicalRgba(10.0, 30.0));
                    assertEquals(0xffff00ff, canvas.sampleLogicalRgba(30.0, 30.0));
                    assertEquals(0xff0000ff, canvas.sampleLogicalRgba(50.0, 10.0));
                    assertEquals(0x00ff00ff, canvas.sampleLogicalRgba(70.0, 10.0));
                    assertEquals(0x0000ffff, canvas.sampleLogicalRgba(50.0, 30.0));
                    assertEquals(0xffff00ff, canvas.sampleLogicalRgba(70.0, 30.0));
                    assertEquals(0x00000000, canvas.sampleLogicalRgba(40.5, 0.5));
                    assertEquals(0xffff00ff, canvas.sampleLogicalRgba(100.0, 20.0));

                    // 3. Live StaticLayout typography in View tree.
                    BasisUIViews.TextNodeView regText =
                            (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("RegularText");
                    BasisUIViews.TextNodeView boldText =
                            (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("BoldText");
                    BasisUIViews.TextNodeView reactText =
                            (BasisUIViews.TextNodeView)
                                    host.viewWithAccessibilityLabel("ReactiveWeightText");
                    BasisUIViews.TextNodeView centeredText =
                            (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("CenteredText");
                    BasisUIViews.TextNodeView rightText =
                            (BasisUIViews.TextNodeView)
                                    host.viewWithAccessibilityLabel("RightAlignedText");
                    BasisUIViews.TextNodeView unclampedText =
                            (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("UnclampedText");
                    BasisUIViews.TextNodeView clampedText =
                            (BasisUIViews.TextNodeView) host.viewWithAccessibilityLabel("ClampedText");
                    BasisUIViews.TextNodeView hardNewlineText =
                            (BasisUIViews.TextNodeView)
                                    host.viewWithAccessibilityLabel("HardNewlineText");
                    BasisUIViews.ButtonNodeView toggleWeightBtn =
                            (BasisUIViews.ButtonNodeView)
                                    host.viewWithAccessibilityLabel("ToggleWeightBtn");
                    assertNotNull(regText);
                    assertNotNull(boldText);
                    assertNotNull(reactText);
                    assertNotNull(centeredText);
                    assertNotNull(rightText);
                    assertNotNull(unclampedText);
                    assertNotNull(clampedText);
                    assertNotNull(hardNewlineText);
                    assertNotNull(toggleWeightBtn);

                    assertTrue(boldText.pixelWidth() > regText.pixelWidth());
                    assertTrue(clampedText.pixelHeight() < unclampedText.pixelHeight());
                    StaticLayout clampedSL = host.getStaticLayout(clampedText.shapedTextId);
                    assertNotNull(clampedSL);
                    assertEquals(2, clampedSL.getLineCount());
                    assertTrue(clampedSL.getEllipsisCount(1) > 0);
                    assertTrue(hardNewlineText.pixelHeight() > regText.pixelHeight() * 2.2);

                    int reactWBefore = reactText.pixelWidth();
                    assertTrue(toggleWeightBtn.triggerPress());
                    assertTrue(reactText.pixelWidth() > reactWBefore);

                    Bitmap centerTxtBmp =
                            renderViewToBitmap(centeredText, centeredText.getWidth(), centeredText.getHeight());
                    Bitmap rightTxtBmp =
                            renderViewToBitmap(rightText, rightText.getWidth(), rightText.getHeight());
                    try {
                        double centerCx = horizontalAlphaCentroidX(centerTxtBmp);
                        double rightCx = horizontalAlphaCentroidX(rightTxtBmp);
                        assertTrue(
                                "Center-aligned text centroid expected near center, got " + centerCx,
                                centerCx > centeredText.getWidth() * 0.35
                                        && centerCx < centeredText.getWidth() * 0.65);
                        assertTrue(
                                "End-aligned text centroid expected near right, got " + rightCx,
                                rightCx > rightText.getWidth() * 0.70);
                    } finally {
                        centerTxtBmp.recycle();
                        rightTxtBmp.recycle();
                    }

                    // 4. ContainerBuilder::clips_to_bounds(true) hardware + software pixel clipping.
                    BasisUIViews.NodeView clippedCard =
                            host.viewWithAccessibilityLabel("ClippedCard");
                    assertNotNull(clippedCard);
                    assertTrue(clippedCard.isClipsToBounds());
                    assertTrue(clippedCard.getClipToOutline());
                    assertTrue(clippedCard.getClipChildren());

                    ViewGroup cardParent = (ViewGroup) clippedCard.getParent();
                    assertNotNull(cardParent);
                    int parentW = cardParent.getWidth();
                    int parentH = cardParent.getHeight();
                    assertTrue(
                            "Expected bounded cardParent width near 780px, got " + parentW,
                            parentW >= 778 && parentW <= 782);
                    assertTrue(
                            "Expected bounded cardParent height in (0, 4000], got " + parentH,
                            parentH > 0 && parentH <= 4000);
                    int cx = clippedCard.getLeft();
                    int cy = clippedCard.getTop();
                    int winW = Math.min(260, Math.max(200, parentW - cx));
                    int winH = Math.min(180, Math.max(100, parentH - cy));
                    Bitmap localBmp =
                            Bitmap.createBitmap(winW, winH, Bitmap.Config.ARGB_8888);
                    try {
                        Canvas localCanvas = new Canvas(localBmp);
                        localCanvas.translate(-cx, -cy);
                        cardParent.draw(localCanvas);
                        int insidePx =
                                BasisUIGeometry.argbToRgba(localBmp.getPixel(80, 40));
                        assertTrue("Inside ClippedCard must be green", ((insidePx >>> 16) & 0xFF) > 240);
                        assertTrue(((insidePx >>> 24) & 0xFF) < 20);
                        int rightOverflowPx =
                                BasisUIGeometry.argbToRgba(localBmp.getPixel(190, 40));
                        assertEquals(
                                "Right overflow outside ClippedCard must be clipped",
                                0x00000000,
                                rightOverflowPx);
                        int cornerPx =
                                BasisUIGeometry.argbToRgba(localBmp.getPixel(2, 2));
                        assertEquals(
                                "Rounded corner outside r=16 arc must be clipped",
                                0x00000000,
                                cornerPx);
                    } finally {
                        localBmp.recycle();
                    }

                    // 5. Form attributes, on_submit & dynamic unmount RC cleanup.
                    BasisUIViews.EditTextNodeView emailField =
                            (BasisUIViews.EditTextNodeView)
                                    host.viewWithAccessibilityLabel("EmailField");
                    BasisUIViews.EditTextNodeView pwField =
                            (BasisUIViews.EditTextNodeView)
                                    host.viewWithAccessibilityLabel("PasswordField");
                    BasisUIViews.EditTextNodeView dynField =
                            (BasisUIViews.EditTextNodeView)
                                    host.viewWithAccessibilityLabel("DynamicSubmitField");
                    BasisUIViews.ButtonNodeView toggleDynBtn =
                            (BasisUIViews.ButtonNodeView)
                                    host.viewWithAccessibilityLabel("ToggleDynamicBtn");
                    BasisUIViews.TextNodeView statusView =
                            (BasisUIViews.TextNodeView)
                                    host.viewWithAccessibilityLabel("MediaFormsStatus");
                    assertNotNull(emailField);
                    assertNotNull(pwField);
                    assertNotNull(dynField);
                    assertNotNull(toggleDynBtn);
                    assertNotNull(statusView);

                    assertEquals(BasisUIGeometry.AUTOFILL_EMAIL, emailField.liveAutofillKind());
                    assertEquals(
                            InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS,
                            emailField.getEditText().getInputType() & InputType.TYPE_MASK_VARIATION);
                    assertEquals(
                            EditorInfo.IME_ACTION_NEXT,
                            emailField.getEditText().getImeOptions() & EditorInfo.IME_MASK_ACTION);
                    assertTrue(
                            (emailField.getEditText().getInputType()
                                            & InputType.TYPE_TEXT_FLAG_AUTO_CORRECT)
                                    != 0);
                    assertFalse(
                            emailField.getEditText().getTransformationMethod()
                                    instanceof PasswordTransformationMethod);

                    assertEquals(BasisUIGeometry.AUTOFILL_PASSWORD, pwField.liveAutofillKind());
                    assertEquals(
                            EditorInfo.IME_ACTION_DONE,
                            pwField.getEditText().getImeOptions() & EditorInfo.IME_MASK_ACTION);
                    assertEquals(
                            0,
                            pwField.getEditText().getInputType()
                                    & InputType.TYPE_TEXT_FLAG_AUTO_CORRECT);
                    assertTrue(
                            pwField.getEditText().getTransformationMethod()
                                    instanceof PasswordTransformationMethod);

                    assertEquals(BasisUIGeometry.AUTOFILL_USERNAME, dynField.liveAutofillKind());
                    assertEquals(
                            EditorInfo.IME_ACTION_GO,
                            dynField.getEditText().getImeOptions() & EditorInfo.IME_MASK_ACTION);

                    // Real EditText IME submit fires on_submit & updates status text.
                    assertTrue(pwField.getEditText().requestFocus());
                    pwField.getEditText().append("s3cr3t");
                    pwField.getEditText().onEditorAction(EditorInfo.IME_ACTION_DONE);
                    assertTrue(
                            "on_submit should increment submits=1, got: " + statusView.renderedText,
                            statusView.renderedText.contains("submits=1"));

                    // 6. Plain scroll_view keyboard avoidance when PasswordField is focused & keyboard rises.
                    BasisUIViews.ScrollNodeView scrollView =
                            (BasisUIViews.ScrollNodeView)
                                    host.viewWithAccessibilityLabel("MediaFormsScroll");
                    assertNotNull(scrollView);
                    int baseContentHPx = scrollView.getContentContainer().getHeight();
                    assertEquals(
                            1,
                            host.enqueueEnvironment(
                                    false, 390.0, 800.0, 2.0, 0.0, 0.0, 0.0, 0.0, 300.0, 1.0, inst));
                    assertEquals(1, host.tickInstance(inst));
                    assertTrue(
                            "Expected content height expansion >= +600px",
                            scrollView.getContentContainer().getHeight() >= baseContentHPx + 598);
                    assertTrue(
                            "Expected plain scroll_view to auto-scroll focused PasswordField into view",
                            scrollView.getInnerScrollView().getScrollY() > 0);

                    // Dismiss keyboard -> content height restores cleanly.
                    assertEquals(
                            1,
                            host.enqueueEnvironment(
                                    false, 390.0, 800.0, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, inst));
                    assertEquals(1, host.tickInstance(inst));
                    assertTrue(
                            Math.abs(scrollView.getContentContainer().getHeight() - baseContentHPx) <= 2);

                    // 7. Unmount dynamic subtree -> registered image & on_submit callback cleaned up.
                    int cbsBefore = host.stat(inst, BasisUIGeometry.STAT_ACTIVE_CALLBACKS);
                    assertTrue(toggleDynBtn.triggerPress());
                    assertEquals(2, host.getActiveRegisteredImageCount());
                    assertEquals(
                            2, host.stat(inst, BasisUIGeometry.STAT_ACTIVE_REGISTERED_IMAGES));
                    assertEquals(
                            cbsBefore - 1, host.stat(inst, BasisUIGeometry.STAT_ACTIVE_CALLBACKS));

                    // Teardown & strict cleanliness.
                    assertEquals(1, host.disposeInstance(inst));
                    instHolder[0] = 0;
                    assertTrue(host.isPoolClean());
                    assertEquals(0, host.getActiveViewCount());
                    assertEquals(0, host.getActiveRegisteredImageCount());
                    assertEquals(0, host.getActiveCanvasBackingCount());
                    assertEquals(0, host.destroyHost());
                    hostHolder[0] = null;

                    int[] jniAfter = activity.uiHost.getJniDiagnostics();
                    assertEquals(jniBaseline[0], jniAfter[0]);
                    assertEquals(jniBaseline[1], jniAfter[1]);
                    assertEquals(0, jniAfter[2]);
                });
            } finally {
                scenario.onActivity(activity -> {
                    if (hostHolder[0] != null) {
                        if (instHolder[0] > 0) {
                            hostHolder[0].disposeInstance(instHolder[0]);
                            instHolder[0] = 0;
                        }
                        assertEquals(0, hostHolder[0].destroyHost());
                        hostHolder[0] = null;
                    }
                    if (stageHolder[0] != null && stageHolder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stageHolder[0].getParent()).removeView(stageHolder[0]);
                    }
                    assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                });
            }
        }
    }

    @Test
    public void mediaFormsFileUriTraversalUnregisterAnd200RoundBitmapFactoryZeroJniLeaks() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);

            final byte[] png2x2 = new byte[] {
                (byte) 0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d,
                0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00, 0x00, 0x02, 0x08,
                0x06, 0x00, 0x00, 0x00, 0x72, (byte) 0xb6, 0x0d, 0x24, 0x00, 0x00, 0x00, 0x14,
                0x49, 0x44, 0x41, 0x54, 0x78, (byte) 0x9c, 0x63, (byte) 0xf8, (byte) 0xcf,
                (byte) 0xc0, (byte) 0xf0, 0x1f, 0x0c, (byte) 0x81, 0x34, 0x10, 0x30,
                (byte) 0xfc, 0x07, 0x00, 0x47, (byte) 0xca, 0x08, (byte) 0xf8, (byte) 0x8b,
                0x4e, 0x43, (byte) 0x85, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44,
                (byte) 0xae, 0x42, 0x60, (byte) 0x82
            };

            final File[] tmpFileHolder = new File[1];
            final BasisUIViews.RootContainerView[] stageHolder = new BasisUIViews.RootContainerView[1];
            final BasisUIHost[] fhostHolder = new BasisUIHost[1];
            final int[] jniBaseline = new int[3];

            try {
                // Part 1: file:/// PNG decode, asset://../ traversal rejection, source switch clear,
                // and OP_REGISTER_IMAGE / OP_UNREGISTER_IMAGE lifecycle.
                scenario.onActivity(activity -> {
                    int[] diag = activity.uiHost.getJniDiagnostics();
                    System.arraycopy(diag, 0, jniBaseline, 0, 3);

                    File tmpFile = new File(activity.getCacheDir(), "basis_android_file_test.png");
                    try (FileOutputStream fos = new FileOutputStream(tmpFile)) {
                        fos.write(png2x2);
                    } catch (IOException e) {
                        throw new AssertionError("Failed to write temp PNG file", e);
                    }
                    tmpFileHolder[0] = tmpFile;

                    BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage, new FrameLayout.LayoutParams(780, 1600));
                    stageHolder[0] = stage;

                    BasisUIHost fhost = new BasisUIHost(88, 1, 2.0, stage);
                    fhost.deterministicMeasure = false;
                    assertTrue(fhost.isAutoLoadImages());
                    fhostHolder[0] = fhost;

                    byte[] frame = new byte[2048];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_IMAGE);
                    off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_IMAGE);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendInsertChild(frame, off, 0, 2, 1);
                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 20.0, 20.0);
                    off += appendSetLayoutFrame(frame, off, 2, 24.0, 0.0, 20.0, 20.0);
                    off += appendSetImage(frame, off, 1, 1, 0, "file://" + tmpFile.getAbsolutePath());
                    off += appendSetImage(frame, off, 2, 2, 0, "asset://../Article.png");
                    initDownlinkHeader(frame, off, 88, 1, 0, 8, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                });

                long fileDeadline = SystemClock.uptimeMillis() + 3000L;
                final boolean[] fileLoaded = { false };
                while (!fileLoaded[0] && SystemClock.uptimeMillis() < fileDeadline) {
                    scenario.onActivity(activity -> {
                        BasisUIViews.ImageNodeView img1 =
                                (BasisUIViews.ImageNodeView) fhostHolder[0].viewForId(1);
                        fileLoaded[0] = img1 != null && img1.loadedBitmap != null;
                    });
                    if (!fileLoaded[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue("file:/// PNG did not decode asynchronously", fileLoaded[0]);
                SystemClock.sleep(60);

                scenario.onActivity(activity -> {
                    BasisUIHost fhost = fhostHolder[0];
                    BasisUIViews.ImageNodeView img1 = (BasisUIViews.ImageNodeView) fhost.viewForId(1);
                    BasisUIViews.ImageNodeView img2 = (BasisUIViews.ImageNodeView) fhost.viewForId(2);
                    assertNotNull(img1.loadedBitmap);
                    assertEquals(2, img1.loadedBitmap.getWidth());
                    assertEquals(2, img1.loadedBitmap.getHeight());
                    assertNull("asset://../ traversal must be rejected", img2.loadedBitmap);

                    // Switch img1 to nonexistent file -> clears loadedBitmap immediately and stays null.
                    byte[] frame = new byte[2048];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetImage(
                            frame, off, 1, 3, 0, "file:///nonexistent_basis_image_xyz.png");
                    initDownlinkHeader(frame, off, 88, 2, 1, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertNull(img1.loadedBitmap);

                    // Register memory://99 -> loads cleanly.
                    byte[] white2x2 = new byte[16];
                    Arrays.fill(white2x2, (byte) 0xFF);
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendRegisterImageRgba8(frame, off, 99, 2, 2, white2x2);
                    off += appendSetImage(frame, off, 1, 4, 0, "memory://99");
                    initDownlinkHeader(frame, off, 88, 3, 2, 2, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(1, fhost.getActiveRegisteredImageCount());
                });

                long memDeadline = SystemClock.uptimeMillis() + 3000L;
                final boolean[] memLoaded = { false };
                while (!memLoaded[0] && SystemClock.uptimeMillis() < memDeadline) {
                    scenario.onActivity(activity -> {
                        BasisUIViews.ImageNodeView img1 =
                                (BasisUIViews.ImageNodeView) fhostHolder[0].viewForId(1);
                        memLoaded[0] = img1 != null && img1.loadedBitmap != null;
                    });
                    if (!memLoaded[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue("memory://99 did not load asynchronously", memLoaded[0]);

                scenario.onActivity(activity -> {
                    BasisUIHost fhost = fhostHolder[0];
                    BasisUIViews.ImageNodeView img1 = (BasisUIViews.ImageNodeView) fhost.viewForId(1);
                    byte[] frame = new byte[512];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendUnregisterImage(frame, off, 99);
                    initDownlinkHeader(frame, off, 88, 4, 3, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(0, fhost.getActiveRegisteredImageCount());

                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetImage(frame, off, 1, 5, 0, "memory://99");
                    initDownlinkHeader(frame, off, 88, 5, 4, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertNull(img1.loadedBitmap);
                });
                SystemClock.sleep(60);

                scenario.onActivity(activity -> {
                    BasisUIViews.ImageNodeView img1 =
                            (BasisUIViews.ImageNodeView) fhostHolder[0].viewForId(1);
                    assertNull("Unregistered memory://99 must fail to reload", img1.loadedBitmap);
                    assertEquals(0, fhostHolder[0].destroyHost());
                    fhostHolder[0] = null;
                });

                // Part 2: 200-round high-frequency ROOT_MEDIA_FORMS async BitmapFactory mount/dispose stress -> 0 JNI leaks!
                for (int batch = 0; batch < 20; batch++) {
                    final int batchIdx = batch;
                    scenario.onActivity(activity -> {
                        for (int r = 0; r < 10; r++) {
                            int round = batchIdx * 10 + r;
                            BasisUIHost host = new BasisUIHost(round + 1, 1, 2.0, stageHolder[0]);
                            host.deterministicMeasure = false;
                            host.autoFlushInteractiveEvents = true;
                            host.enableSystemHaptics = false;
                            int inst =
                                    host.mountMediaForms(
                                            390.0, 800.0, (round & 1) != 0, 0.0, 0.0, 0.0, 0.0);
                            assertTrue(inst > 0);
                            host.setActiveInstance(inst);
                            assertEquals(1, host.tickInstance(inst));
                            assertEquals(
                                    "round " + round + " dispose not clean",
                                    1,
                                    host.disposeInstance(inst));
                            assertTrue(host.isPoolClean());
                            assertEquals(0, host.getActiveViewCount());
                            assertEquals(0, host.getActiveRegisteredImageCount());
                            assertEquals(0, host.getActiveCanvasBackingCount());
                            assertEquals(0, host.destroyHost());
                        }
                    });
                    SystemClock.sleep(10);
                }

                // Allow any in-flight background decodes to drain cleanly and assert zero JNI leaks.
                SystemClock.sleep(150);
                scenario.onActivity(activity -> {
                    int[] diag = activity.uiHost.getJniDiagnostics();
                    assertEquals(jniBaseline[0], diag[0]);
                    assertEquals(jniBaseline[1], diag[1]);
                    assertEquals(0, diag[2]);
                });
            } finally {
                if (tmpFileHolder[0] != null) {
                    //noinspection ResultOfMethodCallIgnored
                    tmpFileHolder[0].delete();
                }
                scenario.onActivity(activity -> {
                    if (fhostHolder[0] != null) {
                        assertEquals(0, fhostHolder[0].destroyHost());
                        fhostHolder[0] = null;
                    }
                    if (stageHolder[0] != null && stageHolder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stageHolder[0].getParent()).removeView(stageHolder[0]);
                    }
                    assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                });
            }
        }
    }

    @Test
    public void staticRequestFrameForInstanceWakesAndRejectsInvalid() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);

            assertEquals(0, BasisUIHost.requestFrameForInstance(0));
            assertEquals(0, BasisUIHost.requestFrameForInstance(-1));
            assertEquals(0, UiNative.requestFrameForInstance(0));
            assertEquals(0, UiNative.requestFrameForInstance(999999));

            final BasisUIViews.RootContainerView[] stageHolder = new BasisUIViews.RootContainerView[1];
            final BasisUIHost[] hostHolder = new BasisUIHost[1];
            final int[] instHolder = new int[1];
            final int[] jniBaseline = new int[3];

            try {
                scenario.onActivity(activity -> {
                    int[] diag = activity.uiHost.getJniDiagnostics();
                    System.arraycopy(diag, 0, jniBaseline, 0, 3);

                    BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage);
                    stageHolder[0] = stage;

                    BasisUIHost host = new BasisUIHost(91, 1, 2.0, stage);
                    host.autoFlushInteractiveEvents = false;
                    hostHolder[0] = host;

                    int inst = host.mountShowcase(390.0, 600.0, false, 0.0, 0.0, 0.0, 0.0);
                    assertTrue(inst > 0);
                    instHolder[0] = inst;
                    host.setActiveInstance(inst);
                    assertEquals(1, host.tickInstance(inst));
                    assertEquals(0, host.getWakeCount());
                    assertEquals(0, host.getWakeFlushCount());

                    AtomicInteger bgRc = new AtomicInteger(0);
                    Thread bg = new Thread(() -> bgRc.set(BasisUIHost.requestFrameForInstance(inst)));
                    bg.start();
                    try {
                        bg.join(5000L);
                        assertFalse("Static wake background thread hung", bg.isAlive());
                    } catch (InterruptedException e) {
                        Thread.currentThread().interrupt();
                        throw new AssertionError(e);
                    }
                    assertEquals(1, bgRc.get());
                    assertEquals(1, host.getWakeCount());
                });

                long deadline = SystemClock.uptimeMillis() + 3000L;
                boolean[] flushed = { false };
                while (!flushed[0] && SystemClock.uptimeMillis() < deadline) {
                    scenario.onActivity(activity -> flushed[0] = hostHolder[0].getWakeFlushCount() >= 1);
                    if (!flushed[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue("Expected static requestFrameForInstance wake flush", flushed[0]);

                scenario.onActivity(activity -> {
                    BasisUIHost host = hostHolder[0];
                    int inst = instHolder[0];
                    assertEquals(1, host.disposeInstance(inst));
                    assertTrue(host.isPoolClean());
                    assertEquals(0, BasisUIHost.requestFrameForInstance(inst));
                    assertEquals(0, host.destroyHost());
                    hostHolder[0] = null;
                    instHolder[0] = 0;

                    int[] diag = activity.uiHost.getJniDiagnostics();
                    assertEquals(jniBaseline[0], diag[0]);
                    assertEquals(jniBaseline[1], diag[1]);
                    assertEquals(0, diag[2]);
                });
            } finally {
                scenario.onActivity(activity -> {
                    if (hostHolder[0] != null) {
                        if (instHolder[0] > 0) {
                            hostHolder[0].disposeInstance(instHolder[0]);
                        }
                        assertEquals(0, hostHolder[0].destroyHost());
                        hostHolder[0] = null;
                    }
                    if (stageHolder[0] != null && stageHolder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stageHolder[0].getParent()).removeView(stageHolder[0]);
                    }
                    assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                });
            }
        }
    }

    @Test
    public void adaptiveWidthTextAndCanvasTextAlignmentPixelReadback() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            scenario.onActivity(activity -> {
                int[] jniBaseline = activity.uiHost.getJniDiagnostics();
                BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                activity.screen.addView(stage, new FrameLayout.LayoutParams(400, 200));
                BasisUIHost host = new BasisUIHost(92, 1, 2.0, stage);
                host.deterministicMeasure = false;
                List<Integer> allocatedIds = new ArrayList<>();
                try {
                    // 1. Adaptive-width single-line text measured with maxWidth=200.0 (layoutW=400px)
                    //    but drawn inside its intrinsic FlexStart box (widthPx < layoutW).
                    int[] singleAligns = {
                        BasisUIGeometry.TEXT_ALIGN_CENTER,
                        BasisUIGeometry.TEXT_ALIGN_END
                    };
                    for (int align : singleAligns) {
                        int id = host.measureDirect("Hi", 16.0, true, 200.0);
                        assertTrue(id > 0);
                        allocatedIds.add(id);
                        double[] m = host.onMeasure(id, "Hi", 16.0, true, 200.0, 400, align, 0, 0);
                        StaticLayout sl = host.getStaticLayout(id);
                        assertNotNull(sl);
                        int adaptiveWpx = Math.max(1, (int) Math.ceil(m[0] * 2.0));
                        int adaptiveHpx = Math.max(1, (int) Math.ceil(m[1] * 2.0));
                        assertTrue(
                                "Adaptive width must be strictly narrower than StaticLayout width",
                                adaptiveWpx < sl.getWidth());

                        Bitmap bmp = Bitmap.createBitmap(adaptiveWpx, adaptiveHpx, Bitmap.Config.ARGB_8888);
                        try {
                            Canvas c = new Canvas(bmp);
                            assertTrue(host.drawShapedText(id, c, adaptiveWpx, adaptiveHpx, 0xFF000000, false));
                            double cx = horizontalAlphaCentroidX(bmp);
                            assertTrue(
                                    "Adaptive-width aligned text (align=" + align + ") must draw visibly inside bounds, got " + cx,
                                    cx > 0.0 && cx < adaptiveWpx);
                        } finally {
                            bmp.recycle();
                        }

                        // Also verify drawCanvasShapedText in adaptive-width bounds (widthPx < layoutW).
                        Bitmap canvasAdaptBmp = Bitmap.createBitmap(adaptiveWpx, adaptiveHpx, Bitmap.Config.ARGB_8888);
                        try {
                            Canvas cc = new Canvas(canvasAdaptBmp);
                            cc.scale(2.0f, 2.0f);
                            assertTrue(
                                    host.drawCanvasShapedText(
                                            id, cc, 0f, 0f, (float) m[0], (float) m[1], 0xFF000000, 2.0));
                            double ccx = horizontalAlphaCentroidX(canvasAdaptBmp);
                            assertTrue(
                                    "Adaptive-width canvas aligned text (align=" + align + ") must draw visibly inside bounds, got " + ccx,
                                    ccx > 0.0 && ccx < adaptiveWpx);
                        } finally {
                            canvasAdaptBmp.recycle();
                        }
                    }

                    // 2. Two-line adaptive-width text ("WWWWWWWW\nI") in FlexStart box:
                    //    line 2 ("I") must be centered for CENTER and right-aligned for END.
                    int twoLineCenterId = host.measureDirect("WWWWWWWW\nI", 16.0, true, 200.0);
                    int twoLineEndId = host.measureDirect("WWWWWWWW\nI", 16.0, true, 200.0);
                    assertTrue(twoLineCenterId > 0 && twoLineEndId > 0);
                    allocatedIds.add(twoLineCenterId);
                    allocatedIds.add(twoLineEndId);

                    double[] m2c = host.onMeasure(
                            twoLineCenterId, "WWWWWWWW\nI", 16.0, true, 200.0, 400,
                            BasisUIGeometry.TEXT_ALIGN_CENTER, 0, 0);
                    double[] m2e = host.onMeasure(
                            twoLineEndId, "WWWWWWWW\nI", 16.0, true, 200.0, 400,
                            BasisUIGeometry.TEXT_ALIGN_END, 0, 0);
                    int w2px = Math.max(1, (int) Math.ceil(m2c[0] * 2.0));
                    int h2px = Math.max(2, (int) Math.ceil(m2c[1] * 2.0));
                    assertTrue(w2px < host.getStaticLayout(twoLineCenterId).getWidth());
                    assertEquals(w2px, Math.max(1, (int) Math.ceil(m2e[0] * 2.0)));

                    double bottomCenterCx;
                    double bottomEndCx;
                    Bitmap b2c = Bitmap.createBitmap(w2px, h2px, Bitmap.Config.ARGB_8888);
                    Bitmap b2e = Bitmap.createBitmap(w2px, h2px, Bitmap.Config.ARGB_8888);
                    try {
                        assertTrue(host.drawShapedText(twoLineCenterId, new Canvas(b2c), w2px, h2px, 0xFF000000, false));
                        assertTrue(host.drawShapedText(twoLineEndId, new Canvas(b2e), w2px, h2px, 0xFF000000, false));
                        bottomCenterCx = horizontalAlphaCentroidXInYRange(b2c, h2px / 2, h2px);
                        bottomEndCx = horizontalAlphaCentroidXInYRange(b2e, h2px / 2, h2px);
                    } finally {
                        b2c.recycle();
                        b2e.recycle();
                    }
                    assertTrue(
                            "Adaptive 2-line CENTER bottom line centroid expected near center, got " + bottomCenterCx + " / " + w2px,
                            bottomCenterCx > w2px * 0.25 && bottomCenterCx < w2px * 0.75);
                    assertTrue(
                            "Adaptive 2-line END bottom line centroid expected near right edge, got " + bottomEndCx + " / " + w2px,
                            bottomEndCx > w2px * 0.65 && bottomEndCx > bottomCenterCx);

                    // 3. Canvas text alignment (START / CENTER / END) inside a 200x40 logical box at scale=2.0.
                    int canvasStartId = host.measureDirect("Hi", 16.0, false, 0.0);
                    int canvasCenterId = host.measureDirect("Hi", 16.0, false, 0.0);
                    int canvasEndId = host.measureDirect("Hi", 16.0, false, 0.0);
                    assertTrue(canvasStartId > 0 && canvasCenterId > 0 && canvasEndId > 0);
                    allocatedIds.add(canvasStartId);
                    allocatedIds.add(canvasCenterId);
                    allocatedIds.add(canvasEndId);

                    host.onMeasure(canvasStartId, "Hi", 16.0, false, 0.0, 400, BasisUIGeometry.TEXT_ALIGN_START, 0, 0);
                    host.onMeasure(canvasCenterId, "Hi", 16.0, false, 0.0, 400, BasisUIGeometry.TEXT_ALIGN_CENTER, 0, 0);
                    host.onMeasure(canvasEndId, "Hi", 16.0, false, 0.0, 400, BasisUIGeometry.TEXT_ALIGN_END, 0, 0);

                    double[] canvasCentroids = new double[3];
                    int[] canvasIds = { canvasStartId, canvasCenterId, canvasEndId };
                    for (int idx = 0; idx < 3; idx++) {
                        Bitmap cbmp = Bitmap.createBitmap(400, 80, Bitmap.Config.ARGB_8888);
                        try {
                            Canvas cc = new Canvas(cbmp);
                            cc.scale(2.0f, 2.0f);
                            assertTrue(
                                    host.drawCanvasShapedText(
                                            canvasIds[idx], cc, 0f, 0f, 200f, 40f, 0xFF000000, 2.0));
                            canvasCentroids[idx] = horizontalAlphaCentroidX(cbmp);
                        } finally {
                            cbmp.recycle();
                        }
                    }
                    assertTrue("Canvas START centroid expected near left, got " + canvasCentroids[0],
                            canvasCentroids[0] > 0.0 && canvasCentroids[0] < 400.0 * 0.30);
                    assertTrue("Canvas CENTER centroid expected near middle, got " + canvasCentroids[1],
                            canvasCentroids[1] > 400.0 * 0.35 && canvasCentroids[1] < 400.0 * 0.65);
                    assertTrue("Canvas END centroid expected near right, got " + canvasCentroids[2],
                            canvasCentroids[2] > 400.0 * 0.70);
                    assertTrue(canvasCentroids[0] < canvasCentroids[1] && canvasCentroids[1] < canvasCentroids[2]);

                    for (int id : allocatedIds) {
                        host.releaseLayout(id);
                    }
                    allocatedIds.clear();
                    assertTrue(host.isPoolClean());
                } finally {
                    for (int id : allocatedIds) {
                        host.releaseLayout(id);
                    }
                    assertEquals(0, host.destroyHost());
                    activity.screen.removeView(stage);
                    int[] diag = activity.uiHost.getJniDiagnostics();
                    assertEquals(jniBaseline[0], diag[0]);
                    assertEquals(jniBaseline[1], diag[1]);
                    assertEquals(0, diag[2]);
                }
            });
        }
    }

    @Test
    public void imageDecodePrecheckOwnedRecycleAndRegistryUnregisterRaceSafety() {
        try (ActivityScenario<BasisUIActivity> scenario = ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);

            final byte[] png2x2 = new byte[] {
                (byte) 0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d,
                0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00, 0x00, 0x02, 0x08,
                0x06, 0x00, 0x00, 0x00, 0x72, (byte) 0xb6, 0x0d, 0x24, 0x00, 0x00, 0x00, 0x14,
                0x49, 0x44, 0x41, 0x54, 0x78, (byte) 0x9c, 0x63, (byte) 0xf8, (byte) 0xcf,
                (byte) 0xc0, (byte) 0xf0, 0x1f, 0x0c, (byte) 0x81, 0x34, 0x10, 0x30,
                (byte) 0xfc, 0x07, 0x00, 0x47, (byte) 0xca, 0x08, (byte) 0xf8, (byte) 0x8b,
                0x4e, 0x43, (byte) 0x85, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44,
                (byte) 0xae, 0x42, 0x60, (byte) 0x82
            };
            final byte[] overBudgetPng = createSolidGrayscalePng(5000, 5000);
            final byte[] overDimPng = createSolidGrayscalePng(BasisUIGeometry.MAX_IMAGE_DIM + 1, 1);

            final File[] tmpOversizedHolder = new File[1];
            final File[] tmpValidHolder = new File[1];
            final BasisUIViews.RootContainerView[] stageHolder = new BasisUIViews.RootContainerView[1];
            final BasisUIHost[] fhostHolder = new BasisUIHost[1];
            final Bitmap[] bitmapTrackers = new Bitmap[3];
            final int[] jniBaseline = new int[3];

            try {
                // 1. Pre-check rejects 5000x5000 (> 64 MiB) and 16385x1 (> MAX_IMAGE_DIM) in OP_REGISTER_IMAGE
                //    and rejects 5000x5000 in file:/// async decode.
                scenario.onActivity(activity -> {
                    int[] diag = activity.uiHost.getJniDiagnostics();
                    System.arraycopy(diag, 0, jniBaseline, 0, 3);

                    File tmpOversized = new File(activity.getCacheDir(), "basis_android_oversized_test.png");
                    File tmpValid = new File(activity.getCacheDir(), "basis_android_owned_test.png");
                    try (FileOutputStream fos1 = new FileOutputStream(tmpOversized);
                         FileOutputStream fos2 = new FileOutputStream(tmpValid)) {
                        fos1.write(overBudgetPng);
                        fos2.write(png2x2);
                    } catch (IOException e) {
                        throw new AssertionError("Failed to write temp PNG fixtures", e);
                    }
                    tmpOversizedHolder[0] = tmpOversized;
                    tmpValidHolder[0] = tmpValid;

                    BasisUIViews.RootContainerView stage = new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage, new FrameLayout.LayoutParams(400, 400));
                    stageHolder[0] = stage;

                    BasisUIHost fhost = new BasisUIHost(93, 1, 2.0, stage);
                    fhost.deterministicMeasure = false;
                    fhostHolder[0] = fhost;

                    int regBufSize =
                            BasisUIGeometry.HEADER_BYTES
                                    + BasisUIGeometry.align8(32 + overBudgetPng.length)
                                    + BasisUIGeometry.align8(32 + overDimPng.length);
                    byte[] regFrame = new byte[regBufSize];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendRegisterImagePng(regFrame, off, 501, overBudgetPng);
                    off += appendRegisterImagePng(regFrame, off, 502, overDimPng);
                    initDownlinkHeader(regFrame, off, 93, 1, 0, 2, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(regFrame, off)));
                    assertEquals(
                            "Oversized PNGs exceeding 64 MiB or MAX_IMAGE_DIM must be rejected",
                            0,
                            fhost.getActiveRegisteredImageCount());

                    byte[] frame = new byte[2048];
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_IMAGE);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 20.0, 20.0);
                    off += appendSetImage(frame, off, 1, 1, 0, "file://" + tmpOversized.getAbsolutePath());
                    initDownlinkHeader(frame, off, 93, 2, 1, 4, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                });

                SystemClock.sleep(250);
                scenario.onActivity(activity -> {
                    BasisUIHost fhost = fhostHolder[0];
                    BasisUIViews.ImageNodeView img1 = (BasisUIViews.ImageNodeView) fhost.viewForId(1);
                    assertNull("Oversized 5000x5000 file:/// PNG must be rejected before decode", img1.loadedBitmap);

                    // 2. Load valid private file:/// PNG -> owned bitmap must recycle on source switch.
                    byte[] frame = new byte[2048];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetImage(frame, off, 1, 2, 0, "file://" + tmpValidHolder[0].getAbsolutePath());
                    initDownlinkHeader(frame, off, 93, 3, 2, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                });

                long deadline = SystemClock.uptimeMillis() + 3000L;
                final boolean[] loaded = { false };
                while (!loaded[0] && SystemClock.uptimeMillis() < deadline) {
                    scenario.onActivity(activity -> {
                        BasisUIViews.ImageNodeView img1 =
                                (BasisUIViews.ImageNodeView) fhostHolder[0].viewForId(1);
                        loaded[0] = img1 != null && img1.loadedBitmap != null;
                    });
                    if (!loaded[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue("Valid file:/// PNG did not decode asynchronously", loaded[0]);

                scenario.onActivity(activity -> {
                    BasisUIHost fhost = fhostHolder[0];
                    BasisUIViews.ImageNodeView img1 = (BasisUIViews.ImageNodeView) fhost.viewForId(1);
                    assertNotNull(img1.loadedBitmap);
                    assertTrue("file:/// bitmap must be owned by ImageNodeView", img1.loadedBitmapOwned);
                    assertFalse(img1.loadedBitmap.isRecycled());
                    bitmapTrackers[0] = img1.loadedBitmap;

                    // Register memory://99 and switch source -> old private file bitmap must recycle.
                    byte[] white2x2 = new byte[16];
                    Arrays.fill(white2x2, (byte) 0xFF);
                    byte[] frame = new byte[2048];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendRegisterImageRgba8(frame, off, 99, 2, 2, white2x2);
                    off += appendSetImage(frame, off, 1, 3, 0, "memory://99");
                    initDownlinkHeader(frame, off, 93, 4, 3, 2, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertTrue(
                            "Switching ImageNodeView source must recycle previous owned bitmap",
                            bitmapTrackers[0].isRecycled());
                });

                deadline = SystemClock.uptimeMillis() + 3000L;
                loaded[0] = false;
                while (!loaded[0] && SystemClock.uptimeMillis() < deadline) {
                    scenario.onActivity(activity -> {
                        BasisUIViews.ImageNodeView img1 =
                                (BasisUIViews.ImageNodeView) fhostHolder[0].viewForId(1);
                        loaded[0] = img1 != null && img1.loadedBitmap != null;
                    });
                    if (!loaded[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue("memory://99 did not load asynchronously", loaded[0]);

                scenario.onActivity(activity -> {
                    BasisUIHost fhost = fhostHolder[0];
                    BasisUIViews.ImageNodeView img1 = (BasisUIViews.ImageNodeView) fhost.viewForId(1);
                    assertNotNull(img1.loadedBitmap);
                    assertFalse("memory:// bitmap must not be owned by ImageNodeView", img1.loadedBitmapOwned);
                    bitmapTrackers[1] = img1.loadedBitmap;
                    assertSame(fhost.getRegisteredImageBitmap(99), bitmapTrackers[1]);

                    // Switching ImageNodeView away from memory://99 must NOT recycle registry bitmap.
                    byte[] frame = new byte[2048];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetImage(frame, off, 1, 4, 0, "file:///nonexistent_basis_recycle_test.png");
                    initDownlinkHeader(frame, off, 93, 5, 4, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertNull(img1.loadedBitmap);
                    assertFalse(
                            "Switching ImageNodeView away from memory:// must keep registry bitmap live",
                            bitmapTrackers[1].isRecycled());

                    // Re-bind memory://99 before testing overwrite and unregister detach+recycle.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetImage(frame, off, 1, 5, 0, "memory://99");
                    initDownlinkHeader(frame, off, 93, 6, 5, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                });

                deadline = SystemClock.uptimeMillis() + 3000L;
                loaded[0] = false;
                while (!loaded[0] && SystemClock.uptimeMillis() < deadline) {
                    scenario.onActivity(activity -> {
                        BasisUIViews.ImageNodeView img1 =
                                (BasisUIViews.ImageNodeView) fhostHolder[0].viewForId(1);
                        loaded[0] = img1 != null && img1.loadedBitmap == bitmapTrackers[1];
                    });
                    if (!loaded[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue("Re-binding memory://99 did not complete", loaded[0]);

                scenario.onActivity(activity -> {
                    BasisUIHost fhost = fhostHolder[0];
                    BasisUIViews.ImageNodeView img1 = (BasisUIViews.ImageNodeView) fhost.viewForId(1);

                    // 3. Same-ID OP_REGISTER_IMAGE overwrite must detach live view reference and recycle old bitmap.
                    byte[] red2x2 = new byte[16];
                    for (int i = 0; i < 4; i++) {
                        red2x2[i * 4] = (byte) 0xFF;
                        red2x2[i * 4 + 3] = (byte) 0xFF;
                    }
                    byte[] frame = new byte[2048];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendRegisterImageRgba8(frame, off, 99, 2, 2, red2x2);
                    initDownlinkHeader(frame, off, 93, 7, 6, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertNull("Same-ID OP_REGISTER_IMAGE overwrite must detach live ImageNodeView", img1.loadedBitmap);
                    assertTrue("Same-ID OP_REGISTER_IMAGE overwrite must recycle old registry bitmap", bitmapTrackers[1].isRecycled());
                    bitmapTrackers[2] = fhost.getRegisteredImageBitmap(99);
                    assertNotNull(bitmapTrackers[2]);
                    assertFalse(bitmapTrackers[2].isRecycled());

                    Bitmap renderAfterOverwrite = renderViewToBitmap(img1, 20, 20);
                    renderAfterOverwrite.recycle();

                    // Load new memory://99 bitmap, then OP_UNREGISTER_IMAGE must detach and recycle it.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetImage(frame, off, 1, 6, 0, "memory://99");
                    initDownlinkHeader(frame, off, 93, 8, 7, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                });

                deadline = SystemClock.uptimeMillis() + 3000L;
                loaded[0] = false;
                while (!loaded[0] && SystemClock.uptimeMillis() < deadline) {
                    scenario.onActivity(activity -> {
                        BasisUIViews.ImageNodeView img1 =
                                (BasisUIViews.ImageNodeView) fhostHolder[0].viewForId(1);
                        loaded[0] = img1 != null && img1.loadedBitmap == bitmapTrackers[2];
                    });
                    if (!loaded[0]) {
                        SystemClock.sleep(16);
                    }
                }
                assertTrue("Overwritten memory://99 did not load asynchronously", loaded[0]);

                scenario.onActivity(activity -> {
                    BasisUIHost fhost = fhostHolder[0];
                    BasisUIViews.ImageNodeView img1 = (BasisUIViews.ImageNodeView) fhost.viewForId(1);
                    byte[] frame = new byte[512];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendUnregisterImage(frame, off, 99);
                    initDownlinkHeader(frame, off, 93, 9, 8, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(0, fhost.getActiveRegisteredImageCount());
                    assertNull("OP_UNREGISTER_IMAGE must detach live ImageNodeView", img1.loadedBitmap);
                    assertTrue("OP_UNREGISTER_IMAGE must recycle unregistered bitmap", bitmapTrackers[2].isRecycled());

                    Bitmap renderAfterUnregister = renderViewToBitmap(img1, 20, 20);
                    renderAfterUnregister.recycle();

                    assertEquals(0, fhost.destroyHost());
                    fhostHolder[0] = null;

                    int[] diag = activity.uiHost.getJniDiagnostics();
                    assertEquals(jniBaseline[0], diag[0]);
                    assertEquals(jniBaseline[1], diag[1]);
                    assertEquals(0, diag[2]);
                });
            } finally {
                if (tmpOversizedHolder[0] != null) {
                    //noinspection ResultOfMethodCallIgnored
                    tmpOversizedHolder[0].delete();
                }
                if (tmpValidHolder[0] != null) {
                    //noinspection ResultOfMethodCallIgnored
                    tmpValidHolder[0].delete();
                }
                scenario.onActivity(activity -> {
                    if (fhostHolder[0] != null) {
                        assertEquals(0, fhostHolder[0].destroyHost());
                        fhostHolder[0] = null;
                    }
                    if (stageHolder[0] != null && stageHolder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stageHolder[0].getParent()).removeView(stageHolder[0]);
                    }
                    assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                });
            }
        }
    }

    @Test
    public void modalDialogRolesTwoLevelIsolationBackPriorityAndMultiPageBottomSheet() {
        try (ActivityScenario<BasisUIActivity> scenario =
                ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            BasisUIHost[] fhostHolder = new BasisUIHost[1];
            BasisUIViews.RootContainerView[] stageHolder = new BasisUIViews.RootContainerView[1];
            try {
                scenario.onActivity(activity -> {
                    BasisUIViews.RootContainerView stage =
                            new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage, new FrameLayout.LayoutParams(390, 600));
                    stageHolder[0] = stage;
                    BasisUIHost fhost = new BasisUIHost(96, 1, 2.0, stage);
                    fhostHolder[0] = fhost;

                    byte[] frame = new byte[4096];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_STACK);
                    off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 3, BasisUIGeometry.VIEW_BOTTOM_SHEET);
                    off += appendCreateView(frame, off, 31, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 32, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 4, BasisUIGeometry.VIEW_MODAL_DIALOG);
                    off += appendCreateView(frame, off, 41, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 5, BasisUIGeometry.VIEW_MODAL_DIALOG);
                    off += appendCreateView(frame, off, 51, BasisUIGeometry.VIEW_BOX);

                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendInsertChild(frame, off, 1, 2, 0);
                    off += appendInsertChild(frame, off, 1, 3, 1);
                    off += appendInsertChild(frame, off, 3, 31, 0);
                    off += appendInsertChild(frame, off, 3, 32, 1);
                    off += appendInsertChild(frame, off, 1, 4, 2);
                    off += appendInsertChild(frame, off, 4, 41, 0);
                    off += appendInsertChild(frame, off, 1, 5, 3);
                    off += appendInsertChild(frame, off, 5, 51, 0);

                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 3, 0.0, 200.0, 390.0, 400.0);
                    off += appendSetLayoutFrame(frame, off, 31, 0.0, 0.0, 390.0, 400.0);
                    off += appendSetLayoutFrame(frame, off, 32, 0.0, 0.0, 390.0, 400.0);
                    off += appendSetLayoutFrame(frame, off, 4, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 41, 40.0, 180.0, 310.0, 240.0);
                    off += appendSetLayoutFrame(frame, off, 5, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 51, 60.0, 200.0, 270.0, 200.0);

                    off += appendSetBoxStyle(
                            frame, off, 41, 0xffffffff, BasisUIGeometry.A11Y_DIALOG, "Confirm");
                    off += appendSetBoxStyle(
                            frame, off, 51, 0xffffffff, BasisUIGeometry.A11Y_ALERT, "Alert");
                    off += appendSetNavOverlayProps(frame, off, 3, 0, 0, 0, 0.0);
                    off += appendSetNavOverlayProps(frame, off, 4, 0, 0, 0, 0.0);
                    off += appendSetNavOverlayProps(frame, off, 5, 0, 0, 0, 0.0);
                    initDownlinkHeader(frame, off, 96, 1, 0, 32, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.NodeView baseBox = fhost.viewForId(2);
                    BasisUIViews.BottomSheetNodeView sheet =
                            (BasisUIViews.BottomSheetNodeView) fhost.viewForId(3);
                    BasisUIViews.NodeView sheetPage1 = fhost.viewForId(31);
                    BasisUIViews.NodeView sheetPage2 = fhost.viewForId(32);
                    BasisUIViews.ModalDialogNodeView modal4 =
                            (BasisUIViews.ModalDialogNodeView) fhost.viewForId(4);
                    BasisUIViews.NodeView dialogCard = fhost.viewForId(41);
                    BasisUIViews.ModalDialogNodeView modal5 =
                            (BasisUIViews.ModalDialogNodeView) fhost.viewForId(5);
                    BasisUIViews.NodeView alertCard = fhost.viewForId(51);

                    assertEquals(BasisUIGeometry.A11Y_DIALOG, dialogCard.getA11yRole());
                    assertEquals(BasisUIGeometry.A11Y_ALERT, alertCard.getA11yRole());
                    assertFalse(modal4.isModalOpen());
                    assertFalse(modal4.isClickable());
                    assertNull(BasisUIActivity.findInteractiveBackTarget(stage));

                    // Frame 2: Open multi-page BottomSheet (active=32) -> page 31 hidden & isolated.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame, off, 3, 32, 0,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                    | BasisUIGeometry.NAV_FLAG_SHEET_OPEN,
                            0.0);
                    initDownlinkHeader(frame, off, 96, 2, 1, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertTrue(baseBox.isA11yIsolated());
                    assertFalse(sheet.isA11yIsolated());
                    assertTrue(sheetPage1.isA11yIsolated());
                    assertEquals(View.INVISIBLE, sheetPage1.getVisibility());
                    assertFalse(sheetPage2.isA11yIsolated());
                    assertEquals(View.VISIBLE, sheetPage2.getVisibility());
                    assertSame(sheet, BasisUIActivity.findInteractiveBackTarget(stage));

                    // Frame 3: Open ModalDialog(4) with progress=0.75 -> beats Sheet(3), no vertical shift.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame, off, 4, 41, 1,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE,
                            0.75);
                    initDownlinkHeader(frame, off, 96, 3, 2, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertTrue(modal4.isModalOpen());
                    assertTrue(modal4.isClickable());
                    assertEquals(0f, modal4.getTranslationY(), 0.001f);
                    assertFalse(modal4.isA11yIsolated());
                    assertTrue(sheet.isA11yIsolated());
                    assertTrue(baseBox.isA11yIsolated());
                    assertSame(modal4, BasisUIActivity.findInteractiveBackTarget(stage));

                    // Frame 4: Open ModalDialog(5) -> topmost modal wins isolation & back priority.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame, off, 5, 51, 1,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE,
                            0.0);
                    initDownlinkHeader(frame, off, 96, 4, 3, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertFalse(modal5.isA11yIsolated());
                    assertTrue(modal4.isA11yIsolated());
                    assertTrue(sheet.isA11yIsolated());
                    assertSame(modal5, BasisUIActivity.findInteractiveBackTarget(stage));

                    // Frame 5: Close ModalDialog(5) -> restores ModalDialog(4).
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame, off, 5, 0, 0,
                            BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS,
                            0.0);
                    initDownlinkHeader(frame, off, 96, 5, 4, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertFalse(modal4.isA11yIsolated());
                    assertTrue(sheet.isA11yIsolated());
                    assertSame(modal4, BasisUIActivity.findInteractiveBackTarget(stage));

                    // Frame 6: Close ModalDialog(4) -> restores Sheet(3), BaseBox stays isolated.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame, off, 4, 0, 0,
                            BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS,
                            0.0);
                    initDownlinkHeader(frame, off, 96, 6, 5, 1, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertFalse(modal4.isModalOpen());
                    assertFalse(modal4.isClickable());
                    assertFalse(sheet.isA11yIsolated());
                    assertTrue(baseBox.isA11yIsolated());
                    assertSame(sheet, BasisUIActivity.findInteractiveBackTarget(stage));

                    // Frame 7: Dismiss Sheet(3) removing both pages -> BaseBox unisolated, pages visible again.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendRemoveChild(frame, off, 3, 31);
                    off += appendRemoveChild(frame, off, 3, 32);
                    off += appendSetNavOverlayProps(
                            frame, off, 3, 0, 0,
                            BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS,
                            0.0);
                    initDownlinkHeader(frame, off, 96, 7, 6, 3, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(View.VISIBLE, sheetPage1.getVisibility());
                    assertEquals(View.VISIBLE, sheetPage2.getVisibility());
                    assertFalse(baseBox.isA11yIsolated());
                    assertNull(BasisUIActivity.findInteractiveBackTarget(stage));

                    // Frame 8: Modal(4) opened alongside Sheet(3) (lower child index) still beats Sheet(3).
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetNavOverlayProps(
                            frame, off, 4, 41, 1,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE,
                            0.0);
                    off += appendSetNavOverlayProps(
                            frame, off, 3, 0, 0,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                    | BasisUIGeometry.NAV_FLAG_SHEET_OPEN,
                            0.0);
                    initDownlinkHeader(frame, off, 96, 8, 7, 2, 0);
                    assertEquals(1, fhost.submitFrame(Arrays.copyOf(frame, off)));
                    assertFalse(modal4.isA11yIsolated());
                    assertTrue(sheet.isA11yIsolated());
                    assertSame(modal4, BasisUIActivity.findInteractiveBackTarget(stage));

                    assertEquals(0, fhost.destroyHost());
                    fhostHolder[0] = null;
                });
            } finally {
                scenario.onActivity(activity -> {
                    if (fhostHolder[0] != null) {
                        assertEquals(0, fhostHolder[0].destroyHost());
                        fhostHolder[0] = null;
                    }
                    if (stageHolder[0] != null && stageHolder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stageHolder[0].getParent()).removeView(stageHolder[0]);
                    }
                    assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                });
            }
        }
    }

    @Test
    public void modalDialogRealTouchBackdropAndMultiPageBottomSheetGestureDismissEndToEnd() {
        try (ActivityScenario<BasisUIActivity> scenario =
                ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            BasisUIHost[] fhostHolder = new BasisUIHost[1];
            BasisUIViews.RootContainerView[] stageHolder = new BasisUIViews.RootContainerView[1];
            int[] instHolder = new int[1];
            try {
                scenario.onActivity(activity -> {
                    BasisUIViews.RootContainerView stage =
                            new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage, new FrameLayout.LayoutParams(390, 600));
                    stageHolder[0] = stage;
                    BasisUIHost fhost = new BasisUIHost(97, 1, 2.0, stage);
                    fhost.deterministicMeasure = false;
                    fhost.autoFlushInteractiveEvents = false;
                    fhostHolder[0] = fhost;

                    int inst =
                            fhost.mountRoot(
                                    BasisUIGeometry.ROOT_MODAL_SHEET_INTERACTIVE,
                                    390.0,
                                    600.0,
                                    false,
                                    0.0,
                                    0.0,
                                    0.0,
                                    0.0);
                    assertTrue(inst > 0);
                    instHolder[0] = inst;
                    fhost.setActiveInstance(inst);
                    assertEquals(1, fhost.tickInstance(inst));

                    BasisUIViews.NodeView baseContent =
                            fhost.viewWithAccessibilityLabel("Base Content");
                    BasisUIViews.TextNodeView statusText =
                            (BasisUIViews.TextNodeView)
                                    fhost.viewWithAccessibilityLabel("Interactive Status");
                    BasisUIViews.BottomSheetNodeView sheet =
                            (BasisUIViews.BottomSheetNodeView)
                                    fhost.viewWithAccessibilityLabel("Interactive BottomSheet");
                    BasisUIViews.ModalDialogNodeView modal =
                            (BasisUIViews.ModalDialogNodeView)
                                    fhost.viewWithAccessibilityLabel("Interactive ModalDialog");
                    BasisUIViews.ButtonNodeView openSheetBtn =
                            (BasisUIViews.ButtonNodeView)
                                    fhost.viewWithAccessibilityLabel("Open Two-Page Sheet");
                    assertNotNull(baseContent);
                    assertNotNull(statusText);
                    assertNotNull(sheet);
                    assertNotNull(modal);
                    assertNotNull(openSheetBtn);

                    // 1. Open 2-page BottomSheet -> page 1 invisible & isolated, page 2 visible & active.
                    assertTrue(openSheetBtn.triggerPress());
                    assertEquals(1, fhost.tickInstance(inst));
                    assertEquals(2, sheet.getChildCount());
                    BasisUIViews.NodeView sheetPage1 = (BasisUIViews.NodeView) sheet.getChildAt(0);
                    BasisUIViews.NodeView sheetPage2 = (BasisUIViews.NodeView) sheet.getChildAt(1);
                    assertTrue(baseContent.isA11yIsolated());
                    assertFalse(sheet.isA11yIsolated());
                    assertTrue(sheetPage1.isA11yIsolated());
                    assertEquals(View.INVISIBLE, sheetPage1.getVisibility());
                    assertFalse(sheetPage2.isA11yIsolated());
                    assertEquals(View.VISIBLE, sheetPage2.getVisibility());
                    assertTrue(statusText.renderedText.contains("SD:2 SDM:0 P1D:0 P2D:0"));

                    // 2. Present non-dismissible Alert modal over open 2-page BottomSheet.
                    BasisUIViews.ButtonNodeView sheetLockedBtn =
                            (BasisUIViews.ButtonNodeView)
                                    fhost.viewWithAccessibilityLabel("Sheet Present Locked Alert");
                    assertNotNull(sheetLockedBtn);
                    assertTrue(sheetLockedBtn.triggerPress());
                    assertEquals(1, fhost.tickInstance(inst));
                    assertTrue(modal.isModalOpen());
                    assertFalse(modal.isA11yIsolated());
                    assertTrue(sheet.isA11yIsolated());
                    assertTrue(baseContent.isA11yIsolated());
                    assertSame(modal, BasisUIActivity.findInteractiveBackTarget(stage));

                    BasisUIViews.NodeView alertCard =
                            fhost.viewWithAccessibilityLabel("Locked Alert Card");
                    BasisUIViews.NodeView lockedBackdrop =
                            fhost.viewWithAccessibilityLabel("Modal Overlay Backdrop");
                    assertNotNull(alertCard);
                    assertNotNull(lockedBackdrop);
                    assertEquals(BasisUIGeometry.A11Y_ALERT, alertCard.getA11yRole());

                    // 3. Real Android MotionEvent touch on non-dismissible backdrop intercepts but MUST NOT close.
                    long t0 = SystemClock.uptimeMillis();
                    MotionEvent lDown =
                            MotionEvent.obtain(t0, t0, MotionEvent.ACTION_DOWN, 12f, 12f, 0);
                    MotionEvent lUp =
                            MotionEvent.obtain(t0, t0 + 10, MotionEvent.ACTION_UP, 12f, 12f, 0);
                    assertTrue(lockedBackdrop.onTouchEvent(lDown));
                    assertTrue(lockedBackdrop.onTouchEvent(lUp));
                    lDown.recycle();
                    lUp.recycle();
                    assertEquals(1, fhost.tickInstance(inst));
                    assertTrue(modal.isModalOpen());
                    assertTrue(statusText.renderedText.contains("MO:1 MK:locked_alert MDM:0"));

                    // Back transaction on non-dismissible modal MUST be rejected.
                    assertTrue(modal.beginInteractiveTransaction() > 0);
                    assertTrue(modal.commitInteractiveTransaction());
                    assertEquals(1, fhost.tickInstance(inst));
                    assertTrue(modal.isModalOpen());
                    assertTrue(statusText.renderedText.contains("MO:1 MK:locked_alert MDM:0 MC:0"));

                    // 4. Replace with dismissible Dialog modal -> real MotionEvent touch on backdrop MUST close!
                    BasisUIViews.ButtonNodeView replaceBtn =
                            (BasisUIViews.ButtonNodeView)
                                    fhost.viewWithAccessibilityLabel("Replace With Dismissible");
                    assertNotNull(replaceBtn);
                    assertTrue(replaceBtn.triggerPress());
                    assertEquals(1, fhost.tickInstance(inst));
                    BasisUIViews.NodeView dialogCard =
                            fhost.viewWithAccessibilityLabel("Dismissible Dialog Card");
                    BasisUIViews.NodeView openBackdrop =
                            fhost.viewWithAccessibilityLabel("Modal Overlay Backdrop");
                    assertNotNull(dialogCard);
                    assertNotNull(openBackdrop);
                    assertEquals(BasisUIGeometry.A11Y_DIALOG, dialogCard.getA11yRole());

                    long t1 = SystemClock.uptimeMillis();
                    MotionEvent dDown =
                            MotionEvent.obtain(t1, t1, MotionEvent.ACTION_DOWN, 12f, 12f, 0);
                    MotionEvent dUp =
                            MotionEvent.obtain(t1, t1 + 10, MotionEvent.ACTION_UP, 12f, 12f, 0);
                    assertTrue(openBackdrop.onTouchEvent(dDown));
                    assertTrue(openBackdrop.onTouchEvent(dUp));
                    dDown.recycle();
                    dUp.recycle();
                    assertEquals(1, fhost.tickInstance(inst));
                    assertEquals(1, fhost.tickInstance(inst));
                    assertFalse(modal.isModalOpen());
                    assertFalse(sheet.isA11yIsolated());
                    assertTrue(baseContent.isA11yIsolated());
                    assertTrue(statusText.renderedText.contains("MO:0 MK: MDM:1 MC:0 MD:2"));
                    assertSame(sheet, BasisUIActivity.findInteractiveBackTarget(stage));

                    // 5. Real interactive gesture commit on 2-page BottomSheet -> full-stack disposal!
                    assertTrue(sheet.beginInteractiveTransaction() > 0);
                    assertTrue(sheet.updateInteractiveTransactionProgress(0.65));
                    assertEquals(1, fhost.tickInstance(inst));
                    assertTrue(sheet.commitInteractiveTransaction());
                    assertEquals(1, fhost.tickInstance(inst));
                    assertEquals(1, fhost.tickInstance(inst));
                    assertEquals(0, sheet.getChildCount());
                    assertFalse(baseContent.isA11yIsolated());
                    assertTrue(statusText.renderedText.contains("SD:0 SDM:1 P1D:1 P2D:1"));

                    assertEquals(1, fhost.disposeInstance(inst));
                    instHolder[0] = 0;
                    assertEquals(0, fhost.destroyHost());
                    fhostHolder[0] = null;
                });
            } finally {
                scenario.onActivity(activity -> {
                    if (fhostHolder[0] != null) {
                        if (instHolder[0] > 0) {
                            fhostHolder[0].disposeInstance(instHolder[0]);
                            instHolder[0] = 0;
                        }
                        assertEquals(0, fhostHolder[0].destroyHost());
                        fhostHolder[0] = null;
                    }
                    if (stageHolder[0] != null && stageHolder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stageHolder[0].getParent()).removeView(stageHolder[0]);
                    }
                    assertEquals(1, activity.uiHost.selectRoot(BasisUIGeometry.ROOT_SHOWCASE));
                });
            }
        }
    }

    private static double verticalAlphaCentroidY(Bitmap bmp) {
        int w = bmp.getWidth();
        int h = bmp.getHeight();
        double weightedSum = 0.0;
        double alphaSum = 0.0;
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                int alpha = (bmp.getPixel(x, y) >>> 24) & 0xFF;
                if (alpha > 0) {
                    weightedSum += ((double) y + 0.5) * (double) alpha;
                    alphaSum += (double) alpha;
                }
            }
        }
        return (alphaSum > 0.0) ? (weightedSum / alphaSum) : -1.0;
    }

    @Test
    public void pressableButtonHitSlopDisabledBlocksPointerEventsAndTestId() {
        try (ActivityScenario<BasisUIActivity> scenario =
                ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            BasisUIHost[] hostHolder = new BasisUIHost[1];
            BasisUIViews.RootContainerView[] stageHolder = new BasisUIViews.RootContainerView[1];
            try {
                scenario.onActivity(activity -> {
                    int[] jniBaseline = activity.uiHost.getJniDiagnostics();
                    BasisUIViews.RootContainerView stage =
                            new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage, new FrameLayout.LayoutParams(780, 1200));
                    stageHolder[0] = stage;
                    BasisUIHost host = new BasisUIHost(98, 1, 2.0, stage);
                    host.deterministicMeasure = false;
                    host.autoFlushInteractiveEvents = false;
                    hostHolder[0] = host;

                    byte[] frame = new byte[8192];

                    // 1. Negative wire controls for SetBoxStyle HAS_EXT MUST be rejected.
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_PRESSABLE);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendSetBoxStyle(
                            frame, off, 1, 0x2563ebff, BasisUIGeometry.A11Y_BUTTON, "Bad", 64);
                    initDownlinkHeader(frame, off, 98, 1, 0, 3, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(0, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(0, host.getActiveViewCount());

                    // Non-zero ext_reserved MUST be rejected.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_PRESSABLE);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    int badExtStart = off;
                    off += appendSetBoxStyleExt(
                            frame, off, 1, 0x2563ebff, 1.0, BasisUIGeometry.A11Y_BUTTON,
                            "BadRes", 0, 4.0, 4.0, 4.0, 4.0, 0.5, "tid");
                    // label="BadRes" (6 units = 12B -> align8 = 16B), extOff = badExtStart + 56 + 16 = badExtStart + 72; ext_reserved at +44.
                    BasisUIGeometry.putI32LE(frame, badExtStart + 72 + 44, 1);
                    initDownlinkHeader(frame, off, 98, 1, 0, 3, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(0, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(0, host.getActiveViewCount());

                    // Out-of-range pressed_opacity (> 1.0) MUST be rejected.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_PRESSABLE);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendSetBoxStyleExt(
                            frame, off, 1, 0x2563ebff, 1.0, BasisUIGeometry.A11Y_BUTTON,
                            "BadOp", 0, 0.0, 0.0, 0.0, 0.0, 1.5, "tid");
                    initDownlinkHeader(frame, off, 98, 1, 0, 3, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(0, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(0, host.getActiveViewCount());

                    // Negative hit_slop MUST be rejected.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_PRESSABLE);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    int badSlopStart = off;
                    off += appendSetBoxStyleExt(
                            frame, off, 1, 0x2563ebff, 1.0, BasisUIGeometry.A11Y_BUTTON,
                            "Bad", 0, 4.0, 0.0, 0.0, 0.0, 0.5, "tid");
                    // label="Bad" (3 units = 6B -> align8 = 8B), extOff = badSlopStart + 64
                    BasisUIGeometry.putF64LE(frame, badSlopStart + 64, -2.0);
                    initDownlinkHeader(frame, off, 98, 1, 0, 3, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(0, host.submitFrame(Arrays.copyOf(frame, off)));
                    assertEquals(0, host.getActiveViewCount());

                    // 2. Full interactive scene:
                    //    1: Root Stack (390x600)
                    //    2: Tight non-clipping Column (20,20, 30x30) -> 3: Pressable (0,0, 30x30, hitSlop=10, pressedOpacity=0.5, opacity=0.8) -> 4: Text child
                    //    5: Tight non-clipping Column (100,20, 30x30) -> 6: Button (0,0, 30x30, hitSlop=10, pressedOpacity=0.4, opacity=0.8)
                    //    7: Clipping Box (200,20, 30x30, CLIPS_TO_BOUNDS) -> 8: Button (0,0, 30x30, hitSlop=10)
                    //    9: Disabled Pressable (20,80, 60x30)
                    //   10: Disabled Button (100,80, 60x30)
                    //   11: UnderBox (20,140, 120x50, POINTER_EVENTS)
                    //   12: BlockerBox (20,140, 120x50, BLOCKS_POINTER_EVENTS, pointer_events=0)
                    //   13: ScrollView (20,220, 200x120, content 200x600) -> 14: ScrollPressable (10,20, 180x40, pressedOpacity=0.5)
                    //   15: EditText (20,360, 200x40, test_id="email-input", a11y_label="Email Address")
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_STACK);
                    off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_COLUMN);
                    off += appendCreateView(frame, off, 3, BasisUIGeometry.VIEW_PRESSABLE);
                    off += appendCreateView(frame, off, 4, BasisUIGeometry.VIEW_TEXT);
                    off += appendCreateView(frame, off, 5, BasisUIGeometry.VIEW_COLUMN);
                    off += appendCreateView(frame, off, 6, BasisUIGeometry.VIEW_BUTTON);
                    off += appendCreateView(frame, off, 7, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 8, BasisUIGeometry.VIEW_BUTTON);
                    off += appendCreateView(frame, off, 9, BasisUIGeometry.VIEW_PRESSABLE);
                    off += appendCreateView(frame, off, 10, BasisUIGeometry.VIEW_BUTTON);
                    off += appendCreateView(frame, off, 11, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 12, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 13, BasisUIGeometry.VIEW_SCROLL_VIEW);
                    off += appendCreateView(frame, off, 14, BasisUIGeometry.VIEW_PRESSABLE);
                    off += appendCreateView(frame, off, 15, BasisUIGeometry.VIEW_TEXT_FIELD);

                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendInsertChild(frame, off, 1, 2, 0);
                    off += appendInsertChild(frame, off, 2, 3, 0);
                    off += appendInsertChild(frame, off, 3, 4, 0);
                    off += appendInsertChild(frame, off, 1, 5, 1);
                    off += appendInsertChild(frame, off, 5, 6, 0);
                    off += appendInsertChild(frame, off, 1, 7, 2);
                    off += appendInsertChild(frame, off, 7, 8, 0);
                    off += appendInsertChild(frame, off, 1, 9, 3);
                    off += appendInsertChild(frame, off, 1, 10, 4);
                    off += appendInsertChild(frame, off, 1, 11, 5);
                    off += appendInsertChild(frame, off, 1, 12, 6);
                    off += appendInsertChild(frame, off, 1, 13, 7);
                    off += appendInsertChild(frame, off, 13, 14, 0);
                    off += appendInsertChild(frame, off, 1, 15, 8);

                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 2, 20.0, 20.0, 30.0, 30.0);
                    off += appendSetLayoutFrame(frame, off, 3, 0.0, 0.0, 30.0, 30.0);
                    off += appendSetLayoutFrame(frame, off, 4, 4.0, 4.0, 22.0, 22.0);
                    off += appendSetLayoutFrame(frame, off, 5, 100.0, 20.0, 30.0, 30.0);
                    off += appendSetLayoutFrame(frame, off, 6, 0.0, 0.0, 30.0, 30.0);
                    off += appendSetLayoutFrame(frame, off, 7, 200.0, 20.0, 30.0, 30.0);
                    off += appendSetLayoutFrame(frame, off, 8, 0.0, 0.0, 30.0, 30.0);
                    off += appendSetLayoutFrame(frame, off, 9, 20.0, 80.0, 60.0, 30.0);
                    off += appendSetLayoutFrame(frame, off, 10, 100.0, 80.0, 60.0, 30.0);
                    off += appendSetLayoutFrame(frame, off, 11, 20.0, 140.0, 120.0, 50.0);
                    off += appendSetLayoutFrame(frame, off, 12, 20.0, 140.0, 120.0, 50.0);
                    off += appendSetLayoutFrame(frame, off, 13, 20.0, 220.0, 200.0, 120.0);
                    off += appendSetLayoutFrame(frame, off, 14, 10.0, 60.0, 180.0, 40.0);
                    off += appendSetLayoutFrame(frame, off, 15, 20.0, 360.0, 200.0, 40.0);

                    off += appendSetBoxStyle(
                            frame, off, 1, 0, BasisUIGeometry.A11Y_GROUP, "RootStack", 0);
                    off += appendSetBoxStyle(
                            frame, off, 2, 0, BasisUIGeometry.A11Y_GROUP, "TightPressParent", 0);
                    off += appendSetBoxStyleExt(
                            frame, off, 3, 0x2563ebff, 0.8, BasisUIGeometry.A11Y_BUTTON,
                            "Press Card Label", 0, 10.0, 10.0, 10.0, 10.0, 0.5, "press-card");
                    off += appendSetBoxStyleExt(
                            frame, off, 4, 0, 1.0, BasisUIGeometry.A11Y_TEXT,
                            "Nested Child", 0, 0.0, 0.0, 0.0, 0.0, 1.0, "press-child");
                    off += appendSetBoxStyle(
                            frame, off, 5, 0, BasisUIGeometry.A11Y_GROUP, "TightBtnParent", 0);
                    off += appendSetBoxStyleExt(
                            frame, off, 6, 0x16a34aff, 0.8, BasisUIGeometry.A11Y_BUTTON,
                            "Active Btn Label", 0, 10.0, 10.0, 10.0, 10.0, 0.4, "btn-active");
                    off += appendSetBoxStyle(
                            frame, off, 7, 0, BasisUIGeometry.A11Y_GROUP, "ClipParent",
                            BasisUIGeometry.BOX_STYLE_FLAG_CLIPS_TO_BOUNDS);
                    off += appendSetBoxStyleExt(
                            frame, off, 8, 0x16a34aff, 1.0, BasisUIGeometry.A11Y_BUTTON,
                            "Clipped Btn", 0, 10.0, 10.0, 10.0, 10.0, 0.5, "btn-clipped");
                    off += appendSetBoxStyleExt(
                            frame, off, 9, 0x64748bff, 0.9, BasisUIGeometry.A11Y_BUTTON,
                            "Disabled Press", BasisUIGeometry.BOX_STYLE_FLAG_DISABLED,
                            0.0, 0.0, 0.0, 0.0, 0.5, "press-disabled");
                    off += appendSetBoxStyleExt(
                            frame, off, 10, 0x64748bff, 0.9, BasisUIGeometry.A11Y_BUTTON,
                            "Disabled Btn", BasisUIGeometry.BOX_STYLE_FLAG_DISABLED,
                            0.0, 0.0, 0.0, 0.0, 0.4, "btn-disabled");
                    off += appendSetBoxStyle(
                            frame, off, 11, 0xef4444ff, BasisUIGeometry.A11Y_GROUP, "UnderBox",
                            BasisUIGeometry.BOX_STYLE_FLAG_POINTER_EVENTS);
                    off += appendSetBoxStyle(
                            frame, off, 12, 0x00000080, BasisUIGeometry.A11Y_GROUP, "BlockerBox",
                            BasisUIGeometry.BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS);
                    off += appendSetBoxStyleExt(
                            frame, off, 14, 0x0ea5e9ff, 1.0, BasisUIGeometry.A11Y_BUTTON,
                            "Scroll Item", 0, 0.0, 0.0, 0.0, 0.0, 0.5, "scroll-press");
                    off += appendSetBoxStyleExt(
                            frame, off, 15, 0xffffffff, 1.0, BasisUIGeometry.A11Y_TEXT_FIELD,
                            "Email Address", 0, 0.0, 0.0, 0.0, 0.0, 1.0, "email-input");

                    off += appendSetScrollProps(
                            frame, off, 13,
                            BasisUIGeometry.SCROLL_FLAG_VERTICAL_ENABLED,
                            200.0, 600.0, 0.0, 0.0);
                    off += appendSetTextInputProps(
                            frame, off, 15, 0, 0, 0, -1, -1,
                            BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE,
                            BasisUIGeometry.AUTOFILL_EMAIL,
                            "",
                            "Enter email");

                    initDownlinkHeader(frame, off, 98, 1, 0, 61, BasisUIGeometry.FLAG_FULL_SYNC);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.NodeView rootStack = host.viewForId(1);
                    BasisUIViews.PressableNodeView pressCard =
                            (BasisUIViews.PressableNodeView) host.viewWithTestId("press-card");
                    BasisUIViews.NodeView pressChild = host.viewWithTestId("press-child");
                    BasisUIViews.ButtonNodeView activeBtn =
                            (BasisUIViews.ButtonNodeView) host.viewWithTestId("btn-active");
                    BasisUIViews.ButtonNodeView clippedBtn =
                            (BasisUIViews.ButtonNodeView) host.viewWithTestId("btn-clipped");
                    BasisUIViews.PressableNodeView disabledPress =
                            (BasisUIViews.PressableNodeView) host.viewWithTestId("press-disabled");
                    BasisUIViews.ButtonNodeView disabledBtn =
                            (BasisUIViews.ButtonNodeView) host.viewWithTestId("btn-disabled");
                    BasisUIViews.NodeView underBox = host.viewForId(11);
                    BasisUIViews.NodeView blockerBox = host.viewForId(12);
                    BasisUIViews.ScrollNodeView scrollView =
                            (BasisUIViews.ScrollNodeView) host.viewForId(13);
                    BasisUIViews.PressableNodeView scrollPress =
                            (BasisUIViews.PressableNodeView) host.viewWithTestId("scroll-press");
                    BasisUIViews.EditTextNodeView emailInput =
                            (BasisUIViews.EditTextNodeView) host.viewWithTestId("email-input");

                    assertNotNull(rootStack);
                    assertNotNull(pressCard);
                    assertNotNull(pressChild);
                    assertNotNull(activeBtn);
                    assertNotNull(clippedBtn);
                    assertNotNull(disabledPress);
                    assertNotNull(disabledBtn);
                    assertNotNull(scrollView);
                    assertNotNull(scrollPress);
                    assertNotNull(emailInput);
                    assertSame(pressCard, pressChild.getParent());
                    assertNull(host.viewWithTestId(""));
                    assertNull(host.viewWithTestId("missing-id"));

                    // 3. Verify test_id maps to tag + AccessibilityNodeInfo.viewIdResourceName
                    //    and NEVER pollutes contentDescription (a11y_label).
                    assertEquals("press-card", pressCard.getTag());
                    assertEquals("Press Card Label", pressCard.getContentDescription().toString());
                    assertSame(pressCard, host.viewWithAccessibilityLabel("Press Card Label"));
                    assertNull(host.viewWithAccessibilityLabel("press-card"));

                    AccessibilityNodeInfo pressInfo = AccessibilityNodeInfo.obtain();
                    pressCard.onInitializeAccessibilityNodeInfo(pressInfo);
                    assertEquals("basis:id/press-card", pressInfo.getViewIdResourceName());
                    assertTrue(pressInfo.isEnabled());
                    pressInfo.recycle();

                    assertEquals("email-input", emailInput.getTag());
                    assertEquals("email-input", emailInput.getEditText().getTag());
                    assertEquals("Email Address", emailInput.getContentDescription().toString());
                    assertEquals(
                            "Email Address",
                            emailInput.getEditText().getContentDescription().toString());
                    AccessibilityNodeInfo inputOuterInfo = AccessibilityNodeInfo.obtain();
                    emailInput.onInitializeAccessibilityNodeInfo(inputOuterInfo);
                    assertEquals("basis:id/email-input", inputOuterInfo.getViewIdResourceName());
                    inputOuterInfo.recycle();
                    AccessibilityNodeInfo inputInnerInfo = AccessibilityNodeInfo.obtain();
                    emailInput.getEditText().onInitializeAccessibilityNodeInfo(inputInnerInfo);
                    assertEquals("basis:id/email-input", inputInnerInfo.getViewIdResourceName());
                    inputInnerInfo.recycle();

                    RecordingHostSink spy = new RecordingHostSink(2.0);
                    pressCard.hostSink = spy;
                    activeBtn.hostSink = spy;
                    clippedBtn.hostSink = spy;
                    disabledPress.hostSink = spy;
                    disabledBtn.hostSink = spy;
                    underBox.hostSink = spy;
                    blockerBox.hostSink = spy;
                    scrollPress.hostSink = spy;

                    // 4. Pressable inside tight non-clipping parent: hit_slop overflow at
                    //    logical (12, 35) -> pixel (24, 70) = (-16px, +30px) in pressCard (slop=20px).
                    long t0 = SystemClock.uptimeMillis();
                    MotionEvent pDown = MotionEvent.obtain(t0, t0, MotionEvent.ACTION_DOWN, 24f, 70f, 0);
                    MotionEvent pMoveOut = MotionEvent.obtain(t0, t0 + 10, MotionEvent.ACTION_MOVE, 180f, 70f, 0);
                    MotionEvent pMoveBack = MotionEvent.obtain(t0, t0 + 20, MotionEvent.ACTION_MOVE, 24f, 70f, 0);
                    MotionEvent pUp = MotionEvent.obtain(t0, t0 + 30, MotionEvent.ACTION_UP, 24f, 70f, 0);
                    try {
                        assertTrue(stage.dispatchTouchEvent(pDown));
                        assertTrue(pressCard.isPressActive());
                        assertEquals(0.8f * 0.5f, pressCard.getAlpha(), 0.001f);
                        assertTrue(stage.dispatchTouchEvent(pMoveOut));
                        assertFalse(pressCard.isPressActive());
                        assertEquals(0.8f, pressCard.getAlpha(), 0.001f);
                        assertTrue(stage.dispatchTouchEvent(pMoveBack));
                        assertTrue(pressCard.isPressActive());
                        assertEquals(0.8f * 0.5f, pressCard.getAlpha(), 0.001f);
                        assertTrue(stage.dispatchTouchEvent(pUp));
                    } finally {
                        pDown.recycle();
                        pMoveOut.recycle();
                        pMoveBack.recycle();
                        pUp.recycle();
                    }
                    assertFalse(pressCard.isPressActive());
                    assertEquals(0.8f, pressCard.getAlpha(), 0.001f);
                    assertEquals(1, spy.pressViewIds.size());
                    assertEquals(Integer.valueOf(3), spy.pressViewIds.get(0));
                    // Pressable without pointer_events=1 MUST emit 0 pointer events.
                    assertTrue(spy.pointerEvents.isEmpty());

                    // 5. Button hit_slop overflow through non-clipping parent + pressed_opacity.
                    //    Button 6 is at logical (100,20,30x30) -> pixels (200,40,60x60), hitSlop=20px.
                    //    Touch at pixel (184, 70) = (-16px, 30px) in btn6 -> inside hitSlop!
                    spy.reset();
                    MotionEvent bDown = MotionEvent.obtain(t0 + 40, t0 + 40, MotionEvent.ACTION_DOWN, 184f, 70f, 0);
                    MotionEvent bUp = MotionEvent.obtain(t0 + 40, t0 + 50, MotionEvent.ACTION_UP, 184f, 70f, 0);
                    try {
                        assertTrue(stage.dispatchTouchEvent(bDown));
                        assertTrue(activeBtn.isPressActive());
                        assertEquals(0.8f * 0.4f, activeBtn.getAlpha(), 0.001f);
                        assertTrue(stage.dispatchTouchEvent(bUp));
                    } finally {
                        bDown.recycle();
                        bUp.recycle();
                    }
                    assertFalse(activeBtn.isPressActive());
                    assertEquals(0.8f, activeBtn.getAlpha(), 0.001f);
                    assertEquals(1, spy.pressViewIds.size());
                    assertEquals(Integer.valueOf(6), spy.pressViewIds.get(0));

                    // Clipping parent (7) at logical (200,20,30x30) -> pixels (400,40,60x60) MUST clip
                    // child button 8's hit_slop overflow at pixel (388, 70).
                    spy.reset();
                    MotionEvent cDown = MotionEvent.obtain(t0 + 60, t0 + 60, MotionEvent.ACTION_DOWN, 388f, 70f, 0);
                    try {
                        assertFalse(stage.dispatchTouchEvent(cDown));
                    } finally {
                        cDown.recycle();
                    }
                    assertTrue(spy.pressViewIds.isEmpty());

                    // 6. Disabled Pressable & Button: setEnabled(false), AccessibilityNodeInfo.isEnabled()==false,
                    //    block triggerPress/performClick/touches with 0 uplink events.
                    assertFalse(disabledPress.isEnabled());
                    assertFalse(disabledBtn.isEnabled());
                    AccessibilityNodeInfo disPressInfo = AccessibilityNodeInfo.obtain();
                    disabledPress.onInitializeAccessibilityNodeInfo(disPressInfo);
                    assertFalse(disPressInfo.isEnabled());
                    disPressInfo.recycle();
                    AccessibilityNodeInfo disBtnInfo = AccessibilityNodeInfo.obtain();
                    disabledBtn.onInitializeAccessibilityNodeInfo(disBtnInfo);
                    assertFalse(disBtnInfo.isEnabled());
                    disBtnInfo.recycle();

                    spy.reset();
                    assertFalse(disabledPress.triggerPress());
                    assertFalse(disabledPress.performClick());
                    assertFalse(disabledBtn.triggerPress());
                    assertFalse(disabledBtn.performClick());
                    // Touch at disabledPress center: logical (50,95) -> pixel (100,190)
                    MotionEvent dpDown = MotionEvent.obtain(t0 + 70, t0 + 70, MotionEvent.ACTION_DOWN, 100f, 190f, 0);
                    MotionEvent dpUp = MotionEvent.obtain(t0 + 70, t0 + 80, MotionEvent.ACTION_UP, 100f, 190f, 0);
                    // Touch at disabledBtn center: logical (130,95) -> pixel (260,190)
                    MotionEvent dbDown = MotionEvent.obtain(t0 + 90, t0 + 90, MotionEvent.ACTION_DOWN, 260f, 190f, 0);
                    MotionEvent dbUp = MotionEvent.obtain(t0 + 90, t0 + 100, MotionEvent.ACTION_UP, 260f, 190f, 0);
                    try {
                        assertTrue(stage.dispatchTouchEvent(dpDown));
                        assertFalse(disabledPress.isPressActive());
                        assertEquals(0.9f, disabledPress.getAlpha(), 0.001f);
                        assertTrue(stage.dispatchTouchEvent(dpUp));
                        assertTrue(stage.dispatchTouchEvent(dbDown));
                        assertFalse(disabledBtn.isPressActive());
                        assertEquals(0.9f, disabledBtn.getAlpha(), 0.001f);
                        assertTrue(stage.dispatchTouchEvent(dbUp));
                    } finally {
                        dpDown.recycle();
                        dpUp.recycle();
                        dbDown.recycle();
                        dbUp.recycle();
                    }
                    assertTrue(spy.pressViewIds.isEmpty());
                    assertTrue(spy.pointerEvents.isEmpty());

                    // 7. blocks_pointer_events (view 12 over view 11) consumes touches with 0 uplink events!
                    spy.reset();
                    MotionEvent blkDown = MotionEvent.obtain(t0 + 110, t0 + 110, MotionEvent.ACTION_DOWN, 100f, 320f, 0);
                    MotionEvent blkUp = MotionEvent.obtain(t0 + 110, t0 + 120, MotionEvent.ACTION_UP, 100f, 320f, 0);
                    try {
                        assertTrue(stage.dispatchTouchEvent(blkDown));
                        assertTrue(stage.dispatchTouchEvent(blkUp));
                    } finally {
                        blkDown.recycle();
                        blkUp.recycle();
                    }
                    assertTrue(spy.pointerEvents.isEmpty());
                    assertTrue(spy.pressViewIds.isEmpty());

                    // 8. Pressable inside ScrollNodeView: tap fires Press, vertical drag beyond touchSlop cancels Press!
                    spy.reset();
                    MotionEvent stDown = MotionEvent.obtain(t0 + 125, t0 + 125, MotionEvent.ACTION_DOWN, 160f, 600f, 0);
                    MotionEvent stUp = MotionEvent.obtain(t0 + 125, t0 + 128, MotionEvent.ACTION_UP, 160f, 600f, 0);
                    try {
                        assertTrue(stage.dispatchTouchEvent(stDown));
                        assertTrue(scrollPress.isPressActive());
                        assertEquals(0.5f, scrollPress.getAlpha(), 0.001f);
                        assertTrue(stage.dispatchTouchEvent(stUp));
                    } finally {
                        stDown.recycle();
                        stUp.recycle();
                    }
                    assertFalse(scrollPress.isPressActive());
                    assertEquals(1.0f, scrollPress.getAlpha(), 0.001f);
                    assertEquals(1, spy.pressViewIds.size());
                    assertEquals(Integer.valueOf(14), spy.pressViewIds.get(0));

                    spy.reset();
                    int dragDist = Math.max(80, ViewConfiguration.get(activity).getScaledTouchSlop() * 4);
                    // scrollView is at pixel (40, 440, 400x240); scrollPress is at local (20, 120, 360x80)
                    // -> stage coords (60..420, 560..640); start at (160, 600) and drag up by dragDist.
                    MotionEvent sdDown = MotionEvent.obtain(t0 + 130, t0 + 130, MotionEvent.ACTION_DOWN, 160f, 600f, 0);
                    MotionEvent sdMove1 = MotionEvent.obtain(t0 + 130, t0 + 140, MotionEvent.ACTION_MOVE, 160f, 600f - dragDist * 0.5f, 0);
                    MotionEvent sdMove2 = MotionEvent.obtain(t0 + 130, t0 + 150, MotionEvent.ACTION_MOVE, 160f, 600f - dragDist, 0);
                    MotionEvent sdUp = MotionEvent.obtain(t0 + 130, t0 + 160, MotionEvent.ACTION_UP, 160f, 600f - dragDist, 0);
                    try {
                        assertTrue(stage.dispatchTouchEvent(sdDown));
                        assertTrue(scrollPress.isPressActive());
                        assertEquals(0.5f, scrollPress.getAlpha(), 0.001f);
                        stage.dispatchTouchEvent(sdMove1);
                        stage.dispatchTouchEvent(sdMove2);
                        stage.dispatchTouchEvent(sdUp);
                    } finally {
                        sdDown.recycle();
                        sdMove1.recycle();
                        sdMove2.recycle();
                        sdUp.recycle();
                    }
                    assertFalse(scrollPress.isPressActive());
                    assertEquals(1.0f, scrollPress.getAlpha(), 0.001f);
                    assertTrue("ScrollView drag MUST cancel Pressable press", spy.pressViewIds.isEmpty());

                    // 9. Mid-press disable & clearing test_id & disabling blocks_pointer_events.
                    MotionEvent mpDown = MotionEvent.obtain(t0 + 170, t0 + 170, MotionEvent.ACTION_DOWN, 220f, 70f, 0);
                    try {
                        assertTrue(stage.dispatchTouchEvent(mpDown));
                        assertTrue(activeBtn.isPressActive());
                        assertEquals(0.8f * 0.4f, activeBtn.getAlpha(), 0.001f);
                    } finally {
                        mpDown.recycle();
                    }

                    // Restore real hostSink before submitting Frame 2.
                    pressCard.hostSink = host;
                    activeBtn.hostSink = host;
                    clippedBtn.hostSink = host;
                    disabledPress.hostSink = host;
                    disabledBtn.hostSink = host;
                    underBox.hostSink = host;
                    blockerBox.hostSink = host;
                    scrollPress.hostSink = host;

                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetBoxStyleExt(
                            frame, off, 6, 0x16a34aff, 0.8, BasisUIGeometry.A11Y_BUTTON,
                            "Active Btn Label", BasisUIGeometry.BOX_STYLE_FLAG_DISABLED,
                            10.0, 10.0, 10.0, 10.0, 0.4, "");
                    off += appendSetBoxStyle(
                            frame, off, 12, 0, BasisUIGeometry.A11Y_GROUP, "BlockerBox", 0);
                    initDownlinkHeader(frame, off, 98, 2, 1, 2, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    assertTrue(activeBtn.isDisabled());
                    assertFalse(activeBtn.isPressActive());
                    assertEquals(0.8f, activeBtn.getAlpha(), 0.001f);
                    assertNull(activeBtn.getTag());
                    assertNull(host.viewWithTestId("btn-active"));
                    AccessibilityNodeInfo clearedInfo = AccessibilityNodeInfo.obtain();
                    activeBtn.onInitializeAccessibilityNodeInfo(clearedInfo);
                    assertNull(clearedInfo.getViewIdResourceName());
                    assertFalse(clearedInfo.isEnabled());
                    clearedInfo.recycle();

                    // BlockerBox turned off -> touch passes through to UnderBox (view 11).
                    underBox.hostSink = spy;
                    blockerBox.hostSink = spy;
                    spy.reset();
                    MotionEvent passDown = MotionEvent.obtain(t0 + 190, t0 + 190, MotionEvent.ACTION_DOWN, 100f, 320f, 0);
                    MotionEvent passUp = MotionEvent.obtain(t0 + 190, t0 + 200, MotionEvent.ACTION_UP, 100f, 320f, 0);
                    try {
                        assertTrue(stage.dispatchTouchEvent(passDown));
                        assertTrue(stage.dispatchTouchEvent(passUp));
                    } finally {
                        passDown.recycle();
                        passUp.recycle();
                    }
                    assertEquals(2, spy.pointerEvents.size());
                    assertTrue(spy.pointerEvents.get(0).startsWith("11:2:"));

                    underBox.hostSink = host;
                    blockerBox.hostSink = host;
                    host.destroyAllViews();
                    assertTrue(host.isPoolClean());
                    assertEquals(0, host.destroyHost());
                    hostHolder[0] = null;
                    int[] jniAfter = activity.uiHost.getJniDiagnostics();
                    assertArrayEquals(jniBaseline, jniAfter);
                });
            } finally {
                scenario.onActivity(activity -> {
                    if (hostHolder[0] != null) {
                        assertEquals(0, hostHolder[0].destroyHost());
                        hostHolder[0] = null;
                    }
                    if (stageHolder[0] != null && stageHolder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stageHolder[0].getParent()).removeView(stageHolder[0]);
                    }
                });
            }
        }
    }

    @Test
    public void buttonTextAlignPixelReadbackAndKeepAliveHiddenAndDef01VisibilityInvariant() {
        try (ActivityScenario<BasisUIActivity> scenario =
                ActivityScenario.launch(BasisUIActivity.class)) {
            awaitMounted(scenario);
            BasisUIHost[] hostHolder = new BasisUIHost[1];
            BasisUIViews.RootContainerView[] stageHolder = new BasisUIViews.RootContainerView[1];
            try {
                scenario.onActivity(activity -> {
                    int[] jniBaseline = activity.uiHost.getJniDiagnostics();
                    BasisUIViews.RootContainerView stage =
                            new BasisUIViews.RootContainerView(activity);
                    activity.screen.addView(stage, new FrameLayout.LayoutParams(780, 1200));
                    stageHolder[0] = stage;
                    BasisUIHost host = new BasisUIHost(99, 1, 2.0, stage);
                    host.deterministicMeasure = false;
                    host.autoFlushInteractiveEvents = false;
                    hostHolder[0] = host;

                    // Part A: Button text_align (centered=true) preserves vertical centering
                    //         while aligning horizontally per entry.textAlign (Start / Center / End).
                    int btnStartId = host.measureDirect("Hi", 16.0, false, 0.0);
                    int btnCenterId = host.measureDirect("Hi", 16.0, false, 0.0);
                    int btnEndId = host.measureDirect("Hi", 16.0, false, 0.0);
                    assertTrue(btnStartId > 0 && btnCenterId > 0 && btnEndId > 0);
                    host.onMeasure(btnStartId, "Hi", 16.0, false, 0.0, 600, BasisUIGeometry.TEXT_ALIGN_START, 1, 1);
                    host.onMeasure(btnCenterId, "Hi", 16.0, false, 0.0, 600, BasisUIGeometry.TEXT_ALIGN_CENTER, 1, 1);
                    host.onMeasure(btnEndId, "Hi", 16.0, false, 0.0, 600, BasisUIGeometry.TEXT_ALIGN_END, 1, 1);

                    double[] cx = new double[3];
                    double[] cy = new double[3];
                    int[] ids = { btnStartId, btnCenterId, btnEndId };
                    for (int i = 0; i < 3; i++) {
                        Bitmap bmp = Bitmap.createBitmap(400, 100, Bitmap.Config.ARGB_8888);
                        try {
                            Canvas c = new Canvas(bmp);
                            assertTrue(host.drawShapedText(ids[i], c, 400, 100, 0xFF000000, true));
                            cx[i] = horizontalAlphaCentroidX(bmp);
                            cy[i] = verticalAlphaCentroidY(bmp);
                        } finally {
                            bmp.recycle();
                        }
                    }
                    assertTrue("Button START expected near left, got " + cx[0], cx[0] > 0.0 && cx[0] < 400.0 * 0.30);
                    assertTrue("Button CENTER expected near middle, got " + cx[1], cx[1] > 400.0 * 0.35 && cx[1] < 400.0 * 0.65);
                    assertTrue("Button END expected near right, got " + cx[2], cx[2] > 400.0 * 0.70);
                    for (int i = 0; i < 3; i++) {
                        assertTrue(
                                "Button vertical centroid expected near middle of 100px height, got " + cy[i],
                                cy[i] > 30.0 && cy[i] < 70.0);
                        host.releaseLayout(ids[i]);
                    }
                    assertTrue(host.isPoolClean());

                    // Part B: Keep-alive hidden (styleHidden -> View.GONE + NO_HIDE_DESCENDANTS),
                    //         shaped_text_id=0 safe retirement, ScrollNodeView offset preservation,
                    //         and EditTextNodeView text/selection preservation + focus release.
                    int liveTextId = host.measureDirect("KeepAlive", 16.0, false, 0.0);
                    assertTrue(liveTextId > 0);
                    assertTrue(host.isShapedTextIdLive(liveTextId));

                    byte[] frame = new byte[8192];
                    int off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 1, BasisUIGeometry.VIEW_STACK);
                    off += appendCreateView(frame, off, 2, BasisUIGeometry.VIEW_COLUMN);
                    off += appendCreateView(frame, off, 3, BasisUIGeometry.VIEW_SCROLL_VIEW);
                    off += appendCreateView(frame, off, 4, BasisUIGeometry.VIEW_TEXT);
                    off += appendCreateView(frame, off, 5, BasisUIGeometry.VIEW_TEXT_FIELD);
                    off += appendCreateView(frame, off, 6, BasisUIGeometry.VIEW_BOX);
                    off += appendInsertChild(frame, off, 0, 1, 0);
                    off += appendInsertChild(frame, off, 1, 2, 0);
                    off += appendInsertChild(frame, off, 2, 3, 0);
                    off += appendInsertChild(frame, off, 2, 4, 1);
                    off += appendInsertChild(frame, off, 2, 5, 2);
                    off += appendInsertChild(frame, off, 1, 6, 1);
                    off += appendSetLayoutFrame(frame, off, 1, 0.0, 0.0, 390.0, 600.0);
                    off += appendSetLayoutFrame(frame, off, 2, 0.0, 0.0, 390.0, 400.0);
                    off += appendSetLayoutFrame(frame, off, 3, 0.0, 0.0, 390.0, 120.0);
                    off += appendSetLayoutFrame(frame, off, 4, 0.0, 130.0, 200.0, 30.0);
                    off += appendSetLayoutFrame(frame, off, 5, 0.0, 170.0, 200.0, 40.0);
                    off += appendSetLayoutFrame(frame, off, 6, 0.0, 420.0, 200.0, 40.0);
                    off += appendSetBoxStyle(frame, off, 1, 0, BasisUIGeometry.A11Y_GROUP, "Root", 0);
                    off += appendSetBoxStyle(frame, off, 2, 0, BasisUIGeometry.A11Y_GROUP, "TabHost", 0);
                    off += appendSetBoxStyle(frame, off, 6, 0, BasisUIGeometry.A11Y_NONE, "", 0);
                    off += appendSetShapedText(frame, off, 4, liveTextId, 0x0f172aff, 16.0, "KeepAlive");
                    off += appendSetScrollProps(
                            frame, off, 3,
                            BasisUIGeometry.SCROLL_FLAG_VERTICAL_ENABLED
                                    | BasisUIGeometry.SCROLL_FLAG_APPLY_OFFSET_CORRECTION,
                            390.0, 1200.0, 0.0, 120.0);
                    off += appendSetTextInputProps(
                            frame, off, 5, 0, 2, 6, -1, -1,
                            BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE
                                    | BasisUIGeometry.TEXT_INPUT_FLAG_FOCUSED,
                            BasisUIGeometry.AUTOFILL_NONE,
                            "keep-alive",
                            "Hint");
                    initDownlinkHeader(frame, off, 99, 1, 0, 24, BasisUIGeometry.FLAG_FULL_SYNC);
                    stage.requestFocus();
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    host.releaseLayout(liveTextId);

                    BasisUIViews.NodeView tabHost = host.viewForId(2);
                    BasisUIViews.ScrollNodeView scrollNode =
                            (BasisUIViews.ScrollNodeView) host.viewForId(3);
                    BasisUIViews.TextNodeView textNode =
                            (BasisUIViews.TextNodeView) host.viewForId(4);
                    BasisUIViews.EditTextNodeView inputNode =
                            (BasisUIViews.EditTextNodeView) host.viewForId(5);
                    BasisUIViews.NodeView unlabeledBox = host.viewForId(6);

                    if (!inputNode.getEditText().isFocused()) {
                        assertTrue(inputNode.getEditText().requestFocus());
                        inputNode.getEditText().setSelection(2, 6);
                    }
                    assertTrue(inputNode.getEditText().isFocused());

                    assertEquals(View.VISIBLE, tabHost.getVisibility());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_YES,
                            tabHost.getImportantForAccessibility());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_NO,
                            unlabeledBox.getImportantForAccessibility());
                    assertEquals(240, scrollNode.getInnerScrollView().getScrollY());
                    assertEquals("keep-alive", inputNode.getEditText().getText().toString());
                    assertEquals(2, inputNode.getEditText().getSelectionStart());
                    assertEquals(6, inputNode.getEditText().getSelectionEnd());
                    assertTrue(host.isShapedTextIdLive(liveTextId));

                    // Frame 2: Hide TabHost & unlabeledBox + retire textNode via shaped_text_id=0.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetBoxStyle(
                            frame, off, 2, 0, BasisUIGeometry.A11Y_GROUP, "TabHost",
                            BasisUIGeometry.BOX_STYLE_FLAG_HIDDEN);
                    off += appendSetBoxStyle(
                            frame, off, 6, 0, BasisUIGeometry.A11Y_NONE, "",
                            BasisUIGeometry.BOX_STYLE_FLAG_HIDDEN);
                    off += appendSetShapedText(frame, off, 4, 0, 0x0f172aff, 16.0, "KeepAlive");
                    initDownlinkHeader(frame, off, 99, 2, 1, 3, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    assertTrue(tabHost.isStyleHidden());
                    assertEquals(View.GONE, tabHost.getVisibility());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                            tabHost.getImportantForAccessibility());
                    assertEquals(View.GONE, unlabeledBox.getVisibility());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                            unlabeledBox.getImportantForAccessibility());
                    assertFalse(inputNode.getEditText().isFocused());
                    assertEquals("keep-alive", inputNode.getEditText().getText().toString());
                    assertEquals(2, inputNode.getEditText().getSelectionStart());
                    assertEquals(6, inputNode.getEditText().getSelectionEnd());
                    assertEquals(0, textNode.shapedTextId);
                    assertFalse(
                            "Old shapedTextId MUST be physically retired when shaped_text_id=0",
                            host.isShapedTextIdLive(liveTextId));
                    assertEquals(240, scrollNode.getInnerScrollView().getScrollY());
                    Bitmap hiddenRender = host.renderTreeForStaticLayoutVerification();
                    assertNotNull(hiddenRender);
                    hiddenRender.recycle();

                    // Frame 3: Restore visible + re-measure text -> ScrollView offset & input intact!
                    int restoredTextId = host.measureDirect("KeepAlive", 16.0, false, 0.0);
                    assertTrue(restoredTextId > 0);
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetBoxStyle(
                            frame, off, 2, 0, BasisUIGeometry.A11Y_GROUP, "TabHost", 0);
                    off += appendSetBoxStyle(
                            frame, off, 6, 0, BasisUIGeometry.A11Y_NONE, "", 0);
                    off += appendSetShapedText(
                            frame, off, 4, restoredTextId, 0x0f172aff, 16.0, "KeepAlive");
                    initDownlinkHeader(frame, off, 99, 3, 2, 3, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));
                    host.releaseLayout(restoredTextId);

                    assertFalse(tabHost.isStyleHidden());
                    assertEquals(View.VISIBLE, tabHost.getVisibility());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_YES,
                            tabHost.getImportantForAccessibility());
                    assertEquals(View.VISIBLE, unlabeledBox.getVisibility());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_NO,
                            unlabeledBox.getImportantForAccessibility());
                    assertEquals(240, scrollNode.getInnerScrollView().getScrollY());
                    assertEquals("keep-alive", inputNode.getEditText().getText().toString());
                    assertEquals(2, inputNode.getEditText().getSelectionStart());
                    assertEquals(6, inputNode.getEditText().getSelectionEnd());

                    // Part C (DEF-01 invariant): single-source visibility/a11y across
                    //         REMOVE_CHILD, REORDER_CHILDREN, and cross-parent INSERT_CHILD.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendCreateView(frame, off, 20, BasisUIGeometry.VIEW_BOTTOM_SHEET);
                    off += appendCreateView(frame, off, 21, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 22, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 23, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 24, BasisUIGeometry.VIEW_BOX);
                    off += appendCreateView(frame, off, 25, BasisUIGeometry.VIEW_BOX);
                    off += appendInsertChild(frame, off, 1, 20, 2);
                    off += appendInsertChild(frame, off, 20, 21, 0);
                    off += appendInsertChild(frame, off, 20, 22, 1);
                    off += appendInsertChild(frame, off, 20, 23, 2);
                    off += appendInsertChild(frame, off, 20, 24, 3);
                    off += appendInsertChild(frame, off, 1, 25, 3);
                    off += appendSetBoxStyle(frame, off, 21, 0, BasisUIGeometry.A11Y_GROUP, "ActivePage", 0);
                    off += appendSetBoxStyle(frame, off, 22, 0, BasisUIGeometry.A11Y_GROUP, "InactivePageB", 0);
                    off += appendSetBoxStyle(
                            frame, off, 23, 0, BasisUIGeometry.A11Y_GROUP, "StyleHiddenPage",
                            BasisUIGeometry.BOX_STYLE_FLAG_HIDDEN);
                    off += appendSetBoxStyle(frame, off, 24, 0, BasisUIGeometry.A11Y_GROUP, "ReparentPageC", 0);
                    off += appendSetBoxStyle(frame, off, 25, 0, BasisUIGeometry.A11Y_GROUP, "FreeContainer", 0);
                    off += appendSetNavOverlayProps(
                            frame, off, 20, 21, 0,
                            BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE
                                    | BasisUIGeometry.NAV_FLAG_SHEET_OPEN,
                            0.0);
                    initDownlinkHeader(frame, off, 99, 4, 3, 18, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    BasisUIViews.NodeView pageB = host.viewForId(22);
                    BasisUIViews.NodeView styleHiddenPage = host.viewForId(23);
                    BasisUIViews.NodeView reparentPageC = host.viewForId(24);
                    // Inactive normal page -> INVISIBLE; inactive + styleHidden -> GONE.
                    assertTrue(pageB.isOverlayHidden());
                    assertTrue(pageB.isA11yIsolated());
                    assertEquals(View.INVISIBLE, pageB.getVisibility());
                    assertTrue(styleHiddenPage.isOverlayHidden());
                    assertTrue(styleHiddenPage.isStyleHidden());
                    assertEquals(View.GONE, styleHiddenPage.getVisibility());
                    assertTrue(reparentPageC.isOverlayHidden());
                    assertEquals(View.INVISIBLE, reparentPageC.getVisibility());

                    // Frame 5: REMOVE_CHILD(20, 23) keeps styleHidden -> GONE;
                    //          cross-parent INSERT_CHILD(25, 22) clears overlayHidden & a11yIsolated -> VISIBLE;
                    //          REORDER_CHILDREN(25, [22, 24]) cross-parent reparents 24 -> clears overlayHidden -> VISIBLE;
                    //          close Sheet(20) so FreeContainer(25) is unisolated.
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendRemoveChild(frame, off, 20, 23);
                    off += appendInsertChild(frame, off, 25, 22, 0);
                    off += appendReorderChildren(frame, off, 25, new int[] { 22, 24 });
                    off += appendSetNavOverlayProps(frame, off, 20, 0, 0, 0, 0.0);
                    initDownlinkHeader(frame, off, 99, 5, 4, 4, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    assertFalse(styleHiddenPage.isOverlayHidden());
                    assertFalse(styleHiddenPage.isA11yIsolated());
                    assertTrue(styleHiddenPage.isStyleHidden());
                    assertEquals(View.GONE, styleHiddenPage.getVisibility());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                            styleHiddenPage.getImportantForAccessibility());

                    assertFalse(pageB.isOverlayHidden());
                    assertFalse(pageB.isA11yIsolated());
                    assertEquals(View.VISIBLE, pageB.getVisibility());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_YES,
                            pageB.getImportantForAccessibility());

                    assertFalse(reparentPageC.isOverlayHidden());
                    assertFalse(reparentPageC.isA11yIsolated());
                    assertEquals(View.VISIBLE, reparentPageC.getVisibility());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_YES,
                            reparentPageC.getImportantForAccessibility());

                    // Frame 6: Mark ReparentPageC(24) styleHidden=true (Phase 2).
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendSetBoxStyle(
                            frame, off, 24, 0, BasisUIGeometry.A11Y_GROUP, "ReparentPageC",
                            BasisUIGeometry.BOX_STYLE_FLAG_HIDDEN);
                    initDownlinkHeader(frame, off, 99, 6, 5, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    // Frame 7: REORDER_CHILDREN(25, [22]) drops 24 while styleHidden=true (Phase 1) -> stays GONE!
                    off = BasisUIGeometry.HEADER_BYTES;
                    off += appendReorderChildren(frame, off, 25, new int[] { 22 });
                    initDownlinkHeader(frame, off, 99, 7, 6, 1, 0);
                    assertEquals(1, host.submitFrame(Arrays.copyOf(frame, off)));

                    assertTrue(reparentPageC.isStyleHidden());
                    assertFalse(reparentPageC.isOverlayHidden());
                    assertEquals(View.GONE, reparentPageC.getVisibility());
                    assertEquals(
                            View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS,
                            reparentPageC.getImportantForAccessibility());

                    host.destroyAllViews();
                    assertTrue(host.isPoolClean());
                    assertEquals(0, host.destroyHost());
                    hostHolder[0] = null;
                    int[] jniAfter = activity.uiHost.getJniDiagnostics();
                    assertArrayEquals(jniBaseline, jniAfter);
                });
            } finally {
                scenario.onActivity(activity -> {
                    if (hostHolder[0] != null) {
                        assertEquals(0, hostHolder[0].destroyHost());
                        hostHolder[0] = null;
                    }
                    if (stageHolder[0] != null && stageHolder[0].getParent() instanceof ViewGroup) {
                        ((ViewGroup) stageHolder[0].getParent()).removeView(stageHolder[0]);
                    }
                });
            }
        }
    }
}
