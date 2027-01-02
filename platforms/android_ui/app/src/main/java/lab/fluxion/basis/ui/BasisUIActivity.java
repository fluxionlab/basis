package lab.fluxion.basis.ui;

import android.app.Activity;
import android.content.res.Configuration;
import android.graphics.Insets;
import android.os.Build;
import android.os.Bundle;
import android.util.Log;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.window.BackEvent;
import android.window.OnBackAnimationCallback;
import android.window.OnBackInvokedCallback;
import android.window.OnBackInvokedDispatcher;

/**
 * Standalone Activity hosting the Phase 2 composable ViewCtx showcase root on Android Views.
 * Syncs safe area, IME keyboard inset, dynamic fontScale, dark mode, and Predictive Back.
 */
public final class BasisUIActivity extends Activity {
    private static final String LOG_TAG = "BasisUI";

    private static final class RetainedSession {
        final int instanceId;
        final BasisUIHost oldHost;
        final int nextHostGen;

        RetainedSession(int instanceId, BasisUIHost oldHost, int nextHostGen) {
            this.instanceId = instanceId;
            this.oldHost = oldHost;
            this.nextHostGen = nextHostGen;
        }
    }

    public FrameLayout screen;
    public BasisUIViews.RootContainerView rootContainer;
    public BasisUIHost uiHost;
    public int instanceId;
    public boolean mounted;

    private int hostGen = 1;
    private RetainedSession pendingRetained;
    private boolean retainedForConfigChange;
    private int configChangeReconnectCount;
    private boolean edgeToEdgeConfigured;
    private double lastWidth;
    private double lastHeight;
    private double lastScale = 1.0;
    private double lastSafeTop;
    private double lastSafeLeft;
    private double lastSafeBottom;
    private double lastSafeRight;
    private double lastKeyboardInset;
    private double lastFontScale = 1.0;
    private boolean lastDarkMode;
    private double pendingSafeTop;
    private double pendingSafeLeft;
    private double pendingSafeBottom;
    private double pendingSafeRight;
    private double pendingKeyboardInset;
    private Object predictiveBackCallback;
    private boolean predictiveBackRegistered;

