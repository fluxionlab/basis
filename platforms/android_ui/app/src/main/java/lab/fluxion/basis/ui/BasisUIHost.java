package lab.fluxion.basis.ui;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.text.Layout;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.text.TextUtils;
import android.util.Log;
import android.view.HapticFeedbackConstants;
import android.view.View;
import android.view.ViewGroup;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityNodeProvider;
import android.view.inputmethod.InputMethodManager;

import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.lang.ref.WeakReference;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Iterator;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * Generic Phase 2 Android Views ViewRegistry + four-party StaticLayout pool host.
 * Mirrors platforms/ios_ui/BasisUIHost.m and platforms/shared/basis_ui_host.c.
 */
public final class BasisUIHost extends UiNative implements BasisUIViews.HostSink {
    private static final String LOG_TAG = "BasisUI";

    public interface FrameCommitListener {
        void onFrameCommitted();
    }

    private static final class ShapedTextEntry {
        final StaticLayout layout;
        final int textAlign;
        final float maxLineWidthPx;

        ShapedTextEntry(StaticLayout layout, int textAlign, float maxLineWidthPx) {
            this.layout = layout;
            this.textAlign = textAlign;
            this.maxLineWidthPx = maxLineWidthPx;
        }
    }

    private static final class RegisteredImageEntry {
        final int imageId;
        final int width;
        final int height;
        final Bitmap bitmap;

        RegisteredImageEntry(int imageId, int width, int height, Bitmap bitmap) {
            this.imageId = imageId;
            this.width = width;
            this.height = height;
            this.bitmap = bitmap;
        }
    }

    private static final ExecutorService IMAGE_DECODE_EXECUTOR =
            Executors.newFixedThreadPool(
                    2,
                    r -> {
                        Thread t = new Thread(r, "basis-ui-image-decode");
                        t.setDaemon(true);
                        return t;
                    });

    private final int hostGen;
    private double scale;
    private BasisUIViews.RootContainerView rootContainer;
    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    private FrameCommitListener frameCommitListener;
    private int hostHandle;
    private int activeInstance;
    private int boundWakeInstance;
    private int lastSeq;
    private boolean inDraw;
    private boolean applyingDownlinkFrame;
    private final AtomicBoolean flushScheduled = new AtomicBoolean(false);
    private final AtomicBoolean wakePending = new AtomicBoolean(false);
    private final AtomicBoolean hostDestroyed = new AtomicBoolean(false);
    private final AtomicInteger wakeCount = new AtomicInteger(0);
    private final AtomicInteger pendingWakeInstance = new AtomicInteger(0);
    private int wakeFlushCount;

    private final Runnable coalescedFlushRunnable = () -> {
        flushScheduled.set(false);
        boolean hadWake = wakePending.getAndSet(false);
        if (hostDestroyed.get() || hostHandle <= 0) {
            return;
        }
        int targetInstance = pendingWakeInstance.get();
        if (targetInstance <= 0 || activeInstance != targetInstance) {
            return;
        }
        if (hadWake) {
            wakeFlushCount += 1;
        }
        tickInstance(targetInstance);
    };

    public boolean deterministicMeasure;
    public boolean autoFlushInteractiveEvents;
    public boolean enableSystemHaptics = true;
    private boolean autoLoadImagesOverride;
    private boolean autoLoadImagesValue;

    private int staticLayoutAllocCount;
    private int staticLayoutReleaseCount;
    private int staticLayoutMeasureCount;
    private int staticLayoutDrawCount;
    private int reShapeDuringDrawCount;
    private int canvasBackingAllocCount;
    private int canvasBackingReleaseCount;
    private int activeCanvasBackingCount;
    private int acceptedFrames;
    private int rejectedFrames;
    private int lastFrameOps;
    private int layoutTreeCount;
    private int editTextRequestLayoutCount;
    private int editTextMeasureCount;
    private int hapticCount;
    private int lastHapticSeq;
    private int lastHapticKind = BasisUIGeometry.HAPTIC_NONE;

    private final Map<Integer, BasisUIViews.NodeView> viewsById = new HashMap<>();
    private final Map<Integer, ShapedTextEntry> shapedTexts = new HashMap<>();
    private final LinkedHashSet<BasisUIViews.EditTextNodeView> dirtyInputs = new LinkedHashSet<>();
    private final Map<Integer, Integer> nextNavTxByViewId = new HashMap<>();
    private final Object registeredImagesLock = new Object();
    private final Map<Integer, RegisteredImageEntry> registeredImages = new HashMap<>();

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

    public void updateScale(double newScale) {
        if (!(newScale > 0.0) || !Double.isFinite(newScale)) {
            return;
        }
        if (Math.abs(newScale - this.scale) <= 1e-9) {
            return;
        }
        this.scale = newScale;
        boolean changed = false;
        for (BasisUIViews.NodeView view : viewsById.values()) {
            if (view.reapplyForScale(newScale)) {
                changed = true;
            }
        }
        if (changed && !applyingDownlinkFrame) {
            layoutTree();
        }
    }

    public void setFrameCommitListener(FrameCommitListener listener) {
        this.frameCommitListener = listener;
    }

    private void notifyFrameCommitted() {
        FrameCommitListener listener = this.frameCommitListener;
        if (listener != null) {
            listener.onFrameCommitted();
        }
    }

    public int getActiveInstance() {
        return activeInstance;
    }

    public int getWakeCount() {
        return wakeCount.get();
    }

    public int getWakeFlushCount() {
        return wakeFlushCount;
    }

    public int requestFrame(int instance) {
        if (instance <= 0) {
            return 0;
        }
        return nativeRequestFrame(instance);
    }

    /**
     * Thread-safe static wake helper for external background tasks that only hold an instance ID.
     */
    public static int requestFrameForInstance(int instance) {
        return UiNative.requestFrameForInstance(instance);
    }

    private void unbindWakeIfBound(int instance) {
        if (boundWakeInstance <= 0 || hostHandle <= 0) {
            return;
        }
        if (instance > 0 && boundWakeInstance != instance) {
            return;
        }
        int bound = boundWakeInstance;
        boundWakeInstance = 0;
        nativeUnbindWake(hostHandle, bound);
    }

    public void setActiveInstance(int instance) {
        int normalized = (instance > 0) ? instance : 0;
        if (this.activeInstance == normalized && this.boundWakeInstance == normalized) {
            return;
        }
        int oldBound = this.boundWakeInstance;
        this.activeInstance = normalized;
        if (oldBound > 0 && oldBound != normalized) {
            this.boundWakeInstance = 0;
            if (hostHandle > 0) {
                nativeUnbindWake(hostHandle, oldBound);
            }
        }
        if (normalized > 0 && hostHandle > 0 && !hostDestroyed.get()) {
            if (nativeBindWake(hostHandle, normalized) == 1) {
                this.boundWakeInstance = normalized;
            }
        }
    }

