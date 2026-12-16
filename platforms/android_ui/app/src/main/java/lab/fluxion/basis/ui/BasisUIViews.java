package lab.fluxion.basis.ui;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffColorFilter;
import android.graphics.Rect;
import android.graphics.RectF;
import android.text.Editable;
import android.text.InputType;
import android.text.NoCopySpan;
import android.text.SpanWatcher;
import android.text.Spannable;
import android.text.Spanned;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.autofill.AutofillValue;
import android.view.inputmethod.BaseInputConnection;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputConnectionWrapper;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.ScrollView;

import java.lang.ref.WeakReference;
import java.lang.reflect.Proxy;
import java.util.Collections;
import java.util.Set;
import java.util.WeakHashMap;

/**
 * Custom exact-layout Android ViewGroup hierarchy for all 10 Phase 2 view kinds:
 * Column, Row, Stack, Box, Text, Button, Image, ScrollView, TextField, and MultilineTextField.
 */
public final class BasisUIViews {
    private BasisUIViews() {}

    public interface HostSink {
        boolean drawShapedText(
                int shapedTextId,
                Canvas canvas,
                int widthPx,
                int heightPx,
                int textArgb,
                boolean centered);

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

        void onEditTextRequestLayout();

        void onEditTextMeasure();

        void focusFallbackContainer();

        boolean hasActiveInstance();

        double getScale();
    }

