package lab.fluxion.basis.ui;

import android.app.Activity;
import android.content.res.Configuration;
import android.graphics.Insets;
import android.os.Bundle;
import android.view.View;
import android.view.WindowInsets;
import android.widget.FrameLayout;

/**
 * Standalone Activity hosting the Phase 2 composable ViewCtx showcase root on Android Views.
 */
public final class BasisUIActivity extends Activity {
    public FrameLayout screen;
    public BasisUIViews.RootContainerView rootContainer;
    public BasisUIHost uiHost;
    public int instanceId;
    public boolean mounted;

    private double lastWidth;
    private double lastHeight;
    private double lastSafeTop;
    private double lastSafeLeft;
    private double lastSafeBottom;
    private double lastSafeRight;
    private boolean lastDarkMode;
    private double pendingSafeTop;
    private double pendingSafeLeft;
    private double pendingSafeBottom;
    private double pendingSafeRight;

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
            pendingSafeTop = sys.top / density;
            pendingSafeLeft = sys.left / density;
            pendingSafeBottom = sys.bottom / density;
            pendingSafeRight = sys.right / density;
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
    }

    private boolean isDarkMode() {
        int night = getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK;
        return night == Configuration.UI_MODE_NIGHT_YES;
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

        BasisUIHost host = new BasisUIHost(1, 1, density, rootContainer);
        host.autoFlushInteractiveEvents = true;
        int inst = host.mountShowcase(
                w, h, dark, pendingSafeTop, pendingSafeLeft, pendingSafeBottom, pendingSafeRight);
        if (inst <= 0) {
            host.destroyHost();
            return;
        }
        host.setActiveInstance(inst);
        uiHost = host;
        instanceId = inst;
        mounted = true;
        lastWidth = w;
        lastHeight = h;
        lastSafeTop = pendingSafeTop;
        lastSafeLeft = pendingSafeLeft;
        lastSafeBottom = pendingSafeBottom;
        lastSafeRight = pendingSafeRight;
        lastDarkMode = dark;
        host.tickInstance(inst);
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
        double density = uiHost.getScale();
        double w = wPx / density;
        double h = hPx / density;
        boolean dark = isDarkMode();
        if (Math.abs(w - lastWidth) < 0.01
                && Math.abs(h - lastHeight) < 0.01
                && Math.abs(pendingSafeTop - lastSafeTop) < 0.01
                && Math.abs(pendingSafeLeft - lastSafeLeft) < 0.01
                && Math.abs(pendingSafeBottom - lastSafeBottom) < 0.01
                && Math.abs(pendingSafeRight - lastSafeRight) < 0.01
                && dark == lastDarkMode) {
            return;
        }
        lastWidth = w;
        lastHeight = h;
        lastSafeTop = pendingSafeTop;
        lastSafeLeft = pendingSafeLeft;
        lastSafeBottom = pendingSafeBottom;
        lastSafeRight = pendingSafeRight;
        lastDarkMode = dark;
        uiHost.enqueueEnvironment(
                dark,
                w,
                h,
                density,
                pendingSafeTop,
                pendingSafeLeft,
                pendingSafeBottom,
                pendingSafeRight,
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
            return true;
        }
        int inst = instanceId;
        BasisUIHost host = uiHost;
        mounted = false;
        instanceId = 0;
        uiHost = null;
        int clean = host.disposeInstance(inst);
        int leaked = host.destroyHost();
        return clean == 1 && leaked == 0;
    }

    @Override
    protected void onDestroy() {
        closeHost();
        super.onDestroy();
    }
}