    /**
     * Detaches this host from the old Activity during configuration-change recreation so the
     * MoonBit instance stays alive while views, listeners, wake binding, and Activity references
     * are cleanly released ahead of reconnectInstanceExt() on the recreated Activity.
     */
    public void detachForReconnect() {
        unbindWakeIfBound(0);
        activeInstance = 0;
        frameCommitListener = null;
        mainHandler.removeCallbacks(coalescedFlushRunnable);
        flushScheduled.set(false);
        wakePending.set(false);
        pendingWakeInstance.set(0);
        destroyAllViews();
        rootContainer = null;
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

    public int getCanvasBackingAllocCount() {
        return canvasBackingAllocCount;
    }

    public int getCanvasBackingReleaseCount() {
        return canvasBackingReleaseCount;
    }

    public int getActiveCanvasBackingCount() {
        return activeCanvasBackingCount;
    }

    public int getHapticCount() {
        return hapticCount;
    }

    public int getLastHapticSeq() {
        return lastHapticSeq;
    }

    public int getLastHapticKind() {
        return lastHapticKind;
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

    public boolean isAutoLoadImages() {
        return autoLoadImagesOverride ? autoLoadImagesValue : !deterministicMeasure;
    }

    public void setAutoLoadImages(boolean autoLoadImages) {
        this.autoLoadImagesOverride = true;
        this.autoLoadImagesValue = autoLoadImages;
    }

    public int getActiveRegisteredImageCount() {
        synchronized (registeredImagesLock) {
            return registeredImages.size();
        }
    }

    private RegisteredImageEntry getRegisteredImageEntry(int imageId) {
        if (imageId <= 0) {
            return null;
        }
        synchronized (registeredImagesLock) {
            return registeredImages.get(imageId);
        }
    }

    @Override
    public Bitmap getRegisteredImageBitmap(int imageId) {
        RegisteredImageEntry entry = getRegisteredImageEntry(imageId);
        return (entry != null) ? entry.bitmap : null;
    }

    private void detachAndRecycleRegisteredBitmap(Bitmap oldBitmap) {
        if (oldBitmap == null) {
            return;
        }
        for (BasisUIViews.NodeView view : viewsById.values()) {
            if (view instanceof BasisUIViews.ImageNodeView) {
                BasisUIViews.ImageNodeView imgView = (BasisUIViews.ImageNodeView) view;
                if (imgView.loadedBitmap == oldBitmap) {
                    imgView.loadedBitmap = null;
                    imgView.loadedBitmapOwned = false;
                    imgView.invalidate();
                }
            }
        }
        if (!oldBitmap.isRecycled()) {
            oldBitmap.recycle();
        }
    }

    private void clearRegisteredImages() {
        List<RegisteredImageEntry> removed;
        synchronized (registeredImagesLock) {
            if (registeredImages.isEmpty()) {
                return;
            }
            removed = new ArrayList<>(registeredImages.values());
            registeredImages.clear();
        }
        for (RegisteredImageEntry entry : removed) {
            if (entry != null && entry.bitmap != null) {
                detachAndRecycleRegisteredBitmap(entry.bitmap);
            }
        }
    }

    private static Bitmap decodeRgba8Bitmap(
            byte[] frame, int payloadOff, int byteLen, int width, int height) {
        if (frame == null
                || payloadOff < 0
                || !BasisUIGeometry.isImageDimensionsWithinBudget(width, height)) {
            return null;
        }
        long expectedBytes = (long) width * (long) height * 4L;
        if (expectedBytes <= 0L
                || expectedBytes > Integer.MAX_VALUE
                || byteLen != (int) expectedBytes
                || payloadOff + byteLen > frame.length) {
            return null;
        }
        try {
            int pixelCount = width * height;
            int[] argb = new int[pixelCount];
            for (int i = 0; i < pixelCount; i++) {
                int base = payloadOff + i * 4;
                int r = frame[base] & 0xFF;
                int g = frame[base + 1] & 0xFF;
                int b = frame[base + 2] & 0xFF;
                int a = frame[base + 3] & 0xFF;
                argb[i] = (a << 24) | (r << 16) | (g << 8) | b;
            }
            return Bitmap.createBitmap(argb, width, height, Bitmap.Config.ARGB_8888);
        } catch (OutOfMemoryError | RuntimeException ignored) {
            return null;
        }
    }

    private static Bitmap decodePngBytesBitmap(byte[] frame, int payloadOff, int byteLen) {
        if (frame == null
                || payloadOff < 0
                || byteLen <= 0
                || payloadOff + byteLen > frame.length) {
            return null;
        }
        BitmapFactory.Options bounds = new BitmapFactory.Options();
        bounds.inJustDecodeBounds = true;
        try {
            BitmapFactory.decodeByteArray(frame, payloadOff, byteLen, bounds);
        } catch (OutOfMemoryError | RuntimeException ignored) {
            return null;
        }
        if (!BasisUIGeometry.isImageDimensionsWithinBudget(bounds.outWidth, bounds.outHeight)) {
            return null;
        }
        BitmapFactory.Options opts = new BitmapFactory.Options();
        opts.inScaled = false;
        opts.inPreferredConfig = Bitmap.Config.ARGB_8888;
        Bitmap decoded;
        try {
            decoded = BitmapFactory.decodeByteArray(frame, payloadOff, byteLen, opts);
        } catch (OutOfMemoryError | RuntimeException ignored) {
            return null;
        }
        if (decoded == null
                || !BasisUIGeometry.isImageDimensionsWithinBudget(
                        decoded.getWidth(), decoded.getHeight())) {
            if (decoded != null && !decoded.isRecycled()) {
                decoded.recycle();
            }
            return null;
        }
        return decoded;
    }

    private void scheduleAsyncImageLoad(int viewId, int requestId, String source) {
        if (hostDestroyed.get() || hostHandle <= 0) {
            return;
        }
        final WeakReference<BasisUIHost> hostRef = new WeakReference<>(this);
        final AtomicBoolean destroyedFlag = this.hostDestroyed;
        final int capturedHostGen = this.hostGen;
        final String capturedSource = (source != null) ? source : "";
        final boolean isMemoryScheme = capturedSource.startsWith("memory://");
        final boolean decodedOwned = !isMemoryScheme;
        final int memoryImageId =
                isMemoryScheme
                        ? BasisUIGeometry.parseStrictMemoryImageId(capturedSource.substring(9))
                        : 0;
        final Context appContext =
                (rootContainer != null && rootContainer.getContext() != null)
                        ? rootContainer.getContext().getApplicationContext()
                        : null;

        IMAGE_DECODE_EXECUTOR.execute(() -> {
            if (destroyedFlag.get()) {
                return;
            }
            Bitmap decoded = null;
            double logicalW = 0.0;
            double logicalH = 0.0;

            if (isMemoryScheme) {
                if (memoryImageId > 0) {
                    BasisUIHost h = hostRef.get();
                    if (h != null && !destroyedFlag.get()) {
                        RegisteredImageEntry entry = h.getRegisteredImageEntry(memoryImageId);
                        if (entry != null && entry.bitmap != null && !entry.bitmap.isRecycled()) {
                            decoded = entry.bitmap;
                            logicalW = (double) entry.width;
                            logicalH = (double) entry.height;
                        }
                    }
                }
            } else if (capturedSource.startsWith("asset://")) {
                String relPath = capturedSource.substring(8);
                if (BasisUIGeometry.isSafeRelativeAssetPath(relPath) && appContext != null) {
                    BitmapFactory.Options bounds = new BitmapFactory.Options();
                    bounds.inJustDecodeBounds = true;
                    boolean boundsOk = false;
                    try (InputStream boundsIs = appContext.getAssets().open(relPath)) {
                        BitmapFactory.decodeStream(boundsIs, null, bounds);
                        boundsOk = BasisUIGeometry.isImageDimensionsWithinBudget(
                                bounds.outWidth, bounds.outHeight);
                    } catch (IOException | OutOfMemoryError | RuntimeException ignored) {
                        boundsOk = false;
                    }
                    if (boundsOk) {
                        BitmapFactory.Options opts = new BitmapFactory.Options();
                        opts.inScaled = false;
                        opts.inPreferredConfig = Bitmap.Config.ARGB_8888;
                        try (InputStream is = appContext.getAssets().open(relPath)) {
                            decoded = BitmapFactory.decodeStream(is, null, opts);
                        } catch (IOException | OutOfMemoryError | RuntimeException ignored) {
                            decoded = null;
                        }
                        if (decoded != null
                                && BasisUIGeometry.isImageDimensionsWithinBudget(
                                        decoded.getWidth(), decoded.getHeight())) {
                            logicalW = (double) decoded.getWidth();
                            logicalH = (double) decoded.getHeight();
                        } else {
                            if (decoded != null && !decoded.isRecycled()) {
                                decoded.recycle();
                            }
                            decoded = null;
                        }
                    }
                }
            } else if (capturedSource.startsWith("file:///")) {
                String decodedPath = BasisUIGeometry.decodeSafeFileUriPath(capturedSource);
                if (decodedPath != null) {
                    File file = new File(decodedPath);
                    if (file.isFile() && file.canRead()) {
                        BitmapFactory.Options bounds = new BitmapFactory.Options();
                        bounds.inJustDecodeBounds = true;
                        boolean boundsOk = false;
                        try {
                            BitmapFactory.decodeFile(decodedPath, bounds);
                            boundsOk = BasisUIGeometry.isImageDimensionsWithinBudget(
                                    bounds.outWidth, bounds.outHeight);
                        } catch (OutOfMemoryError | RuntimeException ignored) {
                            boundsOk = false;
                        }
                        if (boundsOk) {
                            BitmapFactory.Options opts = new BitmapFactory.Options();
                            opts.inScaled = false;
                            opts.inPreferredConfig = Bitmap.Config.ARGB_8888;
                            try {
                                decoded = BitmapFactory.decodeFile(decodedPath, opts);
                            } catch (OutOfMemoryError | RuntimeException ignored) {
                                decoded = null;
                            }
                            if (decoded != null
                                    && BasisUIGeometry.isImageDimensionsWithinBudget(
                                            decoded.getWidth(), decoded.getHeight())) {
                                logicalW = (double) decoded.getWidth();
                                logicalH = (double) decoded.getHeight();
                            } else {
                                if (decoded != null && !decoded.isRecycled()) {
                                    decoded.recycle();
                                }
                                decoded = null;
                            }
                        }
                    }
                }
            }
            // All other schemes (e.g. avatar://, http://, https://) perform zero network access
            // and fall through with decoded == null -> async IMAGE_FAILED on main thread (N-01).

            if (destroyedFlag.get()) {
                if (decodedOwned && decoded != null && !decoded.isRecycled()) {
                    decoded.recycle();
                }
                return;
            }

            final Bitmap finalDecoded = decoded;
            final double finalW = logicalW;
            final double finalH = logicalH;
            boolean posted = mainHandler.post(() -> {
                if (destroyedFlag.get()) {
                    if (decodedOwned && finalDecoded != null && !finalDecoded.isRecycled()) {
                        finalDecoded.recycle();
                    }
                    return;
                }
                BasisUIHost strongHost = hostRef.get();
                if (strongHost == null
                        || strongHost.hostHandle <= 0
                        || strongHost.hostGen != capturedHostGen) {
                    if (decodedOwned && finalDecoded != null && !finalDecoded.isRecycled()) {
                        finalDecoded.recycle();
                    }
                    return;
                }
                BasisUIViews.NodeView node = strongHost.viewsById.get(viewId);
                if (!(node instanceof BasisUIViews.ImageNodeView)) {
                    if (decodedOwned && finalDecoded != null && !finalDecoded.isRecycled()) {
                        finalDecoded.recycle();
                    }
                    return;
                }
                BasisUIViews.ImageNodeView imgView = (BasisUIViews.ImageNodeView) node;
                if (imgView.imageRequestId != requestId
                        || !capturedSource.equals(imgView.imageSource)) {
                    if (decodedOwned && finalDecoded != null && !finalDecoded.isRecycled()) {
                        finalDecoded.recycle();
                    }
                    return;
                }
                boolean validDecoded =
                        finalDecoded != null
                                && finalW > 0.0
                                && finalH > 0.0
                                && !finalDecoded.isRecycled();
                if (validDecoded && isMemoryScheme) {
                    RegisteredImageEntry currentEntry =
                            strongHost.getRegisteredImageEntry(memoryImageId);
                    if (currentEntry == null || currentEntry.bitmap != finalDecoded) {
                        validDecoded = false;
                    }
                }
                if (validDecoded) {
                    imgView.setLoadedBitmap(finalDecoded, decodedOwned);
                    imgView.invalidate();
                    if (capturedSource.startsWith("asset://")) {
                        Log.i(
                                LOG_TAG,
                                "BASIS_UI_ANDROID_ASSET_LOADED source="
                                        + capturedSource
                                        + " width="
                                        + Math.round(finalW)
                                        + " height="
                                        + Math.round(finalH));
                    }
                    if (strongHost.activeInstance > 0) {
                        int ok = strongHost.enqueueImageLoaded(
                                viewId, requestId, finalW, finalH, strongHost.activeInstance);
                        if (ok == 1) {
                            strongHost.scheduleAutoFlushIfNeeded();
                        }
                    }
                } else {
                    if (decodedOwned && finalDecoded != null && !finalDecoded.isRecycled()) {
                        finalDecoded.recycle();
                    }
                    imgView.clearLoadedBitmap();
                    imgView.invalidate();
                    if (capturedSource.startsWith("asset://")) {
                        Log.i(LOG_TAG, "BASIS_UI_ANDROID_ASSET_FAILED source=" + capturedSource);
                    }
                    if (strongHost.activeInstance > 0) {
                        int ok = strongHost.enqueueImageFailed(
                                viewId, requestId, strongHost.activeInstance);
                        if (ok == 1) {
                            strongHost.scheduleAutoFlushIfNeeded();
                        }
                    }
                }
            });
            if (!posted && decodedOwned && finalDecoded != null && !finalDecoded.isRecycled()) {
                finalDecoded.recycle();
            }
        });
    }

    public int getLiveStaticLayoutCount() {
        return shapedTexts.size();
    }

    public StaticLayout getStaticLayout(int shapedTextId) {
        ShapedTextEntry entry = shapedTexts.get(shapedTextId);
        return (entry != null) ? entry.layout : null;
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
        return stats[0] == 1 && shapedTexts.isEmpty();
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

    public int[] getJniDiagnostics() {
        int[] stats = nativeJniDiagnostics();
        if (stats == null || stats.length < 3) {
            return new int[] { -1, -1, -1 };
        }
        return stats;
    }

    public int selectRoot(int rootKind) {
        return nativeSelectRoot(rootKind);
    }

    public int mountDefaultRoot(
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
        return mountDefaultRoot(
                width, height, darkMode, safeTop, safeLeft, safeBottom, safeRight);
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

    public int mountNavCanvasGolden(
            double width,
            double height,
            boolean darkMode,
            double safeTop,
            double safeLeft,
            double safeBottom,
            double safeRight) {
        return mountRoot(
                BasisUIGeometry.ROOT_NAV_CANVAS_GOLDEN,
                width,
                height,
                darkMode,
                safeTop,
                safeLeft,
                safeBottom,
                safeRight);
    }

    public int mountEnduranceComposite(
            double width,
            double height,
            boolean darkMode,
            double safeTop,
            double safeLeft,
            double safeBottom,
            double safeRight) {
        return mountRoot(
                BasisUIGeometry.ROOT_ENDURANCE_COMPOSITE,
                width,
                height,
                darkMode,
                safeTop,
                safeLeft,
                safeBottom,
                safeRight);
    }

    public int mountMediaForms(
            double width,
            double height,
            boolean darkMode,
            double safeTop,
            double safeLeft,
            double safeBottom,
            double safeRight) {
        return mountRoot(
                BasisUIGeometry.ROOT_MEDIA_FORMS,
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
        int prevActive = this.activeInstance;
        if (prevActive <= 0) {
            this.activeInstance = instance;
        }
        try {
            synchronizeDirtyInputs(instance);
            int ok = nativeTick(hostHandle, instance);
            if (ok == 0) {
                rejectedFrames += 1;
            }
            return ok;
        } finally {
            if (prevActive <= 0) {
                this.activeInstance = prevActive;
            }
        }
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
        unbindWakeIfBound(instance);
        if (activeInstance == instance) {
            activeInstance = 0;
        }
        updateScale(newScale);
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

    public int reconnectInstanceExt(
            int instance,
            int newHostGen,
            double width,
            double height,
            double newScale,
            boolean darkMode,
            double safeTop,
            double safeLeft,
            double safeBottom,
            double safeRight,
            double keyboardInset,
            double fontScale) {
        unbindWakeIfBound(instance);
        if (activeInstance == instance) {
            activeInstance = 0;
        }
        updateScale(newScale);
        destroyAllViews();
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeReconnectExt(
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
                safeRight,
                keyboardInset,
                fontScale);
    }

    public int disposeInstance(int instance) {
        unbindWakeIfBound(instance);
        if (activeInstance == instance) {
            activeInstance = 0;
        }
        destroyAllViews();
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeDispose(hostHandle, instance);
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
        return enqueueEnvironment(
                darkMode,
                width,
                height,
                envScale,
                safeTop,
                safeLeft,
                safeBottom,
                safeRight,
                0.0,
                1.0,
                instance);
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
            double keyboardInset,
            double fontScale,
            int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        updateScale(envScale);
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
                safeRight,
                keyboardInset,
                fontScale);
    }

    public int enqueueNavTransaction(
            int viewId, int phase, int transactionId, double progress, int instance) {
        noteObservedNavTransactionId(viewId, transactionId);
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeEnqueueNavTransaction(
                hostHandle, instance, viewId, phase, transactionId, progress);
    }

    public int enqueueCanvasA11yAction(int viewId, int action, int itemId, int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeEnqueueCanvasA11yAction(hostHandle, instance, viewId, action, itemId);
    }

    public int enqueueCanvasBackingLost(int viewId, int instance) {
        BasisUIViews.NodeView view = viewsById.get(viewId);
        if (view instanceof BasisUIViews.CanvasNodeView) {
            ((BasisUIViews.CanvasNodeView) view).discardBacking();
        }
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeEnqueueCanvasBackingLost(hostHandle, instance, viewId);
    }

    public int dispatchCanvasPointer(
            int viewId, int pointerId, int kind, double x, double y, int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return -1;
        }
        return nativeCanvasPointer(hostHandle, instance, viewId, pointerId, kind, x, y);
    }

    public void forceFullRedrawAllCanvases(int instance) {
        List<Integer> canvasIds = new ArrayList<>();
        for (Map.Entry<Integer, BasisUIViews.NodeView> entry : viewsById.entrySet()) {
            if (entry.getValue().viewKind == BasisUIGeometry.VIEW_CANVAS_VIEW) {
                canvasIds.add(entry.getKey());
            }
        }
        Collections.sort(canvasIds);
        for (int cid : canvasIds) {
            enqueueCanvasBackingLost(cid, instance);
        }
    }

    private void triggerSystemHaptic(int kind) {
        if (rootContainer == null) {
            return;
        }
        int feedback;
        switch (kind) {
            case BasisUIGeometry.HAPTIC_LIGHT:
                feedback = HapticFeedbackConstants.CLOCK_TICK;
                break;
            case BasisUIGeometry.HAPTIC_MEDIUM:
                feedback = HapticFeedbackConstants.VIRTUAL_KEY;
                break;
            case BasisUIGeometry.HAPTIC_HEAVY:
                feedback = HapticFeedbackConstants.LONG_PRESS;
                break;
            case BasisUIGeometry.HAPTIC_SELECTION:
                feedback = HapticFeedbackConstants.KEYBOARD_TAP;
                break;
            case BasisUIGeometry.HAPTIC_SUCCESS:
                feedback = HapticFeedbackConstants.CONFIRM;
                break;
            case BasisUIGeometry.HAPTIC_WARNING:
                feedback = HapticFeedbackConstants.CONTEXT_CLICK;
                break;
            case BasisUIGeometry.HAPTIC_ERROR:
                feedback = HapticFeedbackConstants.REJECT;
                break;
            case BasisUIGeometry.HAPTIC_NONE:
            default:
                return;
        }
        rootContainer.performHapticFeedback(feedback);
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

    public int enqueueTextInputSubmit(int viewId, int instance) {
        if (hostHandle <= 0 || instance <= 0) {
            return 0;
        }
        return nativeEnqueueTextInputSubmit(hostHandle, instance, viewId);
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
            } else if (view instanceof BasisUIViews.CanvasNodeView) {
                BasisUIViews.CanvasNodeView cv = (BasisUIViews.CanvasNodeView) view;
                for (int id : cv.getHeldTextIds()) {
                    if (id > 0) {
                        toRetire.add(id);
                    }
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
        clearRegisteredImages();
        if (rootContainer != null) {
            rootContainer.removeAllViews();
        }
        if (hostHandle > 0) {
            for (int id : toRetire) {
                nativeViewRetire(hostHandle, id);
            }
        }
        notifyFrameCommitted();
    }

    public int destroyHost() {
        hostDestroyed.set(true);
        frameCommitListener = null;
        mainHandler.removeCallbacks(coalescedFlushRunnable);
        flushScheduled.set(false);
        wakePending.set(false);
        pendingWakeInstance.set(0);
        unbindWakeIfBound(0);
        activeInstance = 0;
        destroyAllViews();
        rootContainer = null;
        if (hostHandle <= 0) {
            return 0;
        }
        int handle = hostHandle;
        hostHandle = 0;
        int leaked = nativeDestroyHost(handle);
        shapedTexts.clear();
        clearRegisteredImages();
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

    public BasisUIViews.NodeView viewWithTestId(String testId) {
        if (testId == null || testId.isEmpty()) {
            return null;
        }
        BasisUIViews.NodeView best = null;
        for (BasisUIViews.NodeView v : viewsById.values()) {
            if (testId.equals(v.getTestId())) {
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
            double maxWidth,
            int fontWeight,
            int textAlign,
            int maxLines,
            int ellipsis) {
        if (inDraw) {
            reShapeDuringDrawCount += 1;
        }
        String safeText = (text != null) ? text : "";
        TextPaint paint = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        paint.setTextSize((float) (fontSize * scale));
        int clampedWeight = BasisUIGeometry.clampInt(fontWeight > 0 ? fontWeight : 400, 1, 1000);
        paint.setTypeface(Typeface.create(Typeface.DEFAULT, clampedWeight, false));

        int outerWidthPx;
        if (hasMaxWidth && maxWidth > 0.0) {
            outerWidthPx = Math.max(1, (int) Math.ceil(maxWidth * scale));
        } else {
            outerWidthPx = Math.max(1, (int) Math.ceil(Layout.getDesiredWidth(safeText, paint)));
        }

        Layout.Alignment alignment;
        if (textAlign == BasisUIGeometry.TEXT_ALIGN_CENTER) {
            alignment = Layout.Alignment.ALIGN_CENTER;
        } else if (textAlign == BasisUIGeometry.TEXT_ALIGN_END) {
            alignment = Layout.Alignment.ALIGN_OPPOSITE;
        } else {
            alignment = Layout.Alignment.ALIGN_NORMAL;
        }

        StaticLayout.Builder builder = StaticLayout.Builder
                .obtain(safeText, 0, safeText.length(), paint, outerWidthPx)
                .setAlignment(alignment)
                .setIncludePad(false);
        if (maxLines > 0) {
            builder.setMaxLines(maxLines);
            if (ellipsis != 0) {
                builder.setEllipsize(TextUtils.TruncateAt.END);
                builder.setEllipsizedWidth(outerWidthPx);
            }
        }
        StaticLayout layout = builder.build();

        float maxLineW = 0f;
        if (!safeText.isEmpty()) {
            for (int i = 0; i < layout.getLineCount(); i++) {
                float lw = layout.getLineWidth(i);
                if (lw > maxLineW) {
                    maxLineW = lw;
                }
            }
        }
        shapedTexts.put(shapedTextId, new ShapedTextEntry(layout, textAlign, maxLineW));
        staticLayoutAllocCount += 1;
        staticLayoutMeasureCount += 1;

        if (deterministicMeasure) {
            if (fontWeight == 400 && maxLines <= 0) {
                return BasisUIGeometry.deterministicMeasure(
                        safeText.length(), fontSize, hasMaxWidth, maxWidth);
            }
            double weightFactor = 1.0;
            if (fontWeight >= 700) {
                weightFactor = 1.08;
            } else if (fontWeight >= 600) {
                weightFactor = 1.05;
            } else if (fontWeight >= 500) {
                weightFactor = 1.025;
            }
            double rawW = (double) safeText.length() * fontSize * 0.5 * weightFactor;
            double lineH = fontSize * 1.25;
            double w = rawW;
            int lines = 1;
            if (hasMaxWidth && maxWidth > 0.0 && rawW > maxWidth) {
                double rawLines = Math.ceil(rawW / maxWidth);
                lines = (!Double.isFinite(rawLines) || rawLines >= (double) Integer.MAX_VALUE)
                        ? Integer.MAX_VALUE
                        : Math.max(1, (int) rawLines);
                w = maxWidth;
            }
            if (maxLines > 0 && lines > maxLines) {
                lines = maxLines;
            }
            return new double[] {
                    w,
                    lineH * (double) lines,
                    fontSize,
                    fontSize + lineH * (double) (lines - 1),
                    (double) lines
            };
        }

        int lineCount = Math.max(1, layout.getLineCount());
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
        shapedTexts.remove(shapedTextId);
        staticLayoutReleaseCount += 1;
    }

    @Override
    void onDecodedLocusFrame(int viewId, int[] damagePx, int[] cmdInts, double[] cmdDoubles) {
        BasisUIViews.NodeView view = viewsById.get(viewId);
        if (view instanceof BasisUIViews.CanvasNodeView) {
            ((BasisUIViews.CanvasNodeView) view)
                    .replayDecodedLocusFrame(damagePx, cmdInts, cmdDoubles);
        }
    }

    @Override
    void onWake(int instance) {
        scheduleCoalescedFlush(instance, true);
    }

    @Override
    boolean onApplyFrame(byte[] frame) {
        if (frame == null || frame.length < BasisUIGeometry.HEADER_BYTES || rootContainer == null) {
            return false;
        }
        int frameSeq = BasisUIGeometry.readI32LE(frame, 16);
        int opCount = BasisUIGeometry.readI32LE(frame, 24);
        int flags = BasisUIGeometry.readI32LE(frame, 28);
        boolean isFullSync = (flags & BasisUIGeometry.FLAG_FULL_SYNC) != 0;

        List<Integer> retiredIds = new ArrayList<>();
        List<BasisUIViews.EditTextNodeView> pendingFocusCorrections = null;
        LinkedHashSet<Integer> pendingImageLoadViewIds = null;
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
                    } else if (view instanceof BasisUIViews.CanvasNodeView) {
                        BasisUIViews.CanvasNodeView cv = (BasisUIViews.CanvasNodeView) view;
                        for (int id : cv.getHeldTextIds()) {
                            if (id > 0) {
                                retiredIds.add(id);
                            }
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
                clearRegisteredImages();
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
                            } else if (existing instanceof BasisUIViews.CanvasNodeView) {
                                BasisUIViews.CanvasNodeView oldCv =
                                        (BasisUIViews.CanvasNodeView) existing;
                                for (int id : oldCv.getHeldTextIds()) {
                                    if (id > 0) {
                                        retiredIds.add(id);
                                    }
                                }
                            }
                            if (existing instanceof BasisUIViews.EditTextNodeView) {
                                dirtyInputs.remove((BasisUIViews.EditTextNodeView) existing);
                            }
                            ViewGroup oldParent =
                                    (existing.getParent() instanceof ViewGroup)
                                            ? (ViewGroup) existing.getParent()
                                            : null;
                            existing.detachAndCleanup();
                            BasisUIViews.syncParentBottomSheetIsolation(oldParent, null);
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
                                ViewGroup oldParent =
                                        (child.getParent() instanceof ViewGroup)
                                                ? (ViewGroup) child.getParent()
                                                : null;
                                if (oldParent != null) {
                                    oldParent.removeView(child);
                                    child.setA11yIsolated(false);
                                    child.setOverlayHidden(false);
                                    BasisUIViews.syncParentBottomSheetIsolation(oldParent, null);
                                }
                                int targetIdx = Math.max(0, Math.min(index, parent.getChildCount()));
                                parent.addView(child, targetIdx);
                                geometryChanged = true;
                            }
                            child.parentViewId = parentId;
                            BasisUIViews.syncParentBottomSheetIsolation(parent, null);
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_REMOVE_CHILD: {
                        int parentId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int childId = BasisUIGeometry.readI32LE(frame, off + 12);
                        ViewGroup parent = getChildContainerForParent(parentId);
                        BasisUIViews.NodeView child = viewsById.get(childId);
                        if (child != null) {
                            ViewGroup oldParent =
                                    (child.getParent() instanceof ViewGroup)
                                            ? (ViewGroup) child.getParent()
                                            : null;
                            if (parent == null || oldParent == parent) {
                                if (oldParent != null) {
                                    oldParent.removeView(child);
                                    geometryChanged = true;
                                }
                            }
                            if (child.parentViewId == parentId) {
                                child.parentViewId = -1;
                                child.setA11yIsolated(false);
                                child.setOverlayHidden(false);
                            }
                            if (oldParent != null) {
                                BasisUIViews.syncParentBottomSheetIsolation(oldParent, null);
                            }
                            if (parent != null && parent != oldParent) {
                                BasisUIViews.syncParentBottomSheetIsolation(parent, null);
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
                            Set<ViewGroup> touchedOldParents = new HashSet<>();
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
                                            nv.setA11yIsolated(false);
                                            nv.setOverlayHidden(false);
                                        }
                                        geometryChanged = true;
                                    }
                                }
                            }
                            for (BasisUIViews.NodeView child : orderedViews) {
                                if (child.getParent() != parent) {
                                    if (child.getParent() instanceof ViewGroup) {
                                        ViewGroup oldParent = (ViewGroup) child.getParent();
                                        oldParent.removeView(child);
                                        child.setA11yIsolated(false);
                                        child.setOverlayHidden(false);
                                        touchedOldParents.add(oldParent);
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
                            for (ViewGroup oldParent : touchedOldParents) {
                                BasisUIViews.syncParentBottomSheetIsolation(oldParent, null);
                            }
                            BasisUIViews.syncParentBottomSheetIsolation(parent, null);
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
                        BasisUIGeometry.DecodedBoxStyle boxStyle =
                                BasisUIGeometry.decodeSetBoxStyle(frame, off, recLen);
                        if (boxStyle == null) {
                            return false;
                        }
                        BasisUIViews.NodeView view = viewsById.get(boxStyle.viewId);
                        if (view != null) {
                            view.applyBoxStyle(
                                    boxStyle.bgRgba,
                                    boxStyle.borderRgba,
                                    boxStyle.borderWidth,
                                    boxStyle.cornerRadius,
                                    boxStyle.opacity,
                                    boxStyle.a11yRole,
                                    boxStyle.a11yLabel,
                                    boxStyle.boxStyleFlags,
                                    boxStyle.hitSlopTop,
                                    boxStyle.hitSlopLeft,
                                    boxStyle.hitSlopBottom,
                                    boxStyle.hitSlopRight,
                                    boxStyle.pressedOpacity,
                                    boxStyle.testId,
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
                            boolean sourceChanged =
                                    ((BasisUIViews.ImageNodeView) view)
                                            .applyImage(requestId, tintRgba, source);
                            if (sourceChanged && isAutoLoadImages() && requestId > 0) {
                                if (pendingImageLoadViewIds == null) {
                                    pendingImageLoadViewIds = new LinkedHashSet<>();
                                }
                                pendingImageLoadViewIds.add(viewId);
                            }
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
                        int kbRet = BasisUIGeometry.readI32LE(frame, off + 44);
                        int keyboardType = kbRet & 0xFF;
                        int returnKeyType = (kbRet >>> 8) & 0xFF;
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
                                    keyboardType,
                                    returnKeyType,
                                    textRgba,
                                    fontSize,
                                    text,
                                    placeholder,
                                    isFullSync,
                                    scale);
                            dirtyInputs.remove(ti);
                            if (ti.needsFocusCorrection()) {
                                if (pendingFocusCorrections == null) {
                                    pendingFocusCorrections = new ArrayList<>();
                                }
                                pendingFocusCorrections.add(ti);
                            }
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_SET_NAV_OVERLAY_PROPS: {
                        int viewId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int activePageViewId = BasisUIGeometry.readI32LE(frame, off + 12);
                        int transactionId = BasisUIGeometry.readI32LE(frame, off + 16);
                        int navFlags = BasisUIGeometry.readI32LE(frame, off + 20);
                        double navProgress = BasisUIGeometry.readF64LE(frame, off + 24);
                        BasisUIViews.NodeView view = viewsById.get(viewId);
                        if (view instanceof BasisUIViews.NavOverlayNodeView) {
                            ((BasisUIViews.NavOverlayNodeView) view).applyNavOverlayProps(
                                    activePageViewId, transactionId, navFlags, navProgress);
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_SET_CANVAS_FRAME: {
                        int viewId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int canvasFlags = BasisUIGeometry.readI32LE(frame, off + 12);
                        double logicalW = BasisUIGeometry.readF64LE(frame, off + 16);
                        double logicalH = BasisUIGeometry.readF64LE(frame, off + 24);
                        double canvasScale = BasisUIGeometry.readF64LE(frame, off + 32);
                        int activeTextCount = BasisUIGeometry.readI32LE(frame, off + 40);
                        int wireLen = BasisUIGeometry.readI32LE(frame, off + 44);
                        int idsOff = off + 48;
                        int wireOff = off + BasisUIGeometry.align8(48 + activeTextCount * 4);
                        BasisUIViews.NodeView view = viewsById.get(viewId);
                        if (view instanceof BasisUIViews.CanvasNodeView) {
                            BasisUIViews.CanvasNodeView cv = (BasisUIViews.CanvasNodeView) view;
                            int[] nextIds = new int[Math.max(0, activeTextCount)];
                            for (int k = 0; k < nextIds.length; k++) {
                                int tid = BasisUIGeometry.readI32LE(frame, idsOff + k * 4);
                                nextIds[k] = tid;
                                nativeViewAcquire(hostHandle, tid);
                            }
                            for (int oldTid : cv.getHeldTextIds()) {
                                if (oldTid > 0) {
                                    retiredIds.add(oldTid);
                                }
                            }
                            cv.replaceHeldTextIds(nextIds);
                            cv.applyCanvasFrame(
                                    canvasFlags,
                                    logicalW,
                                    logicalH,
                                    canvasScale,
                                    frame,
                                    wireOff,
                                    wireLen);
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_SET_CANVAS_A11Y_NODES: {
                        int viewId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int nodeCount = BasisUIGeometry.readI32LE(frame, off + 12);
                        BasisUIViews.NodeView view = viewsById.get(viewId);
                        if (view instanceof BasisUIViews.CanvasNodeView) {
                            ((BasisUIViews.CanvasNodeView) view).applyCanvasA11yNodes(
                                    frame, off + 16, recLen - 16, nodeCount);
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_TRIGGER_HAPTIC: {
                        int hapticKind = BasisUIGeometry.readI32LE(frame, off + 12);
                        int hapticSeq = BasisUIGeometry.readI32LE(frame, off + 16);
                        if (hapticSeq > lastHapticSeq) {
                            lastHapticSeq = hapticSeq;
                            lastHapticKind = hapticKind;
                            hapticCount += 1;
                            if (enableSystemHaptics) {
                                triggerSystemHaptic(hapticKind);
                            }
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_REGISTER_IMAGE: {
                        int imageId = BasisUIGeometry.readI32LE(frame, off + 8);
                        int fmtCode = BasisUIGeometry.readI32LE(frame, off + 12);
                        int imgW = BasisUIGeometry.readI32LE(frame, off + 16);
                        int imgH = BasisUIGeometry.readI32LE(frame, off + 20);
                        int byteLen = BasisUIGeometry.readI32LE(frame, off + 24);
                        Bitmap decoded = null;
                        if (fmtCode == BasisUIGeometry.IMAGE_FORMAT_RGBA8) {
                            decoded = decodeRgba8Bitmap(frame, off + 32, byteLen, imgW, imgH);
                        } else if (fmtCode == BasisUIGeometry.IMAGE_FORMAT_PNG) {
                            decoded = decodePngBytesBitmap(frame, off + 32, byteLen);
                        }
                        if (decoded != null
                                && decoded.getWidth() > 0
                                && decoded.getHeight() > 0
                                && imageId > 0) {
                            RegisteredImageEntry entry = new RegisteredImageEntry(
                                    imageId, decoded.getWidth(), decoded.getHeight(), decoded);
                            RegisteredImageEntry previous;
                            synchronized (registeredImagesLock) {
                                previous = registeredImages.put(imageId, entry);
                            }
                            if (previous != null
                                    && previous.bitmap != null
                                    && previous.bitmap != decoded) {
                                detachAndRecycleRegisteredBitmap(previous.bitmap);
                            }
                        }
                        break;
                    }
                    case BasisUIGeometry.OP_UNREGISTER_IMAGE: {
                        int imageId = BasisUIGeometry.readI32LE(frame, off + 8);
                        if (imageId > 0) {
                            RegisteredImageEntry removed;
                            synchronized (registeredImagesLock) {
                                removed = registeredImages.remove(imageId);
                            }
                            if (removed != null && removed.bitmap != null) {
                                detachAndRecycleRegisteredBitmap(removed.bitmap);
                            }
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
                            } else if (view instanceof BasisUIViews.CanvasNodeView) {
                                BasisUIViews.CanvasNodeView cv = (BasisUIViews.CanvasNodeView) view;
                                for (int id : cv.getHeldTextIds()) {
                                    if (id > 0) {
                                        retiredIds.add(id);
                                    }
                                }
                            }
                            if (view instanceof BasisUIViews.EditTextNodeView) {
                                dirtyInputs.remove((BasisUIViews.EditTextNodeView) view);
                            }
                            ViewGroup oldParent =
                                    (view.getParent() instanceof ViewGroup)
                                            ? (ViewGroup) view.getParent()
                                            : null;
                            view.detachAndCleanup();
                            BasisUIViews.syncParentBottomSheetIsolation(oldParent, null);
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

        if (pendingFocusCorrections != null) {
            for (BasisUIViews.EditTextNodeView ti : pendingFocusCorrections) {
                if (viewsById.get(ti.viewId) == ti) {
                    ti.emitFocusCorrectionIfNeeded();
                }
            }
        }
        if (pendingImageLoadViewIds != null) {
            for (int imgVid : pendingImageLoadViewIds) {
                BasisUIViews.NodeView node = viewsById.get(imgVid);
                if (node instanceof BasisUIViews.ImageNodeView) {
                    BasisUIViews.ImageNodeView iv = (BasisUIViews.ImageNodeView) node;
                    if (iv.imageRequestId > 0) {
                        scheduleAsyncImageLoad(iv.viewId, iv.imageRequestId, iv.imageSource);
                    }
                }
            }
        }
        notifyFrameCommitted();
        return true;
    }

    public void layoutTree() {
        if (rootContainer == null) {
            return;
        }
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
            ShapedTextEntry entry = shapedTexts.get(shapedTextId);
            StaticLayout layout = (entry != null) ? entry.layout : null;
            if (layout != null) {
                layout.getPaint().setColor(textArgb);
                float alignW = Math.max((float) widthPx, entry.maxLineWidthPx);
                float deltaW = alignW - (float) layout.getWidth();
                float dx = 0f;
                if (entry.textAlign == BasisUIGeometry.TEXT_ALIGN_CENTER) {
                    dx = (float) Math.floor(deltaW * 0.5f);
                } else if (entry.textAlign == BasisUIGeometry.TEXT_ALIGN_END) {
                    dx = deltaW;
                }
                float dy = centered
                        ? Math.max(0f, (float) Math.floor((heightPx - layout.getHeight()) * 0.5))
                        : 0f;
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
    public boolean drawCanvasShapedText(
            int shapedTextId,
            Canvas canvas,
            float x,
            float y,
            float w,
            float h,
            int textArgb,
            double targetScale) {
        if (hostHandle <= 0 || shapedTextId <= 0 || canvas == null || targetScale <= 0.0) {
            return false;
        }
        if (!nativeBeginDrawFlight(hostHandle, shapedTextId)) {
            return false;
        }
        boolean drew = false;
        try {
            ShapedTextEntry entry = shapedTexts.get(shapedTextId);
            StaticLayout layout = (entry != null) ? entry.layout : null;
            if (layout != null) {
                layout.getPaint().setColor(textArgb);
                int save = canvas.save();
                if (w > 0f && h > 0f) {
                    canvas.clipRect(x, y, x + w, y + h);
                }
                canvas.translate(x, y);
                float inv = (float) (1.0 / targetScale);
                canvas.scale(inv, inv);
                float boxWpx = (w > 0f) ? (float) (w * targetScale) : 0f;
                float alignW = Math.max(boxWpx, entry.maxLineWidthPx);
                float deltaW = alignW - (float) layout.getWidth();
                float dx = 0f;
                if (entry.textAlign == BasisUIGeometry.TEXT_ALIGN_CENTER) {
                    dx = (float) Math.floor(deltaW * 0.5f);
                } else if (entry.textAlign == BasisUIGeometry.TEXT_ALIGN_END) {
                    dx = deltaW;
                }
                if (dx != 0f) {
                    canvas.translate(dx, 0f);
                }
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

    private void scheduleCoalescedFlush(int instance, boolean isWake) {
        if (instance <= 0 || hostDestroyed.get()) {
            return;
        }
        if (isWake) {
            wakeCount.incrementAndGet();
            wakePending.set(true);
        }
        pendingWakeInstance.set(instance);
        if (!flushScheduled.compareAndSet(false, true)) {
            return;
        }
        if (!mainHandler.post(coalescedFlushRunnable)) {
            flushScheduled.set(false);
        }
    }

    private void scheduleAutoFlushIfNeeded() {
        if (autoFlushInteractiveEvents && activeInstance > 0 && !hostDestroyed.get()) {
            scheduleCoalescedFlush(activeInstance, false);
        }
    }

    @Override
    public boolean isApplyingDownlinkFrame() {
        return applyingDownlinkFrame;
    }

    @Override
    public boolean dispatchPointer(int kind, int viewId, double logicalX, double logicalY) {
        if (activeInstance <= 0) {
            return false;
        }
        int ok = enqueuePointer(kind, viewId, logicalX, logicalY, activeInstance);
        if (ok == 1) {
            scheduleAutoFlushIfNeeded();
        }
        return ok == 1;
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
        scheduleAutoFlushIfNeeded();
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
        int ok = enqueueTextInputFocus(viewId, focused, activeInstance);
        if (ok == 1) {
            scheduleAutoFlushIfNeeded();
        }
        return ok == 1;
    }

    @Override
    public boolean dispatchTextInputSubmit(int viewId) {
        if (activeInstance <= 0) {
            return false;
        }
        synchronizeDirtyInputs(activeInstance);
        int ok = enqueueTextInputSubmit(viewId, activeInstance);
        if (ok == 1 && autoFlushInteractiveEvents) {
            return tickInstance(activeInstance) == 1;
        }
        return ok == 1;
    }

    @Override
    public boolean dispatchNavTransaction(
            int viewId, int phase, int transactionId, double progress) {
        if (activeInstance <= 0) {
            return false;
        }
        int ok = enqueueNavTransaction(viewId, phase, transactionId, progress, activeInstance);
        if (ok == 1 && autoFlushInteractiveEvents) {
            return tickInstance(activeInstance) == 1;
        }
        return ok == 1;
    }

    @Override
    public int nextNavTransactionId(int viewId) {
        if (viewId <= 0) {
            return 0;
        }
        Integer curObj = nextNavTxByViewId.get(viewId);
        int nextTx = (curObj != null && curObj >= 1) ? curObj : 1;
        int after = (nextTx < Integer.MAX_VALUE) ? (nextTx + 1) : Integer.MAX_VALUE;
        nextNavTxByViewId.put(viewId, after);
        return nextTx;
    }

    @Override
    public void noteObservedNavTransactionId(int viewId, int transactionId) {
        if (viewId <= 0 || transactionId <= 0) {
            return;
        }
        Integer curObj = nextNavTxByViewId.get(viewId);
        int cur = (curObj != null && curObj >= 1) ? curObj : 1;
        int candidate =
                (transactionId < Integer.MAX_VALUE) ? (transactionId + 1) : Integer.MAX_VALUE;
        if (candidate > cur) {
            nextNavTxByViewId.put(viewId, candidate);
        }
    }

    @Override
    public int dispatchCanvasPointer(
            int viewId, int pointerId, int kind, double logicalX, double logicalY) {
        if (activeInstance <= 0) {
            return -1;
        }
        int flags =
                dispatchCanvasPointer(
                        viewId, pointerId, kind, logicalX, logicalY, activeInstance);
        if (flags >= 0) {
            scheduleAutoFlushIfNeeded();
        }
        return flags;
    }

    @Override
    public boolean dispatchCanvasA11yAction(int viewId, int action, int itemId) {
        if (activeInstance <= 0) {
            return false;
        }
        int ok = enqueueCanvasA11yAction(viewId, action, itemId, activeInstance);
        if (ok == 1 && autoFlushInteractiveEvents) {
            return tickInstance(activeInstance) == 1;
        }
        return ok == 1;
    }

    @Override
    public boolean dispatchCanvasBackingLost(int viewId) {
        if (activeInstance <= 0) {
            return false;
        }
        int ok = enqueueCanvasBackingLost(viewId, activeInstance);
        if (ok == 1 && autoFlushInteractiveEvents) {
            return tickInstance(activeInstance) == 1;
        }
        return ok == 1;
    }

    @Override
    public int[] computeCanvasBackingSize(
            double logicalWidth, double logicalHeight, double scale) {
        return nativeComputeCanvasBackingSize(logicalWidth, logicalHeight, scale);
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
        if (hostHandle <= 0 || frameBytes == null || wireLen <= 0) {
            return false;
        }
        return nativeDecodeLocusWire(
                hostHandle, viewId, frameBytes, wireOffset, wireLen, scale, backingW, backingH);
    }

    @Override
    public void noteCanvasBackingAllocated() {
        canvasBackingAllocCount += 1;
        activeCanvasBackingCount += 1;
    }

    @Override
    public void noteCanvasBackingReleased() {
        canvasBackingReleaseCount += 1;
        if (activeCanvasBackingCount > 0) {
            activeCanvasBackingCount -= 1;
        }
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
            View focused = rootContainer.findFocus();
            Context ctx = rootContainer.getContext();
            if (ctx != null) {
                Object service = ctx.getSystemService(Context.INPUT_METHOD_SERVICE);
                if (service instanceof InputMethodManager) {
                    IBinder token = (focused != null) ? focused.getWindowToken() : null;
                    if (token == null) {
                        token = rootContainer.getWindowToken();
                    }
                    if (token != null) {
                        ((InputMethodManager) service).hideSoftInputFromWindow(token, 0);
                    }
                }
            }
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

    private static final class CanvasProbeSpec {
        final String name;
        final double x;
        final double y;

        CanvasProbeSpec(String name, double x, double y) {
            this.name = name;
            this.x = x;
            this.y = y;
        }
    }

    private static final CanvasProbeSpec[] CHART_CANVAS_PROBES = {
        new CanvasProbeSpec("bar1_init", 40.0, 70.0),
        new CanvasProbeSpec("bar1_drag", 88.0, 70.0),
        new CanvasProbeSpec("bar1_inc", 124.0, 70.0),
        new CanvasProbeSpec("bar2", 200.0, 70.0),
        new CanvasProbeSpec("blank", 280.0, 110.0),
    };

    private static final CanvasProbeSpec[] SPARKLINE_CANVAS_PROBES = {
        new CanvasProbeSpec("spark_bar", 36.0, 28.0),
        new CanvasProbeSpec("spark_bar2", 96.0, 30.0),
        new CanvasProbeSpec("spark_blank", 280.0, 28.0),
    };

    private BasisUIViews.CanvasNodeView findMatchingRefCanvas(
            BasisUIHost refHost, BasisUIViews.CanvasNodeView canvas) {
        if (refHost == null || canvas == null) {
            return null;
        }
        CharSequence desc = canvas.getContentDescription();
        String label = (desc != null) ? desc.toString() : "";
        BasisUIViews.NodeView byId = refHost.viewForId(canvas.viewId);
        if (byId instanceof BasisUIViews.CanvasNodeView) {
            CharSequence refDesc = byId.getContentDescription();
            if (label.equals(refDesc != null ? refDesc.toString() : "")) {
                return (BasisUIViews.CanvasNodeView) byId;
            }
        }
        BasisUIViews.NodeView byLabel = refHost.viewWithAccessibilityLabel(label);
        if (byLabel instanceof BasisUIViews.CanvasNodeView) {
            return (BasisUIViews.CanvasNodeView) byLabel;
        }
        return null;
    }

    private void appendNavCanvasViewPreorder(
            ViewGroup parent, BasisUIHost refHost, StringBuilder out, boolean[] first) {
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
            String labelStr = (desc != null) ? desc.toString() : "";
            BasisUIGeometry.appendJsonString(out, labelStr);
            boolean isolated =
                    v.getImportantForAccessibility()
                            == View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS;
            out.append(",\"a11y_isolated\":").append(isolated ? "true" : "false");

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
            if (v instanceof BasisUIViews.NavOverlayNodeView) {
                BasisUIViews.NavOverlayNodeView ov = (BasisUIViews.NavOverlayNodeView) v;
                int activePage = ov.hasNavOverlayProps ? ov.navActivePageViewId : 0;
                int txId = ov.hasNavOverlayProps ? ov.navTransactionId : 0;
                int nf = ov.hasNavOverlayProps ? ov.navFlags : 0;
                double prog = ov.hasNavOverlayProps ? ov.navProgress : 0.0;
                out.append(",\"nav_active_page_view_id\":").append(activePage)
                        .append(",\"nav_tx_id\":").append(txId)
                        .append(",\"nav_modal_a11y_isolate\":")
                        .append(
                                (nf & BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE) != 0
                                        ? "true"
                                        : "false")
                        .append(",\"nav_restore_focus\":")
                        .append(
                                (nf & BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS) != 0
                                        ? "true"
                                        : "false")
                        .append(",\"nav_sheet_open\":")
                        .append(
                                (nf & BasisUIGeometry.NAV_FLAG_SHEET_OPEN) != 0
                                        ? "true"
                                        : "false")
                        .append(",\"nav_progress\":");
                BasisUIGeometry.appendFixed2(out, prog);
                out.append(",\"nav_focus_restore_count\":").append(ov.focusRestoreCount);
            }
            if (v instanceof BasisUIViews.CanvasNodeView) {
                BasisUIViews.CanvasNodeView cv = (BasisUIViews.CanvasNodeView) v;
                int wPx = cv.hasBacking() ? cv.getBackingWidthPx() : 0;
                int hPx = cv.hasBacking() ? cv.getBackingHeightPx() : 0;
                int diffPx = -1;
                if (cv.hasBacking()) {
                    BasisUIViews.CanvasNodeView refCv = findMatchingRefCanvas(refHost, cv);
                    if (refCv != null && refCv.hasBacking()) {
                        diffPx = cv.diffPixelsAgainstCanvas(refCv);
                    }
                }
                out.append(",\"canvas_width_px\":").append(wPx)
                        .append(",\"canvas_height_px\":").append(hPx)
                        .append(",\"canvas_active_text_count\":").append(cv.getHeldTextCount())
                        .append(",\"canvas_frame_count\":").append(cv.canvasFrameCount)
                        .append(",\"canvas_full_redraw_count\":").append(cv.canvasFullRedrawCount)
                        .append(",\"canvas_ref_diff_pixels\":").append(diffPx)
                        .append(",\"canvas_a11y_nodes\":[");
                AccessibilityNodeProvider provider = cv.getAccessibilityNodeProvider();
                boolean firstNode = true;
                for (BasisUIViews.CanvasA11yNode node : cv.getCanvasA11yNodes()) {
                    if (!firstNode) {
                        out.append(',');
                    }
                    firstNode = false;
                    String liveLabel = node.label;
                    String liveValue = node.value;
                    if (provider != null) {
                        AccessibilityNodeInfo info =
                                provider.createAccessibilityNodeInfo(node.itemId);
                        if (info != null) {
                            CharSequence cd = info.getContentDescription();
                            CharSequence sd = info.getStateDescription();
                            if (cd != null) {
                                liveLabel = cd.toString();
                            }
                            if (sd != null) {
                                liveValue = sd.toString();
                            }
                            info.recycle();
                        }
                    }
                    out.append("{\"item_id\":").append(node.itemId).append(",\"role\":");
                    BasisUIGeometry.appendJsonString(
                            out, BasisUIGeometry.a11yRoleName(node.role));
                    out.append(",\"actions_mask\":").append(node.actionsMask)
                            .append(",\"frame\":{\"x\":");
                    BasisUIGeometry.appendFixed2(out, node.x);
                    out.append(",\"y\":");
                    BasisUIGeometry.appendFixed2(out, node.y);
                    out.append(",\"w\":");
                    BasisUIGeometry.appendFixed2(out, node.w);
                    out.append(",\"h\":");
                    BasisUIGeometry.appendFixed2(out, node.h);
                    out.append("},\"label\":");
                    BasisUIGeometry.appendJsonString(out, liveLabel);
                    out.append(",\"value\":");
                    BasisUIGeometry.appendJsonString(out, liveValue);
                    out.append('}');
                }
                out.append("],\"canvas_probes\":[");
                if (cv.hasBacking()) {
                    CanvasProbeSpec[] specs = null;
                    if ("Chart Canvas".equals(labelStr)) {
                        specs = CHART_CANVAS_PROBES;
                    } else if ("Mini Sparkline Canvas".equals(labelStr)) {
                        specs = SPARKLINE_CANVAS_PROBES;
                    }
                    if (specs != null) {
                        for (int j = 0; j < specs.length; j++) {
                            if (j > 0) {
                                out.append(',');
                            }
                            int rgba = cv.sampleLogicalRgba(specs[j].x, specs[j].y);
                            out.append("{\"name\":");
                            BasisUIGeometry.appendJsonString(out, specs[j].name);
                            out.append(",\"x\":");
                            BasisUIGeometry.appendFixed2(out, specs[j].x);
                            out.append(",\"y\":");
                            BasisUIGeometry.appendFixed2(out, specs[j].y);
                            out.append(",\"rgba\":");
                            BasisUIGeometry.appendRgbaHex(out, rgba);
                            out.append('}');
                        }
                    }
                }
                out.append(']');
            }
            out.append('}');

            appendNavCanvasViewPreorder(childContainer, refHost, out, first);
        }
    }

    public String navCanvasGoldenStepJson(
            String stepName,
            BasisUIHost refHost,
            boolean accepted,
            int layoutSolvesDelta,
            int textMeasuresDelta,
            int frameOps,
            int[] pointerArbitrations) {
        int[] poolStats = getPoolStats();
        int violations = poolStats[5] + poolStats[6];
        StringBuilder out = new StringBuilder(8192);
        out.append("{\"step_name\":");
        BasisUIGeometry.appendJsonString(out, stepName);
        out.append(",\"host_gen\":").append(hostGen)
                .append(",\"accepted\":").append(accepted ? "true" : "false")
                .append(",\"layout_solves_delta\":").append(layoutSolvesDelta)
                .append(",\"text_measures_delta\":").append(textMeasuresDelta)
                .append(",\"frame_ops\":").append(frameOps)
                .append(",\"active_views\":").append(viewsById.size())
                .append(",\"active_text_pool_entries\":").append(poolStats[1])
                .append(",\"pool_violations\":").append(violations)
                .append(",\"pointer_arbitrations\":[");
        if (pointerArbitrations != null) {
            for (int i = 0; i < pointerArbitrations.length; i++) {
                if (i > 0) {
                    out.append(',');
                }
                out.append(pointerArbitrations[i]);
            }
        }
        out.append("],\"haptic_count\":").append(hapticCount)
                .append(",\"last_haptic_seq\":").append(lastHapticSeq)
                .append(",\"last_haptic_kind\":");
        BasisUIGeometry.appendJsonString(
                out,
                hapticCount > 0 ? BasisUIGeometry.hapticKindName(lastHapticKind) : "None");
        out.append(",\"root_children\":[");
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
        appendNavCanvasViewPreorder(rootContainer, refHost, out, firstView);
        out.append("]}");
        return out.toString();
    }
}
