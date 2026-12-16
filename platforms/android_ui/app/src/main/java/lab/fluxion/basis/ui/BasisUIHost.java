package lab.fluxion.basis.ui;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.text.Layout;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.view.View;
import android.view.ViewGroup;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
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
    private int hostHandle;
    private int activeInstance;
    private int lastSeq;
    private boolean inDraw;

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

    private final Map<Integer, BasisUIViews.NodeView> viewsById = new HashMap<>();
    private final Map<Integer, StaticLayout> staticLayouts = new HashMap<>();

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

    public int getActiveViewCount() {
        return viewsById.size();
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

    public int mountShowcase(
            double width,
            double height,
            boolean darkMode,
            double safeTop,
            double safeLeft,
            double safeBottom,
            double safeRight) {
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

    public int tickInstance(int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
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

    public void destroyAllViews() {
        List<Integer> toRetire = new ArrayList<>();
        for (BasisUIViews.NodeView view : viewsById.values()) {
            if (view instanceof BasisUIViews.TextNodeView) {
                BasisUIViews.TextNodeView tv = (BasisUIViews.TextNodeView) view;
                if (tv.hasShapedText && tv.shapedTextId > 0) {
                    toRetire.add(tv.shapedTextId);
                }
            }
            view.detachAndCleanup();
        }
        viewsById.clear();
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

        List<Integer> retiredIds = new ArrayList<>();
        if ((flags & BasisUIGeometry.FLAG_FULL_SYNC) != 0) {
            for (BasisUIViews.NodeView view : viewsById.values()) {
                if (view instanceof BasisUIViews.TextNodeView) {
                    BasisUIViews.TextNodeView tv = (BasisUIViews.TextNodeView) view;
                    if (tv.hasShapedText && tv.shapedTextId > 0) {
                        retiredIds.add(tv.shapedTextId);
                    }
                }
                view.detachAndCleanup();
            }
            viewsById.clear();
            rootContainer.removeAllViews();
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
                        existing.detachAndCleanup();
                    }
                    BasisUIViews.NodeView created =
                            BasisUIViews.createView(ctx, viewId, kind, this);
                    if (created != null) {
                        viewsById.put(viewId, created);
                    }
                    break;
                }
                case BasisUIGeometry.OP_INSERT_CHILD: {
                    int parentId = BasisUIGeometry.readI32LE(frame, off + 8);
                    int childId = BasisUIGeometry.readI32LE(frame, off + 12);
                    int index = BasisUIGeometry.readI32LE(frame, off + 16);
                    ViewGroup parent = (parentId == 0) ? rootContainer : viewsById.get(parentId);
                    BasisUIViews.NodeView child = viewsById.get(childId);
                    if (parent != null && child != null) {
                        if (child.getParent() instanceof ViewGroup) {
                            ((ViewGroup) child.getParent()).removeView(child);
                        }
                        int targetIdx = Math.max(0, Math.min(index, parent.getChildCount()));
                        parent.addView(child, targetIdx);
                        child.parentViewId = parentId;
                    }
                    break;
                }
                case BasisUIGeometry.OP_REMOVE_CHILD: {
                    int parentId = BasisUIGeometry.readI32LE(frame, off + 8);
                    int childId = BasisUIGeometry.readI32LE(frame, off + 12);
                    ViewGroup parent = (parentId == 0) ? rootContainer : viewsById.get(parentId);
                    BasisUIViews.NodeView child = viewsById.get(childId);
                    if (child != null) {
                        if (parent == null || child.getParent() == parent) {
                            if (child.getParent() instanceof ViewGroup) {
                                ((ViewGroup) child.getParent()).removeView(child);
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
                    ViewGroup parent = (parentId == 0) ? rootContainer : viewsById.get(parentId);
                    if (parent != null) {
                        int[] ordered = new int[count];
                        Set<Integer> orderedSet = new HashSet<>(count * 2);
                        for (int c = 0; c < count; c++) {
                            int cid = BasisUIGeometry.readI32LE(frame, off + 16 + c * 4);
                            ordered[c] = cid;
                            orderedSet.add(cid);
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
                                }
                            }
                        }
                        for (int c = 0; c < count; c++) {
                            BasisUIViews.NodeView child = viewsById.get(ordered[c]);
                            if (child != null) {
                                if (child.getParent() instanceof ViewGroup) {
                                    ((ViewGroup) child.getParent()).removeView(child);
                                }
                                int targetIdx = Math.min(c, parent.getChildCount());
                                parent.addView(child, targetIdx);
                                child.parentViewId = parentId;
                            }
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
                    if (view != null) {
                        view.applyLayoutFrame(x, y, w, h, scale);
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
                        view.detachAndCleanup();
                    }
                    break;
                }
                default:
                    return false;
            }
            off += recLen;
        }

        // Phase D: retire old confirmed view holds AFTER new holds were acquired.
        for (int id : retiredIds) {
            nativeViewRetire(hostHandle, id);
        }

        layoutTree();

        this.lastSeq = frameSeq;
        this.acceptedFrames += 1;
        this.lastFrameOps = opCount;
        return true;
    }

    public void layoutTree() {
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
        rootContainer.measure(
                View.MeasureSpec.makeMeasureSpec(safeW, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(safeH, View.MeasureSpec.EXACTLY));
        rootContainer.layout(0, 0, safeW, safeH);
    }

    public Bitmap renderTreeForStaticLayoutVerification() {
        layoutTree();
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
            boolean firstChild = true;
            for (int c = 0; c < v.getChildCount(); c++) {
                View child = v.getChildAt(c);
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
            out.append('}');

            appendViewPreorder(v, out, first);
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