    @Override
    @SuppressWarnings("deprecation")
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        Object retained = getLastNonConfigurationInstance();
        if (retained instanceof RetainedSession) {
            pendingRetained = (RetainedSession) retained;
        }
        if (getWindow() != null) {
            getWindow().setDecorFitsSystemWindows(false);
            getWindow().setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_NOTHING);
            edgeToEdgeConfigured = true;
        }
        screen = new FrameLayout(this);
        rootContainer = new BasisUIViews.RootContainerView(this);
        screen.addView(
                rootContainer,
                new FrameLayout.LayoutParams(
                        FrameLayout.LayoutParams.MATCH_PARENT,
                        FrameLayout.LayoutParams.MATCH_PARENT));
        setContentView(screen);
        rootContainer.requestFocus();

        screen.setOnApplyWindowInsetsListener((v, insets) -> {
            double density = Math.max(1.0, getResources().getDisplayMetrics().density);
            Insets sys = insets.getInsets(
                    WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            Insets ime = insets.getInsets(WindowInsets.Type.ime());
            pendingSafeTop = sys.top / density;
            pendingSafeLeft = sys.left / density;
            pendingSafeBottom = sys.bottom / density;
            pendingSafeRight = sys.right / density;
            pendingKeyboardInset = Math.max(0.0, ime.bottom / density);
            if (mounted) {
                syncEnvironmentNow();
            }
            return insets;
        });
        screen.requestApplyInsets();

        rootContainer.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> {
            if (!mounted) {
                mountIfNeeded();
            } else if ((r - l) != (or - ol) || (b - t) != (ob - ot)) {
                syncEnvironmentNow();
            }
        });

        int backMode = BasisUIGeometry.backDispatchModeForSdk(Build.VERSION.SDK_INT);
        if (Build.VERSION.SDK_INT >= 34 && backMode == BasisUIGeometry.BACK_MODE_ANIMATION_34) {
            OnBackAnimationCallback cb = new OnBackAnimationCallback() {
                private BasisUIViews.NavOverlayNodeView activeTarget;

                @Override
                public void onBackStarted(BackEvent backEvent) {
                    activeTarget = findInteractiveBackTarget(rootContainer);
                    if (activeTarget != null) {
                        activeTarget.beginInteractiveTransaction();
                        if (backEvent != null) {
                            activeTarget.updateInteractiveTransactionProgress(
                                    backEvent.getProgress());
                        }
                    }
                }

                @Override
                public void onBackProgressed(BackEvent backEvent) {
                    if (activeTarget != null && backEvent != null) {
                        activeTarget.updateInteractiveTransactionProgress(backEvent.getProgress());
                    }
                }

                @Override
                public void onBackCancelled() {
                    if (activeTarget != null) {
                        activeTarget.cancelInteractiveTransaction();
                        activeTarget = null;
                    }
                }

                @Override
                public void onBackInvoked() {
                    BasisUIViews.NavOverlayNodeView target =
                            (activeTarget != null)
                                    ? activeTarget
                                    : findInteractiveBackTarget(rootContainer);
                    activeTarget = null;
                    if (target instanceof BasisUIViews.NavStackNodeView) {
                        ((BasisUIViews.NavStackNodeView) target).onPredictiveBackInvoked();
                    } else if (target != null) {
                        if (target.getActiveGestureTransactionId() <= 0
                                && target.beginInteractiveTransaction() <= 0) {
                            return;
                        }
                        target.commitInteractiveTransaction();
                    }
                }
            };
            predictiveBackCallback = cb;
        } else if (Build.VERSION.SDK_INT == 33 && backMode == BasisUIGeometry.BACK_MODE_INVOKED_33) {
            OnBackInvokedCallback cb = () -> handleLegacyBackPressed();
            predictiveBackCallback = cb;
        }
    }

    public boolean isPredictiveBackRegistered() {
        return predictiveBackRegistered;
    }

    public boolean isEdgeToEdgeConfigured() {
        return edgeToEdgeConfigured;
    }

    public int getHostGen() {
        return hostGen;
    }

    public int getConfigChangeReconnectCount() {
        return configChangeReconnectCount;
    }

    /**
     * Handles system back press on API 30-33 (or direct legacy fallback): dismisses an open
     * BottomSheet or pops a non-root NavigationStack page and returns true; returns false at root
     * with no open overlay so the system can run default back navigation.
     */
    public boolean handleLegacyBackPressed() {
        if (!mounted || uiHost == null) {
            return false;
        }
        BasisUIViews.NavOverlayNodeView target = findInteractiveBackTarget(rootContainer);
        if (target == null) {
            return false;
        }
        if (target instanceof BasisUIViews.NavStackNodeView) {
            return ((BasisUIViews.NavStackNodeView) target).onPredictiveBackInvoked();
        }
        if (target.getActiveGestureTransactionId() <= 0
                && target.beginInteractiveTransaction() <= 0) {
            return false;
        }
        return target.commitInteractiveTransaction();
    }

    @Override
    @SuppressWarnings("deprecation")
    public void onBackPressed() {
        if (handleLegacyBackPressed()) {
            return;
        }
        super.onBackPressed();
    }

    public void syncPredictiveBackRegistration() {
        if (Build.VERSION.SDK_INT < 33
                || !(predictiveBackCallback instanceof OnBackInvokedCallback)) {
            return;
        }
        int action =
                BasisUIGeometry.computeBackRegistrationTransition(
                        Build.VERSION.SDK_INT,
                        true,
                        mounted,
                        uiHost != null,
                        mounted && uiHost != null && findInteractiveBackTarget(rootContainer) != null,
                        predictiveBackRegistered);
        if (action == BasisUIGeometry.BACK_REG_NOOP) {
            return;
        }
        OnBackInvokedCallback cb = (OnBackInvokedCallback) predictiveBackCallback;
        if (action == BasisUIGeometry.BACK_REG_REGISTER) {
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(
                    OnBackInvokedDispatcher.PRIORITY_DEFAULT, cb);
            predictiveBackRegistered = true;
        } else {
            getOnBackInvokedDispatcher().unregisterOnBackInvokedCallback(cb);
            predictiveBackRegistered = false;
        }
    }

    static BasisUIViews.NavOverlayNodeView findInteractiveBackTarget(ViewGroup root) {
        if (root == null) {
            return null;
        }
        if (root instanceof BasisUIViews.NodeView) {
            BasisUIViews.NodeView rootNode = (BasisUIViews.NodeView) root;
            if (rootNode.isA11yIsolated() || rootNode.isStyleHidden()) {
                return null;
            }
        }
        BasisUIViews.NavOverlayNodeView foundSheet = null;
        BasisUIViews.NavStackNodeView foundNav = null;
        for (int i = root.getChildCount() - 1; i >= 0; i--) {
            View child = root.getChildAt(i);
            if (child instanceof BasisUIViews.NodeView) {
                BasisUIViews.NodeView childNode = (BasisUIViews.NodeView) child;
                if (childNode.isA11yIsolated() || childNode.isStyleHidden()) {
                    continue;
                }
            }
            if (child instanceof BasisUIViews.ModalDialogNodeView) {
                BasisUIViews.ModalDialogNodeView modal = (BasisUIViews.ModalDialogNodeView) child;
                if (!modal.isModalOpen()) {
                    continue;
                }
                BasisUIViews.NavOverlayNodeView nestedInModal = findInteractiveBackTarget(modal);
                return (nestedInModal != null) ? nestedInModal : modal;
            }
            if (child instanceof BasisUIViews.BottomSheetNodeView) {
                BasisUIViews.BottomSheetNodeView sheet = (BasisUIViews.BottomSheetNodeView) child;
                if (!sheet.isSheetOpen()) {
                    continue;
                }
                BasisUIViews.NavOverlayNodeView nestedInSheet = findInteractiveBackTarget(sheet);
                if (nestedInSheet instanceof BasisUIViews.ModalDialogNodeView) {
                    return nestedInSheet;
                }
                if (foundSheet == null) {
                    foundSheet = (nestedInSheet != null) ? nestedInSheet : sheet;
                }
                continue;
            }
            if (child instanceof ViewGroup) {
                BasisUIViews.NavOverlayNodeView nested =
                        findInteractiveBackTarget((ViewGroup) child);
                if (nested instanceof BasisUIViews.ModalDialogNodeView) {
                    return nested;
                }
                if (nested instanceof BasisUIViews.BottomSheetNodeView && foundSheet == null) {
                    foundSheet = nested;
                }
                if (nested instanceof BasisUIViews.NavStackNodeView && foundNav == null) {
                    foundNav = (BasisUIViews.NavStackNodeView) nested;
                }
            }
            if (child instanceof BasisUIViews.NavStackNodeView && foundNav == null) {
                BasisUIViews.NavStackNodeView nav = (BasisUIViews.NavStackNodeView) child;
                if (nav.canPop()) {
                    foundNav = nav;
                }
            }
        }
        return (foundSheet != null) ? foundSheet : foundNav;
    }

    private boolean isDarkMode() {
        int night = getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK;
        return night == Configuration.UI_MODE_NIGHT_YES;
    }

    private double currentFontScale() {
        return BasisUIGeometry.clampFontScale(getResources().getConfiguration().fontScale);
    }

    public void mountIfNeeded() {
        if (mounted) {
            return;
        }
        int wPx = rootContainer.getWidth();
        int hPx = rootContainer.getHeight();
        if (wPx <= 0 || hPx <= 0) {
            return;
        }
        double density = Math.max(1.0, getResources().getDisplayMetrics().density);
        double w = wPx / density;
        double h = hPx / density;
        boolean dark = isDarkMode();
        double fs = currentFontScale();
        double kb = BasisUIGeometry.sanitizeNonNegDouble(pendingKeyboardInset);

        if (pendingRetained != null) {
            RetainedSession retained = pendingRetained;
            pendingRetained = null;
            int nextGen = Math.max(2, retained.nextHostGen);
            int inst = retained.instanceId;
            BasisUIHost oldHost = retained.oldHost;
            int reconnected =
                    oldHost.reconnectInstanceExt(
                            inst,
                            nextGen,
                            w,
                            h,
                            density,
                            dark,
                            pendingSafeTop,
                            pendingSafeLeft,
                            pendingSafeBottom,
                            pendingSafeRight,
                            kb,
                            fs);
            oldHost.destroyHost();
            if (reconnected == 1) {
                BasisUIHost newHost = new BasisUIHost(nextGen, 1, density, rootContainer);
                newHost.autoFlushInteractiveEvents = true;
                newHost.setActiveInstance(inst);
                newHost.setFrameCommitListener(this::syncPredictiveBackRegistration);
                hostGen = nextGen;
                uiHost = newHost;
                instanceId = inst;
                mounted = true;
                configChangeReconnectCount += 1;
                lastWidth = w;
                lastHeight = h;
                lastScale = density;
                lastSafeTop = pendingSafeTop;
                lastSafeLeft = pendingSafeLeft;
                lastSafeBottom = pendingSafeBottom;
                lastSafeRight = pendingSafeRight;
                lastKeyboardInset = kb;
                lastFontScale = fs;
                lastDarkMode = dark;
                newHost.tickInstance(inst);
                syncPredictiveBackRegistration();
                return;
            }
            // Fallback: clean up retained MoonBit instance before cold mount.
            BasisUIHost cleanupHost = new BasisUIHost(nextGen, 1, density, rootContainer);
            cleanupHost.disposeInstance(inst);
            cleanupHost.destroyHost();
        }

        hostGen = 1;
        BasisUIHost host = new BasisUIHost(hostGen, 1, density, rootContainer);
        host.autoFlushInteractiveEvents = true;
        int inst = host.mountDefaultRoot(
                w, h, dark, pendingSafeTop, pendingSafeLeft, pendingSafeBottom, pendingSafeRight);
        if (inst <= 0) {
            host.destroyHost();
            return;
        }
        host.setActiveInstance(inst);
        host.setFrameCommitListener(this::syncPredictiveBackRegistration);
        uiHost = host;
        instanceId = inst;
        mounted = true;
        lastWidth = w;
        lastHeight = h;
        lastScale = density;
        lastSafeTop = pendingSafeTop;
        lastSafeLeft = pendingSafeLeft;
        lastSafeBottom = pendingSafeBottom;
        lastSafeRight = pendingSafeRight;
        lastKeyboardInset = 0.0;
        lastFontScale = 1.0;
        lastDarkMode = dark;
        if (kb > 0.0 || Math.abs(fs - 1.0) > 0.001) {
            lastKeyboardInset = kb;
            lastFontScale = fs;
            host.enqueueEnvironment(
                    dark,
                    w,
                    h,
                    density,
                    pendingSafeTop,
                    pendingSafeLeft,
                    pendingSafeBottom,
                    pendingSafeRight,
                    kb,
                    fs,
                    inst);
        }
        host.tickInstance(inst);
        syncPredictiveBackRegistration();
        Log.i(
                LOG_TAG,
                "BASIS_UI_ANDROID_SMOKE mounted=1 views="
                        + host.getActiveViewCount()
                        + " instance="
                        + inst
                        + " accepted_frames="
                        + host.getAcceptedFrames());
    }

    public void syncEnvironmentNow() {
        if (!mounted || uiHost == null || instanceId <= 0) {
            return;
        }
        int wPx = rootContainer.getWidth();
        int hPx = rootContainer.getHeight();
        if (wPx <= 0 || hPx <= 0) {
            return;
        }
        double density = Math.max(1.0, getResources().getDisplayMetrics().density);
        double w = wPx / density;
        double h = hPx / density;
        boolean dark = isDarkMode();
        double kb = BasisUIGeometry.sanitizeNonNegDouble(pendingKeyboardInset);
        double fs = currentFontScale();
        if (Math.abs(w - lastWidth) < 0.01
                && Math.abs(h - lastHeight) < 0.01
                && Math.abs(density - lastScale) < 0.001
                && Math.abs(pendingSafeTop - lastSafeTop) < 0.01
                && Math.abs(pendingSafeLeft - lastSafeLeft) < 0.01
                && Math.abs(pendingSafeBottom - lastSafeBottom) < 0.01
                && Math.abs(pendingSafeRight - lastSafeRight) < 0.01
                && Math.abs(kb - lastKeyboardInset) < 0.01
                && Math.abs(fs - lastFontScale) < 0.001
                && dark == lastDarkMode) {
            return;
        }
        lastWidth = w;
        lastHeight = h;
        lastScale = density;
        lastSafeTop = pendingSafeTop;
        lastSafeLeft = pendingSafeLeft;
        lastSafeBottom = pendingSafeBottom;
        lastSafeRight = pendingSafeRight;
        lastKeyboardInset = kb;
        lastFontScale = fs;
        lastDarkMode = dark;
        uiHost.updateScale(density);
        uiHost.enqueueEnvironment(
                dark,
                w,
                h,
                density,
                pendingSafeTop,
                pendingSafeLeft,
                pendingSafeBottom,
                pendingSafeRight,
                kb,
                fs,
                instanceId);
        uiHost.tickInstance(instanceId);
    }

    @Override
    public void onConfigurationChanged(Configuration newConfig) {
        super.onConfigurationChanged(newConfig);
        syncEnvironmentNow();
    }

    @Override
    @SuppressWarnings("deprecation")
    public Object onRetainNonConfigurationInstance() {
        if (mounted && uiHost != null && instanceId > 0) {
            BasisUIHost oldHost = uiHost;
            int inst = instanceId;
            int nextGen = hostGen + 1;
            oldHost.detachForReconnect();
            mounted = false;
            instanceId = 0;
            uiHost = null;
            retainedForConfigChange = true;
            syncPredictiveBackRegistration();
            return new RetainedSession(inst, oldHost, nextGen);
        }
        if (pendingRetained != null) {
            RetainedSession passThrough = pendingRetained;
            pendingRetained = null;
            retainedForConfigChange = true;
            return passThrough;
        }
        return null;
    }

    public boolean closeHost() {
        boolean allClean = true;
        if (pendingRetained != null) {
            RetainedSession retained = pendingRetained;
            pendingRetained = null;
            int clean = retained.oldHost.disposeInstance(retained.instanceId);
            int leaked = retained.oldHost.destroyHost();
            allClean = (clean == 1 && leaked == 0);
        }
        if (!mounted || uiHost == null) {
            syncPredictiveBackRegistration();
            return allClean;
        }
        int inst = instanceId;
        BasisUIHost host = uiHost;
        host.setFrameCommitListener(null);
        mounted = false;
        instanceId = 0;
        uiHost = null;
        syncPredictiveBackRegistration();
        int clean = host.disposeInstance(inst);
        int leaked = host.destroyHost();
        return allClean && clean == 1 && leaked == 0;
    }

    @Override
    protected void onDestroy() {
        if (Build.VERSION.SDK_INT >= 33
                && predictiveBackRegistered
                && predictiveBackCallback instanceof OnBackInvokedCallback) {
            getOnBackInvokedDispatcher()
                    .unregisterOnBackInvokedCallback((OnBackInvokedCallback) predictiveBackCallback);
            predictiveBackRegistered = false;
        }
        predictiveBackCallback = null;
        if (retainedForConfigChange && isChangingConfigurations()) {
            mounted = false;
            instanceId = 0;
            uiHost = null;
        } else {
            closeHost();
        }
        super.onDestroy();
    }
}