    /**
     * Exact-layout root container placing top-level NodeView children at their solved pixel frames.
     */
    public static final class RootContainerView extends ViewGroup {
        public RootContainerView(Context context) {
            super(context);
            setWillNotDraw(true);
            setClipChildren(false);
            // Prevent Android automatic initial focus search from focusing the first EditText on mount.
            setFocusableInTouchMode(true);
            setDescendantFocusability(FOCUS_BEFORE_DESCENDANTS);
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
        protected int pixelLeft;
        protected int pixelTop;
        protected int pixelRight;
        protected int pixelBottom;

        protected int bgArgb = 0;
        protected int borderArgb = 0;
        protected float borderWidthPx = 0f;
        protected float cornerRadiusPx = 0f;
        protected int a11yRole = BasisUIGeometry.A11Y_NONE;

        private final Paint fillPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint strokePaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF drawRect = new RectF();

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
                            info.setClassName("android.view.ViewGroup");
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
                        default:
                            break;
                    }
                }
            });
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

        /**
         * Updates snapped pixel bounds. Only marks dirty / calls requestLayout() when the
         * snapped pixel rectangle actually changed.
         */
        public boolean applyLayoutFrame(
                double x, double y, double width, double height, double scale) {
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

        public void applyBoxStyle(
                int bgRgba,
                int borderRgba,
                double borderWidth,
                double cornerRadius,
                double opacity,
                int a11yRole,
                String a11yLabel,
                double scale) {
            this.bgArgb = BasisUIGeometry.rgbaToArgb(bgRgba);
            this.borderArgb = BasisUIGeometry.rgbaToArgb(borderRgba);
            this.borderWidthPx = (float) (borderWidth * scale);
            this.cornerRadiusPx = (float) (cornerRadius * scale);
            this.a11yRole = a11yRole;
            setAlpha((float) opacity);
            String label = (a11yLabel != null) ? a11yLabel : "";
            setContentDescription(label);
            boolean accessible =
                    a11yRole != BasisUIGeometry.A11Y_NONE || !label.isEmpty();
            setImportantForAccessibility(
                    accessible
                            ? IMPORTANT_FOR_ACCESSIBILITY_YES
                            : IMPORTANT_FOR_ACCESSIBILITY_NO);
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
            setOnClickListener(null);
            setOnTouchListener(null);
            setAccessibilityDelegate(null);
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
        public ButtonNodeView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_BUTTON, sink);
            setClickable(true);
            setFocusable(true);
            setOnClickListener(v -> {
                if (hostSink != null) {
                    hostSink.dispatchPress(viewId);
                }
            });
        }

        public boolean triggerPress() {
            if (hostSink == null) {
                return false;
            }
            return hostSink.dispatchPress(viewId);
        }

        @Override
        public boolean onTouchEvent(MotionEvent event) {
            if (hostSink != null) {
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
            return super.onTouchEvent(event);
        }
    }

    public static final class ImageNodeView extends NodeView {
        public String imageSource = "";
        public int imageRequestId;
        public int imageTintRgba;
        public Bitmap loadedBitmap;

        private final Paint bitmapPaint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        private final Rect dstRect = new Rect();

        public ImageNodeView(Context context, int viewId, HostSink sink) {
            super(context, viewId, BasisUIGeometry.VIEW_IMAGE, sink);
        }

        public void applyImage(int requestId, int tintRgba, String source) {
            this.imageRequestId = requestId;
            this.imageTintRgba = tintRgba;
            this.imageSource = (source != null) ? source : "";
            invalidate();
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
        public ContentViewGroup(Context context) {
            super(context);
            setWillNotDraw(true);
            setClipChildren(false);
            setFocusableInTouchMode(true);
            setDescendantFocusability(FOCUS_BEFORE_DESCENDANTS);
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
            InnerScrollView(Context context) {
                super(context);
                setSaveEnabled(false);
                setOverScrollMode(OVER_SCROLL_NEVER);
                setVerticalScrollBarEnabled(false);
                setHorizontalScrollBarEnabled(false);
                setPadding(0, 0, 0, 0);
                setClipChildren(true);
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
                        if (getScrollX() != pendingScrollXPx || getScrollY() != pendingScrollYPx) {
                            scrollTo(pendingScrollXPx, pendingScrollYPx);
                            offsetCorrectionCount += 1;
                        }
                        pendingCorrection = false;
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

        public boolean applyScrollProps(
                int flags,
                double contentWidth,
                double contentHeight,
                double offsetX,
                double offsetY,
                double scale) {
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
                int targetX = BasisUIGeometry.snapPixels(
                        BasisUIGeometry.sanitizeNonNegDouble(offsetX), scale);
                int targetY = BasisUIGeometry.snapPixels(
                        BasisUIGeometry.sanitizeNonNegDouble(offsetY), scale);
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
            }
            return geomChanged;
        }

        public void setScrollOffset(
                double offsetX, double offsetY, boolean dragging, boolean decelerating) {
            double scale = (hostSink != null) ? hostSink.getScale() : 2.0;
            int targetX = BasisUIGeometry.snapPixels(offsetX, scale);
            int targetY = BasisUIGeometry.snapPixels(offsetY, scale);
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
            double ox = BasisUIGeometry.sanitizeNonNegDouble(
                    BasisUIGeometry.pixelToLogical(scrollXPx, scale));
            double oy = BasisUIGeometry.sanitizeNonNegDouble(
                    BasisUIGeometry.pixelToLogical(scrollYPx, scale));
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
        private boolean isMultiline;
        private boolean editable = true;
        private int textRgba = 0x0f172aff;
        private double fontSize = 14.0;
        private String placeholderText = "";

        private boolean visualPropsInitialized;
        private int lastAutofillKind = BasisUIGeometry.AUTOFILL_NONE;
        private boolean lastEditable = true;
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

        public EditTextNodeView(Context context, int viewId, int viewKind, HostSink sink) {
            super(context, viewId, viewKind, sink);
            this.isMultiline = (viewKind == BasisUIGeometry.VIEW_MULTILINE_TEXT_FIELD);
            this.installing = true;
            this.spanWatcher = new ComposingSpanWatcher(this);
            this.innerEditText = new BasisUIEditText(context, this, this.isMultiline);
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

        void watchComposingSpans() {
            Editable ed = innerEditText.getText();
            if (ed != null && ed.getSpanStart(spanWatcher) < 0) {
                ed.setSpan(spanWatcher, 0, ed.length(), Spanned.SPAN_INCLUSIVE_INCLUSIVE);
            }
        }

        void handleNativeInputChanged() {
            if (installing) {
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
                }
            }
            return BasisUIGeometry.AUTOFILL_NONE;
        }

        public TextInputSnapshot captureLiveSnapshot() {
            Editable ed = innerEditText.getText();
            String text = (ed != null) ? ed.toString() : "";
            int len = text.length();
            boolean focused = innerEditText.isFocused();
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

        private void applyNativeVisualProps(
                int autofillKind,
                boolean editable,
                int textRgba,
                double fontSize,
                String placeholder,
                double scale) {
            if (!visualPropsInitialized || autofillKind != lastAutofillKind) {
                if (autofillKind == BasisUIGeometry.AUTOFILL_ONE_TIME_CODE) {
                    innerEditText.setAutofillHints("smsOTPCode");
                } else {
                    innerEditText.setAutofillHints();
                }
                lastAutofillKind = autofillKind;
            }
            if (!visualPropsInitialized || editable != lastEditable) {
                innerEditText.setEnabled(editable);
                innerEditText.setFocusable(editable);
                innerEditText.setFocusableInTouchMode(editable);
                lastEditable = editable;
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
                int textRgba,
                double fontSize,
                String text,
                String placeholder,
                boolean isFullSync,
                double scale) {
            installing = true;
            try {
                this.hasTextInputProps = true;
                this.autofillKind = autofillKind;
                this.isMultiline =
                        (inputFlags & BasisUIGeometry.TEXT_INPUT_FLAG_MULTILINE) != 0;
                this.editable =
                        (inputFlags & BasisUIGeometry.TEXT_INPUT_FLAG_EDITABLE) != 0;
                this.textRgba = textRgba;
                this.fontSize = fontSize;
                this.placeholderText = (placeholder != null) ? placeholder : "";

                applyNativeVisualProps(
                        autofillKind,
                        this.editable,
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
                    this.lastFocused = innerEditText.isFocused();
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
                double scale) {
            super.applyBoxStyle(
                    bgRgba,
                    borderRgba,
                    borderWidth,
                    cornerRadius,
                    opacity,
                    a11yRole,
                    a11yLabel,
                    scale);
            String label = (a11yLabel != null) ? a11yLabel : "";
            CharSequence prevDesc = innerEditText.getContentDescription();
            if (prevDesc == null || !label.equals(prevDesc.toString())) {
                innerEditText.setContentDescription(label);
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
            default:
                return null;
        }
    }
}
