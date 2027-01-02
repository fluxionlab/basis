package lab.fluxion.basis.ui;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Matrix;
import android.graphics.Outline;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffColorFilter;
import android.graphics.Rect;
import android.graphics.RectF;
import android.os.Bundle;
import android.os.IBinder;
import android.os.SystemClock;
import android.text.Editable;
import android.text.InputType;
import android.text.NoCopySpan;
import android.text.SpanWatcher;
import android.text.Spannable;
import android.text.Spanned;
import android.text.method.PasswordTransformationMethod;
import android.text.method.SingleLineTransformationMethod;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.VelocityTracker;
import android.view.View;
import android.view.ViewConfiguration;
import android.view.ViewGroup;
import android.view.ViewOutlineProvider;
import android.view.ViewParent;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityNodeProvider;
import android.view.autofill.AutofillValue;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputConnectionWrapper;
import android.view.inputmethod.InputMethodManager;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.ScrollView;

import java.lang.ref.WeakReference;
import java.lang.reflect.Proxy;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.WeakHashMap;

/**
 * Custom exact-layout Android ViewGroup hierarchy for all 15 Phase 2 view kinds:
 * Column, Row, Stack, Box, Text, Button, Image, ScrollView, TextField, MultilineTextField,
 * NavigationStack, BottomSheet, CanvasView, ModalDialog, and Pressable.
 */
public final class BasisUIViews {
    private BasisUIViews() {}

    private static boolean hasAnyHitSlopInSubtree(View view) {
        if (view == null || view.getVisibility() != View.VISIBLE) {
            return false;
        }
        if (view instanceof NodeView) {
            NodeView nv = (NodeView) view;
            if (nv.isA11yIsolated() || nv.isStyleHidden() || nv.isOverlayHidden()) {
                return false;
            }
            if (nv.hasHitSlop()) {
                return true;
            }
        }
        if (view instanceof ViewGroup) {
            ViewGroup vg = (ViewGroup) view;
            for (int i = 0; i < vg.getChildCount(); i++) {
                if (hasAnyHitSlopInSubtree(vg.getChildAt(i))) {
                    return true;
                }
            }
        }
        return false;
    }

    private static boolean canChildReceiveTouchPoint(
            ViewGroup parent, View child, float parentX, float parentY) {
        if (child == null || child.getVisibility() != View.VISIBLE) {
            return false;
        }
        if (child instanceof NodeView) {
            NodeView nv = (NodeView) child;
            if (nv.isA11yIsolated() || nv.isStyleHidden() || nv.isOverlayHidden()) {
                return false;
            }
        }
        float childX = parentX + parent.getScrollX() - child.getLeft() - child.getTranslationX();
        float childY = parentY + parent.getScrollY() - child.getTop() - child.getTranslationY();
        if (childX >= 0f
                && childX < (float) child.getWidth()
                && childY >= 0f
                && childY < (float) child.getHeight()) {
            return true;
        }
        if (child instanceof NodeView) {
            NodeView nv = (NodeView) child;
            if (nv.isPointInEffectiveHitBounds(childX, childY)) {
                return true;
            }
            if (nv.isClipsToBounds() || nv instanceof ScrollNodeView) {
                return false;
            }
            for (int i = nv.getChildCount() - 1; i >= 0; i--) {
                if (canChildReceiveTouchPoint(nv, nv.getChildAt(i), childX, childY)) {
                    return true;
                }
            }
            return false;
        }
        if (child instanceof ViewGroup && !(child instanceof ScrollView)) {
            ViewGroup vg = (ViewGroup) child;
            for (int i = vg.getChildCount() - 1; i >= 0; i--) {
                if (canChildReceiveTouchPoint(vg, vg.getChildAt(i), childX, childY)) {
                    return true;
                }
            }
        }
        return false;
    }

    private static boolean dispatchTransformedToChild(
            ViewGroup parent, View child, MotionEvent ev) {
        if (child == null || ev == null) {
            return false;
        }
        float offsetX = (float) (parent.getScrollX() - child.getLeft()) - child.getTranslationX();
        float offsetY = (float) (parent.getScrollY() - child.getTop()) - child.getTranslationY();
        MotionEvent transformed = MotionEvent.obtain(ev);
        transformed.offsetLocation(offsetX, offsetY);
        try {
            return child.dispatchTouchEvent(transformed);
        } finally {
            transformed.recycle();
        }
    }

    private static void dispatchCancelToChild(
            ViewGroup parent, View child, MotionEvent ev) {
        if (child == null) {
            return;
        }
        long now = (ev != null) ? ev.getEventTime() : SystemClock.uptimeMillis();
        long downTime = (ev != null) ? ev.getDownTime() : now;
        float x = (ev != null) ? ev.getX() : 0f;
        float y = (ev != null) ? ev.getY() : 0f;
        MotionEvent cancel = MotionEvent.obtain(downTime, now, MotionEvent.ACTION_CANCEL, x, y, 0);
        try {
            dispatchTransformedToChild(parent, child, cancel);
        } finally {
            cancel.recycle();
        }
    }

    public interface HostSink {
        boolean drawShapedText(
                int shapedTextId,
                Canvas canvas,
                int widthPx,
                int heightPx,
                int textArgb,
                boolean centered);

        boolean drawCanvasShapedText(
                int shapedTextId,
                Canvas canvas,
                float x,
                float y,
                float w,
                float h,
                int textArgb,
                double targetScale);

        boolean dispatchPress(int viewId);

        boolean dispatchPointer(int kind, int viewId, double logicalX, double logicalY);

        boolean dispatchScroll(
                int viewId,
                double offsetX,
                double offsetY,
                double viewportW,
                double viewportH,
                boolean dragging,
                boolean decelerating);

        void noteTextInputDirty(EditTextNodeView inputView);

        boolean dispatchTextInputSnapshot(
                int viewId,
                int version,
                String text,
                int selStart,
                int selEnd,
                int markedStart,
                int markedEnd,
                boolean focused);

        boolean dispatchTextInputFocus(int viewId, boolean focused);

        boolean dispatchTextInputSubmit(int viewId);

        Bitmap getRegisteredImageBitmap(int imageId);

        boolean dispatchNavTransaction(int viewId, int phase, int transactionId, double progress);

        int nextNavTransactionId(int viewId);

        void noteObservedNavTransactionId(int viewId, int transactionId);

        int dispatchCanvasPointer(
                int viewId, int pointerId, int kind, double logicalX, double logicalY);

        boolean dispatchCanvasA11yAction(int viewId, int action, int itemId);

        boolean dispatchCanvasBackingLost(int viewId);

        int[] computeCanvasBackingSize(double logicalWidth, double logicalHeight, double scale);

        boolean decodeLocusWire(
                int viewId,
                byte[] frameBytes,
                int wireOffset,
                int wireLen,
                double scale,
                int backingW,
                int backingH);

        void noteCanvasBackingAllocated();

        void noteCanvasBackingReleased();

        void onEditTextRequestLayout();

        void onEditTextMeasure();

        void focusFallbackContainer();

        boolean hasActiveInstance();

        boolean isApplyingDownlinkFrame();

        double getScale();
    }

    /**
     * Exact-layout root container placing top-level NodeView children at their solved pixel frames.
     */
    public static final class RootContainerView extends ViewGroup {
        private View hitSlopTouchTarget;

        public RootContainerView(Context context) {
            super(context);
            setWillNotDraw(true);
            setClipChildren(false);
            // Prevent Android automatic initial focus search from focusing the first EditText on mount.
            setFocusableInTouchMode(true);
            setDescendantFocusability(FOCUS_BEFORE_DESCENDANTS);
        }

        private static boolean isInsideEditTextNode(View view) {
            View cur = view;
            while (cur != null) {
                if (cur instanceof EditTextNodeView || cur instanceof EditText) {
                    return true;
                }
                ViewParent parent = cur.getParent();
                cur = (parent instanceof View) ? (View) parent : null;
            }
            return false;
        }

        private static boolean isPointInsideProtectedKeyboardView(
                ViewGroup parent, float x, float y) {
            for (int i = parent.getChildCount() - 1; i >= 0; i--) {
                View child = parent.getChildAt(i);
                if (child == null || child.getVisibility() != View.VISIBLE) {
                    continue;
                }
                if (child instanceof NodeView) {
                    NodeView nv = (NodeView) child;
                    if (nv.isA11yIsolated() || nv.isStyleHidden() || nv.isOverlayHidden()) {
                        continue;
                    }
                }
                float childX = x + parent.getScrollX() - child.getLeft() - child.getTranslationX();
                float childY = y + parent.getScrollY() - child.getTop() - child.getTranslationY();
                boolean inBounds =
                        childX >= 0f
                                && childX < child.getWidth()
                                && childY >= 0f
                                && childY < child.getHeight();
                if (child instanceof EditTextNodeView
                        || child instanceof EditText
                        || child instanceof ButtonNodeView
                        || child instanceof PressableNodeView) {
                    boolean hit =
                            (child instanceof NodeView)
                                    ? ((NodeView) child).isPointInEffectiveHitBounds(childX, childY)
                                    : inBounds;
                    if (hit) {
                        return true;
                    }
                    if (!(child instanceof PressableNodeView)) {
                        continue;
                    }
                }
                if (child instanceof ViewGroup) {
                    boolean clips =
                            child instanceof ScrollNodeView
                                    || child instanceof ScrollView
                                    || (child instanceof NodeView
                                            && ((NodeView) child).isClipsToBounds());
                    if (!inBounds && clips) {
                        continue;
                    }
                    if (isPointInsideProtectedKeyboardView((ViewGroup) child, childX, childY)) {
                        return true;
                    }
                    if (inBounds
                            && child instanceof NodeView
                            && (((NodeView) child).isPointerEventsEnabled()
                                    || ((NodeView) child).isBlocksPointerEvents()
                                    || ((NodeView) child).handlesOwnTouchEvents())) {
                        return false;
                    }
                }
            }
            return false;
        }

        private void hideSoftKeyboard(View focusedView) {
            Context ctx = getContext();
            if (ctx == null) {
                return;
            }
            Object service = ctx.getSystemService(Context.INPUT_METHOD_SERVICE);
            if (!(service instanceof InputMethodManager)) {
                return;
            }
            IBinder token = (focusedView != null) ? focusedView.getWindowToken() : null;
            if (token == null) {
                token = getWindowToken();
            }
            if (token != null) {
                ((InputMethodManager) service).hideSoftInputFromWindow(token, 0);
            }
        }

        @Override
        public boolean dispatchTouchEvent(MotionEvent ev) {
            if (ev != null && ev.getActionMasked() == MotionEvent.ACTION_DOWN) {
                hitSlopTouchTarget = null;
                View focused = findFocus();
                if (focused != null
                        && isInsideEditTextNode(focused)
                        && !isPointInsideProtectedKeyboardView(this, ev.getX(), ev.getY())) {
                    hideSoftKeyboard(focused);
                    requestFocus();
                    if (focused.isFocused()) {
                        focused.clearFocus();
                    }
                }
            }
            if (ev != null) {
                int action = ev.getActionMasked();
                if (hitSlopTouchTarget != null) {
                    View target = hitSlopTouchTarget;
                    if (target.getParent() != this) {
                        hitSlopTouchTarget = null;
                        return false;
                    }
                    boolean handled = dispatchTransformedToChild(this, target, ev);
                    if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                        hitSlopTouchTarget = null;
                    }
                    return handled;
                }
                if (action == MotionEvent.ACTION_DOWN && hasAnyHitSlopInSubtree(this)) {
                    for (int i = getChildCount() - 1; i >= 0; i--) {
                        View child = getChildAt(i);
                        if (canChildReceiveTouchPoint(this, child, ev.getX(), ev.getY())) {
                            if (dispatchTransformedToChild(this, child, ev)) {
                                hitSlopTouchTarget = child;
                                return true;
                            }
                        }
                    }
                    return false;
                }
            }
            return super.dispatchTouchEvent(ev);
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            int w = MeasureSpec.getSize(widthMeasureSpec);
            int h = MeasureSpec.getSize(heightMeasureSpec);
            for (int i = 0; i < getChildCount(); i++) {
                View child = getChildAt(i);
                if (child instanceof NodeView) {
                    NodeView nv = (NodeView) child;
                    nv.measure(
                            MeasureSpec.makeMeasureSpec(nv.pixelWidth(), MeasureSpec.EXACTLY),
                            MeasureSpec.makeMeasureSpec(nv.pixelHeight(), MeasureSpec.EXACTLY));
                }
            }
            setMeasuredDimension(w, h);
        }

