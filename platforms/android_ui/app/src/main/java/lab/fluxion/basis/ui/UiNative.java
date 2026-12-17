package lab.fluxion.basis.ui;

/**
 * Portable JNI boundary for Phase 2 generic composable ViewCtx host (`libbasis_ui.so`).
 * All native declarations and abstract callbacks are checked 1:1 by scripts/check-ui-jni.py.
 */
abstract class UiNative {
    static {
        System.loadLibrary("basis_ui");
    }

    final native int nativeCreateHost(int hostGen, int poolStartId);
    final native int nativeDestroyHost(int hostHandle);
    final native int nativeSelectRoot(int rootKind);
    final native int nativeMount(int hostGen, double width, double height, double scale, int darkMode, double safeTop, double safeLeft, double safeBottom, double safeRight);
    final native int nativeTick(int hostHandle, int instance);
    final native int nativeReconnect(int hostHandle, int instance, int newHostGen, double width, double height, double scale, int darkMode, double safeTop, double safeLeft, double safeBottom, double safeRight);
    final native int nativeReconnectExt(int hostHandle, int instance, int newHostGen, double width, double height, double scale, int darkMode, double safeTop, double safeLeft, double safeBottom, double safeRight, double keyboardInset, double fontScale);
    final native int nativeDispose(int hostHandle, int instance);
    final native int nativeBindWake(int hostHandle, int instance);
    final native void nativeUnbindWake(int hostHandle, int instance);
    final native int nativeRequestFrame(int instance);
    static native int nativeRequestFrameForInstance(int instance);

    public static int requestFrameForInstance(int instance) {
        if (instance <= 0) {
            return 0;
        }
        return nativeRequestFrameForInstance(instance);
    }
    final native int nativeStat(int instance, int field);
    final native int nativeEnqueuePress(int hostHandle, int instance, int viewId);
    final native int nativeEnqueuePointer(int hostHandle, int instance, int viewId, int kind, double x, double y);
    final native int nativeEnqueueImageLoaded(int hostHandle, int instance, int viewId, int requestId, double width, double height);
    final native int nativeEnqueueImageFailed(int hostHandle, int instance, int viewId, int requestId);
    final native int nativeEnqueueEnvironment(int hostHandle, int instance, int darkMode, double width, double height, double scale, double safeTop, double safeLeft, double safeBottom, double safeRight, double keyboardInset, double fontScale);
    final native int nativeEnqueueScroll(int hostHandle, int instance, int viewId, double offsetX, double offsetY, double viewportW, double viewportH, int scrollFlags);
    final native int nativeEnqueueTextInputSnapshot(int hostHandle, int instance, int viewId, int version, String text, int selStart, int selEnd, int markedStart, int markedEnd, boolean focused);
    final native int nativeEnqueueTextInputFocus(int hostHandle, int instance, int viewId, boolean focused);
    final native int nativeEnqueueTextInputSubmit(int hostHandle, int instance, int viewId);
    final native int nativeEnqueueNavTransaction(int hostHandle, int instance, int viewId, int phase, int transactionId, double progress);
    final native int nativeEnqueueCanvasA11yAction(int hostHandle, int instance, int viewId, int action, int itemId);
    final native int nativeEnqueueCanvasBackingLost(int hostHandle, int instance, int viewId);
    final native int nativeCanvasPointer(int hostHandle, int instance, int viewId, int pointerId, int kind, double x, double y);
    final native int[] nativeComputeCanvasBackingSize(double logicalWidth, double logicalHeight, double scale);
    final native boolean nativeDecodeLocusWire(int hostHandle, int viewId, byte[] wire, int offset, int length, double scale, int backingW, int backingH);
    final native int nativeSubmitFrame(int hostHandle, byte[] frame);
    final native void nativeSetRejectNext(int hostHandle, boolean reject);
    final native int nativeMeasureDirect(int hostHandle, String text, double fontSize, boolean hasMaxWidth, double maxWidth);
    final native void nativeReleaseLayout(int hostHandle, int shapedTextId);
    final native int nativeViewAcquire(int hostHandle, int shapedTextId);
    final native int nativeViewRetire(int hostHandle, int shapedTextId);
    final native boolean nativeBeginDrawFlight(int hostHandle, int shapedTextId);
    final native void nativeEndDrawFlight(int hostHandle, int shapedTextId);
    final native int nativeAcquireDrawTicket(int hostHandle, int[] shapedTextIds);
    final native int nativeFinishDrawTicket(int hostHandle, int ticketId);
    final native int[] nativePoolStats(int hostHandle);
    final native int[] nativePoolHolders(int hostHandle, int shapedTextId);
    final native int[] nativeJniDiagnostics();
    final native boolean nativeVerifyBorrowEnqueue(int hostHandle, int instance, int viewId);

    abstract double[] onMeasure(int shapedTextId, String text, double fontSize, boolean hasMaxWidth, double maxWidth, int fontWeight, int textAlign, int maxLines, int ellipsis);
    abstract void onPhysicalDestroy(int shapedTextId);
    abstract boolean onApplyFrame(byte[] frame);
    abstract void onDecodedLocusFrame(int viewId, int[] damagePx, int[] cmdInts, double[] cmdDoubles);
    abstract void onWake(int instance);
}
