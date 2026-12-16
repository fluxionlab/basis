package lab.fluxion.basis.ui;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffColorFilter;
import android.graphics.Rect;
import android.graphics.RectF;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.accessibility.AccessibilityNodeInfo;

/**
 * Custom exact-layout Android ViewGroup hierarchy for all 7 Phase 2 view kinds:
 * Column, Row, Stack, Box, Text, Button, and Image.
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
     * Base custom ViewGroup for all 7 view kinds with exact child positioning,
     * box background/border/radius rendering, and Android accessibility role mapping.
     */
    public static class NodeView extends ViewGroup {
        public final int viewId;
        public final int viewKind;
        public int parentViewId = -1;

        protected HostSink hostSink;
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
                        default:
                            break;
                    }
                }
            });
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

        public void applyLayoutFrame(
                double x, double y, double width, double height, double scale) {
            this.pixelLeft = BasisUIGeometry.snapPixels(x, scale);
            this.pixelTop = BasisUIGeometry.snapPixels(y, scale);
            this.pixelRight = BasisUIGeometry.snapPixels(x + width, scale);
            this.pixelBottom = BasisUIGeometry.snapPixels(y + height, scale);
            requestLayout();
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

        public void detachAndCleanup() {
            setOnClickListener(null);
            setOnTouchListener(null);
            setAccessibilityDelegate(null);
            hostSink = null;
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
            default:
                return null;
        }
    }
}