        @Override
        protected void onLayout(boolean changed, int l, int t, int r, int b) {
            for (int i = 0; i < getChildCount(); i++) {
                View child = getChildAt(i);
                if (child instanceof NodeView) {
                    NodeView nv = (NodeView) child;
                    nv.layout(nv.pixelLeft(), nv.pixelTop(), nv.pixelRight(), nv.pixelBottom());
                }
            }
        }
    }

    /**
     * Base custom ViewGroup for all 10 view kinds with exact child positioning,
     * unified getChildContainer() nesting, box rendering, and Android accessibility role mapping.
     */
    public static class NodeView extends ViewGroup {
        public final int viewId;
        public final int viewKind;
        public int parentViewId = -1;

        protected HostSink hostSink;
        protected boolean hasAppliedFrame;
        protected double logicalX;
        protected double logicalY;
        protected double logicalW;
        protected double logicalH;
        protected int pixelLeft;
        protected int pixelTop;
        protected int pixelRight;
        protected int pixelBottom;

        protected int bgArgb = 0;
        protected int borderArgb = 0;
        protected double lastBorderWidthLogical = 0.0;
        protected double lastCornerRadiusLogical = 0.0;
        protected float borderWidthPx = 0f;
        protected float cornerRadiusPx = 0f;
        protected int a11yRole = BasisUIGeometry.A11Y_NONE;
        protected String a11yLabel = "";
        protected String testId = "";
        protected boolean hasAppliedBoxStyle;
        protected boolean a11yIsolated;
        protected boolean styleHidden;
        protected boolean overlayHidden;
        protected boolean pointerEventsEnabled;
        protected boolean blocksPointerEvents;
        protected boolean clipsToBounds;
        protected boolean disabled;
        protected float baseOpacity = 1.0f;
        protected double pressedOpacity = 1.0;
        protected double hitSlopTopLogical;
        protected double hitSlopLeftLogical;
        protected double hitSlopBottomLogical;
        protected double hitSlopRightLogical;
        protected float hitSlopTopPx;
        protected float hitSlopLeftPx;
        protected float hitSlopBottomPx;
        protected float hitSlopRightPx;

        private View hitSlopTouchTarget;
        private boolean selfHandlingHitSlop;
        private boolean disallowInterceptHitSlop;

        private final Paint fillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF drawRect = new RectF();
        private final Path clipPath = new Path();
        private ViewOutlineProvider clipOutlineProvider;

        public NodeView(Context context, int viewId, int viewKind, HostSink sink) {
            super(context);
            this.viewId = viewId;
            this.viewKind = viewKind;
            this.hostSink = sink;
            setWillNotDraw(false);
            setClipChildren(false);
            fillPaint.setStyle(Paint.Style.FILL);
            strokePaint.setStyle(Paint.Style.STROKE);
            setAccessibilityDelegate(new AccessibilityDelegate() {
                @Override
                public void onInitializeAccessibilityNodeInfo(
                        View host, AccessibilityNodeInfo info) {
                    super.onInitializeAccessibilityNodeInfo(host, info);
                    switch (a11yRole) {
                        case BasisUIGeometry.A11Y_GROUP:
                        case BasisUIGeometry.A11Y_SHEET:
                            info.setClassName("android.view.ViewGroup");
                            break;
                        case BasisUIGeometry.A11Y_DIALOG:
                            info.setClassName("android.app.Dialog");
                            break;
                        case BasisUIGeometry.A11Y_ALERT:
                            info.setClassName("android.app.AlertDialog");
                            break;
                        case BasisUIGeometry.A11Y_TEXT:
                            info.setClassName("android.widget.TextView");
                            break;
                        case BasisUIGeometry.A11Y_BUTTON:
                            info.setClassName("android.widget.Button");
                            break;
                        case BasisUIGeometry.A11Y_IMAGE:
                            info.setClassName("android.widget.ImageView");
                            break;
                        case BasisUIGeometry.A11Y_HEADER:
                            info.setHeading(true);
                            break;
                        case BasisUIGeometry.A11Y_TEXT_FIELD:
                            info.setClassName("android.widget.EditText");
                            break;
                        case BasisUIGeometry.A11Y_SCROLL_AREA:
                            info.setClassName("android.widget.ScrollView");
                            info.setScrollable(true);
                            break;
                        case BasisUIGeometry.A11Y_CANVAS:
                            info.setClassName("android.view.View");
                            break;
                        case BasisUIGeometry.A11Y_ADJUSTABLE:
                            info.setClassName("android.widget.SeekBar");
                            break;
                        default:
                            break;
                    }
                    info.setEnabled(!disabled);
                    if (testId != null && !testId.isEmpty()) {
                        info.setViewIdResourceName("basis:id/" + testId);
                    } else {
                        info.setViewIdResourceName(null);
                    }
                }
            });
        }

        public boolean isA11yIsolated() {
            return a11yIsolated;
        }

        public boolean isStyleHidden() {
            return styleHidden;
        }

        public boolean isOverlayHidden() {
            return overlayHidden;
        }

        public boolean isDisabled() {
            return disabled;
        }

        public boolean isBlocksPointerEvents() {
            return blocksPointerEvents;
        }

        public float getBaseOpacity() {
            return baseOpacity;
        }

        public double getPressedOpacity() {
            return pressedOpacity;
        }

        public String getTestId() {
            return testId;
        }

        public float getHitSlopTopPx() {
            return hitSlopTopPx;
        }

        public float getHitSlopLeftPx() {
            return hitSlopLeftPx;
        }

        public float getHitSlopBottomPx() {
            return hitSlopBottomPx;
        }

        public float getHitSlopRightPx() {
            return hitSlopRightPx;
        }

        public boolean hasHitSlop() {
            return hitSlopTopPx > 0f
                    || hitSlopLeftPx > 0f
                    || hitSlopBottomPx > 0f
                    || hitSlopRightPx > 0f;
        }

        public boolean isPointInEffectiveHitBounds(float localX, float localY) {
            return localX >= -hitSlopLeftPx
                    && localX < (float) getWidth() + hitSlopRightPx
                    && localY >= -hitSlopTopPx
                    && localY < (float) getHeight() + hitSlopBottomPx;
        }

        /**
         * Single authoritative sink for NodeView visibility and accessibility importance.
         * No caller outside this method may directly mutate NodeView visibility or
         * importantForAccessibility.
         */
        protected void syncEffectiveVisibilityAndA11y() {
            if (styleHidden) {
                setVisibility(View.GONE);
            } else if (overlayHidden) {
                setVisibility(View.INVISIBLE);
            } else {
                setVisibility(View.VISIBLE);
            }
            boolean hideA11y = styleHidden || a11yIsolated;
            if (hideA11y) {
                setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
                setDescendantFocusability(FOCUS_BLOCK_DESCENDANTS);
            } else {
                setDescendantFocusability(FOCUS_AFTER_DESCENDANTS);
                if (hasAppliedBoxStyle) {
                    boolean accessible =
                            a11yRole != BasisUIGeometry.A11Y_NONE
                                    || (a11yLabel != null && !a11yLabel.isEmpty());
                    setImportantForAccessibility(
                            accessible
                                    ? IMPORTANT_FOR_ACCESSIBILITY_YES
                                    : IMPORTANT_FOR_ACCESSIBILITY_NO);
                } else {
                    setImportantForAccessibility(IMPORTANT_FOR_ACCESSIBILITY_YES);
                }
            }
        }

        public void syncEffectiveOpacity() {
            setAlpha(baseOpacity);
        }

        protected void onInteractiveStateChanged() {
            syncEffectiveOpacity();
        }

        public void setA11yIsolated(boolean isolated) {
            boolean wasIsolated = this.a11yIsolated;
            this.a11yIsolated = isolated;
            if (!wasIsolated && isolated) {
                releaseNativeFocusForIsolationInSubtree(this);
            }
            syncEffectiveVisibilityAndA11y();
            onInteractiveStateChanged();
        }

        public void setStyleHidden(boolean hidden) {
            boolean wasHidden = this.styleHidden;
            this.styleHidden = hidden;
            if (!wasHidden && hidden) {
                releaseNativeFocusForIsolationInSubtree(this);
            }
            syncEffectiveVisibilityAndA11y();
            onInteractiveStateChanged();
        }

        public void setOverlayHidden(boolean hidden) {
            this.overlayHidden = hidden;
            syncEffectiveVisibilityAndA11y();
            onInteractiveStateChanged();
        }

        public void setDisabled(boolean disabled) {
            this.disabled = disabled;
            setEnabled(!disabled);
            onInteractiveStateChanged();
        }

        @Override
        public void requestDisallowInterceptTouchEvent(boolean disallowIntercept) {
            this.disallowInterceptHitSlop = disallowIntercept;
            super.requestDisallowInterceptTouchEvent(disallowIntercept);
        }

        @Override
        public boolean dispatchTouchEvent(MotionEvent ev) {
            if (ev == null || a11yIsolated || styleHidden || overlayHidden) {
                if (hitSlopTouchTarget != null) {
                    dispatchCancelToChild(this, hitSlopTouchTarget, ev);
                    hitSlopTouchTarget = null;
                }
                selfHandlingHitSlop = false;
                return false;
            }
            int action = ev.getActionMasked();
            if (action == MotionEvent.ACTION_DOWN) {
                hitSlopTouchTarget = null;
                selfHandlingHitSlop = false;
                disallowInterceptHitSlop = false;
            }
            if (hitSlopTouchTarget != null) {
                View target = hitSlopTouchTarget;
                if (target.getParent() != this) {
                    hitSlopTouchTarget = null;
                    return false;
                }
                boolean intercepted =
                        !disallowInterceptHitSlop
                                && action != MotionEvent.ACTION_CANCEL
                                && onInterceptTouchEvent(ev);
                if (intercepted) {
                    dispatchCancelToChild(this, target, ev);
                    hitSlopTouchTarget = null;
                    selfHandlingHitSlop = true;
                    boolean handled = onTouchEvent(ev);
                    if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                        selfHandlingHitSlop = false;
                    }
                    return handled;
                }
                boolean handled = dispatchTransformedToChild(this, target, ev);
                if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                    hitSlopTouchTarget = null;
                }
                return handled;
            }
            if (selfHandlingHitSlop) {
                boolean handled = onTouchEvent(ev);
                if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                    selfHandlingHitSlop = false;
                }
                return handled;
            }
            if (action == MotionEvent.ACTION_DOWN && hasAnyHitSlopInSubtree(this)) {
                boolean inOwnBounds =
                        ev.getX() >= 0f
                                && ev.getX() < (float) getWidth()
                                && ev.getY() >= 0f
                                && ev.getY() < (float) getHeight();
                boolean canCheckChildren = inOwnBounds || !clipsToBounds;
                boolean intercepted = onInterceptTouchEvent(ev);
                if (!intercepted && canCheckChildren && getChildCount() > 0) {
                    for (int i = getChildCount() - 1; i >= 0; i--) {
                        View child = getChildAt(i);
                        if (canChildReceiveTouchPoint(this, child, ev.getX(), ev.getY())) {
                            if (dispatchTransformedToChild(this, child, ev)) {
                                hitSlopTouchTarget = child;
                                return true;
                            }
                        }
                    }
                }
                if (isPointInEffectiveHitBounds(ev.getX(), ev.getY())) {
                    boolean handled = onTouchEvent(ev);
                    if (handled) {
                        selfHandlingHitSlop = true;
                    }
                    return handled;
                }
                return false;
            }
            return super.dispatchTouchEvent(ev);
        }

        /**
         * Unified child container for arbitrary-depth nesting (InsertChild, RemoveChild,
         * ReorderChildren, and golden snapshot traversal). Regular containers return `this`;
         * ScrollNodeView returns its internal exact-layout ContentViewGroup.
         */
        public ViewGroup getChildContainer() {
            return this;
        }

        public int pixelLeft() {
            return pixelLeft;
        }

        public int pixelTop() {
            return pixelTop;
        }

        public int pixelRight() {
            return pixelRight;
        }

        public int pixelBottom() {
            return pixelBottom;
        }

        public int pixelWidth() {
            return Math.max(0, pixelRight - pixelLeft);
        }

        public int pixelHeight() {
            return Math.max(0, pixelBottom - pixelTop);
        }

        public int getBgArgb() {
            return bgArgb;
        }

        public int getBorderArgb() {
            return borderArgb;
        }

        public float getBorderWidthPx() {
            return borderWidthPx;
        }

        public float getCornerRadiusPx() {
            return cornerRadiusPx;
        }

        public int getA11yRole() {
            return a11yRole;
        }

        public boolean isPointerEventsEnabled() {
            return pointerEventsEnabled;
        }

        public boolean isClipsToBounds() {
            return clipsToBounds;
        }

        protected boolean isContainerKind() {
            return viewKind == BasisUIGeometry.VIEW_COLUMN
                    || viewKind == BasisUIGeometry.VIEW_ROW
                    || viewKind == BasisUIGeometry.VIEW_STACK
                    || viewKind == BasisUIGeometry.VIEW_BOX
                    || viewKind == BasisUIGeometry.VIEW_PRESSABLE;
        }

        private void syncContainerClipping() {
            if (!isContainerKind()) {
                return;
            }
            setClipChildren(clipsToBounds);
            setClipToPadding(clipsToBounds);
            if (clipsToBounds) {
                if (clipOutlineProvider == null) {
                    clipOutlineProvider = new ViewOutlineProvider() {
                        @Override
                        public void getOutline(View view, Outline outline) {
                            int w = view.getWidth();
                            int h = view.getHeight();
                            if (w <= 0 || h <= 0) {
                                outline.setEmpty();
                                return;
                            }
                            float maxR = Math.min(w, h) * 0.5f;
                            float r = Math.max(0f, Math.min(cornerRadiusPx, maxR));
                            if (r > 0f) {
                                outline.setRoundRect(0, 0, w, h, r);
                            } else {
                                outline.setRect(0, 0, w, h);
                            }
                        }
                    };
                }
                setOutlineProvider(clipOutlineProvider);
                setClipToOutline(true);
                invalidateOutline();
            } else {
                setClipToOutline(false);
                setOutlineProvider(ViewOutlineProvider.BACKGROUND);
            }
        }

        protected boolean handlesOwnTouchEvents() {
            return false;
        }

        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if ((!pointerEventsEnabled && !blocksPointerEvents) || handlesOwnTouchEvents()) {
                return super.onTouchEvent(event);
            }
            if (pointerEventsEnabled && hostSink != null && event != null) {
                double scale = hostSink.getScale();
                double lx = BasisUIGeometry.pixelToLogical(Math.round(event.getX()), scale);
                double ly = BasisUIGeometry.pixelToLogical(Math.round(event.getY()), scale);
                int action = event.getActionMasked();
                if (action == MotionEvent.ACTION_DOWN) {
                    hostSink.dispatchPointer(
                            BasisUIGeometry.UPLINK_POINTER_DOWN, viewId, lx, ly);
                } else if (action == MotionEvent.ACTION_UP) {
                    hostSink.dispatchPointer(
                            BasisUIGeometry.UPLINK_POINTER_UP, viewId, lx, ly);
                } else if (action == MotionEvent.ACTION_CANCEL) {
                    hostSink.dispatchPointer(
                            BasisUIGeometry.UPLINK_POINTER_CANCEL, viewId, lx, ly);
                }
            }
            return true;
        }

        /**
         * Updates snapped pixel bounds. Only marks dirty / calls requestLayout() when the
         * snapped pixel rectangle actually changed.
         */
        public boolean applyLayoutFrame(
                double x, double y, double width, double height, double scale) {
            this.logicalX = x;
            this.logicalY = y;
            this.logicalW = width;
            this.logicalH = height;
            int l = BasisUIGeometry.snapPixels(x, scale);
            int t = BasisUIGeometry.snapPixels(y, scale);
            int r = BasisUIGeometry.snapPixels(x + width, scale);
            int b = BasisUIGeometry.snapPixels(y + height, scale);
            if (hasAppliedFrame
                    && l == this.pixelLeft
                    && t == this.pixelTop
                    && r == this.pixelRight
                    && b == this.pixelBottom) {
                return false;
            }
            this.hasAppliedFrame = true;
            this.pixelLeft = l;
            this.pixelTop = t;
            this.pixelRight = r;
            this.pixelBottom = b;
            requestLayout();
            return true;
        }

        public boolean reapplyForScale(double scale) {
            boolean changed = false;
            if (hasAppliedFrame) {
                changed = applyLayoutFrame(logicalX, logicalY, logicalW, logicalH, scale);
            }
            this.hitSlopTopPx = (float) (this.hitSlopTopLogical * scale);
            this.hitSlopLeftPx = (float) (this.hitSlopLeftLogical * scale);
            this.hitSlopBottomPx = (float) (this.hitSlopBottomLogical * scale);
            this.hitSlopRightPx = (float) (this.hitSlopRightLogical * scale);
            float nextBorder = (float) (lastBorderWidthLogical * scale);
            float nextRadius = (float) (lastCornerRadiusLogical * scale);
            if (Math.abs(nextBorder - this.borderWidthPx) > 0.01f
                    || Math.abs(nextRadius - this.cornerRadiusPx) > 0.01f) {
                this.borderWidthPx = nextBorder;
                this.cornerRadiusPx = nextRadius;
                if (this.clipsToBounds && isContainerKind()) {
                    invalidateOutline();
                }
                invalidate();
            }
            return changed;
        }

        public final void applyBoxStyle(
                int bgRgba,
                int borderRgba,
                double borderWidth,
                double cornerRadius,
                double opacity,
                int a11yRole,
                String a11yLabel,
                int boxStyleFlags,
                double scale) {
            applyBoxStyle(
                    bgRgba,
                    borderRgba,
                    borderWidth,
                    cornerRadius,
                    opacity,
                    a11yRole,
                    a11yLabel,
                    boxStyleFlags,
                    0.0,
                    0.0,
                    0.0,
                    0.0,
                    1.0,
                    "",
                    scale);
        }

        public void applyBoxStyle(
                int bgRgba,
                int borderRgba,
                double borderWidth,
                double cornerRadius,
                double opacity,
                int a11yRole,
                String a11yLabel,
                int boxStyleFlags,
                double hitSlopTop,
                double hitSlopLeft,
                double hitSlopBottom,
                double hitSlopRight,
                double pressedOpacity,
                String testId,
                double scale) {
            this.bgArgb = BasisUIGeometry.rgbaToArgb(bgRgba);
            this.borderArgb = BasisUIGeometry.rgbaToArgb(borderRgba);
            this.lastBorderWidthLogical = borderWidth;
            this.lastCornerRadiusLogical = cornerRadius;
            this.borderWidthPx = (float) (borderWidth * scale);
            this.cornerRadiusPx = (float) (cornerRadius * scale);
            this.baseOpacity = Double.isFinite(opacity) ? (float) opacity : 1.0f;
            this.pressedOpacity = BasisUIGeometry.sanitizePressedOpacity(pressedOpacity);
            this.hitSlopTopLogical = BasisUIGeometry.sanitizeNonNegDouble(hitSlopTop);
            this.hitSlopLeftLogical = BasisUIGeometry.sanitizeNonNegDouble(hitSlopLeft);
            this.hitSlopBottomLogical = BasisUIGeometry.sanitizeNonNegDouble(hitSlopBottom);
            this.hitSlopRightLogical = BasisUIGeometry.sanitizeNonNegDouble(hitSlopRight);
            this.hitSlopTopPx = (float) (this.hitSlopTopLogical * scale);
            this.hitSlopLeftPx = (float) (this.hitSlopLeftLogical * scale);
            this.hitSlopBottomPx = (float) (this.hitSlopBottomLogical * scale);
            this.hitSlopRightPx = (float) (this.hitSlopRightLogical * scale);
            this.a11yRole = a11yRole;
            this.a11yLabel = (a11yLabel != null) ? a11yLabel : "";
            this.testId = (testId != null) ? testId : "";
            this.hasAppliedBoxStyle = true;
            this.pointerEventsEnabled =
                    (boxStyleFlags & BasisUIGeometry.BOX_STYLE_FLAG_POINTER_EVENTS) != 0;
            this.blocksPointerEvents =
                    (boxStyleFlags & BasisUIGeometry.BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS) != 0;
            this.clipsToBounds =
                    isContainerKind()
                            && (boxStyleFlags & BasisUIGeometry.BOX_STYLE_FLAG_CLIPS_TO_BOUNDS) != 0;
            syncContainerClipping();
            setContentDescription(this.a11yLabel);
            setTag(this.testId.isEmpty() ? null : this.testId);
            boolean nextDisabled =
                    (boxStyleFlags & BasisUIGeometry.BOX_STYLE_FLAG_DISABLED) != 0;
            boolean nextHidden =
                    (boxStyleFlags & BasisUIGeometry.BOX_STYLE_FLAG_HIDDEN) != 0;
            setDisabled(nextDisabled);
            setStyleHidden(nextHidden);
            if (a11yRole == BasisUIGeometry.A11Y_BUTTON) {
                setClickable(true);
            }
            invalidate();
        }

        /**
         * Phase 1 of teardown: severs host callbacks and delegates before removing any view
         * from the ViewGroup hierarchy so focus/scroll listeners cannot fire during removal.
         */
        public void detachFromHost() {
            hitSlopTouchTarget = null;
            selfHandlingHitSlop = false;
            disallowInterceptHitSlop = false;
            setOnClickListener(null);
            setOnTouchListener(null);
            setAccessibilityDelegate(null);
            clipOutlineProvider = null;
            setOutlineProvider(ViewOutlineProvider.BACKGROUND);
            hostSink = null;
        }

        public void detachAndCleanup() {
            detachFromHost();
            if (getParent() instanceof ViewGroup) {
                ((ViewGroup) getParent()).removeView(this);
            }
            parentViewId = -1;
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            int w = pixelWidth();
            int h = pixelHeight();
            for (int i = 0; i < getChildCount(); i++) {
                View child = getChildAt(i);
                if (child instanceof NodeView) {
                    NodeView nv = (NodeView) child;
                    nv.measure(
                            MeasureSpec.makeMeasureSpec(nv.pixelWidth(), MeasureSpec.EXACTLY),
                            MeasureSpec.makeMeasureSpec(nv.pixelHeight(), MeasureSpec.EXACTLY));
                }
            }
            setMeasuredDimension(w, h);
        }

        @Override
        protected void onLayout(boolean changed, int l, int t, int r, int b) {
            for (int i = 0; i < getChildCount(); i++) {
                View child = getChildAt(i);
                if (child instanceof NodeView) {
                    NodeView nv = (NodeView) child;
                    nv.layout(nv.pixelLeft(), nv.pixelTop(), nv.pixelRight(), nv.pixelBottom());
                }
            }
        }

        @Override
        protected void onDraw(Canvas canvas) {
            int w = getWidth();
            int h = getHeight();
            if (w <= 0 || h <= 0) {
                return;
            }
            if ((bgArgb >>> 24) != 0) {
                fillPaint.setColor(bgArgb);
                drawRect.set(0f, 0f, (float) w, (float) h);
                if (cornerRadiusPx > 0f) {
                    canvas.drawRoundRect(drawRect, cornerRadiusPx, cornerRadiusPx, fillPaint);
                } else {
                    canvas.drawRect(drawRect, fillPaint);
                }
            }
            if (borderWidthPx > 0f && (borderArgb >>> 24) != 0) {
                strokePaint.setColor(borderArgb);
                strokePaint.setStrokeWidth(borderWidthPx);
                float half = borderWidthPx * 0.5f;
                drawRect.set(half, half, (float) w - half, (float) h - half);
                if (cornerRadiusPx > 0f) {
                    canvas.drawRoundRect(drawRect, cornerRadiusPx, cornerRadiusPx, strokePaint);
                } else {
                    canvas.drawRect(drawRect, strokePaint);
                }
            }
        }

        @Override
        protected void dispatchDraw(Canvas canvas) {
            if (clipsToBounds && isContainerKind()) {
                int w = getWidth();
                int h = getHeight();
                int save = canvas.save();
                if (w > 0 && h > 0) {
                    float maxR = Math.min(w, h) * 0.5f;
                    float r = Math.max(0f, Math.min(cornerRadiusPx, maxR));
                    if (r > 0f) {
                        clipPath.reset();
                        drawRect.set(0f, 0f, (float) w, (float) h);
                        clipPath.addRoundRect(drawRect, r, r, Path.Direction.CW);
                        canvas.clipPath(clipPath);
                    } else {
                        canvas.clipRect(0, 0, w, h);
                    }
                }
                try {
                    super.dispatchDraw(canvas);
                } finally {
                    canvas.restoreToCount(save);
                }
                return;
            }
            super.dispatchDraw(canvas);
        }
    }

    public static final class ColumnView extends NodeView {
        public ColumnView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_COLUMN, sink);
        }
    }

    public static final class RowView extends NodeView {
        public RowView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_ROW, sink);
        }
    }

    public static final class StackView extends NodeView {
        public StackView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_STACK, sink);
        }
    }

    public static final class BoxView extends NodeView {
        public BoxView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_BOX, sink);
        }
    }

    public static final class PressableNodeView extends NodeView {
        private boolean pressActive;

        public PressableNodeView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_PRESSABLE, sink);
            this.a11yRole = BasisUIGeometry.A11Y_BUTTON;
            setClickable(true);
            setFocusable(true);
            setOnClickListener(v -> triggerPress());
        }

        public boolean isPressActive() {
            return pressActive;
        }

        @Override
        public void syncEffectiveOpacity() {
            float factor = (pressActive && !disabled) ? (float) pressedOpacity : 1.0f;
            setAlpha(baseOpacity * factor);
        }

        @Override
        protected void onInteractiveStateChanged() {
            if (disabled || styleHidden || overlayHidden || a11yIsolated) {
                pressActive = false;
            }
            syncEffectiveOpacity();
        }

        private void setPressActive(boolean active) {
            pressActive = active && !disabled && !styleHidden && !overlayHidden && !a11yIsolated;
            syncEffectiveOpacity();
        }

        @Override
        protected boolean handlesOwnTouchEvents() {
            return true;
        }

        public boolean triggerPress() {
            if (disabled || styleHidden || overlayHidden || a11yIsolated || hostSink == null) {
                return false;
            }
            return hostSink.dispatchPress(viewId);
        }

        @Override
        public boolean performClick() {
            if (disabled || styleHidden || overlayHidden || a11yIsolated) {
                return false;
            }
            return super.performClick();
        }

        @Override
        public boolean onInterceptTouchEvent(MotionEvent ev) {
            if (disabled) {
                return true;
            }
            return super.onInterceptTouchEvent(ev);
        }

        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (event == null) {
                return false;
            }
            int action = event.getActionMasked();
            float x = event.getX();
            float y = event.getY();
            if (action == MotionEvent.ACTION_DOWN && !isPointInEffectiveHitBounds(x, y)) {
                return false;
            }
            if (disabled || styleHidden || overlayHidden || a11yIsolated) {
                setPressActive(false);
                return disabled && !styleHidden && !overlayHidden && !a11yIsolated;
            }
            if (action == MotionEvent.ACTION_DOWN) {
                setPressActive(true);
                if (pointerEventsEnabled && hostSink != null) {
                    double scale = hostSink.getScale();
                    double lx = BasisUIGeometry.pixelToLogical(Math.round(x), scale);
                    double ly = BasisUIGeometry.pixelToLogical(Math.round(y), scale);
                    hostSink.dispatchPointer(BasisUIGeometry.UPLINK_POINTER_DOWN, viewId, lx, ly);
                }
                return true;
            } else if (action == MotionEvent.ACTION_MOVE) {
                setPressActive(isPointInEffectiveHitBounds(x, y));
                return true;
            } else if (action == MotionEvent.ACTION_UP) {
                boolean wasPressed = pressActive;
                setPressActive(false);
                if (pointerEventsEnabled && hostSink != null) {
                    double scale = hostSink.getScale();
                    double lx = BasisUIGeometry.pixelToLogical(Math.round(x), scale);
                    double ly = BasisUIGeometry.pixelToLogical(Math.round(y), scale);
                    hostSink.dispatchPointer(BasisUIGeometry.UPLINK_POINTER_UP, viewId, lx, ly);
                }
                if (wasPressed && isPointInEffectiveHitBounds(x, y)) {
                    performClick();
                }
                return true;
            } else if (action == MotionEvent.ACTION_CANCEL) {
                setPressActive(false);
                if (pointerEventsEnabled && hostSink != null) {
                    double scale = hostSink.getScale();
                    double lx = BasisUIGeometry.pixelToLogical(Math.round(x), scale);
                    double ly = BasisUIGeometry.pixelToLogical(Math.round(y), scale);
                    hostSink.dispatchPointer(
                            BasisUIGeometry.UPLINK_POINTER_CANCEL, viewId, lx, ly);
                }
                return true;
            }
            return true;
        }

        @Override
        public void detachFromHost() {
            pressActive = false;
            super.detachFromHost();
        }
    }

    public static class TextNodeView extends NodeView {
        public boolean hasShapedText;
        public int shapedTextId;
        public int textRgba;
        public double fontSize;
        public String renderedText = "";
        public int drawCount;

        public TextNodeView(Context context, int viewId, int viewKind, HostSink sink) {
            super(context, viewId, viewKind, sink);
        }

        public TextNodeView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_TEXT, sink);
        }

        public void applyShapedText(
                int shapedTextId, int textRgba, double fontSize, String text) {
            this.hasShapedText = true;
            this.shapedTextId = shapedTextId;
            this.textRgba = textRgba;
            this.fontSize = fontSize;
            this.renderedText = (text != null) ? text : "";
            invalidate();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            if (hasShapedText && shapedTextId > 0 && hostSink != null) {
                int argb = BasisUIGeometry.rgbaToArgb(textRgba);
                boolean centered = (viewKind == BasisUIGeometry.VIEW_BUTTON);
                if (hostSink.drawShapedText(
                        shapedTextId, canvas, getWidth(), getHeight(), argb, centered)) {
                    drawCount += 1;
                }
            }
        }
    }

    public static final class ButtonNodeView extends TextNodeView {
        private boolean pressActive;

        public ButtonNodeView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_BUTTON, sink);
            setClickable(true);
            setFocusable(true);
            setOnClickListener(v -> triggerPress());
        }

        public boolean isPressActive() {
            return pressActive;
        }

        @Override
        public void syncEffectiveOpacity() {
            float factor = (pressActive && !disabled) ? (float) pressedOpacity : 1.0f;
            setAlpha(baseOpacity * factor);
        }

        @Override
        protected void onInteractiveStateChanged() {
            if (disabled || styleHidden || overlayHidden || a11yIsolated) {
                pressActive = false;
            }
            syncEffectiveOpacity();
        }

        private void setPressActive(boolean active) {
            pressActive = active && !disabled && !styleHidden && !overlayHidden && !a11yIsolated;
            syncEffectiveOpacity();
        }

        @Override
        protected boolean handlesOwnTouchEvents() {
            return true;
        }

        public boolean triggerPress() {
            if (disabled || styleHidden || overlayHidden || a11yIsolated || hostSink == null) {
                return false;
            }
            return hostSink.dispatchPress(viewId);
        }

        @Override
        public boolean performClick() {
            if (disabled || styleHidden || overlayHidden || a11yIsolated) {
                return false;
            }
            return super.performClick();
        }

        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (event == null) {
                return false;
            }
            int action = event.getActionMasked();
            float x = event.getX();
            float y = event.getY();
            if (action == MotionEvent.ACTION_DOWN && !isPointInEffectiveHitBounds(x, y)) {
                return false;
            }
            if (disabled || styleHidden || overlayHidden || a11yIsolated) {
                setPressActive(false);
                return disabled && !styleHidden && !overlayHidden && !a11yIsolated;
            }
            if (action == MotionEvent.ACTION_DOWN) {
                setPressActive(true);
                if (hostSink != null) {
                    double scale = hostSink.getScale();
                    double lx = BasisUIGeometry.pixelToLogical(Math.round(x), scale);
                    double ly = BasisUIGeometry.pixelToLogical(Math.round(y), scale);
                    hostSink.dispatchPointer(BasisUIGeometry.UPLINK_POINTER_DOWN, viewId, lx, ly);
                }
                return true;
            } else if (action == MotionEvent.ACTION_MOVE) {
                setPressActive(isPointInEffectiveHitBounds(x, y));
                return true;
            } else if (action == MotionEvent.ACTION_UP) {
                boolean wasPressed = pressActive;
                setPressActive(false);
                if (hostSink != null) {
                    double scale = hostSink.getScale();
                    double lx = BasisUIGeometry.pixelToLogical(Math.round(x), scale);
                    double ly = BasisUIGeometry.pixelToLogical(Math.round(y), scale);
                    hostSink.dispatchPointer(BasisUIGeometry.UPLINK_POINTER_UP, viewId, lx, ly);
                }
                if (wasPressed && isPointInEffectiveHitBounds(x, y)) {
                    performClick();
                }
                return true;
            } else if (action == MotionEvent.ACTION_CANCEL) {
                setPressActive(false);
                if (hostSink != null) {
                    double scale = hostSink.getScale();
                    double lx = BasisUIGeometry.pixelToLogical(Math.round(x), scale);
                    double ly = BasisUIGeometry.pixelToLogical(Math.round(y), scale);
                    hostSink.dispatchPointer(
                            BasisUIGeometry.UPLINK_POINTER_CANCEL, viewId, lx, ly);
                }
                return true;
            }
            return true;
        }

        @Override
        public void detachFromHost() {
            pressActive = false;
            super.detachFromHost();
        }
    }

    public static final class ImageNodeView extends NodeView {
        public boolean hasImageProps;
        public String imageSource = "";
        public int imageRequestId;
        public int imageTintRgba;
        public Bitmap loadedBitmap;
        public boolean loadedBitmapOwned;

        private final Paint bitmapPaint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        private final Rect dstRect = new Rect();

        public ImageNodeView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_IMAGE, sink);
        }

        public void clearLoadedBitmap() {
            Bitmap old = this.loadedBitmap;
            boolean wasOwned = this.loadedBitmapOwned;
            this.loadedBitmap = null;
            this.loadedBitmapOwned = false;
            if (wasOwned && old != null && !old.isRecycled()) {
                old.recycle();
            }
        }

        public void setLoadedBitmap(Bitmap bitmap, boolean owned) {
            Bitmap old = this.loadedBitmap;
            boolean wasOwned = this.loadedBitmapOwned;
            this.loadedBitmap = bitmap;
            this.loadedBitmapOwned = (bitmap != null) && owned;
            if (wasOwned && old != null && old != bitmap && !old.isRecycled()) {
                old.recycle();
            }
        }

        public boolean applyImage(int requestId, int tintRgba, String source) {
            String nextSource = (source != null) ? source : "";
            boolean changed =
                    !this.hasImageProps
                            || this.imageRequestId != requestId
                            || !this.imageSource.equals(nextSource);
            this.hasImageProps = true;
            this.imageRequestId = requestId;
            this.imageTintRgba = tintRgba;
            this.imageSource = nextSource;
            if (changed) {
                clearLoadedBitmap();
            }
            invalidate();
            return changed;
        }

        @Override
        public void detachFromHost() {
            clearLoadedBitmap();
            super.detachFromHost();
        }

        @Override
        protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            if (loadedBitmap != null && !loadedBitmap.isRecycled() && getWidth() > 0 && getHeight() > 0) {
                int tintArgb = BasisUIGeometry.rgbaToArgb(imageTintRgba);
                if ((tintArgb >>> 24) != 0) {
                    bitmapPaint.setColorFilter(
                            new PorterDuffColorFilter(tintArgb, PorterDuff.Mode.SRC_IN));
                } else {
                    bitmapPaint.setColorFilter(null);
                }
                dstRect.set(0, 0, getWidth(), getHeight());
                canvas.drawBitmap(loadedBitmap, null, dstRect, bitmapPaint);
            }
        }
    }

    /**
     * Exact-layout content ViewGroup placed inside ScrollNodeView's InnerScrollView.
     */
    public static final class ContentViewGroup extends ViewGroup {
        private View hitSlopTouchTarget;

        public ContentViewGroup(Context context) {
            super(context);
            setWillNotDraw(true);
            setClipChildren(false);
            setFocusableInTouchMode(true);
            setDescendantFocusability(FOCUS_BEFORE_DESCENDANTS);
        }

        @Override
        public boolean dispatchTouchEvent(MotionEvent ev) {
            if (ev != null) {
                int action = ev.getActionMasked();
                if (action == MotionEvent.ACTION_DOWN) {
                    hitSlopTouchTarget = null;
                }
                if (hitSlopTouchTarget != null) {
                    View target = hitSlopTouchTarget;
                    if (target.getParent() != this) {
                        hitSlopTouchTarget = null;
                        return false;
                    }
                    boolean handled = dispatchTransformedToChild(this, target, ev);
                    if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                        hitSlopTouchTarget = null;
                    }
                    return handled;
                }
                if (action == MotionEvent.ACTION_DOWN && hasAnyHitSlopInSubtree(this)) {
                    for (int i = getChildCount() - 1; i >= 0; i--) {
                        View child = getChildAt(i);
                        if (canChildReceiveTouchPoint(this, child, ev.getX(), ev.getY())) {
                            if (dispatchTransformedToChild(this, child, ev)) {
                                hitSlopTouchTarget = child;
                                return true;
                            }
                        }
                    }
                    return false;
                }
            }
            return super.dispatchTouchEvent(ev);
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            int w = MeasureSpec.getSize(widthMeasureSpec);
            int h = MeasureSpec.getSize(heightMeasureSpec);
            for (int i = 0; i < getChildCount(); i++) {
                View child = getChildAt(i);
                if (child instanceof NodeView) {
                    NodeView nv = (NodeView) child;
                    nv.measure(
                            MeasureSpec.makeMeasureSpec(nv.pixelWidth(), MeasureSpec.EXACTLY),
                            MeasureSpec.makeMeasureSpec(nv.pixelHeight(), MeasureSpec.EXACTLY));
                }
            }
            setMeasuredDimension(w, h);
        }

        @Override
        protected void onLayout(boolean changed, int l, int t, int r, int b) {
            for (int i = 0; i < getChildCount(); i++) {
                View child = getChildAt(i);
                if (child instanceof NodeView) {
                    NodeView nv = (NodeView) child;
                    nv.layout(nv.pixelLeft(), nv.pixelTop(), nv.pixelRight(), nv.pixelBottom());
                }
            }
        }
    }

    /**
     * Composable ScrollView node wrapping an exact-measuring InnerScrollView + ContentViewGroup.
     * Supports arbitrary-depth nesting via getChildContainer(), blocks focus/caret scroll hijacking
     * for offscreen pinned editors, and applies explicit offset corrections atomically in onLayout.
     */
    public static final class ScrollNodeView extends NodeView {
        public boolean hasScrollProps;
        public int scrollFlags;

        private final InnerScrollView innerScrollView;
        private final ContentViewGroup contentContainer;

        private int contentWidthPx;
        private int contentHeightPx;
        private boolean pendingCorrection;
        private int pendingScrollXPx;
        private int pendingScrollYPx;
        private boolean installingScroll;
        private boolean overrideScrollFlags;
        private boolean overrideDragging;
        private boolean overrideDecelerating;

        private int offsetCorrectionCount;
        private int scrollEventCount;

        private final class InnerScrollView extends ScrollView {
            boolean disallowIntercept;
            int canvasPreemptCount;
            private final int touchSlop;
            private boolean horizDragging;
            private int activePointerId = MotionEvent.INVALID_POINTER_ID;
            private float downX;
            private float downY;
            private float lastMotionX;
            private float lastMotionY;

            InnerScrollView(Context context) {
                super(context);
                this.touchSlop = ViewConfiguration.get(context).getScaledTouchSlop();
                setSaveEnabled(false);
                setOverScrollMode(OVER_SCROLL_NEVER);
                setVerticalScrollBarEnabled(false);
                setHorizontalScrollBarEnabled(false);
                setPadding(0, 0, 0, 0);
                setClipChildren(true);
            }

            boolean isHorizontalEnabled() {
                return !hasScrollProps
                        || (scrollFlags & BasisUIGeometry.SCROLL_FLAG_HORIZONTAL_ENABLED) != 0;
            }

            boolean isVerticalEnabled() {
                return !hasScrollProps
                        || (scrollFlags & BasisUIGeometry.SCROLL_FLAG_VERTICAL_ENABLED) != 0;
            }

            int maxScrollXPx() {
                if (!isHorizontalEnabled()) {
                    return 0;
                }
                int vw = Math.max(getWidth(), pixelWidth());
                int cw = Math.max(contentWidthPx, contentContainer.getWidth());
                return Math.max(0, cw - vw);
            }

            int maxScrollYPx() {
                if (!isVerticalEnabled()) {
                    return 0;
                }
                int vh = Math.max(getHeight(), pixelHeight());
                int ch = Math.max(contentHeightPx, contentContainer.getHeight());
                return Math.max(0, ch - vh);
            }

            int clampAxisScrollX(int x) {
                if (!isHorizontalEnabled()) {
                    return 0;
                }
                return BasisUIGeometry.clampInt(x, 0, maxScrollXPx());
            }

            int clampAxisScrollY(int y) {
                if (!isVerticalEnabled()) {
                    return 0;
                }
                return BasisUIGeometry.clampInt(y, 0, maxScrollYPx());
            }

            @Override
            public void scrollTo(int x, int y) {
                int clampedX = clampAxisScrollX(x);
                int clampedY = clampAxisScrollY(y);
                super.scrollTo(clampedX, clampedY);
            }

            @Override
            public void requestDisallowInterceptTouchEvent(boolean disallowIntercept) {
                this.disallowIntercept = disallowIntercept;
                if (disallowIntercept) {
                    horizDragging = false;
                }
                super.requestDisallowInterceptTouchEvent(disallowIntercept);
            }

            @Override
            public boolean onInterceptTouchEvent(MotionEvent ev) {
                int action = ev.getActionMasked();
                if (action == MotionEvent.ACTION_DOWN && canvasPreemptCount == 0) {
                    disallowIntercept = false;
                    horizDragging = false;
                    activePointerId = ev.getPointerId(0);
                    downX = ev.getX();
                    downY = ev.getY();
                    lastMotionX = downX;
                    lastMotionY = downY;
                }
                if (disallowIntercept || canvasPreemptCount > 0) {
                    horizDragging = false;
                    return false;
                }
                boolean horiz = isHorizontalEnabled();
                boolean vert = isVerticalEnabled();
                if (!horiz && !vert) {
                    return false;
                }
                if (horiz && action == MotionEvent.ACTION_MOVE) {
                    int ptrIdx = (activePointerId != MotionEvent.INVALID_POINTER_ID)
                            ? ev.findPointerIndex(activePointerId)
                            : 0;
                    if (ptrIdx >= 0) {
                        float x = ev.getX(ptrIdx);
                        float y = ev.getY(ptrIdx);
                        float dx = x - downX;
                        float dy = y - downY;
                        if (Math.abs(dx) > touchSlop && (!vert || Math.abs(dx) >= Math.abs(dy))) {
                            horizDragging = true;
                            lastMotionX = downX;
                            lastMotionY = downY;
                            ViewParent parent = getParent();
                            if (parent != null) {
                                parent.requestDisallowInterceptTouchEvent(true);
                            }
                            return true;
                        }
                    }
                } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                    horizDragging = false;
                    activePointerId = MotionEvent.INVALID_POINTER_ID;
                }
                if (!vert) {
                    return false;
                }
                return super.onInterceptTouchEvent(ev);
            }

            @Override
            public boolean onTouchEvent(MotionEvent ev) {
                if (disallowIntercept || canvasPreemptCount > 0) {
                    horizDragging = false;
                    return false;
                }
                boolean horiz = isHorizontalEnabled();
                boolean vert = isVerticalEnabled();
                if (!horiz && !vert) {
                    return false;
                }
                int action = ev.getActionMasked();
                if (horiz
                        && (!vert
                                || horizDragging
                                || action == MotionEvent.ACTION_DOWN
                                || action == MotionEvent.ACTION_MOVE)) {
                    if (action == MotionEvent.ACTION_DOWN) {
                        activePointerId = ev.getPointerId(0);
                        downX = ev.getX();
                        downY = ev.getY();
                        lastMotionX = downX;
                        lastMotionY = downY;
                        horizDragging = false;
                        if (!vert) {
                            return true;
                        }
                        return super.onTouchEvent(ev);
                    } else if (action == MotionEvent.ACTION_MOVE) {
                        int ptrIdx = (activePointerId != MotionEvent.INVALID_POINTER_ID)
                                ? ev.findPointerIndex(activePointerId)
                                : 0;
                        if (ptrIdx < 0) {
                            ptrIdx = 0;
                            activePointerId = ev.getPointerId(0);
                        }
                        float x = ev.getX(ptrIdx);
                        float y = ev.getY(ptrIdx);
                        if (!horizDragging) {
                            float totalDx = x - downX;
                            float totalDy = y - downY;
                            if (Math.abs(totalDx) > touchSlop
                                    && (!vert || Math.abs(totalDx) >= Math.abs(totalDy))) {
                                horizDragging = true;
                                lastMotionX = downX;
                                lastMotionY = downY;
                                ViewParent parent = getParent();
                                if (parent != null) {
                                    parent.requestDisallowInterceptTouchEvent(true);
                                }
                            }
                        }
                        if (horizDragging) {
                            int deltaX = Math.round(lastMotionX - x);
                            int deltaY = vert ? Math.round(lastMotionY - y) : 0;
                            lastMotionX = x;
                            lastMotionY = y;
                            if (deltaX != 0 || deltaY != 0) {
                                int targetX = clampAxisScrollX(getScrollX() + deltaX);
                                int targetY = clampAxisScrollY(getScrollY() + deltaY);
                                overrideScrollFlags = true;
                                overrideDragging = true;
                                overrideDecelerating = false;
                                try {
                                    scrollTo(targetX, targetY);
                                } finally {
                                    overrideScrollFlags = false;
                                }
                            }
                            return true;
                        }
                        if (!vert) {
                            return true;
                        }
                        return super.onTouchEvent(ev);
                    } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                        boolean wasHoriz = horizDragging;
                        horizDragging = false;
                        activePointerId = MotionEvent.INVALID_POINTER_ID;
                        if (wasHoriz) {
                            overrideScrollFlags = true;
                            overrideDragging = false;
                            overrideDecelerating = false;
                            try {
                                dispatchNativeScrollChanged(getScrollX(), getScrollY());
                            } finally {
                                overrideScrollFlags = false;
                            }
                            return true;
                        }
                        if (!vert) {
                            return true;
                        }
                        return super.onTouchEvent(ev);
                    } else if (action == MotionEvent.ACTION_POINTER_UP) {
                        int pointerIndex = ev.getActionIndex();
                        int pointerId = ev.getPointerId(pointerIndex);
                        if (pointerId == activePointerId) {
                            int newIndex = (pointerIndex == 0) ? 1 : 0;
                            if (newIndex < ev.getPointerCount()) {
                                activePointerId = ev.getPointerId(newIndex);
                                lastMotionX = ev.getX(newIndex);
                                lastMotionY = ev.getY(newIndex);
                            } else {
                                activePointerId = MotionEvent.INVALID_POINTER_ID;
                            }
                        }
                        return !vert || horizDragging || super.onTouchEvent(ev);
                    }
                }
                if (!vert) {
                    return false;
                }
                return super.onTouchEvent(ev);
            }

            @Override
            protected void measureChild(
                    View child, int parentWidthMeasureSpec, int parentHeightMeasureSpec) {
                child.measure(
                        MeasureSpec.makeMeasureSpec(contentWidthPx, MeasureSpec.EXACTLY),
                        MeasureSpec.makeMeasureSpec(contentHeightPx, MeasureSpec.EXACTLY));
            }

            @Override
            protected void measureChildWithMargins(
                    View child,
                    int parentWidthMeasureSpec,
                    int widthUsed,
                    int parentHeightMeasureSpec,
                    int heightUsed) {
                child.measure(
                        MeasureSpec.makeMeasureSpec(contentWidthPx, MeasureSpec.EXACTLY),
                        MeasureSpec.makeMeasureSpec(contentHeightPx, MeasureSpec.EXACTLY));
            }

            // Offscreen pinned editors must never hijack scroll position on focus or caret updates.
            @Override
            protected int computeScrollDeltaToGetChildRectOnScreen(Rect rect) {
                return 0;
            }

            @Override
            public boolean requestChildRectangleOnScreen(
                    View child, Rect rectangle, boolean immediate) {
                return false;
            }

            @Override
            protected void onScrollChanged(int l, int t, int oldl, int oldt) {
                super.onScrollChanged(l, t, oldl, oldt);
                if (!installingScroll) {
                    dispatchNativeScrollChanged(l, t);
                }
            }

            @Override
            protected void onLayout(boolean changed, int l, int t, int r, int b) {
                installingScroll = true;
                try {
                    super.onLayout(changed, l, t, r, b);
                    if (pendingCorrection) {
                        int targetX = clampAxisScrollX(pendingScrollXPx);
                        int targetY = clampAxisScrollY(pendingScrollYPx);
                        if (getScrollX() != targetX || getScrollY() != targetY) {
                            scrollTo(targetX, targetY);
                            offsetCorrectionCount += 1;
                        }
                        pendingCorrection = false;
                    } else {
                        int clampedX = clampAxisScrollX(getScrollX());
                        int clampedY = clampAxisScrollY(getScrollY());
                        if (getScrollX() != clampedX || getScrollY() != clampedY) {
                            scrollTo(clampedX, clampedY);
                        }
                    }
                } finally {
                    installingScroll = false;
                }
            }
        }

        public ScrollNodeView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_SCROLL_VIEW, sink);
            setClipChildren(true);
            this.innerScrollView = new InnerScrollView(context);
            this.contentContainer = new ContentViewGroup(context);
            this.innerScrollView.addView(
                    this.contentContainer, new FrameLayout.LayoutParams(0, 0));
            addView(this.innerScrollView, new ViewGroup.LayoutParams(0, 0));
        }

        @Override
        public ViewGroup getChildContainer() {
            return contentContainer;
        }

        public ScrollView getInnerScrollView() {
            return innerScrollView;
        }

        public ContentViewGroup getContentContainer() {
            return contentContainer;
        }

        public int getOffsetCorrectionCount() {
            return offsetCorrectionCount;
        }

        public int getScrollEventCount() {
            return scrollEventCount;
        }

        public boolean isScrollPreemptedByCanvas() {
            return innerScrollView.canvasPreemptCount > 0 || innerScrollView.disallowIntercept;
        }

        public void setCanvasPreemptingScroll(boolean preempting) {
            if (preempting) {
                int prev = innerScrollView.canvasPreemptCount;
                innerScrollView.canvasPreemptCount += 1;
                if (prev == 0) {
                    innerScrollView.requestDisallowInterceptTouchEvent(true);
                }
            } else if (innerScrollView.canvasPreemptCount > 0) {
                innerScrollView.canvasPreemptCount -= 1;
                if (innerScrollView.canvasPreemptCount == 0) {
                    innerScrollView.requestDisallowInterceptTouchEvent(false);
                }
            }
        }

        public boolean applyScrollProps(
                int flags,
                double contentWidth,
                double contentHeight,
                double offsetX,
                double offsetY,
                double scale) {
            boolean flagsChanged = (!this.hasScrollProps || this.scrollFlags != flags);
            this.hasScrollProps = true;
            this.scrollFlags = flags;
            boolean applyCorrection =
                    (flags & BasisUIGeometry.SCROLL_FLAG_APPLY_OFFSET_CORRECTION) != 0;

            int nextCW = BasisUIGeometry.snapPixels(
                    BasisUIGeometry.sanitizeNonNegDouble(contentWidth), scale);
            int nextCH = BasisUIGeometry.snapPixels(
                    BasisUIGeometry.sanitizeNonNegDouble(contentHeight), scale);
            boolean geomChanged = (nextCW != this.contentWidthPx || nextCH != this.contentHeightPx);
            if (geomChanged) {
                this.contentWidthPx = nextCW;
                this.contentHeightPx = nextCH;
                ViewGroup.LayoutParams lp = contentContainer.getLayoutParams();
                if (lp != null) {
                    lp.width = nextCW;
                    lp.height = nextCH;
                } else {
                    contentContainer.setLayoutParams(new FrameLayout.LayoutParams(nextCW, nextCH));
                }
                contentContainer.requestLayout();
                innerScrollView.requestLayout();
                requestLayout();
            }

            if (applyCorrection) {
                int targetX = innerScrollView.clampAxisScrollX(
                        BasisUIGeometry.snapPixels(
                                BasisUIGeometry.sanitizeNonNegDouble(offsetX), scale));
                int targetY = innerScrollView.clampAxisScrollY(
                        BasisUIGeometry.snapPixels(
                                BasisUIGeometry.sanitizeNonNegDouble(offsetY), scale));
                this.pendingScrollXPx = targetX;
                this.pendingScrollYPx = targetY;
                this.pendingCorrection = true;
                if (geomChanged
                        || innerScrollView.getScrollX() != targetX
                        || innerScrollView.getScrollY() != targetY) {
                    innerScrollView.requestLayout();
                    requestLayout();
                    geomChanged = true;
                }
            } else if (flagsChanged) {
                int clampedX = innerScrollView.clampAxisScrollX(innerScrollView.getScrollX());
                int clampedY = innerScrollView.clampAxisScrollY(innerScrollView.getScrollY());
                if (innerScrollView.getScrollX() != clampedX
                        || innerScrollView.getScrollY() != clampedY) {
                    innerScrollView.requestLayout();
                    requestLayout();
                    geomChanged = true;
                }
            }
            return geomChanged;
        }

        public void setScrollOffset(
                double offsetX, double offsetY, boolean dragging, boolean decelerating) {
            double scale = (hostSink != null) ? hostSink.getScale() : 2.0;
            int targetX = innerScrollView.clampAxisScrollX(
                    BasisUIGeometry.snapPixels(offsetX, scale));
            int targetY = innerScrollView.clampAxisScrollY(
                    BasisUIGeometry.snapPixels(offsetY, scale));
            overrideScrollFlags = true;
            overrideDragging = dragging;
            overrideDecelerating = decelerating;
            try {
                int prevX = innerScrollView.getScrollX();
                int prevY = innerScrollView.getScrollY();
                innerScrollView.scrollTo(targetX, targetY);
                if (innerScrollView.getScrollX() == prevX && innerScrollView.getScrollY() == prevY) {
                    dispatchNativeScrollChanged(
                            innerScrollView.getScrollX(), innerScrollView.getScrollY());
                }
            } finally {
                overrideScrollFlags = false;
            }
        }

        private void dispatchNativeScrollChanged(int scrollXPx, int scrollYPx) {
            pendingCorrection = false;
            scrollEventCount += 1;
            if (hostSink == null) {
                return;
            }
            double scale = hostSink.getScale();
            double ox = innerScrollView.isHorizontalEnabled()
                    ? BasisUIGeometry.sanitizeNonNegDouble(
                            BasisUIGeometry.pixelToLogical(scrollXPx, scale))
                    : 0.0;
            double oy = innerScrollView.isVerticalEnabled()
                    ? BasisUIGeometry.sanitizeNonNegDouble(
                            BasisUIGeometry.pixelToLogical(scrollYPx, scale))
                    : 0.0;
            double vw = BasisUIGeometry.sanitizeNonNegDouble(
                    BasisUIGeometry.pixelToLogical(innerScrollView.getWidth(), scale));
            double vh = BasisUIGeometry.sanitizeNonNegDouble(
                    BasisUIGeometry.pixelToLogical(innerScrollView.getHeight(), scale));
            boolean dragging = overrideScrollFlags && overrideDragging;
            boolean decelerating = overrideScrollFlags && overrideDecelerating;
            hostSink.dispatchScroll(viewId, ox, oy, vw, vh, dragging, decelerating);
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            int w = pixelWidth();
            int h = pixelHeight();
            innerScrollView.measure(
                    MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY),
                    MeasureSpec.makeMeasureSpec(h, MeasureSpec.EXACTLY));
            setMeasuredDimension(w, h);
        }

        @Override
        protected void onLayout(boolean changed, int l, int t, int r, int b) {
            innerScrollView.layout(0, 0, Math.max(0, r - l), Math.max(0, b - t));
        }

        @Override
        public void detachFromHost() {
            installingScroll = true;
            pendingCorrection = false;
            super.detachFromHost();
        }
    }

    /**
     * Immutable live snapshot captured from real Android EditText + ComposingSpan state.
     */
    public static final class TextInputSnapshot {
        public final String text;
        public final int selStart;
        public final int selEnd;
        public final int markedStart;
        public final int markedEnd;
        public final boolean focused;

        public TextInputSnapshot(
                String text,
                int selStart,
                int selEnd,
                int markedStart,
                int markedEnd,
                boolean focused) {
            this.text = (text != null) ? text : "";
            this.selStart = selStart;
            this.selEnd = selEnd;
            this.markedStart = markedStart;
            this.markedEnd = markedEnd;
            this.focused = focused;
        }
    }

    /**
     * SpanWatcher capturing ComposingSpan additions/removals/changes (including span-only
     * finishComposingText that does not alter text or selection).
     */
    private static final class ComposingSpanWatcher implements SpanWatcher, NoCopySpan {
        private final WeakReference<EditTextNodeView> ownerRef;

        ComposingSpanWatcher(EditTextNodeView owner) {
            this.ownerRef = new WeakReference<>(owner);
        }

        private void check(Spannable text) {
            EditTextNodeView owner = ownerRef.get();
            if (owner == null || text == null) {
                return;
            }
            int ms = BaseInputConnection.getComposingSpanStart(text);
            int me = BaseInputConnection.getComposingSpanEnd(text);
            if (ms != owner.lastMarkedStart || me != owner.lastMarkedEnd) {
                owner.handleNativeInputChanged();
            }
        }

        @Override
        public void onSpanAdded(Spannable text, Object what, int start, int end) {
            check(text);
        }

        @Override
        public void onSpanRemoved(Spannable text, Object what, int start, int end) {
            check(text);
        }

        @Override
        public void onSpanChanged(
                Spannable text, Object what, int ostart, int oend, int nstart, int nend) {
            check(text);
        }
    }

    /**
     * Real Android EditText enforcing MeasureSpec.EXACTLY, tracking requestLayout/onMeasure counts,
     * watching ComposingSpan changes, and cleanly severing active InputConnections on unmount.
     */
    public static final class BasisUIEditText extends EditText {
        private static final InputConnection INACTIVE_CONNECTION =
                (InputConnection)
                        Proxy.newProxyInstance(
                                BasisUIEditText.class.getClassLoader(),
                                new Class<?>[] { InputConnection.class },
                                (proxy, method, args) -> {
                                    if (method.getReturnType() == boolean.class) {
                                        return false;
                                    }
                                    if (method.getReturnType() == int.class) {
                                        return 0;
                                    }
                                    return null;
                                });

        private static final class ManagedConnection extends InputConnectionWrapper {
            ManagedConnection(InputConnection target) {
                super(target, true);
            }

            void disconnect() {
                super.closeConnection();
                setTarget(INACTIVE_CONNECTION);
            }
        }

        private final WeakReference<EditTextNodeView> ownerRef;
        private final Set<ManagedConnection> connections =
                Collections.newSetFromMap(new WeakHashMap<>());
        private boolean initialized;
        private int requestLayoutCount;
        private int measureCount;
        private int layoutCount;

        public BasisUIEditText(Context context, EditTextNodeView owner, boolean multiline) {
            super(context);
            this.ownerRef = new WeakReference<>(owner);
            setSaveEnabled(false);
            setBackground(null);
            setPadding(0, 0, 0, 0);
            setIncludeFontPadding(false);
            if (multiline) {
                setSingleLine(false);
                setGravity(Gravity.TOP | Gravity.START);
                setInputType(
                        InputType.TYPE_CLASS_TEXT
                                | InputType.TYPE_TEXT_FLAG_MULTI_LINE
                                | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
            } else {
                setSingleLine(true);
                setGravity(Gravity.CENTER_VERTICAL | Gravity.START);
                setInputType(
                        InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
            }
            this.initialized = true;
        }

        public int getRequestLayoutCount() {
            return requestLayoutCount;
        }

        public int getMeasureCount() {
            return measureCount;
        }

        public int getLayoutCount() {
            return layoutCount;
        }

        void disconnectAllInputConnections() {
            ManagedConnection[] active;
            synchronized (connections) {
                active = connections.toArray(new ManagedConnection[0]);
                connections.clear();
            }
            for (ManagedConnection conn : active) {
                if (conn != null) {
                    conn.disconnect();
                }
            }
            cancelPendingInputEvents();
        }

        @Override
        public InputConnection onCreateInputConnection(EditorInfo outAttrs) {
            InputConnection ic = super.onCreateInputConnection(outAttrs);
            if (ic == null) {
                return null;
            }
            ManagedConnection wrapped = new ManagedConnection(ic);
            synchronized (connections) {
                connections.add(wrapped);
            }
            return wrapped;
        }

        @Override
        public void requestLayout() {
            if (initialized && isLayoutRequested()) {
                return;
            }
            super.requestLayout();
            if (initialized) {
                requestLayoutCount += 1;
                EditTextNodeView owner = ownerRef.get();
                if (owner != null && owner.hostSink != null) {
                    owner.hostSink.onEditTextRequestLayout();
                }
            }
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            if (MeasureSpec.getMode(widthMeasureSpec) != MeasureSpec.EXACTLY
                    || MeasureSpec.getMode(heightMeasureSpec) != MeasureSpec.EXACTLY) {
                throw new IllegalStateException("BasisUIEditText requires MeasureSpec.EXACTLY");
            }
            super.onMeasure(widthMeasureSpec, heightMeasureSpec);
            measureCount += 1;
            EditTextNodeView owner = ownerRef.get();
            if (owner != null && owner.hostSink != null) {
                owner.hostSink.onEditTextMeasure();
            }
        }

        @Override
        protected void onLayout(boolean changed, int left, int top, int right, int bottom) {
            super.onLayout(changed, left, top, right, bottom);
            layoutCount += 1;
        }

        @Override
        protected void onTextChanged(CharSequence text, int start, int lengthBefore, int lengthAfter) {
            super.onTextChanged(text, start, lengthBefore, lengthAfter);
            EditTextNodeView owner = (ownerRef != null) ? ownerRef.get() : null;
            if (owner != null) {
                owner.handleNativeInputChanged();
            }
        }

        @Override
        protected void onSelectionChanged(int selStart, int selEnd) {
            super.onSelectionChanged(selStart, selEnd);
            EditTextNodeView owner = (ownerRef != null) ? ownerRef.get() : null;
            if (owner != null) {
                owner.handleNativeInputChanged();
            }
        }

        @Override
        protected void onFocusChanged(boolean focused, int direction, Rect previouslyFocusedRect) {
            super.onFocusChanged(focused, direction, previouslyFocusedRect);
            EditTextNodeView owner = (ownerRef != null) ? ownerRef.get() : null;
            if (owner != null) {
                owner.handleNativeInputChanged();
            }
        }

        @Override
        public void autofill(AutofillValue value) {
            super.autofill(value);
            EditTextNodeView owner = (ownerRef != null) ? ownerRef.get() : null;
            if (owner != null) {
                owner.watchComposingSpans();
                owner.handleNativeInputChanged();
            }
        }
    }

    /**
     * Composable single-line or multiline native text input node backed by real BasisUIEditText.
     * Enforces version fencing, ComposingSpan protection, echo suppression, smsOTPCode autofill,
     * and cached exact-size measure/layout skipping.
     */
    public static final class EditTextNodeView extends NodeView {
        private final BasisUIEditText innerEditText;
        private final ComposingSpanWatcher spanWatcher;

        public boolean hasTextInputProps;
        private int localVersion;
        private int autofillKind = BasisUIGeometry.AUTOFILL_NONE;
        private int keyboardType = BasisUIGeometry.KEYBOARD_DEFAULT;
        private int returnKeyType = BasisUIGeometry.RETURN_KEY_DEFAULT;
        private boolean isMultiline;
        private boolean editable = true;
        private boolean secure;
        private boolean autocorrect;
        private int textRgba = 0x0f172aff;
        private double fontSize = 14.0;
        private String placeholderText = "";

        private boolean visualPropsInitialized;
        private int lastAutofillKind = BasisUIGeometry.AUTOFILL_NONE;
        private boolean lastEditable = true;
        private boolean lastSecure;
        private int lastInputType = -1;
        private int lastImeOptions = -1;
        private int lastTextArgb;
        private float lastFontSizePx = -1f;
        private String lastPlaceholder = "";

        private boolean installing;
        private int cachedSelStart;
        private int cachedSelEnd;
        private String lastText = "";
        private int lastSelStart;
        private int lastSelEnd;
        int lastMarkedStart = -1;
        int lastMarkedEnd = -1;
        private boolean lastFocused;

        private int lastMeasuredChildW = -1;
        private int lastMeasuredChildH = -1;
        private int lastLaidOutChildW = -1;
        private int lastLaidOutChildH = -1;

        private int appliedWriteCount;
        private int ignoredStaleWriteCount;
        private boolean needsFocusCorrection;
        private int focusCorrectionCount;

        public EditTextNodeView(Context context, int viewId, int viewKind, HostSink sink) {
            super(context, viewId, viewKind, sink);
            this.isMultiline = (viewKind == BasisUIGeometry.VIEW_MULTILINE_TEXT_FIELD);
            this.installing = true;
            this.spanWatcher = new ComposingSpanWatcher(this);
            this.innerEditText = new BasisUIEditText(context, this, this.isMultiline);
            this.innerEditText.setAccessibilityDelegate(new AccessibilityDelegate() {
                @Override
                public void onInitializeAccessibilityNodeInfo(
                        View host, AccessibilityNodeInfo info) {
                    super.onInitializeAccessibilityNodeInfo(host, info);
                    if (testId != null && !testId.isEmpty()) {
                        info.setViewIdResourceName("basis:id/" + testId);
                    } else {
                        info.setViewIdResourceName(null);
                    }
                    if (disabled) {
                        info.setEnabled(false);
                    }
                }
            });
            if (!this.isMultiline) {
                this.innerEditText.setOnEditorActionListener((v, actionId, event) -> {
                    if (installing || isInIsolatedSubtree()) {
                        return false;
                    }
                    boolean isSubmitAction =
                            actionId == EditorInfo.IME_ACTION_DONE
                                    || actionId == EditorInfo.IME_ACTION_GO
                                    || actionId == EditorInfo.IME_ACTION_NEXT
                                    || actionId == EditorInfo.IME_ACTION_SEARCH
                                    || actionId == EditorInfo.IME_ACTION_SEND
                                    || (actionId == EditorInfo.IME_ACTION_UNSPECIFIED
                                            && (event == null
                                                    || (event.getKeyCode() == KeyEvent.KEYCODE_ENTER
                                                            && event.getAction() == KeyEvent.ACTION_DOWN)));
                    if (!isSubmitAction) {
                        return false;
                    }
                    if (hostSink != null && hostSink.hasActiveInstance()) {
                        synchronizeDirtyState();
                        hostSink.dispatchTextInputSubmit(viewId);
                        return true;
                    }
                    return false;
                });
            }
            addView(this.innerEditText, new ViewGroup.LayoutParams(0, 0));
            watchComposingSpans();
            this.installing = false;
        }

        public BasisUIEditText getEditText() {
            return innerEditText;
        }

        public int getLocalVersion() {
            return localVersion;
        }

        public String getPlaceholderText() {
            return placeholderText;
        }

        public int getAppliedWriteCount() {
            return appliedWriteCount;
        }

        public int getIgnoredStaleWriteCount() {
            return ignoredStaleWriteCount;
        }

        public boolean needsFocusCorrection() {
            return needsFocusCorrection;
        }

        public int getFocusCorrectionCount() {
            return focusCorrectionCount;
        }

        public boolean emitFocusCorrectionIfNeeded() {
            if (!needsFocusCorrection) {
                return false;
            }
            needsFocusCorrection = false;
            if (isInIsolatedSubtree()) {
                this.lastFocused = true;
                return false;
            }
            if (!innerEditText.isFocused() && editable) {
                installing = true;
                try {
                    innerEditText.requestFocus();
                } finally {
                    installing = false;
                }
            }
            if (innerEditText.isFocused()) {
                this.lastFocused = true;
                return false;
            }
            this.lastFocused = false;
            this.focusCorrectionCount += 1;
            if (hostSink == null || !hostSink.hasActiveInstance()) {
                return false;
            }
            return hostSink.dispatchTextInputFocus(viewId, false);
        }

        void watchComposingSpans() {
            Editable ed = innerEditText.getText();
            if (ed != null && ed.getSpanStart(spanWatcher) < 0) {
                ed.setSpan(spanWatcher, 0, ed.length(), Spanned.SPAN_INCLUSIVE_INCLUSIVE);
            }
        }

        public boolean isInIsolatedSubtree() {
            ViewParent cur = this;
            while (cur != null) {
                if (cur instanceof NodeView) {
                    NodeView node = (NodeView) cur;
                    if (node.isA11yIsolated() || node.isStyleHidden()) {
                        return true;
                    }
                }
                cur = cur.getParent();
            }
            return false;
        }

        public void releaseNativeFocusForIsolation() {
            if (!innerEditText.isFocused()) {
                return;
            }
            installing = true;
            try {
                captureLiveSnapshot();
                this.lastFocused = true;
                if (hostSink != null) {
                    hostSink.focusFallbackContainer();
                }
                if (innerEditText.isFocused()) {
                    innerEditText.clearFocus();
                }
            } finally {
                installing = false;
            }
        }

        public void restoreSavedFocusIfNeeded() {
            if (!lastFocused || isInIsolatedSubtree()) {
                return;
            }
            installing = true;
            try {
                if (!innerEditText.isFocused()) {
                    innerEditText.requestFocus();
                }
                if (innerEditText.isFocused()) {
                    Editable ed = innerEditText.getText();
                    int len = (ed != null) ? ed.length() : 0;
                    int s = BasisUIGeometry.clampInt(cachedSelStart, 0, len);
                    int e = BasisUIGeometry.clampInt(cachedSelEnd, s, len);
                    if (innerEditText.getSelectionStart() != s
                            || innerEditText.getSelectionEnd() != e) {
                        innerEditText.setSelection(s, e);
                    }
                }
            } finally {
                installing = false;
            }
        }

        @Override
        public boolean reapplyForScale(double scale) {
            boolean changed = super.reapplyForScale(scale);
            if (hasTextInputProps) {
                float fontSizePx = (float) (this.fontSize * scale);
                if (Math.abs(fontSizePx - lastFontSizePx) > 0.01f) {
                    innerEditText.setTextSize(TypedValue.COMPLEX_UNIT_PX, fontSizePx);
                    lastFontSizePx = fontSizePx;
                }
            }
            return changed;
        }

        void handleNativeInputChanged() {
            if (installing || isInIsolatedSubtree()) {
                return;
            }
            if (hostSink != null) {
                hostSink.noteTextInputDirty(this);
            }
        }

        public boolean hasLiveComposingSpan() {
            Editable ed = innerEditText.getText();
            if (ed == null) {
                return false;
            }
            int ms = BaseInputConnection.getComposingSpanStart(ed);
            int me = BaseInputConnection.getComposingSpanEnd(ed);
            return ms >= 0 && me >= ms;
        }

        public int liveAutofillKind() {
            String[] hints = innerEditText.getAutofillHints();
            if (hints != null) {
                for (String hint : hints) {
                    if ("smsOTPCode".equals(hint)) {
                        return BasisUIGeometry.AUTOFILL_ONE_TIME_CODE;
                    }
                    if (View.AUTOFILL_HINT_USERNAME.equals(hint)) {
                        return BasisUIGeometry.AUTOFILL_USERNAME;
                    }
                    if (View.AUTOFILL_HINT_PASSWORD.equals(hint)) {
                        return BasisUIGeometry.AUTOFILL_PASSWORD;
                    }
                    if (View.AUTOFILL_HINT_EMAIL_ADDRESS.equals(hint)) {
                        return BasisUIGeometry.AUTOFILL_EMAIL;
                    }
                }
            }
            return BasisUIGeometry.AUTOFILL_NONE;
        }

        public TextInputSnapshot captureLiveSnapshot() {
            Editable ed = innerEditText.getText();
            String text = (ed != null) ? ed.toString() : "";
            int len = text.length();
            boolean liveFocused = innerEditText.isFocused();
            boolean focused = isInIsolatedSubtree() ? lastFocused : liveFocused;
            int rawStart = innerEditText.getSelectionStart();
            int rawEnd = innerEditText.getSelectionEnd();
            int selStart;
            int selEnd;
            if (rawStart >= 0 && rawEnd >= 0) {
                int a = Math.min(rawStart, rawEnd);
                int b = Math.max(rawStart, rawEnd);
                selStart = BasisUIGeometry.clampInt(a, 0, len);
                selEnd = BasisUIGeometry.clampInt(b, selStart, len);
                cachedSelStart = selStart;
                cachedSelEnd = selEnd;
            } else {
                selStart = BasisUIGeometry.clampInt(cachedSelStart, 0, len);
                selEnd = BasisUIGeometry.clampInt(cachedSelEnd, selStart, len);
            }
            int markedStart = -1;
            int markedEnd = -1;
            if (ed != null) {
                int ms = BaseInputConnection.getComposingSpanStart(ed);
                int me = BaseInputConnection.getComposingSpanEnd(ed);
                if (ms >= 0 && me >= ms && me <= len) {
                    markedStart = ms;
                    markedEnd = me;
                }
            }
            return new TextInputSnapshot(text, selStart, selEnd, markedStart, markedEnd, focused);
        }

        private void recordLastSnapshotFromLive() {
            TextInputSnapshot live = captureLiveSnapshot();
            this.lastText = live.text;
            this.lastSelStart = live.selStart;
            this.lastSelEnd = live.selEnd;
            this.lastMarkedStart = live.markedStart;
            this.lastMarkedEnd = live.markedEnd;
            this.lastFocused = live.focused;
        }

        public boolean synchronizeDirtyState() {
            if (installing) {
                return true;
            }
            TextInputSnapshot live = captureLiveSnapshot();
            boolean textChanged = !live.text.equals(lastText);
            boolean selChanged = (live.selStart != lastSelStart || live.selEnd != lastSelEnd);
            boolean markedChanged =
                    (live.markedStart != lastMarkedStart || live.markedEnd != lastMarkedEnd);
            boolean focusChanged = (live.focused != lastFocused);
            if (!textChanged && !selChanged && !markedChanged && !focusChanged) {
                return true;
            }

            boolean ok = true;
            if (textChanged || selChanged || markedChanged) {
                if (localVersion < Integer.MAX_VALUE) {
                    localVersion += 1;
                }
                if (hostSink != null && hostSink.hasActiveInstance()) {
                    ok = hostSink.dispatchTextInputSnapshot(
                            viewId,
                            localVersion,
                            live.text,
                            live.selStart,
                            live.selEnd,
                            live.markedStart,
                            live.markedEnd,
                            live.focused);
                }
            } else if (focusChanged) {
                if (hostSink != null && hostSink.hasActiveInstance()) {
                    ok = hostSink.dispatchTextInputFocus(viewId, live.focused);
                }
            }
            if (ok) {
                lastText = live.text;
                lastSelStart = live.selStart;
                lastSelEnd = live.selEnd;
                lastMarkedStart = live.markedStart;
                lastMarkedEnd = live.markedEnd;
                lastFocused = live.focused;
            }
            return ok;
        }

        private static int computeInputType(
                boolean multiline, boolean secure, int keyboardType, boolean autocorrect) {
            int type;
            if (secure && !multiline) {
                if (keyboardType == BasisUIGeometry.KEYBOARD_NUMBER) {
                    type = InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_VARIATION_PASSWORD;
                } else {
                    type = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD;
                }
            } else {
                switch (keyboardType) {
                    case BasisUIGeometry.KEYBOARD_EMAIL:
                        type = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS;
                        break;
                    case BasisUIGeometry.KEYBOARD_NUMBER:
                        type = InputType.TYPE_CLASS_NUMBER;
                        break;
                    case BasisUIGeometry.KEYBOARD_DECIMAL:
                        type = InputType.TYPE_CLASS_NUMBER | InputType.TYPE_NUMBER_FLAG_DECIMAL;
                        break;
                    case BasisUIGeometry.KEYBOARD_PHONE:
                        type = InputType.TYPE_CLASS_PHONE;
                        break;
                    case BasisUIGeometry.KEYBOARD_URL:
                        type = InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_URI;
                        break;
                    case BasisUIGeometry.KEYBOARD_DEFAULT:
                    default:
                        type = InputType.TYPE_CLASS_TEXT;
                        break;
                }
                if (multiline && (type & InputType.TYPE_MASK_CLASS) == InputType.TYPE_CLASS_TEXT) {
                    type |= InputType.TYPE_TEXT_FLAG_MULTI_LINE;
                }
            }
            if ((type & InputType.TYPE_MASK_CLASS) == InputType.TYPE_CLASS_TEXT) {
                if (autocorrect && !secure) {
                    type |= InputType.TYPE_TEXT_FLAG_AUTO_CORRECT;
                } else {
                    type |= InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS;
                }
            }
            return type;
        }

        private static int computeImeOptions(boolean multiline, int returnKeyType) {
            if (multiline) {
                return EditorInfo.IME_FLAG_NO_EXTRACT_UI;
            }
            int action;
            switch (returnKeyType) {
                case BasisUIGeometry.RETURN_KEY_DONE:
                    action = EditorInfo.IME_ACTION_DONE;
                    break;
                case BasisUIGeometry.RETURN_KEY_GO:
                    action = EditorInfo.IME_ACTION_GO;
                    break;
                case BasisUIGeometry.RETURN_KEY_NEXT:
                    action = EditorInfo.IME_ACTION_NEXT;
                    break;
                case BasisUIGeometry.RETURN_KEY_SEARCH:
                    action = EditorInfo.IME_ACTION_SEARCH;
                    break;
                case BasisUIGeometry.RETURN_KEY_SEND:
                    action = EditorInfo.IME_ACTION_SEND;
                    break;
                case BasisUIGeometry.RETURN_KEY_DEFAULT:
                default:
                    action = EditorInfo.IME_ACTION_UNSPECIFIED;
                    break;
            }
            return action | EditorInfo.IME_FLAG_NO_EXTRACT_UI;
        }

        private void applyNativeVisualProps(
                int autofillKind,
                boolean editable,
                boolean secure,
                boolean autocorrect,
                int keyboardType,
                int returnKeyType,
                int textRgba,
                double fontSize,
                String placeholder,
                double scale) {
            if (!visualPropsInitialized || autofillKind != lastAutofillKind) {
                switch (autofillKind) {
                    case BasisUIGeometry.AUTOFILL_ONE_TIME_CODE:
                        innerEditText.setAutofillHints("smsOTPCode");
                        break;
                    case BasisUIGeometry.AUTOFILL_USERNAME:
                        innerEditText.setAutofillHints(View.AUTOFILL_HINT_USERNAME);
                        break;
                    case BasisUIGeometry.AUTOFILL_PASSWORD:
                        innerEditText.setAutofillHints(View.AUTOFILL_HINT_PASSWORD);
                        break;
                    case BasisUIGeometry.AUTOFILL_EMAIL:
                        innerEditText.setAutofillHints(View.AUTOFILL_HINT_EMAIL_ADDRESS);
                        break;
                    case BasisUIGeometry.AUTOFILL_NONE:
                    default:
                        innerEditText.setAutofillHints();
                        break;
                }
                lastAutofillKind = autofillKind;
            }
            int desiredInputType =
                    computeInputType(this.isMultiline, secure, keyboardType, autocorrect);
            boolean effectiveSecure = secure && !this.isMultiline;
            if (!visualPropsInitialized || desiredInputType != lastInputType) {
                if (innerEditText.getInputType() != desiredInputType) {
                    int prevSelStart = innerEditText.getSelectionStart();
                    int prevSelEnd = innerEditText.getSelectionEnd();
                    innerEditText.setInputType(desiredInputType);
                    Editable ed = innerEditText.getText();
                    if (ed != null && prevSelStart >= 0 && prevSelEnd >= 0) {
                        int len = ed.length();
                        int s = BasisUIGeometry.clampInt(Math.min(prevSelStart, prevSelEnd), 0, len);
                        int e = BasisUIGeometry.clampInt(Math.max(prevSelStart, prevSelEnd), s, len);
                        innerEditText.setSelection(s, e);
                    }
                }
                lastInputType = desiredInputType;
            }
            if ((!visualPropsInitialized && effectiveSecure)
                    || (visualPropsInitialized && effectiveSecure != lastSecure)) {
                int prevSelStart = innerEditText.getSelectionStart();
                int prevSelEnd = innerEditText.getSelectionEnd();
                if (effectiveSecure) {
                    innerEditText.setTransformationMethod(PasswordTransformationMethod.getInstance());
                } else if (this.isMultiline) {
                    innerEditText.setTransformationMethod(null);
                } else {
                    innerEditText.setTransformationMethod(
                            SingleLineTransformationMethod.getInstance());
                }
                Editable ed = innerEditText.getText();
                if (ed != null && prevSelStart >= 0 && prevSelEnd >= 0) {
                    int len = ed.length();
                    int s = BasisUIGeometry.clampInt(Math.min(prevSelStart, prevSelEnd), 0, len);
                    int e = BasisUIGeometry.clampInt(Math.max(prevSelStart, prevSelEnd), s, len);
                    innerEditText.setSelection(s, e);
                }
                lastSecure = effectiveSecure;
            } else if (!visualPropsInitialized) {
                lastSecure = false;
            }
            int desiredImeOptions = computeImeOptions(this.isMultiline, returnKeyType);
            if (!visualPropsInitialized || desiredImeOptions != lastImeOptions) {
                if (innerEditText.getImeOptions() != desiredImeOptions) {
                    innerEditText.setImeOptions(desiredImeOptions);
                }
                lastImeOptions = desiredImeOptions;
            }
            boolean effectiveEditable = editable && !this.disabled;
            if (!visualPropsInitialized || effectiveEditable != lastEditable) {
                innerEditText.setEnabled(effectiveEditable);
                innerEditText.setFocusable(effectiveEditable);
                innerEditText.setFocusableInTouchMode(effectiveEditable);
                lastEditable = effectiveEditable;
            }
            int textArgb = BasisUIGeometry.rgbaToArgb(textRgba);
            if (!visualPropsInitialized || textArgb != lastTextArgb) {
                innerEditText.setTextColor(textArgb);
                lastTextArgb = textArgb;
            }
            float fontSizePx = (float) (fontSize * scale);
            if (!visualPropsInitialized || Math.abs(fontSizePx - lastFontSizePx) > 0.01f) {
                innerEditText.setTextSize(TypedValue.COMPLEX_UNIT_PX, fontSizePx);
                lastFontSizePx = fontSizePx;
            }
            String safePlaceholder = (placeholder != null) ? placeholder : "";
            if (!visualPropsInitialized || !safePlaceholder.equals(lastPlaceholder)) {
                innerEditText.setHint(safePlaceholder);
                lastPlaceholder = safePlaceholder;
            }
            visualPropsInitialized = true;
        }

        public void applyTextInputProps(
                int basisVersion,
                int selStart,
                int selEnd,
                int markedStart,
                int markedEnd,
                int inputFlags,
                int autofillKind,
                int keyboardType,
                int returnKeyType,
                int textRgba,
                double fontSize,
                String text,
                String placeholder,
                boolean isFullSync,
                double scale) {
            installing = true;
            this.needsFocusCorrection = false;
            try {
                this.hasTextInputProps = true;
                this.autofillKind = autofillKind;
                this.keyboardType = keyboardType;
                this.returnKeyType = returnKeyType;
                this.isMultiline =
                        (inputFlags & BasisUIGeometry.TEXT_INPUT_FLAG_MULTILINE) != 0;
                this.editable =
                        (inputFlags & BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE) != 0;
                this.secure =
                        (inputFlags & BasisUIGeometry.TEXT_INPUT_FLAG_SECURE) != 0;
                this.autocorrect =
                        (inputFlags & BasisUIGeometry.TEXT_INPUT_FLAG_AUTOCORRECT) != 0;
                this.textRgba = textRgba;
                this.fontSize = fontSize;
                this.placeholderText = (placeholder != null) ? placeholder : "";

                applyNativeVisualProps(
                        autofillKind,
                        this.editable,
                        this.secure,
                        this.autocorrect,
                        this.keyboardType,
                        this.returnKeyType,
                        textRgba,
                        fontSize,
                        this.placeholderText,
                        scale);

                if (isFullSync) {
                    this.localVersion = basisVersion;
                }

                boolean wantFocused =
                        (inputFlags & BasisUIGeometry.TEXT_INPUT_FLAG_FOCUSED) != 0;
                if (isFullSync || basisVersion >= this.localVersion) {
                    if (isInIsolatedSubtree()) {
                        this.lastFocused = wantFocused;
                    } else {
                        if (wantFocused) {
                            if (!innerEditText.isFocused()) {
                                innerEditText.requestFocus();
                            }
                        } else {
                            if (innerEditText.isFocused()) {
                                if (hostSink != null) {
                                    hostSink.focusFallbackContainer();
                                } else {
                                    innerEditText.clearFocus();
                                }
                            }
                        }
                        boolean isNowFocused = innerEditText.isFocused();
                        this.lastFocused = isNowFocused;
                        if (wantFocused && !isNowFocused) {
                            this.needsFocusCorrection = true;
                        }
                    }
                }

                boolean applyTextSel =
                        (inputFlags & BasisUIGeometry.TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION) != 0;
                if (applyTextSel) {
                    boolean hasLiveMarked = hasLiveComposingSpan();
                    if (isFullSync || (basisVersion >= this.localVersion && !hasLiveMarked)) {
                        String safeText = (text != null) ? text : "";
                        Editable ed = innerEditText.getText();
                        String curText = (ed != null) ? ed.toString() : "";
                        if (isFullSync || !curText.equals(safeText)) {
                            if (ed != null) {
                                ed.replace(0, ed.length(), safeText);
                            } else {
                                innerEditText.setText(safeText, EditText.BufferType.EDITABLE);
                            }
                            watchComposingSpans();
                            if (!isFullSync) {
                                appliedWriteCount += 1;
                            }
                        }
                        if (isFullSync
                                && markedStart >= 0
                                && markedEnd >= markedStart
                                && markedEnd <= safeText.length()) {
                            InputConnection ic =
                                    innerEditText.onCreateInputConnection(new EditorInfo());
                            if (ic != null) {
                                ic.setComposingRegion(markedStart, markedEnd);
                            }
                        }
                        int len = safeText.length();
                        int s = BasisUIGeometry.clampInt(selStart, 0, len);
                        int e = BasisUIGeometry.clampInt(selEnd, s, len);
                        cachedSelStart = s;
                        cachedSelEnd = e;
                        if (innerEditText.getSelectionStart() != s
                                || innerEditText.getSelectionEnd() != e) {
                            innerEditText.setSelection(s, e);
                        }
                        recordLastSnapshotFromLive();
                    } else {
                        ignoredStaleWriteCount += 1;
                    }
                }
            } finally {
                installing = false;
            }
            if (this.needsFocusCorrection
                    && (hostSink == null || !hostSink.isApplyingDownlinkFrame())) {
                emitFocusCorrectionIfNeeded();
            }
        }

        @Override
        public boolean applyLayoutFrame(
                double x, double y, double width, double height, double scale) {
            int prevW = pixelWidth();
            int prevH = pixelHeight();
            boolean hadFrame = hasAppliedFrame;
            boolean changed = super.applyLayoutFrame(x, y, width, height, scale);
            int nextW = pixelWidth();
            int nextH = pixelHeight();
            if (!hadFrame || prevW != nextW || prevH != nextH) {
                ViewGroup.LayoutParams lp = innerEditText.getLayoutParams();
                if (lp == null) {
                    innerEditText.setLayoutParams(new ViewGroup.LayoutParams(nextW, nextH));
                } else if (lp.width != nextW || lp.height != nextH) {
                    lp.width = nextW;
                    lp.height = nextH;
                    if (lastMeasuredChildW >= 0) {
                        innerEditText.requestLayout();
                    }
                }
            }
            return changed;
        }

        @Override
        public void applyBoxStyle(
                int bgRgba,
                int borderRgba,
                double borderWidth,
                double cornerRadius,
                double opacity,
                int a11yRole,
                String a11yLabel,
                int boxStyleFlags,
                double hitSlopTop,
                double hitSlopLeft,
                double hitSlopBottom,
                double hitSlopRight,
                double pressedOpacity,
                String testId,
                double scale) {
            super.applyBoxStyle(
                    bgRgba,
                    borderRgba,
                    borderWidth,
                    cornerRadius,
                    opacity,
                    a11yRole,
                    a11yLabel,
                    boxStyleFlags,
                    hitSlopTop,
                    hitSlopLeft,
                    hitSlopBottom,
                    hitSlopRight,
                    pressedOpacity,
                    testId,
                    scale);
            String label = (a11yLabel != null) ? a11yLabel : "";
            CharSequence prevDesc = innerEditText.getContentDescription();
            if (prevDesc == null || !label.equals(prevDesc.toString())) {
                innerEditText.setContentDescription(label);
            }
            innerEditText.setTag(this.testId.isEmpty() ? null : this.testId);
            if (visualPropsInitialized) {
                boolean effectiveEditable = this.editable && !this.disabled;
                if (effectiveEditable != lastEditable) {
                    innerEditText.setEnabled(effectiveEditable);
                    innerEditText.setFocusable(effectiveEditable);
                    innerEditText.setFocusableInTouchMode(effectiveEditable);
                    lastEditable = effectiveEditable;
                }
            }
        }

        @Override
        protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
            int w = pixelWidth();
            int h = pixelHeight();
            if (innerEditText != null
                    && (lastMeasuredChildW != w
                            || lastMeasuredChildH != h
                            || innerEditText.isLayoutRequested())) {
                innerEditText.measure(
                        MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY),
                        MeasureSpec.makeMeasureSpec(h, MeasureSpec.EXACTLY));
                lastMeasuredChildW = w;
                lastMeasuredChildH = h;
            }
            setMeasuredDimension(w, h);
        }

        @Override
        protected void onLayout(boolean changed, int l, int t, int r, int b) {
            int w = Math.max(0, r - l);
            int h = Math.max(0, b - t);
            if (innerEditText != null
                    && (lastLaidOutChildW != w
                            || lastLaidOutChildH != h
                            || innerEditText.isLayoutRequested())) {
                innerEditText.layout(0, 0, w, h);
                lastLaidOutChildW = w;
                lastLaidOutChildH = h;
            }
        }

        @Override
        public void detachFromHost() {
            installing = true;
            HostSink sink = hostSink;
            innerEditText.setOnEditorActionListener(null);
            innerEditText.setAccessibilityDelegate(null);
            super.detachFromHost();
            innerEditText.disconnectAllInputConnections();
            Editable ed = innerEditText.getText();
            if (ed != null) {
                ed.removeSpan(spanWatcher);
            }
            if (innerEditText.isFocused() && sink != null) {
                sink.focusFallbackContainer();
            }
        }
    }

    static void releaseNativeFocusForIsolationInSubtree(View root) {
        if (root == null) {
            return;
        }
        if (root instanceof EditTextNodeView) {
            ((EditTextNodeView) root).releaseNativeFocusForIsolation();
        }
        if (root instanceof ViewGroup) {
            ViewGroup vg = (ViewGroup) root;
            for (int i = 0; i < vg.getChildCount(); i++) {
                releaseNativeFocusForIsolationInSubtree(vg.getChildAt(i));
            }
        }
    }

    static void restoreSavedFocusInSubtree(View root) {
        if (root == null) {
            return;
        }
        if (root instanceof EditTextNodeView) {
            ((EditTextNodeView) root).restoreSavedFocusIfNeeded();
        }
        if (root instanceof ViewGroup) {
            ViewGroup vg = (ViewGroup) root;
            for (int i = 0; i < vg.getChildCount(); i++) {
                restoreSavedFocusInSubtree(vg.getChildAt(i));
            }
        }
    }

    /**
     * Base interactive overlay container for NavigationStack and BottomSheet.
     * Persists monotonic gesture transaction IDs via HostSink (per host_gen, DEF-07)
     * and separates accessibility/focus sync from pure geometric transition translation (DEF-09).
     */
    public abstract static class NavOverlayNodeView extends NodeView {
        public boolean hasNavOverlayProps;
        public int navActivePageViewId;
        public int navTransactionId;
        public int navFlags;
        public double navProgress;
        public int focusRestoreCount;
        protected int activeGestureTransactionId;

        public NavOverlayNodeView(Context context, int viewId, int viewKind, HostSink sink) {
            super(context, viewId, viewKind, sink);
            setClipChildren(true);
        }

        public int getActiveGestureTransactionId() {
            return activeGestureTransactionId;
        }

        @Override
        public boolean applyLayoutFrame(
                double x, double y, double width, double height, double scale) {
            boolean changed = super.applyLayoutFrame(x, y, width, height, scale);
            if (hasNavOverlayProps) {
                syncTransitionVisualTransform();
            }
            return changed;
        }

        @Override
        protected void onLayout(boolean changed, int l, int t, int r, int b) {
            super.onLayout(changed, l, t, r, b);
            if (hasNavOverlayProps) {
                syncTransitionVisualTransform();
            }
        }

        public void applyNavOverlayProps(
                int activePageViewId, int transactionId, int flags, double progress) {
            this.hasNavOverlayProps = true;
            this.navActivePageViewId = activePageViewId;
            this.navTransactionId = transactionId;
            this.navFlags = flags;
            this.navProgress = BasisUIGeometry.clampUnitProgress(progress);
            if (hostSink != null) {
                hostSink.noteObservedNavTransactionId(viewId, transactionId);
            }
            if ((flags & BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS) != 0) {
                this.focusRestoreCount += 1;
            }
            syncOverlayAccessibilityAndFocus();
            syncTransitionVisualTransform();
        }

        protected abstract void syncOverlayAccessibilityAndFocus();

        protected abstract void syncTransitionVisualTransform();

        public int beginInteractiveTransaction() {
            if (hostSink == null || activeGestureTransactionId > 0) {
                return 0;
            }
            int txId = hostSink.nextNavTransactionId(viewId);
            if (txId <= 0) {
                return 0;
            }
            if (hostSink.dispatchNavTransaction(
                    viewId, BasisUIGeometry.NAV_TX_START, txId, 0.0)) {
                activeGestureTransactionId = txId;
                return txId;
            }
            return 0;
        }

        public boolean updateInteractiveTransactionProgress(double progress) {
            if (hostSink == null || activeGestureTransactionId <= 0) {
                return false;
            }
            return hostSink.dispatchNavTransaction(
                    viewId,
                    BasisUIGeometry.NAV_TX_PROGRESS,
                    activeGestureTransactionId,
                    BasisUIGeometry.clampUnitProgress(progress));
        }

        public boolean cancelInteractiveTransaction() {
            int txId = activeGestureTransactionId;
            activeGestureTransactionId = 0;
            if (hostSink == null || txId <= 0) {
                return false;
            }
            return hostSink.dispatchNavTransaction(
                    viewId, BasisUIGeometry.NAV_TX_CANCEL, txId, 0.0);
        }

        public boolean commitInteractiveTransaction() {
            int txId = activeGestureTransactionId;
            activeGestureTransactionId = 0;
            if (hostSink == null || txId <= 0) {
                return false;
            }
            return hostSink.dispatchNavTransaction(
                    viewId, BasisUIGeometry.NAV_TX_COMMIT, txId, 0.0);
        }

        @Override
        public void detachFromHost() {
            activeGestureTransactionId = 0;
            setTranslationX(0f);
            setTranslationY(0f);
            super.detachFromHost();
        }
    }

    /**
     * Composable NavigationStack container supporting Android Predictive Back / interactive
     * swipe-back transactions, lower-page TalkBack isolation, focus restore, and translation sync.
     */
    public static final class NavStackNodeView extends NavOverlayNodeView {
        public NavStackNodeView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_NAVIGATION_STACK, sink);
        }

        public int getPageCount() {
            int count = 0;
            for (int i = 0; i < getChildCount(); i++) {
                if (getChildAt(i) instanceof NodeView) {
                    count += 1;
                }
            }
            return count;
        }

        public boolean canPop() {
            return getPageCount() > 1;
        }

        public int onPredictiveBackStarted() {
            return beginInteractiveTransaction();
        }

        public boolean onPredictiveBackProgressed(float progress) {
            return updateInteractiveTransactionProgress(progress);
        }

        public boolean onPredictiveBackCancelled() {
            return cancelInteractiveTransaction();
        }

        public boolean onPredictiveBackInvoked() {
            if (activeGestureTransactionId <= 0) {
                if (beginInteractiveTransaction() <= 0) {
                    return false;
                }
            }
            return commitInteractiveTransaction();
        }

        @Override
        protected void syncOverlayAccessibilityAndFocus() {
            boolean isolate = (navFlags & BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE) != 0;
            boolean restoreFocus = (navFlags & BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS) != 0;
            NodeView activeView = null;
            for (int i = 0; i < getChildCount(); i++) {
                View sub = getChildAt(i);
                if (!(sub instanceof NodeView)) {
                    continue;
                }
                NodeView child = (NodeView) sub;
                boolean isActive = (child.viewId == navActivePageViewId);
                child.setA11yIsolated(isolate && !isActive);
                if (isActive) {
                    activeView = child;
                }
            }
            if (restoreFocus && activeView != null) {
                restoreSavedFocusInSubtree(activeView);
                activeView.sendAccessibilityEvent(AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED);
            }
        }

        @Override
        protected void syncTransitionVisualTransform() {
            int wPx = pixelWidth();
            float shiftXPx =
                    (navProgress > 0.0 && wPx > 0)
                            ? (float) (navProgress * (double) wPx)
                            : 0f;
            for (int i = 0; i < getChildCount(); i++) {
                View sub = getChildAt(i);
                if (!(sub instanceof NodeView)) {
                    continue;
                }
                NodeView child = (NodeView) sub;
                boolean isActive = (child.viewId == navActivePageViewId);
                child.setTranslationX((isActive && shiftXPx > 0f) ? shiftXPx : 0f);
            }
        }
    }

    static void syncOverlayDirectChildPages(
            NavOverlayNodeView overlay, boolean hideInactive, View excludingView) {
        if (overlay == null || !overlay.hasNavOverlayProps) {
            return;
        }
        boolean isolate = (overlay.navFlags & BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE) != 0;
        for (int i = 0; i < overlay.getChildCount(); i++) {
            View sub = overlay.getChildAt(i);
            if (sub == excludingView || !(sub instanceof NodeView)) {
                continue;
            }
            NodeView child = (NodeView) sub;
            boolean isActive = (child.viewId == overlay.navActivePageViewId);
            boolean shouldIsolate = (isolate && !isActive);
            child.setA11yIsolated(shouldIsolate);
            if (hideInactive) {
                child.setOverlayHidden(shouldIsolate);
            }
        }
    }

    private static boolean isClosedModalOrSheet(View view) {
        if (view instanceof ModalDialogNodeView) {
            return !((ModalDialogNodeView) view).isModalOpen();
        }
        if (view instanceof BottomSheetNodeView) {
            return !((BottomSheetNodeView) view).isSheetOpen();
        }
        return false;
    }

    static void restoreFocusAfterOverlayClose(
            ViewGroup parent, View closingView, boolean hasAnyIsolating) {
        if (parent == null) {
            return;
        }
        if (hasAnyIsolating) {
            NodeView topOverlay = null;
            for (int i = 0; i < parent.getChildCount(); i++) {
                View sub = parent.getChildAt(i);
                if (sub == closingView) {
                    continue;
                }
                if (sub instanceof ModalDialogNodeView) {
                    ModalDialogNodeView modal = (ModalDialogNodeView) sub;
                    if (modal.isActivelyIsolatingSiblings() && !modal.isA11yIsolated()) {
                        topOverlay = modal;
                    }
                } else if (sub instanceof BottomSheetNodeView) {
                    BottomSheetNodeView sheet = (BottomSheetNodeView) sub;
                    if (sheet.isActivelyIsolatingSiblings() && !sheet.isA11yIsolated()) {
                        topOverlay = sheet;
                    }
                }
            }
            if (topOverlay != null) {
                restoreSavedFocusInSubtree(topOverlay);
                topOverlay.sendAccessibilityEvent(AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED);
            }
            return;
        }
        List<NodeView> siblings = new ArrayList<>();
        for (int i = 0; i < parent.getChildCount(); i++) {
            View sub = parent.getChildAt(i);
            if (sub != closingView && sub instanceof NodeView) {
                NodeView sib = (NodeView) sub;
                if (!sib.isA11yIsolated() && !sib.isStyleHidden() && !isClosedModalOrSheet(sib)) {
                    siblings.add(sib);
                }
            }
        }
        Collections.sort(siblings, (a, b) -> Integer.compare(a.viewId, b.viewId));
        for (NodeView sib : siblings) {
            restoreSavedFocusInSubtree(sib);
        }
        if (!siblings.isEmpty()) {
            siblings.get(0).sendAccessibilityEvent(AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED);
        }
    }

    public static boolean syncParentBottomSheetIsolation(
            ViewGroup parentContainer, View excludingView) {
        if (parentContainer == null) {
            return false;
        }
        if (parentContainer instanceof NavStackNodeView) {
            syncOverlayDirectChildPages((NavOverlayNodeView) parentContainer, false, excludingView);
            return false;
        }
        if (parentContainer instanceof BottomSheetNodeView
                || parentContainer instanceof ModalDialogNodeView) {
            syncOverlayDirectChildPages((NavOverlayNodeView) parentContainer, true, excludingView);
            return false;
        }
        ModalDialogNodeView topmostModal = null;
        for (int i = 0; i < parentContainer.getChildCount(); i++) {
            View sub = parentContainer.getChildAt(i);
            if (sub == excludingView) {
                continue;
            }
            if (sub instanceof ModalDialogNodeView) {
                ModalDialogNodeView modal = (ModalDialogNodeView) sub;
                if (modal.isActivelyIsolatingSiblings()) {
                    topmostModal = modal;
                }
            }
        }
        if (topmostModal != null) {
            for (int i = 0; i < parentContainer.getChildCount(); i++) {
                View sub = parentContainer.getChildAt(i);
                if (sub == excludingView || !(sub instanceof NodeView)) {
                    continue;
                }
                NodeView child = (NodeView) sub;
                child.setA11yIsolated(child != topmostModal);
            }
            return true;
        }
        boolean hasIsolatingSheet = false;
        for (int i = 0; i < parentContainer.getChildCount(); i++) {
            View sub = parentContainer.getChildAt(i);
            if (sub == excludingView) {
                continue;
            }
            if (sub instanceof BottomSheetNodeView
                    && ((BottomSheetNodeView) sub).isActivelyIsolatingSiblings()) {
                hasIsolatingSheet = true;
                break;
            }
        }
        for (int i = 0; i < parentContainer.getChildCount(); i++) {
            View sub = parentContainer.getChildAt(i);
            if (sub == excludingView || !(sub instanceof NodeView)) {
                continue;
            }
            NodeView child = (NodeView) sub;
            boolean isIsolatingSelf =
                    (child instanceof BottomSheetNodeView)
                            && ((BottomSheetNodeView) child).isActivelyIsolatingSiblings();
            child.setA11yIsolated(!isIsolatingSelf && hasIsolatingSheet);
        }
        return hasIsolatingSheet;
    }

    /**
     * Composable BottomSheet container supporting drag-to-dismiss transactions, unified parent-level
     * multi-sheet TalkBack/touch/focus isolation (R-10, D-04, DEF-08), and layout-order-independent
     * vertical transition translation (DEF-09).
     */
    public static final class BottomSheetNodeView extends NavOverlayNodeView {
        private final int touchSlop;
        private final int minDismissVelocityPxPerSec;
        private boolean detached;
        private boolean trackingDown;
        private boolean draggingSheet;
        private int activePointerId = MotionEvent.INVALID_POINTER_ID;
        private float downRawX;
        private float downRawY;
        private float dragOriginRawY;
        private VelocityTracker velocityTracker;

        public BottomSheetNodeView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_BOTTOM_SHEET, sink);
            ViewConfiguration vc = ViewConfiguration.get(context);
            this.touchSlop = vc.getScaledTouchSlop();
            this.minDismissVelocityPxPerSec =
                    Math.max(vc.getScaledMinimumFlingVelocity() * 4, 600);
        }

        public int getTouchSlop() {
            return touchSlop;
        }

        public int getMinDismissVelocityPxPerSec() {
            return minDismissVelocityPxPerSec;
        }

        private void addMovementForVelocity(MotionEvent event) {
            if (velocityTracker == null) {
                velocityTracker = VelocityTracker.obtain();
            }
            MotionEvent copy = MotionEvent.obtain(event);
            copy.setLocation(event.getRawX(), event.getRawY());
            velocityTracker.addMovement(copy);
            copy.recycle();
        }

        private void resetTouchTracking() {
            trackingDown = false;
            draggingSheet = false;
            activePointerId = MotionEvent.INVALID_POINTER_ID;
            if (velocityTracker != null) {
                velocityTracker.recycle();
                velocityTracker = null;
            }
        }

        public boolean isSheetOpen() {
            return (navFlags & BasisUIGeometry.NAV_FLAG_SHEET_OPEN) != 0;
        }

        public boolean isActivelyIsolatingSiblings() {
            if (detached || styleHidden || getParent() == null) {
                return false;
            }
            boolean isOpen = (navFlags & BasisUIGeometry.NAV_FLAG_SHEET_OPEN) != 0;
            boolean isolate = (navFlags & BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE) != 0;
            return isOpen && isolate;
        }

        @Override
        protected void onAttachedToWindow() {
            super.onAttachedToWindow();
            if (!detached && getParent() instanceof ViewGroup) {
                syncParentBottomSheetIsolation((ViewGroup) getParent(), null);
            }
        }

        @Override
        protected void onDetachedFromWindow() {
            if (!detached && getParent() instanceof ViewGroup) {
                syncParentBottomSheetIsolation((ViewGroup) getParent(), this);
            }
            super.onDetachedFromWindow();
        }

        @Override
        protected void syncOverlayAccessibilityAndFocus() {
            boolean isOpen = isSheetOpen();
            boolean restoreFocus = (navFlags & BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS) != 0;

            syncOverlayDirectChildPages(this, true, null);
            setClickable(isOpen);
            ViewParent p = getParent();
            if (p instanceof ViewGroup && !(p instanceof NavStackNodeView)) {
                ViewGroup parent = (ViewGroup) p;
                boolean hasAnyIsolating = syncParentBottomSheetIsolation(parent, null);
                if (!isOpen && !hasAnyIsolating && restoreFocus) {
                    restoreFocusAfterOverlayClose(parent, this, false);
                }
            } else {
                setA11yIsolated(false);
            }
        }

        @Override
        protected void syncTransitionVisualTransform() {
            boolean isOpen = isSheetOpen();
            int hPx = pixelHeight();
            float shiftYPx =
                    (isOpen && navProgress > 0.0 && hPx > 0)
                            ? (float) (navProgress * (double) hPx)
                            : 0f;
            setTranslationY(shiftYPx);
        }

        @Override
        public boolean onInterceptTouchEvent(MotionEvent event) {
            if (!isSheetOpen()) {
                resetTouchTracking();
                return false;
            }
            int action = event.getActionMasked();
            if (action == MotionEvent.ACTION_DOWN) {
                resetTouchTracking();
                trackingDown = true;
                activePointerId = event.getPointerId(0);
                downRawX = event.getRawX();
                downRawY = event.getRawY();
                dragOriginRawY = downRawY;
                addMovementForVelocity(event);
                return false;
            } else if (action == MotionEvent.ACTION_MOVE) {
                if (draggingSheet) {
                    return true;
                }
                if (!trackingDown) {
                    return false;
                }
                addMovementForVelocity(event);
                float dx = Math.abs(event.getRawX() - downRawX);
                float dy = event.getRawY() - downRawY;
                if (dy > (float) touchSlop && dy > dx) {
                    if (beginInteractiveTransaction() > 0) {
                        draggingSheet = true;
                        dragOriginRawY = downRawY;
                        ViewParent parent = getParent();
                        if (parent != null) {
                            parent.requestDisallowInterceptTouchEvent(true);
                        }
                        float hPx = Math.max(1f, (float) pixelHeight());
                        double progress =
                                BasisUIGeometry.clampUnitProgress(
                                        (double) (event.getRawY() - dragOriginRawY) / (double) hPx);
                        updateInteractiveTransactionProgress(progress);
                        return true;
                    }
                }
                return false;
            } else if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL) {
                if (!draggingSheet) {
                    resetTouchTracking();
                }
                return false;
            }
            return false;
        }

        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (!isSheetOpen()) {
                resetTouchTracking();
                return false;
            }
            int action = event.getActionMasked();
            float hPx = Math.max(1f, (float) pixelHeight());
            if (action == MotionEvent.ACTION_DOWN) {
                if (!trackingDown) {
                    resetTouchTracking();
                    trackingDown = true;
                    activePointerId = event.getPointerId(0);
                    downRawX = event.getRawX();
                    downRawY = event.getRawY();
                    dragOriginRawY = downRawY;
                    addMovementForVelocity(event);
                }
                return true;
            } else if (action == MotionEvent.ACTION_MOVE) {
                if (!trackingDown && !draggingSheet) {
                    return true;
                }
                addMovementForVelocity(event);
                if (!draggingSheet) {
                    float dx = Math.abs(event.getRawX() - downRawX);
                    float dy = event.getRawY() - downRawY;
                    if (dy > (float) touchSlop && dy > dx) {
                        if (beginInteractiveTransaction() > 0) {
                            draggingSheet = true;
                            dragOriginRawY = downRawY;
                            ViewParent parent = getParent();
                            if (parent != null) {
                                parent.requestDisallowInterceptTouchEvent(true);
                            }
                        }
                    }
                }
                if (draggingSheet) {
                    double progress =
                            BasisUIGeometry.clampUnitProgress(
                                    (double) (event.getRawY() - dragOriginRawY) / (double) hPx);
                    updateInteractiveTransactionProgress(progress);
                }
                return true;
            } else if (action == MotionEvent.ACTION_UP) {
                if (draggingSheet) {
                    addMovementForVelocity(event);
                    float velocityY = 0f;
                    if (velocityTracker != null) {
                        velocityTracker.computeCurrentVelocity(1000);
                        velocityY =
                                (activePointerId != MotionEvent.INVALID_POINTER_ID)
                                        ? velocityTracker.getYVelocity(activePointerId)
                                        : velocityTracker.getYVelocity();
                    }
                    double progress =
                            BasisUIGeometry.clampUnitProgress(
                                    (double) (event.getRawY() - dragOriginRawY) / (double) hPx);
                    resetTouchTracking();
                    if (progress >= 0.45
                            || (progress > 0.0 && velocityY >= (float) minDismissVelocityPxPerSec)) {
                        commitInteractiveTransaction();
                    } else {
                        cancelInteractiveTransaction();
                    }
                } else {
                    resetTouchTracking();
                }
                return true;
            } else if (action == MotionEvent.ACTION_CANCEL) {
                boolean wasDragging = draggingSheet;
                resetTouchTracking();
                if (wasDragging) {
                    cancelInteractiveTransaction();
                }
                return true;
            }
            return true;
        }

        @Override
        public void detachFromHost() {
            detached = true;
            resetTouchTracking();
            if (getParent() instanceof ViewGroup) {
                syncParentBottomSheetIsolation((ViewGroup) getParent(), this);
            }
            super.detachFromHost();
        }
    }

    /**
     * Headless top-level ModalDialog overlay container. Intercepts hits and applies
     * highest-priority two-level sibling TalkBack/touch/focus isolation when open,
     * with NO vertical drag gesture and NO vertical translation animation.
     */
    public static final class ModalDialogNodeView extends NavOverlayNodeView {
        private boolean detached;

        public ModalDialogNodeView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_MODAL_DIALOG, sink);
            setClickable(false);
        }

        public boolean isModalOpen() {
            return navActivePageViewId > 0;
        }

        public boolean isActivelyIsolatingSiblings() {
            if (detached || styleHidden || getParent() == null) {
                return false;
            }
            boolean isolate = (navFlags & BasisUIGeometry.NAV_FLAG_MODAL_A11Y_ISOLATE) != 0;
            return isModalOpen() && isolate;
        }

        @Override
        protected void onAttachedToWindow() {
            super.onAttachedToWindow();
            if (!detached && getParent() instanceof ViewGroup) {
                syncParentBottomSheetIsolation((ViewGroup) getParent(), null);
            }
        }

        @Override
        protected void onDetachedFromWindow() {
            if (!detached && getParent() instanceof ViewGroup) {
                syncParentBottomSheetIsolation((ViewGroup) getParent(), this);
            }
            super.onDetachedFromWindow();
        }

        @Override
        protected void syncOverlayAccessibilityAndFocus() {
            boolean isOpen = isModalOpen();
            boolean restoreFocus = (navFlags & BasisUIGeometry.NAV_FLAG_RESTORE_FOCUS) != 0;

            syncOverlayDirectChildPages(this, true, null);
            setClickable(isOpen);
            ViewParent p = getParent();
            if (p instanceof ViewGroup && !(p instanceof NavStackNodeView)) {
                ViewGroup parent = (ViewGroup) p;
                boolean hasAnyIsolating = syncParentBottomSheetIsolation(parent, null);
                if (!isOpen && restoreFocus) {
                    restoreFocusAfterOverlayClose(parent, this, hasAnyIsolating);
                }
            } else {
                setA11yIsolated(false);
            }
        }

        @Override
        protected void syncTransitionVisualTransform() {
            // ModalDialog does not apply vertical drag translation animation.
            setTranslationY(0f);
        }

        @Override
        public boolean dispatchTouchEvent(MotionEvent ev) {
            if (a11yIsolated || styleHidden || overlayHidden || !isModalOpen()) {
                return false;
            }
            return super.dispatchTouchEvent(ev);
        }

        @Override
        public void detachFromHost() {
            detached = true;
            if (getParent() instanceof ViewGroup) {
                syncParentBottomSheetIsolation((ViewGroup) getParent(), this);
            }
            super.detachFromHost();
        }
    }

    /**
     * Immutable-id virtual accessibility node inside CanvasNodeView exposed via
     * Android AccessibilityNodeProvider for TalkBack.
     */
    public static final class CanvasA11yNode {
        public final int itemId;
        public int role;
        public int actionsMask;
        public double x;
        public double y;
        public double w;
        public double h;
        public String label = "";
        public String value = "";

        public CanvasA11yNode(int itemId) {
            this.itemId = itemId;
        }

        public void update(
                int role,
                int actionsMask,
                double x,
                double y,
                double w,
                double h,
                String label,
                String value) {
            this.role = role;
            this.actionsMask = actionsMask;
            this.x = x;
            this.y = y;
            this.w = w;
            this.h = h;
            this.label = (label != null) ? label : "";
            this.value = (value != null) ? value : "";
        }
    }

    /**
     * Composable multi-instance @locus 2D vector canvas view backed by a persistent Bitmap + Canvas,
     * single-pass exact physical damage-rect union clipping via WINDING Path, synchronous multi-touch
     * JNI arbitration with requestDisallowInterceptTouchEvent, and TalkBack AccessibilityNodeProvider.
     */
    public static final class CanvasNodeView extends NodeView {
        private Bitmap backingBitmap;
        private Canvas backingCanvas;
        private int backingWidthPx;
        private int backingHeightPx;
        private double backingScale = 1.0;

        public boolean hasCanvasFrame;
        public double canvasLogicalWidth;
        public double canvasLogicalHeight;
        public int canvasFrameCount;
        public int canvasRedrawCount;
        public int canvasFullRedrawCount;
        private boolean preventingParentScroll;

        private int[] heldTextIds = new int[0];
        private final List<CanvasA11yNode> a11yNodes = new ArrayList<>();
        private final Set<Integer> activeConsumedPointers = new HashSet<>();
        private final Set<ScrollNodeView> blockedAncestors =
                Collections.newSetFromMap(new WeakHashMap<>());

        private final Paint backingPaint = new Paint(Paint.FILTER_BITMAP_FLAG);
        private final Rect dstRect = new Rect();
        private final Paint locusFillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint locusStrokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint locusImagePaint = new Paint();
        private final Matrix locusMatrix = new Matrix();
        private final RectF locusRectF = new RectF();
        private final Rect locusSrcRect = new Rect();
        private final float[] locusRadii = new float[8];
        private final AccessibilityNodeProvider a11yProvider;

        public CanvasNodeView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_CANVAS_VIEW, sink);
            setClipChildren(true);
            setClickable(true);
            setFocusable(true);
            locusFillPaint.setStyle(Paint.Style.FILL);
            locusStrokePaint.setStyle(Paint.Style.STROKE);
            locusImagePaint.setFilterBitmap(false);
            locusImagePaint.setAntiAlias(false);
            this.a11yProvider = new CanvasAccessibilityNodeProvider();
        }

        public boolean hasBacking() {
            return backingBitmap != null && !backingBitmap.isRecycled();
        }

        public int getBackingWidthPx() {
            return backingWidthPx;
        }

        public int getBackingHeightPx() {
            return backingHeightPx;
        }

        public double getBackingScale() {
            return backingScale;
        }

        public boolean isPreventingParentScroll() {
            return preventingParentScroll;
        }

        public int[] getHeldTextIds() {
            return heldTextIds;
        }

        public int getHeldTextCount() {
            return heldTextIds.length;
        }

        public void replaceHeldTextIds(int[] nextIds) {
            this.heldTextIds = (nextIds != null) ? nextIds : new int[0];
        }

        public List<CanvasA11yNode> getCanvasA11yNodes() {
            return Collections.unmodifiableList(a11yNodes);
        }

        public void discardBacking() {
            if (backingBitmap != null) {
                if (!backingBitmap.isRecycled()) {
                    backingBitmap.recycle();
                }
                backingBitmap = null;
                backingCanvas = null;
                if (hostSink != null) {
                    hostSink.noteCanvasBackingReleased();
                }
            }
            backingWidthPx = 0;
            backingHeightPx = 0;
            invalidate();
        }

        public boolean notifyBackingLost() {
            discardBacking();
            if (hostSink == null) {
                return false;
            }
            return hostSink.dispatchCanvasBackingLost(viewId);
        }

        private boolean ensureBacking(int targetW, int targetH, double targetScale) {
            if (backingBitmap != null
                    && !backingBitmap.isRecycled()
                    && backingWidthPx == targetW
                    && backingHeightPx == targetH
                    && backingScale == targetScale) {
                return false;
            }
            discardBacking();
            backingBitmap = Bitmap.createBitmap(targetW, targetH, Bitmap.Config.ARGB_8888);
            backingCanvas = new Canvas(backingBitmap);
            backingWidthPx = targetW;
            backingHeightPx = targetH;
            backingScale = targetScale;
            if (hostSink != null) {
                hostSink.noteCanvasBackingAllocated();
            }
            return true;
        }

        public boolean applyCanvasFrame(
                int canvasFlags,
                double logicalWidth,
                double logicalHeight,
                double scale,
                byte[] frameBytes,
                int wireOffset,
                int wireLen) {
            this.hasCanvasFrame = true;
            this.canvasLogicalWidth = logicalWidth;
            this.canvasLogicalHeight = logicalHeight;
            this.canvasFrameCount += 1;

            if (wireLen == 0) {
                if ((canvasFlags & BasisUIGeometry.CANVAS_FLAG_FULL_REDRAW) != 0
                        && backingCanvas != null) {
                    backingCanvas.drawColor(0, PorterDuff.Mode.CLEAR);
                    invalidate();
                }
                return true;
            }

            if (hostSink == null) {
                return false;
            }
            int[] dims = hostSink.computeCanvasBackingSize(logicalWidth, logicalHeight, scale);
            if (dims == null || dims.length != 2 || dims[0] <= 0 || dims[1] <= 0) {
                discardBacking();
                return false;
            }
            int targetW = dims[0];
            int targetH = dims[1];

            boolean fullRedraw = (canvasFlags & BasisUIGeometry.CANVAS_FLAG_FULL_REDRAW) != 0;
            boolean recreated = ensureBacking(targetW, targetH, scale);
            if (recreated) {
                fullRedraw = true;
            }
            if (fullRedraw && backingCanvas != null) {
                backingCanvas.drawColor(0, PorterDuff.Mode.CLEAR);
            }

            boolean ok =
                    hostSink.decodeLocusWire(
                            viewId, frameBytes, wireOffset, wireLen, scale, targetW, targetH);
            if (!ok) {
                return false;
            }
            this.canvasRedrawCount += 1;
            if (fullRedraw) {
                this.canvasFullRedrawCount += 1;
            }
            invalidate();
            return true;
        }

        private Path buildRoundedRectPath(
                double x,
                double y,
                double w,
                double h,
                double tlX,
                double tlY,
                double trX,
                double trY,
                double brX,
                double brY,
                double blX,
                double blY) {
            Path path = new Path();
            if (w <= 0.0 || h <= 0.0) {
                return path;
            }
            double maxR = Math.min(w, h) * 0.5;
            locusRadii[0] = (float) Math.max(0.0, Math.min(tlX, maxR));
            locusRadii[1] = (float) Math.max(0.0, Math.min(tlY, maxR));
            locusRadii[2] = (float) Math.max(0.0, Math.min(trX, maxR));
            locusRadii[3] = (float) Math.max(0.0, Math.min(trY, maxR));
            locusRadii[4] = (float) Math.max(0.0, Math.min(brX, maxR));
            locusRadii[5] = (float) Math.max(0.0, Math.min(brY, maxR));
            locusRadii[6] = (float) Math.max(0.0, Math.min(blX, maxR));
            locusRadii[7] = (float) Math.max(0.0, Math.min(blY, maxR));
            locusRectF.set((float) x, (float) y, (float) (x + w), (float) (y + h));
            path.addRoundRect(locusRectF, locusRadii, Path.Direction.CW);
            return path;
        }

        private Path readVectorPath(
                int fillRule, int[] cmdInts, int[] ip, double[] cmdDoubles, int[] dp) {
            Path path = new Path();
            path.setFillType(fillRule == 1 ? Path.FillType.EVEN_ODD : Path.FillType.WINDING);
            int count = cmdInts[ip[0]++];
            for (int i = 0; i < count; i++) {
                int tag = cmdInts[ip[0]++];
                switch (tag) {
                    case 0: {
                        float x = (float) cmdDoubles[dp[0]++];
                        float y = (float) cmdDoubles[dp[0]++];
                        path.moveTo(x, y);
                        break;
                    }
                    case 1: {
                        float x = (float) cmdDoubles[dp[0]++];
                        float y = (float) cmdDoubles[dp[0]++];
                        path.lineTo(x, y);
                        break;
                    }
                    case 2: {
                        float x1 = (float) cmdDoubles[dp[0]++];
                        float y1 = (float) cmdDoubles[dp[0]++];
                        float x2 = (float) cmdDoubles[dp[0]++];
                        float y2 = (float) cmdDoubles[dp[0]++];
                        path.quadTo(x1, y1, x2, y2);
                        break;
                    }
                    case 3: {
                        float x1 = (float) cmdDoubles[dp[0]++];
                        float y1 = (float) cmdDoubles[dp[0]++];
                        float x2 = (float) cmdDoubles[dp[0]++];
                        float y2 = (float) cmdDoubles[dp[0]++];
                        float x3 = (float) cmdDoubles[dp[0]++];
                        float y3 = (float) cmdDoubles[dp[0]++];
                        path.cubicTo(x1, y1, x2, y2, x3, y3);
                        break;
                    }
                    case 4:
                        path.close();
                        break;
                    default:
                        break;
                }
            }
            return path;
        }

        private void configureStrokePaint(
                int argb, double strokeWidth, double strokeMiter, int cap, int join) {
            double sw = (Double.isFinite(strokeWidth) && strokeWidth > 0.0) ? strokeWidth : 0.0;
            if (sw > 32768.0) {
                sw = 32768.0;
            }
            locusStrokePaint.setColor(argb);
            locusStrokePaint.setStrokeWidth((float) sw);
            locusStrokePaint.setStrokeMiter(
                    (float) ((Double.isFinite(strokeMiter) && strokeMiter > 0.0) ? strokeMiter : 4.0));
            if (cap == 1) {
                locusStrokePaint.setStrokeCap(Paint.Cap.ROUND);
            } else if (cap == 2) {
                locusStrokePaint.setStrokeCap(Paint.Cap.SQUARE);
            } else {
                locusStrokePaint.setStrokeCap(Paint.Cap.BUTT);
            }
            if (join == 1) {
                locusStrokePaint.setStrokeJoin(Paint.Join.ROUND);
            } else if (join == 2) {
                locusStrokePaint.setStrokeJoin(Paint.Join.BEVEL);
            } else {
                locusStrokePaint.setStrokeJoin(Paint.Join.MITER);
            }
        }

        public void replayDecodedLocusFrame(int[] damagePx, int[] cmdInts, double[] cmdDoubles) {
            if (backingCanvas == null || damagePx == null || damagePx.length == 0) {
                return;
            }
            int outerSave = backingCanvas.save();
            try {
                // Nonzero WINDING Path over all physical damage rectangles = exact set union:
                // preserves untouched holes between disjoint damage rects and avoids double-blend!
                Path damagePath = new Path();
                damagePath.setFillType(Path.FillType.WINDING);
                for (int i = 0; i + 3 < damagePx.length; i += 4) {
                    damagePath.addRect(
                            (float) damagePx[i],
                            (float) damagePx[i + 1],
                            (float) damagePx[i + 2],
                            (float) damagePx[i + 3],
                            Path.Direction.CW);
                }
                backingCanvas.clipPath(damagePath);
                backingCanvas.drawColor(0, PorterDuff.Mode.CLEAR);

                if (cmdInts == null || cmdInts.length == 0) {
                    return;
                }
                backingCanvas.scale((float) backingScale, (float) backingScale);
                int[] ip = { 0 };
                int[] dp = { 0 };
                while (ip[0] < cmdInts.length) {
                    int op = cmdInts[ip[0]++];
                    switch (op) {
                        case BasisUIGeometry.LOCUS_OP_PUSH_TRANSFORM: {
                            float a = (float) cmdDoubles[dp[0]++];
                            float b = (float) cmdDoubles[dp[0]++];
                            float c = (float) cmdDoubles[dp[0]++];
                            float d = (float) cmdDoubles[dp[0]++];
                            float e = (float) cmdDoubles[dp[0]++];
                            float f = (float) cmdDoubles[dp[0]++];
                            backingCanvas.save();
                            locusMatrix.setValues(new float[] { a, c, e, b, d, f, 0f, 0f, 1f });
                            backingCanvas.concat(locusMatrix);
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_POP_TRANSFORM:
                        case BasisUIGeometry.LOCUS_OP_POP_CLIP:
                        case BasisUIGeometry.LOCUS_OP_POP_OPACITY_LAYER:
                            backingCanvas.restore();
                            break;
                        case BasisUIGeometry.LOCUS_OP_PUSH_CLIP_RECT: {
                            double x = cmdDoubles[dp[0]++];
                            double y = cmdDoubles[dp[0]++];
                            double w = cmdDoubles[dp[0]++];
                            double h = cmdDoubles[dp[0]++];
                            backingCanvas.save();
                            backingCanvas.clipRect(
                                    (float) x, (float) y, (float) (x + w), (float) (y + h));
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_PUSH_CLIP_ROUNDED_RECT: {
                            double x = cmdDoubles[dp[0]++];
                            double y = cmdDoubles[dp[0]++];
                            double w = cmdDoubles[dp[0]++];
                            double h = cmdDoubles[dp[0]++];
                            double tlX = cmdDoubles[dp[0]++];
                            double tlY = cmdDoubles[dp[0]++];
                            double trX = cmdDoubles[dp[0]++];
                            double trY = cmdDoubles[dp[0]++];
                            double brX = cmdDoubles[dp[0]++];
                            double brY = cmdDoubles[dp[0]++];
                            double blX = cmdDoubles[dp[0]++];
                            double blY = cmdDoubles[dp[0]++];
                            backingCanvas.save();
                            backingCanvas.clipPath(
                                    buildRoundedRectPath(
                                            x, y, w, h, tlX, tlY, trX, trY, brX, brY, blX, blY));
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_PUSH_CLIP_PATH: {
                            int fillRule = cmdInts[ip[0]++];
                            Path path = readVectorPath(fillRule, cmdInts, ip, cmdDoubles, dp);
                            backingCanvas.save();
                            backingCanvas.clipPath(path);
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_PUSH_OPACITY_LAYER: {
                            double opv = BasisUIGeometry.clampUnitProgress(cmdDoubles[dp[0]++]);
                            backingCanvas.saveLayerAlpha(null, BasisUIGeometry.clampByte(opv));
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_DRAW_RECT_FILL: {
                            int hasColor = cmdInts[ip[0]++];
                            double x = cmdDoubles[dp[0]++];
                            double y = cmdDoubles[dp[0]++];
                            double w = cmdDoubles[dp[0]++];
                            double h = cmdDoubles[dp[0]++];
                            double r = cmdDoubles[dp[0]++];
                            double g = cmdDoubles[dp[0]++];
                            double b = cmdDoubles[dp[0]++];
                            double a = cmdDoubles[dp[0]++];
                            if (hasColor != 0 && w > 0.0 && h > 0.0) {
                                locusFillPaint.setColor(
                                        BasisUIGeometry.locusColorToArgb(r, g, b, a));
                                backingCanvas.drawRect(
                                        (float) x,
                                        (float) y,
                                        (float) (x + w),
                                        (float) (y + h),
                                        locusFillPaint);
                            }
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_DRAW_RECT_STROKE: {
                            int hasColor = cmdInts[ip[0]++];
                            int cap = cmdInts[ip[0]++];
                            int join = cmdInts[ip[0]++];
                            int align = cmdInts[ip[0]++];
                            double x = cmdDoubles[dp[0]++];
                            double y = cmdDoubles[dp[0]++];
                            double w = cmdDoubles[dp[0]++];
                            double h = cmdDoubles[dp[0]++];
                            double r = cmdDoubles[dp[0]++];
                            double g = cmdDoubles[dp[0]++];
                            double b = cmdDoubles[dp[0]++];
                            double a = cmdDoubles[dp[0]++];
                            double sw = cmdDoubles[dp[0]++];
                            double miter = cmdDoubles[dp[0]++];
                            if (hasColor != 0 && sw > 0.0) {
                                configureStrokePaint(
                                        BasisUIGeometry.locusColorToArgb(r, g, b, a),
                                        sw,
                                        miter,
                                        cap,
                                        join);
                                float half = (float) (sw * 0.5);
                                locusRectF.set(
                                        (float) x, (float) y, (float) (x + w), (float) (y + h));
                                if (align == 1) {
                                    locusRectF.inset(half, half);
                                } else if (align == 2) {
                                    locusRectF.inset(-half, -half);
                                }
                                backingCanvas.drawRect(locusRectF, locusStrokePaint);
                            }
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_DRAW_ROUNDED_RECT_FILL: {
                            int hasColor = cmdInts[ip[0]++];
                            double x = cmdDoubles[dp[0]++];
                            double y = cmdDoubles[dp[0]++];
                            double w = cmdDoubles[dp[0]++];
                            double h = cmdDoubles[dp[0]++];
                            double tlX = cmdDoubles[dp[0]++];
                            double tlY = cmdDoubles[dp[0]++];
                            double trX = cmdDoubles[dp[0]++];
                            double trY = cmdDoubles[dp[0]++];
                            double brX = cmdDoubles[dp[0]++];
                            double brY = cmdDoubles[dp[0]++];
                            double blX = cmdDoubles[dp[0]++];
                            double blY = cmdDoubles[dp[0]++];
                            double r = cmdDoubles[dp[0]++];
                            double g = cmdDoubles[dp[0]++];
                            double b = cmdDoubles[dp[0]++];
                            double a = cmdDoubles[dp[0]++];
                            if (hasColor != 0 && w > 0.0 && h > 0.0) {
                                locusFillPaint.setColor(
                                        BasisUIGeometry.locusColorToArgb(r, g, b, a));
                                backingCanvas.drawPath(
                                        buildRoundedRectPath(
                                                x, y, w, h, tlX, tlY, trX, trY, brX, brY, blX, blY),
                                        locusFillPaint);
                            }
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_DRAW_ROUNDED_RECT_STROKE: {
                            int hasColor = cmdInts[ip[0]++];
                            int cap = cmdInts[ip[0]++];
                            int join = cmdInts[ip[0]++];
                            int align = cmdInts[ip[0]++];
                            double x = cmdDoubles[dp[0]++];
                            double y = cmdDoubles[dp[0]++];
                            double w = cmdDoubles[dp[0]++];
                            double h = cmdDoubles[dp[0]++];
                            double tlX = cmdDoubles[dp[0]++];
                            double tlY = cmdDoubles[dp[0]++];
                            double trX = cmdDoubles[dp[0]++];
                            double trY = cmdDoubles[dp[0]++];
                            double brX = cmdDoubles[dp[0]++];
                            double brY = cmdDoubles[dp[0]++];
                            double blX = cmdDoubles[dp[0]++];
                            double blY = cmdDoubles[dp[0]++];
                            double r = cmdDoubles[dp[0]++];
                            double g = cmdDoubles[dp[0]++];
                            double b = cmdDoubles[dp[0]++];
                            double a = cmdDoubles[dp[0]++];
                            double sw = cmdDoubles[dp[0]++];
                            double miter = cmdDoubles[dp[0]++];
                            if (hasColor != 0 && sw > 0.0) {
                                configureStrokePaint(
                                        BasisUIGeometry.locusColorToArgb(r, g, b, a),
                                        sw,
                                        miter,
                                        cap,
                                        join);
                                double dx = 0.0;
                                if (align == 1) {
                                    dx = sw * 0.5;
                                } else if (align == 2) {
                                    dx = -sw * 0.5;
                                }
                                backingCanvas.drawPath(
                                        buildRoundedRectPath(
                                                x + dx,
                                                y + dx,
                                                Math.max(0.0, w - 2.0 * dx),
                                                Math.max(0.0, h - 2.0 * dx),
                                                tlX,
                                                tlY,
                                                trX,
                                                trY,
                                                brX,
                                                brY,
                                                blX,
                                                blY),
                                        locusStrokePaint);
                            }
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_DRAW_PATH_FILL: {
                            int hasColor = cmdInts[ip[0]++];
                            int fillRule = cmdInts[ip[0]++];
                            double r = cmdDoubles[dp[0]++];
                            double g = cmdDoubles[dp[0]++];
                            double b = cmdDoubles[dp[0]++];
                            double a = cmdDoubles[dp[0]++];
                            Path path = readVectorPath(fillRule, cmdInts, ip, cmdDoubles, dp);
                            if (hasColor != 0) {
                                locusFillPaint.setColor(
                                        BasisUIGeometry.locusColorToArgb(r, g, b, a));
                                backingCanvas.drawPath(path, locusFillPaint);
                            }
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_DRAW_PATH_STROKE: {
                            int hasColor = cmdInts[ip[0]++];
                            int cap = cmdInts[ip[0]++];
                            int join = cmdInts[ip[0]++];
                            ip[0]++; // stroke_align unused for open vector paths
                            double r = cmdDoubles[dp[0]++];
                            double g = cmdDoubles[dp[0]++];
                            double b = cmdDoubles[dp[0]++];
                            double a = cmdDoubles[dp[0]++];
                            double sw = cmdDoubles[dp[0]++];
                            double miter = cmdDoubles[dp[0]++];
                            Path path = readVectorPath(0, cmdInts, ip, cmdDoubles, dp);
                            if (hasColor != 0 && sw > 0.0) {
                                configureStrokePaint(
                                        BasisUIGeometry.locusColorToArgb(r, g, b, a),
                                        sw,
                                        miter,
                                        cap,
                                        join);
                                backingCanvas.drawPath(path, locusStrokePaint);
                            }
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_DRAW_TEXT_RUN: {
                            int shapedTextId = cmdInts[ip[0]++];
                            double x = cmdDoubles[dp[0]++];
                            double y = cmdDoubles[dp[0]++];
                            double w = cmdDoubles[dp[0]++];
                            double h = cmdDoubles[dp[0]++];
                            double r = cmdDoubles[dp[0]++];
                            double g = cmdDoubles[dp[0]++];
                            double b = cmdDoubles[dp[0]++];
                            double a = cmdDoubles[dp[0]++];
                            if (shapedTextId > 0 && hostSink != null) {
                                hostSink.drawCanvasShapedText(
                                        shapedTextId,
                                        backingCanvas,
                                        (float) x,
                                        (float) y,
                                        (float) w,
                                        (float) h,
                                        BasisUIGeometry.locusColorToArgb(r, g, b, a),
                                        backingScale);
                            }
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_DRAW_IMAGE: {
                            int imageId = cmdInts[ip[0]++];
                            int imageFit = cmdInts[ip[0]++];
                            int hasSourceRect = cmdInts[ip[0]++];
                            double dx = cmdDoubles[dp[0]++];
                            double dy = cmdDoubles[dp[0]++];
                            double dw = cmdDoubles[dp[0]++];
                            double dh = cmdDoubles[dp[0]++];
                            double tlX = cmdDoubles[dp[0]++];
                            double tlY = cmdDoubles[dp[0]++];
                            double trX = cmdDoubles[dp[0]++];
                            double trY = cmdDoubles[dp[0]++];
                            double brX = cmdDoubles[dp[0]++];
                            double brY = cmdDoubles[dp[0]++];
                            double blX = cmdDoubles[dp[0]++];
                            double blY = cmdDoubles[dp[0]++];
                            double sx = cmdDoubles[dp[0]++];
                            double sy = cmdDoubles[dp[0]++];
                            double sw = cmdDoubles[dp[0]++];
                            double sh = cmdDoubles[dp[0]++];

                            Bitmap bmp = (hostSink != null && imageId > 0)
                                    ? hostSink.getRegisteredImageBitmap(imageId)
                                    : null;
                            if (bmp != null && !bmp.isRecycled() && dw > 0.0 && dh > 0.0) {
                                int iw = bmp.getWidth();
                                int ih = bmp.getHeight();
                                if (iw > 0 && ih > 0) {
                                    double srcX0 = 0.0;
                                    double srcY0 = 0.0;
                                    double srcW = (double) iw;
                                    double srcH = (double) ih;
                                    if (hasSourceRect != 0) {
                                        srcX0 = Math.max(0.0, Math.min((double) iw, sx));
                                        srcY0 = Math.max(0.0, Math.min((double) ih, sy));
                                        double srcX1 = Math.max(srcX0, Math.min((double) iw, sx + sw));
                                        double srcY1 = Math.max(srcY0, Math.min((double) ih, sy + sh));
                                        srcW = srcX1 - srcX0;
                                        srcH = srcY1 - srcY0;
                                    }
                                    if (srcW > 0.0 && srcH > 0.0) {
                                        double drawX = dx;
                                        double drawY = dy;
                                        double drawW = dw;
                                        double drawH = dh;
                                        if (imageFit == BasisUIGeometry.IMAGE_FIT_CONTAIN) {
                                            double s = Math.min(dw / srcW, dh / srcH);
                                            drawW = srcW * s;
                                            drawH = srcH * s;
                                            drawX = dx + (dw - drawW) * 0.5;
                                            drawY = dy + (dh - drawH) * 0.5;
                                        } else if (imageFit == BasisUIGeometry.IMAGE_FIT_COVER) {
                                            double s = Math.max(dw / srcW, dh / srcH);
                                            drawW = srcW * s;
                                            drawH = srcH * s;
                                            drawX = dx + (dw - drawW) * 0.5;
                                            drawY = dy + (dh - drawH) * 0.5;
                                        } else if (imageFit == BasisUIGeometry.IMAGE_FIT_SCALE_DOWN) {
                                            double s = Math.min(1.0, Math.min(dw / srcW, dh / srcH));
                                            drawW = srcW * s;
                                            drawH = srcH * s;
                                            drawX = dx + (dw - drawW) * 0.5;
                                            drawY = dy + (dh - drawH) * 0.5;
                                        } else if (imageFit == BasisUIGeometry.IMAGE_FIT_NONE) {
                                            drawW = srcW;
                                            drawH = srcH;
                                            drawX = dx + (dw - drawW) * 0.5;
                                            drawY = dy + (dh - drawH) * 0.5;
                                        }

                                        int save = backingCanvas.save();
                                        boolean hasRadius =
                                                (tlX > 0.0 && tlY > 0.0)
                                                        || (trX > 0.0 && trY > 0.0)
                                                        || (brX > 0.0 && brY > 0.0)
                                                        || (blX > 0.0 && blY > 0.0);
                                        if (hasRadius) {
                                            backingCanvas.clipPath(
                                                    buildRoundedRectPath(
                                                            dx,
                                                            dy,
                                                            dw,
                                                            dh,
                                                            tlX,
                                                            tlY,
                                                            trX,
                                                            trY,
                                                            brX,
                                                            brY,
                                                            blX,
                                                            blY));
                                        } else {
                                            backingCanvas.clipRect(
                                                    (float) dx,
                                                    (float) dy,
                                                    (float) (dx + dw),
                                                    (float) (dy + dh));
                                        }
                                        int sl = BasisUIGeometry.clampInt(
                                                (int) Math.floor(srcX0), 0, iw);
                                        int st = BasisUIGeometry.clampInt(
                                                (int) Math.floor(srcY0), 0, ih);
                                        int sr = BasisUIGeometry.clampInt(
                                                (int) Math.ceil(srcX0 + srcW), sl, iw);
                                        int sb = BasisUIGeometry.clampInt(
                                                (int) Math.ceil(srcY0 + srcH), st, ih);
                                        if (sr > sl && sb > st) {
                                            locusSrcRect.set(sl, st, sr, sb);
                                            locusRectF.set(
                                                    (float) drawX,
                                                    (float) drawY,
                                                    (float) (drawX + drawW),
                                                    (float) (drawY + drawH));
                                            backingCanvas.drawBitmap(
                                                    bmp, locusSrcRect, locusRectF, locusImagePaint);
                                        }
                                        backingCanvas.restoreToCount(save);
                                    }
                                }
                            }
                            break;
                        }
                        case BasisUIGeometry.LOCUS_OP_DRAW_BOX_SHADOW:
                        default:
                            break;
                    }
                }
            } finally {
                backingCanvas.restoreToCount(outerSave);
            }
        }

        public void applyCanvasA11yNodes(byte[] frame, int entriesOff, int entriesLen, int count) {
            Map<Integer, CanvasA11yNode> existingById = new HashMap<>(a11yNodes.size() * 2);
            for (CanvasA11yNode node : a11yNodes) {
                existingById.put(node.itemId, node);
            }
            List<CanvasA11yNode> next = new ArrayList<>(Math.max(0, count));
            int pos = entriesOff;
            int end = entriesOff + entriesLen;
            for (int i = 0; i < count && pos + 56 <= end; i++) {
                int itemId = BasisUIGeometry.readI32LE(frame, pos);
                int role = BasisUIGeometry.readI32LE(frame, pos + 4);
                int actionsMask = BasisUIGeometry.readI32LE(frame, pos + 8);
                double x = BasisUIGeometry.readF64LE(frame, pos + 16);
                double y = BasisUIGeometry.readF64LE(frame, pos + 24);
                double w = BasisUIGeometry.readF64LE(frame, pos + 32);
                double h = BasisUIGeometry.readF64LE(frame, pos + 40);
                int labelUnits = BasisUIGeometry.readI32LE(frame, pos + 48);
                int valueUnits = BasisUIGeometry.readI32LE(frame, pos + 52);
                String label = BasisUIGeometry.readUtf16LE(frame, pos + 56, labelUnits);
                String value =
                        BasisUIGeometry.readUtf16LE(frame, pos + 56 + labelUnits * 2, valueUnits);
                int alignedLen = BasisUIGeometry.align8(56 + (labelUnits + valueUnits) * 2);
                pos += alignedLen;

                CanvasA11yNode node = existingById.get(itemId);
                if (node == null) {
                    node = new CanvasA11yNode(itemId);
                }
                node.update(role, actionsMask, x, y, w, h, label, value);
                next.add(node);
            }
            a11yNodes.clear();
            a11yNodes.addAll(next);
            sendAccessibilityEvent(AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED);
        }

        private void updateAncestorScrollPreemption(boolean prevent) {
            ViewParent directParent = getParent();
            if (directParent != null) {
                directParent.requestDisallowInterceptTouchEvent(prevent);
            }
            if (prevent == preventingParentScroll) {
                return;
            }
            preventingParentScroll = prevent;
            if (prevent) {
                ViewParent cur = getParent();
                while (cur != null) {
                    if (cur instanceof ScrollNodeView) {
                        ScrollNodeView sv = (ScrollNodeView) cur;
                        if (blockedAncestors.add(sv)) {
                            sv.setCanvasPreemptingScroll(true);
                        }
                    }
                    cur = cur.getParent();
                }
            } else {
                for (ScrollNodeView sv : new ArrayList<>(blockedAncestors)) {
                    sv.setCanvasPreemptingScroll(false);
                }
                blockedAncestors.clear();
            }
        }

        public int dispatchSyncPointer(int pointerId, int kind, double logicalX, double logicalY) {
            if (hostSink == null) {
                return -1;
            }
            int flags = hostSink.dispatchCanvasPointer(viewId, pointerId, kind, logicalX, logicalY);
            if (flags >= 0) {
                boolean wantPrevent =
                        (flags & BasisUIGeometry.CANVAS_ARBITRATION_PREVENT_PARENT) != 0;
                updateAncestorScrollPreemption(wantPrevent);
            }
            return flags;
        }

        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (hostSink == null) {
                return false;
            }
            double scale = hostSink.getScale();
            int action = event.getActionMasked();
            if (action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_POINTER_DOWN) {
                if (action == MotionEvent.ACTION_DOWN) {
                    activeConsumedPointers.clear();
                }
                int idx = event.getActionIndex();
                int pid = event.getPointerId(idx) + 1;
                double lx = ((double) event.getX(idx)) / scale;
                double ly = ((double) event.getY(idx)) / scale;
                int flags = dispatchSyncPointer(pid, BasisUIGeometry.CANVAS_POINTER_DOWN, lx, ly);
                if (flags > 0) {
                    activeConsumedPointers.add(pid);
                    return true;
                }
                if (activeConsumedPointers.isEmpty()) {
                    // Android will not deliver MOVE/UP/CANCEL when onTouchEvent returns false;
                    // cancel the unconsumed pointer immediately so subsequent gestures can reuse pid.
                    if (flags == 0) {
                        dispatchSyncPointer(pid, BasisUIGeometry.CANVAS_POINTER_CANCEL, lx, ly);
                    }
                    return false;
                }
                return true;
            } else if (action == MotionEvent.ACTION_MOVE) {
                boolean handled = false;
                for (int i = 0; i < event.getPointerCount(); i++) {
                    int pid = event.getPointerId(i) + 1;
                    double lx = ((double) event.getX(i)) / scale;
                    double ly = ((double) event.getY(i)) / scale;
                    int flags =
                            dispatchSyncPointer(pid, BasisUIGeometry.CANVAS_POINTER_MOVE, lx, ly);
                    if (flags > 0) {
                        handled = true;
                    }
                }
                return handled || !activeConsumedPointers.isEmpty();
            } else if (action == MotionEvent.ACTION_POINTER_UP || action == MotionEvent.ACTION_UP) {
                int idx = event.getActionIndex();
                int pid = event.getPointerId(idx) + 1;
                double lx = ((double) event.getX(idx)) / scale;
                double ly = ((double) event.getY(idx)) / scale;
                int flags = dispatchSyncPointer(pid, BasisUIGeometry.CANVAS_POINTER_UP, lx, ly);
                activeConsumedPointers.remove(pid);
                return flags > 0 || !activeConsumedPointers.isEmpty();
            } else if (action == MotionEvent.ACTION_CANCEL) {
                for (int i = 0; i < event.getPointerCount(); i++) {
                    int pid = event.getPointerId(i) + 1;
                    double lx = ((double) event.getX(i)) / scale;
                    double ly = ((double) event.getY(i)) / scale;
                    dispatchSyncPointer(pid, BasisUIGeometry.CANVAS_POINTER_CANCEL, lx, ly);
                }
                activeConsumedPointers.clear();
                return true;
            }
            return false;
        }

        public int samplePhysicalRgba(int px, int py) {
            if (backingBitmap == null
                    || backingBitmap.isRecycled()
                    || px < 0
                    || px >= backingWidthPx
                    || py < 0
                    || py >= backingHeightPx) {
                return 0;
            }
            return BasisUIGeometry.argbToRgba(backingBitmap.getPixel(px, py));
        }

        public int sampleLogicalRgba(double lx, double ly) {
            if (backingBitmap == null
                    || backingBitmap.isRecycled()
                    || !Double.isFinite(lx)
                    || !Double.isFinite(ly)) {
                return 0;
            }
            double pxD = Math.floor(lx * backingScale);
            double pyD = Math.floor(ly * backingScale);
            if (!Double.isFinite(pxD)
                    || !Double.isFinite(pyD)
                    || pxD < 0.0
                    || pxD >= (double) backingWidthPx
                    || pyD < 0.0
                    || pyD >= (double) backingHeightPx) {
                return 0;
            }
            return samplePhysicalRgba((int) pxD, (int) pyD);
        }

        public int diffPixelsAgainstCanvas(CanvasNodeView other) {
            if (other == null || !hasBacking() || !other.hasBacking()) {
                return -1;
            }
            if (backingWidthPx != other.backingWidthPx
                    || backingHeightPx != other.backingHeightPx) {
                int pa = backingWidthPx * backingHeightPx;
                int pb = other.backingWidthPx * other.backingHeightPx;
                return Math.max(pa, pb);
            }
            int count = backingWidthPx * backingHeightPx;
            int[] bufA = new int[count];
            int[] bufB = new int[count];
            backingBitmap.getPixels(bufA, 0, backingWidthPx, 0, 0, backingWidthPx, backingHeightPx);
            other.backingBitmap.getPixels(
                    bufB, 0, backingWidthPx, 0, 0, backingWidthPx, backingHeightPx);
            int diffs = 0;
            for (int i = 0; i < count; i++) {
                if (bufA[i] != bufB[i]) {
                    diffs += 1;
                }
            }
            return diffs;
        }

        @Override
        protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            if (backingBitmap != null
                    && !backingBitmap.isRecycled()
                    && getWidth() > 0
                    && getHeight() > 0) {
                dstRect.set(0, 0, getWidth(), getHeight());
                canvas.drawBitmap(backingBitmap, null, dstRect, backingPaint);
            }
        }

        @Override
        public AccessibilityNodeProvider getAccessibilityNodeProvider() {
            return a11yProvider;
        }

        private CanvasA11yNode findA11yNode(int itemId) {
            for (CanvasA11yNode node : a11yNodes) {
                if (node.itemId == itemId) {
                    return node;
                }
            }
            return null;
        }

        private final class CanvasAccessibilityNodeProvider extends AccessibilityNodeProvider {
            @Override
            public AccessibilityNodeInfo createAccessibilityNodeInfo(int virtualViewId) {
                if (virtualViewId == HOST_VIEW_ID) {
                    AccessibilityNodeInfo info = AccessibilityNodeInfo.obtain(CanvasNodeView.this);
                    onInitializeAccessibilityNodeInfo(info);
                    info.setClassName("android.view.View");
                    for (CanvasA11yNode node : a11yNodes) {
                        info.addChild(CanvasNodeView.this, node.itemId);
                    }
                    return info;
                }
                CanvasA11yNode node = findA11yNode(virtualViewId);
                if (node == null) {
                    return null;
                }
                AccessibilityNodeInfo info = AccessibilityNodeInfo.obtain();
                info.setSource(CanvasNodeView.this, node.itemId);
                info.setParent(CanvasNodeView.this);
                info.setPackageName(getContext().getPackageName());
                info.setContentDescription(node.label);
                info.setStateDescription(node.value);
                if (!node.value.isEmpty()) {
                    info.setText(node.value);
                }
                switch (node.role) {
                    case BasisUIGeometry.A11Y_ADJUSTABLE:
                        info.setClassName("android.widget.SeekBar");
                        break;
                    case BasisUIGeometry.A11Y_BUTTON:
                        info.setClassName("android.widget.Button");
                        break;
                    case BasisUIGeometry.A11Y_HEADER:
                        info.setHeading(true);
                        info.setClassName("android.widget.TextView");
                        break;
                    case BasisUIGeometry.A11Y_IMAGE:
                        info.setClassName("android.widget.ImageView");
                        break;
                    case BasisUIGeometry.A11Y_TEXT:
                        info.setClassName("android.widget.TextView");
                        break;
                    case BasisUIGeometry.A11Y_DIALOG:
                        info.setClassName("android.app.Dialog");
                        break;
                    case BasisUIGeometry.A11Y_ALERT:
                        info.setClassName("android.app.AlertDialog");
                        break;
                    default:
                        info.setClassName("android.view.View");
                        break;
                }
                double sc = (hostSink != null) ? hostSink.getScale() : backingScale;
                int l = BasisUIGeometry.snapPixels(node.x, sc);
                int t = BasisUIGeometry.snapPixels(node.y, sc);
                int r = BasisUIGeometry.snapPixels(node.x + node.w, sc);
                int b = BasisUIGeometry.snapPixels(node.y + node.h, sc);
                Rect boundsParent = new Rect(l, t, r, b);
                info.setBoundsInParent(boundsParent);
                int[] loc = new int[2];
                getLocationOnScreen(loc);
                Rect boundsScreen = new Rect(l + loc[0], t + loc[1], r + loc[0], b + loc[1]);
                info.setBoundsInScreen(boundsScreen);
                info.setVisibleToUser(true);
                info.setEnabled(true);
                if ((node.actionsMask & BasisUIGeometry.CANVAS_A11Y_ACTION_ACTIVATE) != 0) {
                    info.setClickable(true);
                    info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_CLICK);
                }
                if ((node.actionsMask & BasisUIGeometry.CANVAS_A11Y_ACTION_INCREMENT) != 0) {
                    info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD);
                }
                if ((node.actionsMask & BasisUIGeometry.CANVAS_A11Y_ACTION_DECREMENT) != 0) {
                    info.addAction(
                            AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD);
                }
                if ((node.actionsMask & BasisUIGeometry.CANVAS_A11Y_ACTION_DELETE) != 0) {
                    info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_DISMISS);
                }
                return info;
            }

            @Override
            public boolean performAction(int virtualViewId, int action, Bundle arguments) {
                if (virtualViewId == HOST_VIEW_ID) {
                    return performAccessibilityAction(action, arguments);
                }
                CanvasA11yNode node = findA11yNode(virtualViewId);
                if (node == null || hostSink == null) {
                    return false;
                }
                int mappedAction = 0;
                if (action == AccessibilityNodeInfo.ACTION_CLICK
                        && (node.actionsMask & BasisUIGeometry.CANVAS_A11Y_ACTION_ACTIVATE) != 0) {
                    mappedAction = BasisUIGeometry.CANVAS_ACTION_ACTIVATE;
                } else if (action == AccessibilityNodeInfo.ACTION_SCROLL_FORWARD
                        && (node.actionsMask & BasisUIGeometry.CANVAS_A11Y_ACTION_INCREMENT) != 0) {
                    mappedAction = BasisUIGeometry.CANVAS_ACTION_INCREMENT;
                } else if (action == AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD
                        && (node.actionsMask & BasisUIGeometry.CANVAS_A11Y_ACTION_DECREMENT) != 0) {
                    mappedAction = BasisUIGeometry.CANVAS_ACTION_DECREMENT;
                } else if (action == AccessibilityNodeInfo.ACTION_DISMISS
                        && (node.actionsMask & BasisUIGeometry.CANVAS_A11Y_ACTION_DELETE) != 0) {
                    mappedAction = BasisUIGeometry.CANVAS_ACTION_DELETE;
                }
                if (mappedAction == 0) {
                    return false;
                }
                return hostSink.dispatchCanvasA11yAction(viewId, mappedAction, node.itemId);
            }
        }

        @Override
        public void detachFromHost() {
            updateAncestorScrollPreemption(false);
            activeConsumedPointers.clear();
            a11yNodes.clear();
            discardBacking();
            heldTextIds = new int[0];
            super.detachFromHost();
        }
    }

    public static NodeView createView(
            Context context, int viewId, int viewKind, HostSink sink) {
        switch (viewKind) {
            case BasisUIGeometry.VIEW_COLUMN:
                return new ColumnView(context, viewId, sink);
            case BasisUIGeometry.VIEW_ROW:
                return new RowView(context, viewId, sink);
            case BasisUIGeometry.VIEW_STACK:
                return new StackView(context, viewId, sink);
            case BasisUIGeometry.VIEW_BOX:
                return new BoxView(context, viewId, sink);
            case BasisUIGeometry.VIEW_TEXT:
                return new TextNodeView(context, viewId, sink);
            case BasisUIGeometry.VIEW_BUTTON:
                return new ButtonNodeView(context, viewId, sink);
            case BasisUIGeometry.VIEW_IMAGE:
                return new ImageNodeView(context, viewId, sink);
            case BasisUIGeometry.VIEW_SCROLL_VIEW:
                return new ScrollNodeView(context, viewId, sink);
            case BasisUIGeometry.VIEW_TEXT_FIELD:
            case BasisUIGeometry.VIEW_MULTILINE_TEXT_FIELD:
                return new EditTextNodeView(context, viewId, viewKind, sink);
            case BasisUIGeometry.VIEW_NAVIGATION_STACK:
                return new NavStackNodeView(context, viewId, sink);
            case BasisUIGeometry.VIEW_BOTTOM_SHEET:
                return new BottomSheetNodeView(context, viewId, sink);
            case BasisUIGeometry.VIEW_MODAL_DIALOG:
                return new ModalDialogNodeView(context, viewId, sink);
            case BasisUIGeometry.VIEW_CANVAS_VIEW:
                return new CanvasNodeView(context, viewId, sink);
            case BasisUIGeometry.VIEW_PRESSABLE:
                return new PressableNodeView(context, viewId, sink);
            default:
                return null;
        }
    }
}
