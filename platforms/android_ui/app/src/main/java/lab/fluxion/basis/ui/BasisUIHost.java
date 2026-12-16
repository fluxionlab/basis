package lab.fluxion.basis.ui;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.os.Handler;
import android.os.Looper;
import android.text.Layout;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.view.View;
import android.view.ViewGroup;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Iterator;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Generic Phase 2 Android Views ViewRegistry + four-party StaticLayout pool host.
 * Mirrors platforms/ios_ui/BasisUIHost.m and platforms/shared/basis_ui_host.c.
 */
public final class BasisUIHost extends UiNative implements BasisUIViews.HostSink {
    private final int hostGen;
    private final double scale;
    private final BasisUIViews.RootContainerView rootContainer;
    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    private int hostHandle;
    private int activeInstance;
    private int lastSeq;
    private boolean inDraw;
    private boolean applyingDownlinkFrame;
    private boolean scheduledAutoFlush;

    public boolean deterministicMeasure;
    public boolean autoFlushInteractiveEvents;

    private int staticLayoutAllocCount;
    private int staticLayoutReleaseCount;
    private int staticLayoutMeasureCount;
    private int staticLayoutDrawCount;
    private int reShapeDuringDrawCount;
    private int acceptedFrames;
    private int rejectedFrames;
    private int lastFrameOps;
    private int layoutTreeCount;
    private int editTextRequestLayoutCount;
    private int editTextMeasureCount;

    private final Map<Integer, BasisUIViews.NodeView> viewsById = new HashMap<>();
    private final Map<Integer, StaticLayout> staticLayouts = new HashMap<>();
    private final LinkedHashSet<BasisUIViews.EditTextNodeView> dirtyInputs = new LinkedHashSet<>();

    public BasisUIHost(
            int hostGen,
            int poolStartId,
            double scale,
            BasisUIViews.RootContainerView rootContainer) {
        this.hostGen = hostGen;
        this.scale = (scale > 0.0 && Double.isFinite(scale)) ? scale : 2.0;
        this.rootContainer = rootContainer;
        this.hostHandle = nativeCreateHost(hostGen, poolStartId);
        if (this.hostHandle <= 0) {
            throw new IllegalStateException("Failed to initialize native BasisUIHost");
        }
    }

    public int getHostGen() {
        return hostGen;
    }

    public int getLastSeq() {
        return lastSeq;
    }

    @Override
    public double getScale() {
        return scale;
    }

    public int getActiveInstance() {
        return activeInstance;
    }

    public void setActiveInstance(int instance) {
        this.activeInstance = instance;
    }

    public BasisUIViews.RootContainerView getRootContainer() {
        return rootContainer;
    }

    public int getStaticLayoutAllocCount() {
        return staticLayoutAllocCount;
    }

    public int getStaticLayoutReleaseCount() {
        return staticLayoutReleaseCount;
    }

    public int getStaticLayoutMeasureCount() {
        return staticLayoutMeasureCount;
    }

    public int getStaticLayoutDrawCount() {
        return staticLayoutDrawCount;
    }

    public int getReShapeDuringDrawCount() {
        return reShapeDuringDrawCount;
    }

    public int getAcceptedFrames() {
        return acceptedFrames;
    }

    public int getRejectedFrames() {
        return rejectedFrames;
    }

    public int getLastFrameOps() {
        return lastFrameOps;
    }

    public int getLayoutTreeCount() {
        return layoutTreeCount;
    }

    public int getEditTextRequestLayoutCount() {
        return editTextRequestLayoutCount;
    }

    public int getEditTextMeasureCount() {
        return editTextMeasureCount;
    }

    public int getActiveViewCount() {
        return viewsById.size();
    }

    public boolean isInputDirty(BasisUIViews.EditTextNodeView inputView) {
        return dirtyInputs.contains(inputView);
    }

    public int getActiveEditorCount() {
        int count = 0;
        for (BasisUIViews.NodeView view : viewsById.values()) {
            if (view instanceof BasisUIViews.EditTextNodeView) {
                count += 1;
            }
        }
        return count;
    }

    public int getLiveStaticLayoutCount() {
        return staticLayouts.size();
    }

    public StaticLayout getStaticLayout(int shapedTextId) {
        return staticLayouts.get(shapedTextId);
    }

    public void setRejectNextFrame(boolean reject) {
        if (hostHandle > 0) {
            nativeSetRejectNext(hostHandle, reject);
        }
    }

    public int[] getPoolStats() {
        if (hostHandle <= 0) {
            return new int[] { 0, 0, 0, 0, 0, 0, 0 };
        }
        return nativePoolStats(hostHandle);
    }

    public boolean isPoolClean() {
        int[] stats = getPoolStats();
        return stats[0] == 1 && staticLayouts.isEmpty();
    }

    public boolean isShapedTextIdLive(int shapedTextId) {
        if (hostHandle <= 0) {
            return false;
        }
        int[] holders = nativePoolHolders(hostHandle, shapedTextId);
        return holders[0] == 1;
    }

    public int[] getHolderCounts(int shapedTextId) {
        if (hostHandle <= 0) {
            return new int[] { 0, 0, 0, 0, 0 };
        }
        return nativePoolHolders(hostHandle, shapedTextId);
    }

    public int selectRoot(int rootKind) {
        return nativeSelectRoot(rootKind);
    }

    public int mountRoot(
            int rootKind,
            double width,
            double height,
            boolean darkMode,
            double safeTop,
            double safeLeft,
            double safeBottom,
            double safeRight) {
        if (nativeSelectRoot(rootKind) != 1) {
            return 0;
        }
        return nativeMount(
                hostGen,
                width,
                height,
                scale,
                darkMode ? 1 : 0,
                safeTop,
                safeLeft,
                safeBottom,
                safeRight);
    }

