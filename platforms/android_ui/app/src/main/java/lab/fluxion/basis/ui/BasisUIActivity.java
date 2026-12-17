package lab.fluxion.basis.ui;

import android.app.Activity;
import android.content.res.Configuration;
import android.graphics.Insets;
import android.os.Build;
import android.os.Bundle;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.widget.FrameLayout;
import android.window.BackEvent;
import android.window.OnBackAnimationCallback;
import android.window.OnBackInvokedDispatcher;

/**
 * Standalone Activity hosting the Phase 2 composable ViewCtx showcase root on Android Views.
 * Syncs safe area, IME keyboard inset, dynamic fontScale, dark mode, and Predictive Back.
 */
public final class BasisUIActivity extends Activity {
    public FrameLayout screen;
    public BasisUIViews.RootContainerView rootContainer;
    public BasisUIHost uiHost;
    public int instanceId;
    public boolean mounted;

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
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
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

        rootContainer.addOnLayoutChangeListener((v, l, t, r, b, ol, ot, or, ob) -> {
            if (!mounted) {
                mountIfNeeded();
            } else if ((r - l) != (or - ol) || (b - t) != (ob - ot)) {
                syncEnvironmentNow();
            }
        });

        if (Build.VERSION.SDK_INT >= 34) {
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
                        if (target.getActiveGestureTransactionId() <= 0) {
                            target.beginInteractiveTransaction();
                        }
                        target.commitInteractiveTransaction();
                    }
                }
            };
            predictiveBackCallback = cb;
        }
    }

    public boolean isPredictiveBackRegistered() {
        return predictiveBackRegistered;
    }

    public void syncPredictiveBackRegistration() {
        if (Build.VERSION.SDK_INT < 34
                || !(predictiveBackCallback instanceof OnBackAnimationCallback)) {
            return;
        }
        boolean shouldRegister =
                mounted
                        && uiHost != null
                        && findInteractiveBackTarget(rootContainer) != null;
        if (shouldRegister == predictiveBackRegistered) {
            return;
        }
        OnBackAnimationCallback cb = (OnBackAnimationCallback) predictiveBackCallback;
        if (shouldRegister) {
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
        if (root instanceof BasisUIViews.NodeView
                && ((BasisUIViews.NodeView) root).isA11yIsolated()) {
            return null;
        }
        BasisUIViews.NavStackNodeView foundNav = null;
        for (int i = root.getChildCount() - 1; i >= 0; i--) {
            View child = root.getChildAt(i);
            if (child instanceof BasisUIViews.NodeView
                    && ((BasisUIViews.NodeView) child).isA11yIsolated()) {
                continue;
            }
            if (child instanceof BasisUIViews.BottomSheetNodeView) {
                BasisUIViews.BottomSheetNodeView sheet = (BasisUIViews.BottomSheetNodeView) child;
                if (!sheet.isSheetOpen()) {
                    continue;
                }
                BasisUIViews.NavOverlayNodeView nestedInSheet = findInteractiveBackTarget(sheet);
                return (nestedInSheet != null) ? nestedInSheet : sheet;
            }
            if (child instanceof ViewGroup) {
                BasisUIViews.NavOverlayNodeView nested =
                        findInteractiveBackTarget((ViewGroup) child);
                if (nested instanceof BasisUIViews.BottomSheetNodeView) {
                    return nested;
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
        return foundNav;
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

        BasisUIHost host = new BasisUIHost(1, 1, density, rootContainer);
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
        if (pendingKeyboardInset > 0.0 || Math.abs(fs - 1.0) > 0.001) {
            lastKeyboardInset = pendingKeyboardInset;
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
                    pendingKeyboardInset,
                    fs,
                    inst);
        }
        host.tickInstance(inst);
        syncPredictiveBackRegistration();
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

    public boolean closeHost() {
        if (!mounted || uiHost == null) {
            syncPredictiveBackRegistration();
            return true;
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
        return clean == 1 && leaked == 0;
    }

    @Override
    protected void onDestroy() {
        if (Build.VERSION.SDK_INT >= 34
                && predictiveBackRegistered
                && predictiveBackCallback instanceof OnBackAnimationCallback) {
            getOnBackInvokedDispatcher()
                    .unregisterOnBackInvokedCallback((OnBackAnimationCallback) predictiveBackCallback);
            predictiveBackRegistered = false;
        }
        predictiveBackCallback = null;
        closeHost();
        super.onDestroy();
    }
}