    public int mountShowcase(
            double width,
            double height,
            boolean darkMode,
            double safeTop,
            double safeLeft,
            double safeBottom,
            double safeRight) {
        return mountRoot(
                BasisUIGeometry.ROOT_SHOWCASE,
                width,
                height,
                darkMode,
                safeTop,
                safeLeft,
                safeBottom,
                safeRight);
    }

    public void synchronizeDirtyInputs(int instance) {
        if (dirtyInputs.isEmpty() || instance <= 0) {
            dirtyInputs.clear();
            return;
        }
        int prevActive = this.activeInstance;
        if (prevActive <= 0) {
            this.activeInstance = instance;
        }
        try {
            while (!dirtyInputs.isEmpty()) {
                Iterator<BasisUIViews.EditTextNodeView> it = dirtyInputs.iterator();
                BasisUIViews.EditTextNodeView inputView = it.next();
                it.remove();
                if (viewsById.get(inputView.viewId) == inputView) {
                    inputView.synchronizeDirtyState();
                }
            }
        } finally {
            this.activeInstance = prevActive;
        }
    }

    public int tickInstance(int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        synchronizeDirtyInputs(instance);
        int ok = nativeTick(hostHandle, instance);
        if (ok == 0) {
            rejectedFrames += 1;
        }
        return ok;
    }

    public int submitFrame(byte[] frame) {
        if (hostHandle <= 0 || frame == null) {
            return 0;
        }
        int ok = nativeSubmitFrame(hostHandle, frame);
        if (ok == 0) {
            rejectedFrames += 1;
        }
        return ok;
    }

    public int reconnectInstance(
            int instance,
            int newHostGen,
            double width,
            double height,
            double newScale,
            boolean darkMode,
            double safeTop,
            double safeLeft,
            double safeBottom,
            double safeRight) {
        destroyAllViews();
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeReconnect(
                hostHandle,
                instance,
                newHostGen,
                width,
                height,
                newScale,
                darkMode ? 1 : 0,
                safeTop,
                safeLeft,
                safeBottom,
                safeRight);
    }

    public int disposeInstance(int instance) {
        destroyAllViews();
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        int ok = nativeDispose(hostHandle, instance);
        if (activeInstance == instance) {
            activeInstance = 0;
        }
        return ok;
    }

    public int stat(int instance, int field) {
        return nativeStat(instance, field);
    }

    public int measureDirect(String text, double fontSize, boolean hasMaxWidth, double maxWidth) {
        if (hostHandle <= 0) {
            return 0;
        }
        return nativeMeasureDirect(hostHandle, text, fontSize, hasMaxWidth, maxWidth);
    }

    public void releaseLayout(int shapedTextId) {
        if (hostHandle > 0) {
            nativeReleaseLayout(hostHandle, shapedTextId);
        }
    }

    public int acquireDrawTicket(int[] ids) {
        if (hostHandle <= 0 || ids == null || ids.length == 0) {
            return 0;
        }
        return nativeAcquireDrawTicket(hostHandle, ids);
    }

    public int finishDrawTicket(int ticketId) {
        if (hostHandle <= 0 || ticketId <= 0) {
            return -1;
        }
        return nativeFinishDrawTicket(hostHandle, ticketId);
    }

    public boolean verifyBorrowEnqueue(int instance, int viewId) {
        if (hostHandle <= 0 || instance <= 0) {
            return false;
        }
        return nativeVerifyBorrowEnqueue(hostHandle, instance, viewId);
    }

    public int enqueuePress(int viewId, int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeEnqueuePress(hostHandle, instance, viewId);
    }

    public int enqueuePointer(int kind, int viewId, double x, double y, int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeEnqueuePointer(hostHandle, instance, viewId, kind, x, y);
    }

    public int enqueueImageLoaded(
            int viewId, int requestId, double width, double height, int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeEnqueueImageLoaded(hostHandle, instance, viewId, requestId, width, height);
    }

    public int enqueueImageFailed(int viewId, int requestId, int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeEnqueueImageFailed(hostHandle, instance, viewId, requestId);
    }

    public int enqueueEnvironment(
            boolean darkMode,
            double width,
            double height,
            double envScale,
            double safeTop,
            double safeLeft,
            double safeBottom,
            double safeRight,
            int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeEnqueueEnvironment(
                hostHandle,
                instance,
                darkMode ? 1 : 0,
                width,
                height,
                envScale,
                safeTop,
                safeLeft,
                safeBottom,
                safeRight);
    }

    public int enqueueScroll(
            int viewId,
            double offsetX,
            double offsetY,
            double viewportW,
            double viewportH,
            boolean dragging,
            boolean decelerating,
            int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        double ox = BasisUIGeometry.sanitizeNonNegDouble(offsetX);
        double oy = BasisUIGeometry.sanitizeNonNegDouble(offsetY);
        double vw = BasisUIGeometry.sanitizeNonNegDouble(viewportW);
        double vh = BasisUIGeometry.sanitizeNonNegDouble(viewportH);
        BasisUIViews.NodeView view = viewsById.get(viewId);
        if (view != null) {
            if (vw == 0.0) {
                vw = BasisUIGeometry.sanitizeNonNegDouble(
                        BasisUIGeometry.pixelToLogical(view.getWidth(), scale));
            }
            if (vh == 0.0) {
                vh = BasisUIGeometry.sanitizeNonNegDouble(
                        BasisUIGeometry.pixelToLogical(view.getHeight(), scale));
            }
        }
        int flags =
                (dragging ? BasisUIGeometry.SCROLL_EVENT_FLAG_DRAGGING : 0)
                        | (decelerating ? BasisUIGeometry.SCROLL_EVENT_FLAG_DECELERATING : 0);
        return nativeEnqueueScroll(hostHandle, instance, viewId, ox, oy, vw, vh, flags);
    }

    public int enqueueTextInputSnapshot(
            int viewId,
            int version,
            String text,
            int selStart,
            int selEnd,
            int markedStart,
            int markedEnd,
            boolean focused,
            int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        String safeText = (text != null) ? text : "";
        return nativeEnqueueTextInputSnapshot(
                hostHandle,
                instance,
                viewId,
                version,
                safeText,
                selStart,
                selEnd,
                markedStart,
                markedEnd,
                focused);
    }

    public int enqueueTextInputFocus(int viewId, boolean focused, int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeEnqueueTextInputFocus(hostHandle, instance, viewId, focused);
    }

    public void destroyAllViews() {
        List<Integer> toRetire = new ArrayList<>();
        // Pass 1: detach all views BEFORE removing any parent so focus/scroll callbacks
        // cannot re-enqueue into dirtyInputs during view hierarchy teardown.
        for (BasisUIViews.NodeView view : viewsById.values()) {
            if (view instanceof BasisUIViews.TextNodeView) {
                BasisUIViews.TextNodeView tv = (BasisUIViews.TextNodeView) view;
                if (tv.hasShapedText && tv.shapedTextId > 0) {
                    toRetire.add(tv.shapedTextId);
                }
            }
            view.detachFromHost();
        }
        // Pass 2: remove from parents and clear maps.
        for (BasisUIViews.NodeView view : viewsById.values()) {
            if (view.getParent() instanceof ViewGroup) {
                ((ViewGroup) view.getParent()).removeView(view);
            }
            view.parentViewId = -1;
        }
        viewsById.clear();
        dirtyInputs.clear();
        rootContainer.removeAllViews();
        if (hostHandle > 0) {
            for (int id : toRetire) {
                nativeViewRetire(hostHandle, id);
            }
        }
    }

    public int destroyHost() {
        destroyAllViews();
        if (hostHandle <= 0) {
            return 0;
        }
        int handle = hostHandle;
        hostHandle = 0;
        int leaked = nativeDestroyHost(handle);
        staticLayouts.clear();
        return leaked;
    }

    public BasisUIViews.NodeView viewForId(int viewId) {
        return viewsById.get(viewId);
    }

    public BasisUIViews.NodeView viewWithAccessibilityLabel(String label) {
        BasisUIViews.NodeView best = null;
        for (BasisUIViews.NodeView v : viewsById.values()) {
            CharSequence desc = v.getContentDescription();
            if (desc != null && label.equals(desc.toString())) {
                if (best == null || v.viewId < best.viewId) {
                    best = v;
                }
            }
        }
        return best;
    }

    private ViewGroup getChildContainerForParent(int parentId) {
        if (parentId == 0) {
            return rootContainer;
        }
        BasisUIViews.NodeView parentNode = viewsById.get(parentId);
        return (parentNode != null) ? parentNode.getChildContainer() : null;
    }

    @Override
    double[] onMeasure(
            int shapedTextId,
            String text,
            double fontSize,
            boolean hasMaxWidth,
            double maxWidth) {
        if (inDraw) {
            reShapeDuringDrawCount += 1;
        }
        String safeText = (text != null) ? text : "";
        TextPaint paint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        paint.setTextSize((float) (fontSize * scale));

        int outerWidthPx;
        if (hasMaxWidth && maxWidth > 0.0) {
            outerWidthPx = Math.max(1, (int) Math.ceil(maxWidth * scale));
        } else {
            outerWidthPx = Math.max(1, (int) Math.ceil(Layout.getDesiredWidth(safeText, paint)));
        }

        StaticLayout layout = StaticLayout.Builder
                .obtain(safeText, 0, safeText.length(), paint, outerWidthPx)
                .setIncludePad(false)
                .build();

        staticLayouts.put(shapedTextId, layout);
        staticLayoutAllocCount += 1;
        staticLayoutMeasureCount += 1;

        if (deterministicMeasure) {
            return BasisUIGeometry.deterministicMeasure(
                    safeText.length(), fontSize, hasMaxWidth, maxWidth);
        }

        int lineCount = Math.max(1, layout.getLineCount());
        float maxLineW = 0f;
        if (!safeText.isEmpty()) {
            for (int i = 0; i < layout.getLineCount(); i++) {
                float lw = layout.getLineWidth(i);
                if (lw > maxLineW) {
                    maxLineW = lw;
                }
            }
        }
        double w = ((double) maxLineW) / scale;
        double h = ((double) layout.getHeight()) / scale;
        if (h <= 0.0) {
            h = fontSize * 1.25;
        }
        double firstBaseline = ((double) layout.getLineBaseline(0)) / scale;
        double lastBaseline = ((double) layout.getLineBaseline(lineCount - 1)) / scale;
        return new double[] { w, h, firstBaseline, lastBaseline, (double) lineCount };
    }

    @Override
    void onPhysicalDestroy(int shapedTextId) {
        staticLayouts.remove(shapedTextId);
        staticLayoutReleaseCount += 1;
    }

    @Override
    boolean onApplyFrame(byte[] frame) {
        if (frame == null || frame.length < BasisUIGeometry.HEADER_BYTES) {
            return false;
        }
        int frameSeq = BasisUIGeometry.readI32LE(frame, 16);
        int opCount = BasisUIGeometry.readI32LE(frame, 24);
        int flags = BasisUIGeometry.readI32LE(frame, 28);
        boolean isFullSync = (flags & BasisUIGeometry.FLAG_FULL_SYNC) != 0;

        List<Integer> retiredIds = new ArrayList<>();
        boolean geometryChanged = false;
        applyingDownlinkFrame = true;
        try {
            if (isFullSync) {
                geometryChanged = true;
                for (BasisUIViews.NodeView view : viewsById.values()) {
                    if (view instanceof BasisUIViews.TextNodeView) {
                        BasisUIViews.TextNodeView tv = (BasisUIViews.TextNodeView) view;
                        if (tv.hasShapedText && tv.shapedTextId > 0) {
                            retiredIds.add(tv.shapedTextId);
                        }
                    }
                    view.detachFromHost();
                }
                for (BasisUIViews.NodeView view : viewsById.values()) {
                    if (view.getParent() instanceof ViewGroup) {
                        ((ViewGroup) view.getParent()).removeView(view);
                    }
                    view.parentViewId = -1;
                }
                viewsById.clear();
                dirtyInputs.clear();
                rootContainer.removeAllViews();
                rootContainer.requestFocus();
            }

            Context ctx = rootContainer.getContext();
            int off = BasisUIGeometry.HEADER_BYTES;
            for (int i = 0; i < opCount; i++) {
                int opcode = BasisUIGeometry.readU16LE(frame, off);
                int recLen = BasisUIGeometry.readI32LE(frame, off + 4);
                switch (opcode) {
                    case BasisUIGeometry.OP_CREATE_VIEW: {
                        int viewId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int kind = BasisUIGeometry.readI32LE(frame, off + 12);
                        BasisUIViews.NodeView existing = viewsById.get(viewId);
                        if (existing != null) {
                            if (existing instanceof BasisUIViews.TextNodeView) {
                                BasisUIViews.TextNodeView oldTv = (BasisUIViews.TextNodeView) existing;
                                if (oldTv.hasShapedText && oldTv.shapedTextId > 0) {
                                    retiredIds.add(oldTv.shapedTextId);
                                }
                            }
                            if (existing instanceof BasisUIViews.EditTextNodeView) {
                                dirtyInputs.remove((BasisUIViews.EditTextNodeView) existing);
                            }
                            existing.detachAndCleanup();
                        }
                        BasisUIViews.NodeView created =
                                BasisUIViews.createView(ctx, viewId, kind, this);
                        if (created != null) {
                            viewsById.put(viewId, created);
                            geometryChanged = true;
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_INSERT_CHILD: {
                        int parentId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int childId = BasisUIGeometry.readI32LE(frame, off + 12);
                        int index = BasisUIGeometry.readI32LE(frame, off + 16);
                        ViewGroup parent = getChildContainerForParent(parentId);
                        BasisUIViews.NodeView child = viewsById.get(childId);
                        if (parent != null && child != null) {
                            if (child.getParent() == parent) {
                                int curIdx = parent.indexOfChild(child);
                                int targetIdx = Math.max(0, Math.min(index, parent.getChildCount() - 1));
                                if (curIdx != targetIdx) {
                                    List<View> siblings = new ArrayList<>(parent.getChildCount());
                                    for (int s = 0; s < parent.getChildCount(); s++) {
                                        View v = parent.getChildAt(s);
                                        if (v != child) {
                                            siblings.add(v);
                                        }
                                    }
                                    siblings.add(Math.min(targetIdx, siblings.size()), child);
                                    for (View v : siblings) {
                                        parent.bringChildToFront(v);
                                    }
                                    geometryChanged = true;
                                }
                            } else {
                                if (child.getParent() instanceof ViewGroup) {
                                    ((ViewGroup) child.getParent()).removeView(child);
                                }
                                int targetIdx = Math.max(0, Math.min(index, parent.getChildCount()));
                                parent.addView(child, targetIdx);
                                geometryChanged = true;
                            }
                            child.parentViewId = parentId;
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_REMOVE_CHILD: {
                        int parentId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int childId = BasisUIGeometry.readI32LE(frame, off + 12);
                        ViewGroup parent = getChildContainerForParent(parentId);
                        BasisUIViews.NodeView child = viewsById.get(childId);
                        if (child != null) {
                            if (parent == null || child.getParent() == parent) {
                                if (child.getParent() instanceof ViewGroup) {
                                    ((ViewGroup) child.getParent()).removeView(child);
                                    geometryChanged = true;
                                }
                            }
                            if (child.parentViewId == parentId) {
                                child.parentViewId = -1;
                            }
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_REORDER_CHILDREN: {
                        int parentId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int count = BasisUIGeometry.readI32LE(frame, off + 12);
                        ViewGroup parent = getChildContainerForParent(parentId);
                        if (parent != null) {
                            List<BasisUIViews.NodeView> orderedViews = new ArrayList<>(count);
                            Set<Integer> orderedSet = new HashSet<>(count * 2);
                            for (int c = 0; c < count; c++) {
                                int cid = BasisUIGeometry.readI32LE(frame, off + 16 + c * 4);
                                orderedSet.add(cid);
                                BasisUIViews.NodeView child = viewsById.get(cid);
                                if (child != null) {
                                    orderedViews.add(child);
                                }
                            }
                            for (int c = parent.getChildCount() - 1; c >= 0; c--) {
                                View sub = parent.getChildAt(c);
                                if (sub instanceof BasisUIViews.NodeView) {
                                    BasisUIViews.NodeView nv = (BasisUIViews.NodeView) sub;
                                    if (!orderedSet.contains(nv.viewId)) {
                                        parent.removeViewAt(c);
                                        if (nv.parentViewId == parentId) {
                                            nv.parentViewId = -1;
                                        }
                                        geometryChanged = true;
                                    }
                                }
                            }
                            for (BasisUIViews.NodeView child : orderedViews) {
                                if (child.getParent() != parent) {
                                    if (child.getParent() instanceof ViewGroup) {
                                        ((ViewGroup) child.getParent()).removeView(child);
                                    }
                                    parent.addView(child);
                                    geometryChanged = true;
                                }
                                child.parentViewId = parentId;
                            }
                            boolean orderMatches = (parent.getChildCount() == orderedViews.size());
                            if (orderMatches) {
                                for (int c = 0; c < orderedViews.size(); c++) {
                                    if (parent.getChildAt(c) != orderedViews.get(c)) {
                                        orderMatches = false;
                                        break;
                                    }
                                }
                            }
                            if (!orderMatches) {
                                // bringChildToFront reorders children in-place WITHOUT detaching
                                // window, focus, InputConnection, or ComposingSpan.
                                for (BasisUIViews.NodeView child : orderedViews) {
                                    parent.bringChildToFront(child);
                                }
                                geometryChanged = true;
                            }
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_SET_LAYOUT_FRAME: {
                        int viewId = BasisUIGeometry.readI32LE(frame, off + 8);
                        double x = BasisUIGeometry.readF64LE(frame, off + 16);
                        double y = BasisUIGeometry.readF64LE(frame, off + 24);
                        double w = BasisUIGeometry.readF64LE(frame, off + 32);
                        double h = BasisUIGeometry.readF64LE(frame, off + 40);
                        BasisUIViews.NodeView view = viewsById.get(viewId);
                        if (view != null && view.applyLayoutFrame(x, y, w, h, scale)) {
                            geometryChanged = true;
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_SET_BOX_STYLE: {
                        int viewId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int bgRgba = BasisUIGeometry.readI32LE(frame, off + 12);
                        int borderRgba = BasisUIGeometry.readI32LE(frame, off + 16);
                        int a11yRole = BasisUIGeometry.readI32LE(frame, off + 20);
                        double borderWidth = BasisUIGeometry.readF64LE(frame, off + 24);
                        double cornerRadius = BasisUIGeometry.readF64LE(frame, off + 32);
                        double opacity = BasisUIGeometry.readF64LE(frame, off + 40);
                        int units = BasisUIGeometry.readI32LE(frame, off + 48);
                        String label = BasisUIGeometry.readUtf16LE(frame, off + 56, units);
                        BasisUIViews.NodeView view = viewsById.get(viewId);
                        if (view != null) {
                            view.applyBoxStyle(
                                    bgRgba,
                                    borderRgba,
                                    borderWidth,
                                    cornerRadius,
                                    opacity,
                                    a11yRole,
                                    label,
                                    scale);
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_SET_SHAPED_TEXT: {
                        int viewId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int shapedId = BasisUIGeometry.readI32LE(frame, off + 12);
                        int textRgba = BasisUIGeometry.readI32LE(frame, off + 16);
                        int units = BasisUIGeometry.readI32LE(frame, off + 20);
                        double fontSize = BasisUIGeometry.readF64LE(frame, off + 24);
                        String text = BasisUIGeometry.readUtf16LE(frame, off + 32, units);
                        BasisUIViews.NodeView view = viewsById.get(viewId);
                        if (view instanceof BasisUIViews.TextNodeView) {
                            BasisUIViews.TextNodeView tv = (BasisUIViews.TextNodeView) view;
                            if (shapedId > 0) {
                                nativeViewAcquire(hostHandle, shapedId);
                            }
                            if (tv.hasShapedText && tv.shapedTextId > 0) {
                                retiredIds.add(tv.shapedTextId);
                            }
                            tv.applyShapedText(shapedId, textRgba, fontSize, text);
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_SET_IMAGE: {
                        int viewId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int requestId = BasisUIGeometry.readI32LE(frame, off + 12);
                        int tintRgba = BasisUIGeometry.readI32LE(frame, off + 16);
                        int units = BasisUIGeometry.readI32LE(frame, off + 20);
                        String source = BasisUIGeometry.readUtf16LE(frame, off + 24, units);
                        BasisUIViews.NodeView view = viewsById.get(viewId);
                        if (view instanceof BasisUIViews.ImageNodeView) {
                            ((BasisUIViews.ImageNodeView) view).applyImage(requestId, tintRgba, source);
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_SET_SCROLL_PROPS: {
                        int viewId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int scrollFlags = BasisUIGeometry.readI32LE(frame, off + 12);
                        double contentW = BasisUIGeometry.readF64LE(frame, off + 16);
                        double contentH = BasisUIGeometry.readF64LE(frame, off + 24);
                        double offsetX = BasisUIGeometry.readF64LE(frame, off + 32);
                        double offsetY = BasisUIGeometry.readF64LE(frame, off + 40);
                        BasisUIViews.NodeView view = viewsById.get(viewId);
                        if (view instanceof BasisUIViews.ScrollNodeView) {
                            BasisUIViews.ScrollNodeView sv = (BasisUIViews.ScrollNodeView) view;
                            if (sv.applyScrollProps(
                                    scrollFlags, contentW, contentH, offsetX, offsetY, scale)) {
                                geometryChanged = true;
                            }
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_SET_TEXT_INPUT_PROPS: {
                        int viewId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int basisVersion = BasisUIGeometry.readI32LE(frame, off + 12);
                        int selStart = BasisUIGeometry.readI32LE(frame, off + 16);
                        int selEnd = BasisUIGeometry.readI32LE(frame, off + 20);
                        int markedStart = BasisUIGeometry.readI32LE(frame, off + 24);
                        int markedEnd = BasisUIGeometry.readI32LE(frame, off + 28);
                        int inputFlags = BasisUIGeometry.readI32LE(frame, off + 32);
                        int autofillKind = BasisUIGeometry.readI32LE(frame, off + 36);
                        int textRgba = BasisUIGeometry.readI32LE(frame, off + 40);
                        double fontSize = BasisUIGeometry.readF64LE(frame, off + 48);
                        int textUnits = BasisUIGeometry.readI32LE(frame, off + 56);
                        int placeholderUnits = BasisUIGeometry.readI32LE(frame, off + 60);
                        String text = BasisUIGeometry.readUtf16LE(frame, off + 64, textUnits);
                        String placeholder = BasisUIGeometry.readUtf16LE(
                                frame, off + 64 + textUnits * 2, placeholderUnits);
                        BasisUIViews.NodeView view = viewsById.get(viewId);
                        if (view instanceof BasisUIViews.EditTextNodeView) {
                            BasisUIViews.EditTextNodeView ti = (BasisUIViews.EditTextNodeView) view;
                            ti.applyTextInputProps(
                                    basisVersion,
                                    selStart,
                                    selEnd,
                                    markedStart,
                                    markedEnd,
                                    inputFlags,
                                    autofillKind,
                                    textRgba,
                                    fontSize,
                                    text,
                                    placeholder,
                                    isFullSync,
                                    scale);
                            dirtyInputs.remove(ti);
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_DESTROY_VIEW: {
                        int viewId = BasisUIGeometry.readI32LE(frame, off + 8);
                        BasisUIViews.NodeView view = viewsById.remove(viewId);
                        if (view != null) {
                            if (view instanceof BasisUIViews.TextNodeView) {
                                BasisUIViews.TextNodeView tv = (BasisUIViews.TextNodeView) view;
                                if (tv.hasShapedText && tv.shapedTextId > 0) {
                                    retiredIds.add(tv.shapedTextId);
                                }
                            }
                            if (view instanceof BasisUIViews.EditTextNodeView) {
                                dirtyInputs.remove((BasisUIViews.EditTextNodeView) view);
                            }
                            view.detachAndCleanup();
                            geometryChanged = true;
                        }
                        break;
                    }
                    default:
                        return false;
                }
                off += recLen;
            }
        } finally {
            applyingDownlinkFrame = false;
        }

        // Phase D: retire old confirmed view holds AFTER new holds were acquired.
        for (int id : retiredIds) {
            nativeViewRetire(hostHandle, id);
        }

        if (geometryChanged) {
            layoutTree();
        }

        this.lastSeq = frameSeq;
        this.acceptedFrames += 1;
        this.lastFrameOps = opCount;
        return true;
    }

    public void layoutTree() {
        layoutTreeCount += 1;
        int rootW = rootContainer.getWidth();
        int rootH = rootContainer.getHeight();
        if (rootW <= 0 || rootH <= 0) {
            for (int i = 0; i < rootContainer.getChildCount(); i++) {
                View c = rootContainer.getChildAt(i);
                if (c instanceof BasisUIViews.NodeView) {
                    BasisUIViews.NodeView nv = (BasisUIViews.NodeView) c;
                    rootW = Math.max(rootW, nv.pixelRight());
                    rootH = Math.max(rootH, nv.pixelBottom());
                }
            }
        }
        int safeW = Math.max(1, rootW);
        int safeH = Math.max(1, rootH);
        rootContainer.forceLayout();
        rootContainer.measure(
                View.MeasureSpec.makeMeasureSpec(safeW, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(safeH, View.MeasureSpec.EXACTLY));
        rootContainer.layout(0, 0, safeW, safeH);
    }

    public Bitmap renderTreeForStaticLayoutVerification() {
        if (rootContainer.getWidth() <= 0
                || rootContainer.getHeight() <= 0
                || rootContainer.isLayoutRequested()) {
            layoutTree();
        }
        int w = Math.max(1, rootContainer.getWidth());
        int h = Math.max(1, rootContainer.getHeight());
        Bitmap bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(bitmap);
        rootContainer.draw(canvas);
        return bitmap;
    }

    @Override
    public boolean drawShapedText(
            int shapedTextId,
            Canvas canvas,
            int widthPx,
            int heightPx,
            int textArgb,
            boolean centered) {
        if (hostHandle <= 0 || shapedTextId <= 0 || canvas == null) {
            return false;
        }
        if (!nativeBeginDrawFlight(hostHandle, shapedTextId)) {
            return false;
        }
        boolean drew = false;
        try {
            StaticLayout layout = staticLayouts.get(shapedTextId);
            if (layout != null) {
                layout.getPaint().setColor(textArgb);
                float dx = 0f;
                float dy = 0f;
                if (centered) {
                    float lineW = layout.getLineCount() > 0 ? layout.getLineWidth(0) : layout.getWidth();
                    dx = Math.max(0f, (float) Math.floor((widthPx - lineW) * 0.5));
                    dy = Math.max(0f, (float) Math.floor((heightPx - layout.getHeight()) * 0.5));
                }
                int save = canvas.save();
                canvas.translate(dx, dy);
                inDraw = true;
                try {
                    layout.draw(canvas);
                } finally {
                    inDraw = false;
                }
                canvas.restoreToCount(save);
                staticLayoutDrawCount += 1;
                drew = true;
            }
        } finally {
            nativeEndDrawFlight(hostHandle, shapedTextId);
        }
        return drew;
    }

    @Override
    public boolean dispatchPress(int viewId) {
        if (activeInstance <= 0) {
            return false;
        }
        int ok = enqueuePress(viewId, activeInstance);
        if (ok == 1 && autoFlushInteractiveEvents) {
            return tickInstance(activeInstance) == 1;
        }
        return ok == 1;
    }

    @Override
    public boolean dispatchPointer(int kind, int viewId, double logicalX, double logicalY) {
        if (activeInstance <= 0) {
            return false;
        }
        return enqueuePointer(kind, viewId, logicalX, logicalY, activeInstance) == 1;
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
        if (applyingDownlinkFrame || activeInstance <= 0) {
            return false;
        }
        int ok = enqueueScroll(
                viewId, offsetX, offsetY, viewportW, viewportH, dragging, decelerating, activeInstance);
        if (ok == 1 && autoFlushInteractiveEvents) {
            return tickInstance(activeInstance) == 1;
        }
        return ok == 1;
    }

    @Override
    public void noteTextInputDirty(BasisUIViews.EditTextNodeView inputView) {
        if (applyingDownlinkFrame || inputView == null) {
            return;
        }
        dirtyInputs.add(inputView);
        if (autoFlushInteractiveEvents && activeInstance > 0 && !scheduledAutoFlush) {
            scheduledAutoFlush = true;
            mainHandler.post(() -> {
                scheduledAutoFlush = false;
                if (activeInstance > 0 && hostHandle > 0) {
                    tickInstance(activeInstance);
                }
            });
        }
    }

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
        if (activeInstance <= 0) {
            return false;
        }
        return enqueueTextInputSnapshot(
                viewId,
                version,
                text,
                selStart,
                selEnd,
                markedStart,
                markedEnd,
                focused,
                activeInstance) == 1;
    }

    @Override
    public boolean dispatchTextInputFocus(int viewId, boolean focused) {
        if (activeInstance <= 0) {
            return false;
        }
        return enqueueTextInputFocus(viewId, focused, activeInstance) == 1;
    }

    @Override
    public void onEditTextRequestLayout() {
        editTextRequestLayoutCount += 1;
    }

    @Override
    public void onEditTextMeasure() {
        editTextMeasureCount += 1;
    }

    @Override
    public void focusFallbackContainer() {
        if (rootContainer != null) {
            rootContainer.requestFocus();
        }
    }

    @Override
    public boolean hasActiveInstance() {
        return activeInstance > 0;
    }

    private void appendViewPreorder(ViewGroup parent, StringBuilder out, boolean[] first) {
        for (int i = 0; i < parent.getChildCount(); i++) {
            View sub = parent.getChildAt(i);
            if (!(sub instanceof BasisUIViews.NodeView)) {
                continue;
            }
            BasisUIViews.NodeView v = (BasisUIViews.NodeView) sub;
            if (!first[0]) {
                out.append(',');
            }
            first[0] = false;

            out.append("{\"view_id\":").append(v.viewId).append(",\"kind\":");
            BasisUIGeometry.appendJsonString(out, BasisUIGeometry.viewKindName(v.viewKind));
            out.append(",\"parent_id\":").append(v.parentViewId).append(",\"children\":[");
            ViewGroup childContainer = v.getChildContainer();
            boolean firstChild = true;
            for (int c = 0; c < childContainer.getChildCount(); c++) {
                View child = childContainer.getChildAt(c);
                if (!(child instanceof BasisUIViews.NodeView)) {
                    continue;
                }
                if (!firstChild) {
                    out.append(',');
                }
                firstChild = false;
                out.append(((BasisUIViews.NodeView) child).viewId);
            }

            // Read back exact geometry directly from the real Android View pixel bounds.
            double x = BasisUIGeometry.pixelToLogical(v.getLeft(), scale);
            double y = BasisUIGeometry.pixelToLogical(v.getTop(), scale);
            double w = BasisUIGeometry.pixelToLogical(v.getWidth(), scale);
            double h = BasisUIGeometry.pixelToLogical(v.getHeight(), scale);

            out.append("],\"frame\":{\"x\":");
            BasisUIGeometry.appendFixed2(out, x);
            out.append(",\"y\":");
            BasisUIGeometry.appendFixed2(out, y);
            out.append(",\"w\":");
            BasisUIGeometry.appendFixed2(out, w);
            out.append(",\"h\":");
            BasisUIGeometry.appendFixed2(out, h);

            out.append("},\"bg\":");
            BasisUIGeometry.appendRgbaHex(out, BasisUIGeometry.argbToRgba(v.getBgArgb()));
            out.append(",\"border\":");
            BasisUIGeometry.appendRgbaHex(out, BasisUIGeometry.argbToRgba(v.getBorderArgb()));
            out.append(",\"border_w\":");
            BasisUIGeometry.appendFixed2(out, ((double) v.getBorderWidthPx()) / scale);
            out.append(",\"radius\":");
            BasisUIGeometry.appendFixed2(out, ((double) v.getCornerRadiusPx()) / scale);
            out.append(",\"opacity\":");
            BasisUIGeometry.appendFixed2(out, (double) v.getAlpha());
            out.append(",\"a11y_role\":");
            BasisUIGeometry.appendJsonString(out, BasisUIGeometry.a11yRoleName(v.getA11yRole()));
            out.append(",\"a11y_label\":");
            CharSequence desc = v.getContentDescription();
            BasisUIGeometry.appendJsonString(out, desc != null ? desc.toString() : "");

            if (v instanceof BasisUIViews.TextNodeView) {
                BasisUIViews.TextNodeView tv = (BasisUIViews.TextNodeView) v;
                if (tv.hasShapedText) {
                    out.append(",\"has_shaped_text_id\":")
                            .append(tv.shapedTextId > 0 ? "true" : "false")
                            .append(",\"text\":");
                    BasisUIGeometry.appendJsonString(out, tv.renderedText);
                    out.append(",\"text_rgba\":");
                    BasisUIGeometry.appendRgbaHex(out, tv.textRgba);
                    out.append(",\"font_size\":");
                    BasisUIGeometry.appendFixed2(out, tv.fontSize);
                }
            }
            if (v instanceof BasisUIViews.ImageNodeView) {
                BasisUIViews.ImageNodeView iv = (BasisUIViews.ImageNodeView) v;
                out.append(",\"image_source\":");
                BasisUIGeometry.appendJsonString(out, iv.imageSource);
                out.append(",\"image_request_id\":")
                        .append(iv.imageRequestId)
                        .append(",\"image_tint\":");
                BasisUIGeometry.appendRgbaHex(out, iv.imageTintRgba);
            }
            if (v instanceof BasisUIViews.ScrollNodeView) {
                BasisUIViews.ScrollNodeView sv = (BasisUIViews.ScrollNodeView) v;
                double cw = sv.hasScrollProps
                        ? BasisUIGeometry.sanitizeNonNegDouble(
                                BasisUIGeometry.pixelToLogical(
                                        sv.getContentContainer().getWidth(), scale))
                        : 0.0;
                double ch = sv.hasScrollProps
                        ? BasisUIGeometry.sanitizeNonNegDouble(
                                BasisUIGeometry.pixelToLogical(
                                        sv.getContentContainer().getHeight(), scale))
                        : 0.0;
                double ox = BasisUIGeometry.sanitizeNonNegDouble(
                        BasisUIGeometry.pixelToLogical(
                                sv.getInnerScrollView().getScrollX(), scale));
                double oy = BasisUIGeometry.sanitizeNonNegDouble(
                        BasisUIGeometry.pixelToLogical(
                                sv.getInnerScrollView().getScrollY(), scale));
                out.append(",\"scroll_content_w\":");
                BasisUIGeometry.appendFixed2(out, cw);
                out.append(",\"scroll_content_h\":");
                BasisUIGeometry.appendFixed2(out, ch);
                out.append(",\"scroll_offset_x\":");
                BasisUIGeometry.appendFixed2(out, ox);
                out.append(",\"scroll_offset_y\":");
                BasisUIGeometry.appendFixed2(out, oy);
            }
            if (v instanceof BasisUIViews.EditTextNodeView) {
                BasisUIViews.EditTextNodeView ti = (BasisUIViews.EditTextNodeView) v;
                BasisUIViews.TextInputSnapshot snap = ti.captureLiveSnapshot();
                int liveAutofill = ti.liveAutofillKind();
                out.append(",\"input_text\":");
                BasisUIGeometry.appendJsonString(out, snap.text);
                out.append(",\"input_placeholder\":");
                BasisUIGeometry.appendJsonString(out, ti.getPlaceholderText());
                out.append(",\"input_sel_start\":").append(snap.selStart)
                        .append(",\"input_sel_end\":").append(snap.selEnd)
                        .append(",\"input_marked_start\":").append(snap.markedStart)
                        .append(",\"input_marked_end\":").append(snap.markedEnd)
                        .append(",\"input_focused\":").append(snap.focused ? "true" : "false")
                        .append(",\"input_multiline\":")
                        .append(
                                (ti.viewKind == BasisUIGeometry.VIEW_MULTILINE_TEXT_FIELD)
                                        ? "true"
                                        : "false")
                        .append(",\"input_autofill\":");
                BasisUIGeometry.appendJsonString(
                        out, BasisUIGeometry.autofillKindName(liveAutofill));
                out.append(",\"input_version\":").append(ti.getLocalVersion());
            }
            out.append('}');

            appendViewPreorder(childContainer, out, first);
        }
    }

    public String goldenStepJson(
            String stepName,
            boolean accepted,
            int layoutSolvesDelta,
            int textMeasuresDelta,
            int frameOps,
            int staleImageEventsIgnored) {
        int[] poolStats = getPoolStats();
        StringBuilder out = new StringBuilder(4096);
        out.append("{\"step_name\":");
        BasisUIGeometry.appendJsonString(out, stepName);
        out.append(",\"host_gen\":").append(hostGen)
                .append(",\"accepted\":").append(accepted ? "true" : "false")
                .append(",\"layout_solves_delta\":").append(layoutSolvesDelta)
                .append(",\"text_measures_delta\":").append(textMeasuresDelta)
                .append(",\"frame_ops\":").append(frameOps)
                .append(",\"active_views\":").append(viewsById.size())
                .append(",\"active_text_pool_entries\":").append(poolStats[1])
                .append(",\"pool_violations\":").append(poolStats[5])
                .append(",\"stale_image_events_ignored\":").append(staleImageEventsIgnored)
                .append(",\"root_children\":[");
        boolean firstRoot = true;
        for (int i = 0; i < rootContainer.getChildCount(); i++) {
            View sub = rootContainer.getChildAt(i);
            if (!(sub instanceof BasisUIViews.NodeView)) {
                continue;
            }
            if (!firstRoot) {
                out.append(',');
            }
            firstRoot = false;
            out.append(((BasisUIViews.NodeView) sub).viewId);
        }
        out.append("],\"views\":[");
        boolean[] firstView = { true };
        appendViewPreorder(rootContainer, out, firstView);
        out.append("]}");
        return out.toString();
    }
}
