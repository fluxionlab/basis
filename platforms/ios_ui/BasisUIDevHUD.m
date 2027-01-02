#import "BasisUIDevHUD.h"

#if TARGET_OS_SIMULATOR

#import "BasisUIHost.h"
#import "BasisUITextParagraph.h"
#import "BasisUIViews.h"

#include "basis_text_pool.h"

#include <inttypes.h>
#include <math.h>

const CGFloat BasisUIDevMinTouchTargetPoints = 44.0;
static const CGFloat kBasisUIDevTouchTargetEpsilon = 0.0001;
static const CGFloat kBasisUIDevVisibleAlphaThreshold = 0.01;

static void hudAppendFixed2(NSMutableString *out, double value) {
    if (!isfinite(value)) {
        [out appendString:@"0.00"];
        return;
    }
    if (fabs(value) < 0.005) {
        value = 0.0;
    }
    [out appendFormat:@"%.2f", value];
}

static void hudAppendRGBAHex(NSMutableString *out, uint32_t rgba) {
    [out appendFormat:@"\"#%08" PRIx32 "\"", rgba];
}

static void hudAppendJSONString(NSMutableString *out, NSString * _Nullable str) {
    [out appendString:@"\""];
    if (str != nil) {
        NSUInteger len = str.length;
        for (NSUInteger i = 0U; i < len; i++) {
            unichar c = [str characterAtIndex:i];
            switch (c) {
                case '\"': [out appendString:@"\\\""]; break;
                case '\\': [out appendString:@"\\\\"]; break;
                case '\b': [out appendString:@"\\b"]; break;
                case '\f': [out appendString:@"\\f"]; break;
                case '\n': [out appendString:@"\\n"]; break;
                case '\r': [out appendString:@"\\r"]; break;
                case '\t': [out appendString:@"\\t"]; break;
                default:
                    if (c < 0x20) {
                        [out appendFormat:@"\\u%04x", (unsigned int)c];
                    } else {
                        [out appendFormat:@"%C", c];
                    }
                    break;
            }
        }
    }
    [out appendString:@"\""];
}

NSString *BasisUIDevViewKindName(basis_ui_view_kind_t kind) {
    switch (kind) {
        case BASIS_UI_VIEW_COLUMN: return @"column";
        case BASIS_UI_VIEW_ROW: return @"row";
        case BASIS_UI_VIEW_STACK: return @"stack";
        case BASIS_UI_VIEW_BOX: return @"box";
        case BASIS_UI_VIEW_TEXT: return @"text";
        case BASIS_UI_VIEW_BUTTON: return @"button";
        case BASIS_UI_VIEW_IMAGE: return @"image";
        case BASIS_UI_VIEW_SCROLL_VIEW: return @"scroll";
        case BASIS_UI_VIEW_TEXT_FIELD: return @"text_field";
        case BASIS_UI_VIEW_MULTILINE_TEXT_FIELD: return @"multiline_text_field";
        case BASIS_UI_VIEW_NAVIGATION_STACK: return @"nav_stack";
        case BASIS_UI_VIEW_BOTTOM_SHEET: return @"bottom_sheet";
        case BASIS_UI_VIEW_CANVAS_VIEW: return @"canvas";
        case BASIS_UI_VIEW_MODAL_DIALOG: return @"modal_dialog";
        case BASIS_UI_VIEW_PRESSABLE: return @"pressable";
    }
    return @"unknown";
}

NSString *BasisUIDevDarkModeOverrideName(BasisUIDevDarkModeOverride override) {
    switch (override) {
        case BasisUIDevDarkModeOverrideAuto: return @"auto";
        case BasisUIDevDarkModeOverrideLight: return @"light";
        case BasisUIDevDarkModeOverrideDark: return @"dark";
    }
    return @"auto";
}

NSString *BasisUIDevHUDModeName(BasisUIDevHUDMode mode) {
    switch (mode) {
        case BasisUIDevHUDModeCollapsed: return @"collapsed";
        case BasisUIDevHUDModeExpanded: return @"expanded";
        case BasisUIDevHUDModeInspect: return @"inspect";
        case BasisUIDevHUDModeAudit: return @"audit";
    }
    return @"collapsed";
}

BOOL BasisUIDevParseDarkModeOverride(NSString * _Nullable text,
                                     BasisUIDevDarkModeOverride *outOverride) {
    if (text == nil || outOverride == NULL) {
        return NO;
    }
    NSString *lower = [[text stringByTrimmingCharactersInSet:
                                 [NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if ([lower isEqualToString:@"auto"] || [lower isEqualToString:@"system"]) {
        *outOverride = BasisUIDevDarkModeOverrideAuto;
        return YES;
    }
    if ([lower isEqualToString:@"light"]) {
        *outOverride = BasisUIDevDarkModeOverrideLight;
        return YES;
    }
    if ([lower isEqualToString:@"dark"]) {
        *outOverride = BasisUIDevDarkModeOverrideDark;
        return YES;
    }
    return NO;
}

BOOL BasisUIDevParseHUDMode(NSString * _Nullable text, BasisUIDevHUDMode *outMode) {
    if (text == nil || outMode == NULL) {
        return NO;
    }
    NSString *lower = [[text stringByTrimmingCharactersInSet:
                                 [NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if ([lower isEqualToString:@"collapsed"]) {
        *outMode = BasisUIDevHUDModeCollapsed;
        return YES;
    }
    if ([lower isEqualToString:@"expanded"]) {
        *outMode = BasisUIDevHUDModeExpanded;
        return YES;
    }
    if ([lower isEqualToString:@"inspect"]) {
        *outMode = BasisUIDevHUDModeInspect;
        return YES;
    }
    if ([lower isEqualToString:@"audit"]) {
        *outMode = BasisUIDevHUDModeAudit;
        return YES;
    }
    return NO;
}

BOOL BasisUIDevIsAuditableInteractiveNode(BasisUINodeView *node) {
    if (node == nil || node.isDisabled) {
        return NO;
    }
    switch (node.viewKind) {
        case BASIS_UI_VIEW_BUTTON:
        case BASIS_UI_VIEW_PRESSABLE:
        case BASIS_UI_VIEW_TEXT_FIELD:
        case BASIS_UI_VIEW_MULTILINE_TEXT_FIELD:
        case BASIS_UI_VIEW_CANVAS_VIEW:
            return YES;
        case BASIS_UI_VIEW_COLUMN:
        case BASIS_UI_VIEW_ROW:
        case BASIS_UI_VIEW_STACK:
        case BASIS_UI_VIEW_BOX:
        case BASIS_UI_VIEW_TEXT:
        case BASIS_UI_VIEW_IMAGE:
        case BASIS_UI_VIEW_SCROLL_VIEW:
            return node.pointerEventsEnabled;
        case BASIS_UI_VIEW_NAVIGATION_STACK:
        case BASIS_UI_VIEW_BOTTOM_SHEET:
        case BASIS_UI_VIEW_MODAL_DIALOG:
            return NO;
    }
    return NO;
}

static BOOL hudIsNodeExcludedForActiveLayer(BasisUINodeView *node) {
    if (node == nil) {
        return YES;
    }
    if (node.hidden || (CGFloat)node.alpha <= kBasisUIDevVisibleAlphaThreshold || node.a11yIsolated) {
        return YES;
    }
    if ([node isKindOfClass:[BasisUIBottomSheetView class]]) {
        BasisUIBottomSheetView *sheet = (BasisUIBottomSheetView *)node;
        if ((sheet.navFlags & BASIS_UI_NAV_FLAG_SHEET_OPEN) == 0) {
            return YES;
        }
    } else if ([node isKindOfClass:[BasisUIModalDialogView class]]) {
        BasisUIModalDialogView *modal = (BasisUIModalDialogView *)node;
        if (!modal.isModalOpen) {
            return YES;
        }
    }
    return NO;
}

static BOOL hudHasExcludedAncestor(BasisUINodeView *node, UIView * _Nullable stopContainer) {
    UIView *cur = node.superview;
    while (cur != nil && cur != stopContainer) {
        if (cur.hidden || (CGFloat)cur.alpha <= kBasisUIDevVisibleAlphaThreshold) {
            return YES;
        }
        if ([cur isKindOfClass:[BasisUINodeView class]]) {
            BasisUINodeView *anc = (BasisUINodeView *)cur;
            if (hudIsNodeExcludedForActiveLayer(anc)) {
                return YES;
            }
        }
        cur = cur.superview;
    }
    return NO;
}

static BOOL hudShouldSkipOverlayChild(UIView *overlayView, UIView *childView) {
    if (![childView isKindOfClass:[BasisUINodeView class]]) {
        return NO;
    }
    BasisUINodeView *child = (BasisUINodeView *)childView;
    if ([overlayView isKindOfClass:[BasisUINavStackView class]] ||
        [overlayView isKindOfClass:[BasisUIBottomSheetView class]] ||
        [overlayView isKindOfClass:[BasisUIModalDialogView class]]) {
        BasisUINavOverlayNodeView *overlay = (BasisUINavOverlayNodeView *)overlayView;
        if (overlay.hasNavOverlayProps && overlay.navActivePageViewId > 0 &&
            child.viewId != overlay.navActivePageViewId) {
            return YES;
        }
    }
    return NO;
}

static void hudWalkActiveBusinessViews(UIView * _Nullable view,
                                       UIView * _Nullable overlayOwner,
                                       void (^visitor)(BasisUINodeView *node)) {
    if (view == nil || view.hidden || (CGFloat)view.alpha <= kBasisUIDevVisibleAlphaThreshold) {
        return;
    }
    UIView *nextOverlayOwner = nil;
    UIView *childrenContainer = view;
    if ([view isKindOfClass:[BasisUINodeView class]]) {
        BasisUINodeView *node = (BasisUINodeView *)view;
        if (overlayOwner != nil && hudShouldSkipOverlayChild(overlayOwner, node)) {
            return;
        }
        if (hudIsNodeExcludedForActiveLayer(node)) {
            return;
        }
        visitor(node);
        childrenContainer = node.contentContainerView ?: node;
        if ([node isKindOfClass:[BasisUINavOverlayNodeView class]]) {
            nextOverlayOwner = node;
        }
    }
    for (UIView *sub in childrenContainer.subviews) {
        hudWalkActiveBusinessViews(sub, nextOverlayOwner, visitor);
    }
}

static BasisUINodeView * _Nullable hudDeepestVisibleNodeAtPoint(
    UIView * _Nullable view,
    UIView * _Nullable overlayOwner,
    CGPoint pointInView) {
    if (view == nil || view.hidden || (CGFloat)view.alpha <= kBasisUIDevVisibleAlphaThreshold) {
        return nil;
    }
    BasisUINodeView *currentNode = nil;
    UIView *nextOverlayOwner = nil;
    UIView *childrenContainer = view;
    if ([view isKindOfClass:[BasisUINodeView class]]) {
        currentNode = (BasisUINodeView *)view;
        if (overlayOwner != nil && hudShouldSkipOverlayChild(overlayOwner, currentNode)) {
            return nil;
        }
        if (hudIsNodeExcludedForActiveLayer(currentNode)) {
            return nil;
        }
        if (!CGRectContainsPoint(currentNode.bounds, pointInView)) {
            return nil;
        }
        childrenContainer = currentNode.contentContainerView ?: currentNode;
        if ([currentNode isKindOfClass:[BasisUINavOverlayNodeView class]]) {
            nextOverlayOwner = currentNode;
        }
    }
    CGPoint pointInChildren = (childrenContainer == view)
                                  ? pointInView
                                  : [childrenContainer convertPoint:pointInView fromView:view];
    for (UIView *sub in [childrenContainer.subviews reverseObjectEnumerator]) {
        CGPoint subPt = [sub convertPoint:pointInChildren fromView:childrenContainer];
        BasisUINodeView *hit = hudDeepestVisibleNodeAtPoint(sub, nextOverlayOwner, subPt);
        if (hit != nil) {
            return hit;
        }
    }
    return currentNode;
}

static UIEdgeInsets hudComputeParentInsets(BasisUINodeView *node) {
    UIView *parent = node.superview;
    if (parent == nil) {
        return UIEdgeInsetsZero;
    }
    CGRect pBounds = parent.bounds;
    CGRect frame = node.frame;
    CGFloat top = CGRectGetMinY(frame) - CGRectGetMinY(pBounds);
    CGFloat left = CGRectGetMinX(frame) - CGRectGetMinX(pBounds);
    CGFloat bottom = CGRectGetMaxY(pBounds) - CGRectGetMaxY(frame);
    CGFloat right = CGRectGetMaxX(pBounds) - CGRectGetMaxX(frame);
    return UIEdgeInsetsMake(top, left, bottom, right);
}

static const CGFloat kBasisUIDevFontScalePresets[] = {0.0, 0.85, 1.0, 1.25, 1.5, 2.0};
static const NSInteger kBasisUIDevFontScalePresetCount = 6;

@interface BasisUIDevHUDNodeInspection ()
@property (nonatomic, assign, readwrite) int32_t viewId;
@property (nonatomic, assign, readwrite) basis_ui_view_kind_t viewKind;
@property (nonatomic, copy, readwrite) NSString *viewKindName;
@property (nonatomic, copy, readwrite) NSString *a11yLabel;
@property (nonatomic, assign, readwrite) CGRect frame;
@property (nonatomic, assign, readwrite) CGRect frameInContainer;
@property (nonatomic, assign, readwrite) UIEdgeInsets parentInsets;
@property (nonatomic, assign, readwrite) uint32_t bgRGBA;
@property (nonatomic, assign, readwrite) uint32_t borderRGBA;
@property (nonatomic, assign, readwrite) double borderWidth;
@property (nonatomic, assign, readwrite) double cornerRadius;
@property (nonatomic, assign, readwrite) double opacity;
@property (nonatomic, assign, readwrite) BOOL hasTextMetrics;
@property (nonatomic, assign, readwrite) int32_t shapedTextId;
@property (nonatomic, assign, readwrite) double fontSize;
@property (nonatomic, assign, readwrite) int32_t lineCount;
@property (nonatomic, assign, readwrite) double textWidth;
@property (nonatomic, assign, readwrite) double textHeight;
@property (nonatomic, assign, readwrite) int32_t fontWeight;
@property (nonatomic, assign, readwrite) BOOL textTruncated;
@property (nonatomic, assign, readwrite) uint32_t textRGBA;
@end

@implementation BasisUIDevHUDNodeInspection

- (void)appendJSON:(NSMutableString *)out {
    [out appendFormat:@"{\"view_id\":%" PRId32 ",\"kind\":", self.viewId];
    hudAppendJSONString(out, self.viewKindName ?: @"unknown");
    [out appendString:@",\"label\":"];
    hudAppendJSONString(out, self.a11yLabel ?: @"");
    [out appendString:@",\"frame_x\":"];
    hudAppendFixed2(out, (double)self.frame.origin.x);
    [out appendString:@",\"frame_y\":"];
    hudAppendFixed2(out, (double)self.frame.origin.y);
    [out appendString:@",\"frame_w\":"];
    hudAppendFixed2(out, (double)self.frame.size.width);
    [out appendString:@",\"frame_h\":"];
    hudAppendFixed2(out, (double)self.frame.size.height);
    [out appendString:@",\"container_x\":"];
    hudAppendFixed2(out, (double)self.frameInContainer.origin.x);
    [out appendString:@",\"container_y\":"];
    hudAppendFixed2(out, (double)self.frameInContainer.origin.y);
    [out appendString:@",\"container_w\":"];
    hudAppendFixed2(out, (double)self.frameInContainer.size.width);
    [out appendString:@",\"container_h\":"];
    hudAppendFixed2(out, (double)self.frameInContainer.size.height);
    [out appendString:@",\"inset_top\":"];
    hudAppendFixed2(out, (double)self.parentInsets.top);
    [out appendString:@",\"inset_left\":"];
    hudAppendFixed2(out, (double)self.parentInsets.left);
    [out appendString:@",\"inset_bottom\":"];
    hudAppendFixed2(out, (double)self.parentInsets.bottom);
    [out appendString:@",\"inset_right\":"];
    hudAppendFixed2(out, (double)self.parentInsets.right);
    [out appendString:@",\"bg\":"];
    hudAppendRGBAHex(out, self.bgRGBA);
    [out appendString:@",\"border\":"];
    hudAppendRGBAHex(out, self.borderRGBA);
    [out appendString:@",\"border_width\":"];
    hudAppendFixed2(out, self.borderWidth);
    [out appendString:@",\"corner_radius\":"];
    hudAppendFixed2(out, self.cornerRadius);
    [out appendString:@",\"opacity\":"];
    hudAppendFixed2(out, self.opacity);
    [out appendFormat:@",\"has_text_metrics\":%s,\"shaped_text_id\":%" PRId32,
                      self.hasTextMetrics ? "true" : "false",
                      self.shapedTextId];
    [out appendString:@",\"font_size\":"];
    hudAppendFixed2(out, self.fontSize);
    [out appendFormat:@",\"line_count\":%" PRId32, self.lineCount];
    [out appendString:@",\"text_w\":"];
    hudAppendFixed2(out, self.textWidth);
    [out appendString:@",\"text_h\":"];
    hudAppendFixed2(out, self.textHeight);
    [out appendFormat:@",\"font_weight\":%" PRId32 ",\"text_truncated\":%s,\"text_color\":",
                      self.fontWeight,
                      self.textTruncated ? "true" : "false"];
    hudAppendRGBAHex(out, self.textRGBA);
    [out appendString:@"}"];
}

@end

@interface BasisUIDevHUDAuditViolation ()
@property (nonatomic, assign, readwrite) int32_t viewId;
@property (nonatomic, assign, readwrite) basis_ui_view_kind_t viewKind;
@property (nonatomic, copy, readwrite) NSString *viewKindName;
@property (nonatomic, copy, readwrite) NSString *a11yLabel;
@property (nonatomic, assign, readwrite) CGRect frameInContainer;
@property (nonatomic, assign, readwrite) CGSize size;
@end

@implementation BasisUIDevHUDAuditViolation

- (void)appendJSON:(NSMutableString *)out {
    [out appendFormat:@"{\"view_id\":%" PRId32 ",\"kind\":", self.viewId];
    hudAppendJSONString(out, self.viewKindName ?: @"unknown");
    [out appendString:@",\"label\":"];
    hudAppendJSONString(out, self.a11yLabel ?: @"");
    [out appendString:@",\"frame_w\":"];
    hudAppendFixed2(out, (double)self.size.width);
    [out appendString:@",\"frame_h\":"];
    hudAppendFixed2(out, (double)self.size.height);
    [out appendString:@",\"container_x\":"];
    hudAppendFixed2(out, (double)self.frameInContainer.origin.x);
    [out appendString:@",\"container_y\":"];
    hudAppendFixed2(out, (double)self.frameInContainer.origin.y);
    [out appendString:@"}"];
}

@end

@interface BasisUIDevHUDOverlayView : UIView
@property (nonatomic, copy) NSArray<NSValue *> *wireframeRects;
@property (nonatomic, strong, nullable) BasisUIDevHUDNodeInspection *selectedInspection;
@property (nonatomic, assign) CGRect selectedParentRect;
@property (nonatomic, copy) NSArray<BasisUIDevHUDAuditViolation *> *auditViolations;
@property (nonatomic, assign) BOOL showWireframes;
@property (nonatomic, assign) BOOL showAudit;
@end

@implementation BasisUIDevHUDOverlayView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = UIColor.clearColor;
        self.opaque = NO;
        self.userInteractionEnabled = NO;
        self.isAccessibilityElement = NO;
        self.accessibilityElementsHidden = YES;
        _wireframeRects = @[];
        _auditViolations = @[];
        _selectedParentRect = CGRectZero;
    }
    return self;
}

- (void)drawRulerLineFrom:(CGPoint)p1
                       to:(CGPoint)p2
                    label:(NSString *)label
                    color:(UIColor *)color
                inContext:(CGContextRef)ctx {
    CGFloat dx = p2.x - p1.x;
    CGFloat dy = p2.y - p1.y;
    if (hypot(dx, dy) < 2.0) {
        return;
    }
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetLineWidth(ctx, 1.0);
    CGFloat dashes[2] = {3.0, 2.0};
    CGContextSetLineDash(ctx, 0.0, dashes, 2);
    CGContextMoveToPoint(ctx, p1.x, p1.y);
    CGContextAddLineToPoint(ctx, p2.x, p2.y);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);

    NSDictionary *attrs = @{
        NSFontAttributeName : [UIFont monospacedSystemFontOfSize:9.0 weight:UIFontWeightSemibold],
        NSForegroundColorAttributeName : UIColor.whiteColor,
        NSBackgroundColorAttributeName : [UIColor colorWithRed:0.05 green:0.45 blue:0.65 alpha:0.90],
    };
    CGPoint mid = CGPointMake((p1.x + p2.x) * 0.5, (p1.y + p2.y) * 0.5);
    CGSize tsz = [label sizeWithAttributes:attrs];
    [label drawAtPoint:CGPointMake(mid.x - tsz.width * 0.5, mid.y - tsz.height * 0.5)
        withAttributes:attrs];
}

- (void)drawRect:(CGRect)rect {
    (void)rect;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx == NULL) {
        return;
    }

    if (self.showWireframes && self.wireframeRects.count > 0U) {
        CGContextSaveGState(ctx);
        CGContextSetStrokeColorWithColor(
            ctx, [UIColor colorWithRed:0.15 green:0.68 blue:0.98 alpha:0.45].CGColor);
        CGContextSetLineWidth(ctx, 0.75);
        for (NSValue *val in self.wireframeRects) {
            CGRect wr = val.CGRectValue;
            if (wr.size.width > 0.0 && wr.size.height > 0.0) {
                CGContextStrokeRect(ctx, CGRectInset(wr, 0.5, 0.5));
            }
        }
        CGContextRestoreGState(ctx);
    }

    if (self.showAudit && self.auditViolations.count > 0U) {
        NSDictionary *badgeAttrs = @{
            NSFontAttributeName : [UIFont monospacedSystemFontOfSize:9.0 weight:UIFontWeightBold],
            NSForegroundColorAttributeName : UIColor.whiteColor,
        };
        for (BasisUIDevHUDAuditViolation *v in self.auditViolations) {
            CGRect r = v.frameInContainer;
            CGContextSaveGState(ctx);
            CGContextSetFillColorWithColor(
                ctx, [UIColor colorWithRed:0.94 green:0.20 blue:0.20 alpha:0.18].CGColor);
            CGContextFillRect(ctx, r);
            CGContextSetStrokeColorWithColor(
                ctx, [UIColor colorWithRed:0.96 green:0.18 blue:0.18 alpha:0.95].CGColor);
            CGContextSetLineWidth(ctx, 1.5);
            CGContextStrokeRect(ctx, CGRectInset(r, 0.75, 0.75));
            CGContextRestoreGState(ctx);

            NSString *tag = [NSString stringWithFormat:@"%.0fx%.0f",
                                                       (double)v.size.width,
                                                       (double)v.size.height];
            CGSize tsz = [tag sizeWithAttributes:badgeAttrs];
            CGRect badgeRect = CGRectMake(r.origin.x,
                                          MAX(0.0, r.origin.y - tsz.height - 2.0),
                                          tsz.width + 6.0,
                                          tsz.height + 2.0);
            CGContextSaveGState(ctx);
            CGContextSetFillColorWithColor(
                ctx, [UIColor colorWithRed:0.86 green:0.12 blue:0.12 alpha:0.92].CGColor);
            CGContextFillRect(ctx, badgeRect);
            CGContextRestoreGState(ctx);
            [tag drawAtPoint:CGPointMake(badgeRect.origin.x + 3.0, badgeRect.origin.y + 1.0)
              withAttributes:badgeAttrs];
        }
    }

    if (self.selectedInspection != nil) {
        BasisUIDevHUDNodeInspection *sel = self.selectedInspection;
        CGRect r = sel.frameInContainer;
        UIColor *accent = [UIColor colorWithRed:0.06 green:0.78 blue:0.95 alpha:0.98];
        CGContextSaveGState(ctx);
        CGContextSetFillColorWithColor(
            ctx, [UIColor colorWithRed:0.06 green:0.78 blue:0.95 alpha:0.14].CGColor);
        CGContextFillRect(ctx, r);
        CGContextSetStrokeColorWithColor(ctx, accent.CGColor);
        CGContextSetLineWidth(ctx, 2.0);
        CGContextStrokeRect(ctx, r);
        CGContextRestoreGState(ctx);

        CGRect p = self.selectedParentRect;
        if (!CGRectIsEmpty(p)) {
            CGFloat midX = CGRectGetMidX(r);
            CGFloat midY = CGRectGetMidY(r);
            [self drawRulerLineFrom:CGPointMake(midX, CGRectGetMinY(p))
                                 to:CGPointMake(midX, CGRectGetMinY(r))
                              label:[NSString stringWithFormat:@"%.0f", (double)sel.parentInsets.top]
                              color:accent
                          inContext:ctx];
            [self drawRulerLineFrom:CGPointMake(CGRectGetMinX(p), midY)
                                 to:CGPointMake(CGRectGetMinX(r), midY)
                              label:[NSString stringWithFormat:@"%.0f", (double)sel.parentInsets.left]
                              color:accent
                          inContext:ctx];
            [self drawRulerLineFrom:CGPointMake(midX, CGRectGetMaxY(r))
                                 to:CGPointMake(midX, CGRectGetMaxY(p))
                              label:[NSString stringWithFormat:@"%.0f", (double)sel.parentInsets.bottom]
                              color:accent
                          inContext:ctx];
            [self drawRulerLineFrom:CGPointMake(CGRectGetMaxX(r), midY)
                                 to:CGPointMake(CGRectGetMaxX(p), midY)
                              label:[NSString stringWithFormat:@"%.0f", (double)sel.parentInsets.right]
                              color:accent
                          inContext:ctx];
        }
    }
}

@end

@interface BasisUIDevHUDView ()
@property (nonatomic, strong) BasisUIDevHUDOverlayView *overlayView;
@property (nonatomic, strong, readwrite) UIButton *capsuleButton;
@property (nonatomic, strong, readwrite) UIView *panelView;
@property (nonatomic, strong) UIButton *wireframeToggleButton;
@property (nonatomic, strong) UIButton *inspectToggleButton;
@property (nonatomic, strong) UIButton *auditToggleButton;
@property (nonatomic, strong) UILabel *inspectorLabel;
@property (nonatomic, strong) UISegmentedControl *darkSegmented;
@property (nonatomic, strong) UISegmentedControl *fontScaleSegmented;
@property (nonatomic, strong) UIButton *reloadButton;
@property (nonatomic, strong) UIButton *resetButton;
@property (nonatomic, strong, readwrite, nullable) BasisUIDevHUDNodeInspection *selectedInspection;
@property (nonatomic, assign) int32_t selectedViewId;
@property (nonatomic, copy, readwrite) NSArray<BasisUIDevHUDAuditViolation *> *auditViolations;
@property (nonatomic, assign) BOOL updatingControls;
@end

@implementation BasisUIDevHUDView

+ (nullable BasisUIDevHUDNodeInspection *)inspectNode:(BasisUINodeView *)node
                                                 host:(BasisUIHost * _Nullable)host
                                            container:(UIView * _Nullable)container {
    if (node == nil) {
        return nil;
    }
    BasisUIDevHUDNodeInspection *info = [[BasisUIDevHUDNodeInspection alloc] init];
    info.viewId = node.viewId;
    info.viewKind = node.viewKind;
    info.viewKindName = BasisUIDevViewKindName(node.viewKind);
    info.a11yLabel = node.accessibilityLabel ?: @"";
    info.frame = node.frame;
    info.frameInContainer = (container != nil)
                                ? [node convertRect:node.bounds toView:container]
                                : node.frame;
    info.parentInsets = hudComputeParentInsets(node);
    info.bgRGBA = BasisUIRGBAFromUIColor(node.backgroundColor);
    info.borderRGBA = BasisUIRGBAFromCGColor(node.layer.borderColor);
    info.borderWidth = (double)node.layer.borderWidth;
    info.cornerRadius = (double)node.layer.cornerRadius;
    info.opacity = (double)node.alpha;

    if ([node isKindOfClass:[BasisUITextView class]]) {
        BasisUITextView *tv = (BasisUITextView *)node;
        info.textRGBA = tv.textRGBA;
        info.fontSize = tv.fontSize;
        info.shapedTextId = tv.shapedTextId;
        if (host != nil && tv.hasShapedText && tv.shapedTextId > 0) {
            basis_text_pool_t *pool = [host textPool];
            if (pool != NULL && [host isShapedTextIdLive:tv.shapedTextId]) {
                BasisUICoreTextParagraph *para =
                    (BasisUICoreTextParagraph *)basis_text_pool_get(pool, tv.shapedTextId);
                if (para != NULL) {
                    info.hasTextMetrics = YES;
                    info.fontSize = para->fontSize;
                    info.lineCount = para->lineCount;
                    info.textWidth = para->width;
                    info.textHeight = para->height;
                    info.fontWeight = para->fontWeight;
                    info.textTruncated = para->truncated;
                }
            }
        }
    }
    return info;
}

+ (NSArray<BasisUIDevHUDAuditViolation *> *)auditTouchTargetsInContainer:(UIView * _Nullable)container {
    if (container == nil) {
        return @[];
    }
    NSMutableArray<BasisUIDevHUDAuditViolation *> *violations = [NSMutableArray array];
    hudWalkActiveBusinessViews(container, nil, ^(BasisUINodeView *node) {
        if (!BasisUIDevIsAuditableInteractiveNode(node)) {
            return;
        }
        if (hudHasExcludedAncestor(node, container)) {
            return;
        }
        CGSize sz = [node effectiveTouchTargetSize];
        if (sz.width < (BasisUIDevMinTouchTargetPoints - kBasisUIDevTouchTargetEpsilon) ||
            sz.height < (BasisUIDevMinTouchTargetPoints - kBasisUIDevTouchTargetEpsilon)) {
            BasisUIDevHUDAuditViolation *v = [[BasisUIDevHUDAuditViolation alloc] init];
            v.viewId = node.viewId;
            v.viewKind = node.viewKind;
            v.viewKindName = BasisUIDevViewKindName(node.viewKind);
            v.a11yLabel = node.accessibilityLabel ?: @"";
            v.frameInContainer = [node convertRect:node.bounds toView:container];
            v.size = sz;
            [violations addObject:v];
        }
    });
    return [violations copy];
}

+ (nullable BasisUINodeView *)deepestVisibleNodeAtPoint:(CGPoint)pointInContainer
                                            inContainer:(UIView * _Nullable)container {
    if (container == nil) {
        return nil;
    }
    return hudDeepestVisibleNodeAtPoint(container, nil, pointInContainer);
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = UIColor.clearColor;
        self.opaque = NO;
        self.accessibilityIdentifier = @"BasisUIDevHUD";
        _mode = BasisUIDevHUDModeCollapsed;
        _darkModeOverride = BasisUIDevDarkModeOverrideAuto;
        _fontScaleOverride = 0.0;
        _auditViolations = @[];
        _selectedViewId = 0;

        _overlayView = [[BasisUIDevHUDOverlayView alloc] initWithFrame:self.bounds];
        _overlayView.autoresizingMask =
            UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_overlayView];

        _capsuleButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _capsuleButton.backgroundColor = [UIColor colorWithRed:0.09 green:0.11 blue:0.15 alpha:0.90];
        _capsuleButton.layer.cornerRadius = 16.0;
        _capsuleButton.layer.borderColor =
            [UIColor colorWithRed:0.18 green:0.74 blue:0.96 alpha:0.85].CGColor;
        _capsuleButton.layer.borderWidth = 1.0;
        [_capsuleButton setTitle:@"DEV" forState:UIControlStateNormal];
        [_capsuleButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        _capsuleButton.titleLabel.font =
            [UIFont monospacedSystemFontOfSize:11.0 weight:UIFontWeightBold];
        _capsuleButton.accessibilityIdentifier = @"BasisUIDevHUDCapsule";
        _capsuleButton.accessibilityLabel = @"Basis Dev HUD";
        [_capsuleButton addTarget:self
                           action:@selector(handleCapsuleTapped:)
                 forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_capsuleButton];

        [self buildPanelView];
        [self syncPanelAndOverlayVisibility];
    }
    return self;
}

- (UIButton *)makeChipButtonWithTitle:(NSString *)title
                               action:(SEL)action
                         accessibilityId:(NSString *)a11yId {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
    btn.layer.cornerRadius = 8.0;
    btn.layer.borderWidth = 0.75;
    btn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.20].CGColor;
    [btn setTitle:title forState:UIControlStateNormal];
    [btn setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    btn.accessibilityIdentifier = a11yId;
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (void)buildPanelView {
    UIView *panel = [[UIView alloc] initWithFrame:CGRectZero];
    panel.backgroundColor = [UIColor colorWithRed:0.08 green:0.10 blue:0.14 alpha:0.93];
    panel.layer.cornerRadius = 14.0;
    panel.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.18].CGColor;
    panel.layer.borderWidth = 1.0;
    panel.accessibilityIdentifier = @"BasisUIDevHUDPanel";
    panel.hidden = YES;

    _wireframeToggleButton = [self makeChipButtonWithTitle:@"Wireframes"
                                                    action:@selector(handleWireframeTapped:)
                                           accessibilityId:@"BasisDevHUDWireframes"];
    [panel addSubview:_wireframeToggleButton];

    _inspectToggleButton = [self makeChipButtonWithTitle:@"Inspect"
                                                  action:@selector(handleInspectTapped:)
                                         accessibilityId:@"BasisDevHUDInspect"];
    [panel addSubview:_inspectToggleButton];

    _auditToggleButton = [self makeChipButtonWithTitle:@"Audit <44pt"
                                                action:@selector(handleAuditTapped:)
                                       accessibilityId:@"BasisDevHUDAudit"];
    [panel addSubview:_auditToggleButton];

    UILabel *insp = [[UILabel alloc] initWithFrame:CGRectZero];
    insp.numberOfLines = 4;
    insp.font = [UIFont monospacedSystemFontOfSize:10.5 weight:UIFontWeightRegular];
    insp.textColor = [UIColor colorWithRed:0.86 green:0.93 blue:0.99 alpha:1.0];
    insp.text = @"Tap Inspect then tap any view to inspect frame, spacing & CoreText.";
    insp.accessibilityIdentifier = @"BasisDevHUDInspectorReadout";
    _inspectorLabel = insp;
    [panel addSubview:insp];

    _darkSegmented = [[UISegmentedControl alloc] initWithItems:@[@"Auto", @"Light", @"Dark"]];
    _darkSegmented.selectedSegmentIndex = 0;
    _darkSegmented.accessibilityIdentifier = @"BasisDevHUDDarkMode";
    [_darkSegmented addTarget:self
                       action:@selector(handleDarkModeChanged:)
             forControlEvents:UIControlEventValueChanged];
    [panel addSubview:_darkSegmented];

    _fontScaleSegmented =
        [[UISegmentedControl alloc] initWithItems:@[@"Sys", @"0.85", @"1.0", @"1.25", @"1.5", @"2.0"]];
    _fontScaleSegmented.selectedSegmentIndex = 0;
    _fontScaleSegmented.accessibilityIdentifier = @"BasisDevHUDFontScale";
    [_fontScaleSegmented addTarget:self
                            action:@selector(handleFontScaleChanged:)
                  forControlEvents:UIControlEventValueChanged];
    [panel addSubview:_fontScaleSegmented];

    _reloadButton = [self makeChipButtonWithTitle:@"Reload"
                                           action:@selector(handleReloadTapped:)
                                  accessibilityId:@"BasisDevHUDReload"];
    [panel addSubview:_reloadButton];

    _resetButton = [self makeChipButtonWithTitle:@"Reset"
                                          action:@selector(handleResetTapped:)
                                 accessibilityId:@"BasisDevHUDReset"];
    _resetButton.backgroundColor = [UIColor colorWithRed:0.65 green:0.16 blue:0.18 alpha:0.85];
    [panel addSubview:_resetButton];

    [self addSubview:panel];
    _panelView = panel;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _overlayView.frame = self.bounds;
    UIEdgeInsets sa = self.safeAreaInsets;
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    CGFloat capW = 54.0;
    CGFloat capH = 32.0;
    _capsuleButton.frame = CGRectMake(MAX(8.0, w - sa.right - capW - 10.0),
                                      MAX(sa.top + 8.0, h * 0.14),
                                      capW,
                                      capH);

    CGFloat margin = 12.0;
    CGFloat panelW = MAX(220.0, w - sa.left - sa.right - margin * 2.0);
    CGFloat panelH = 228.0;
    CGFloat panelY = MAX(sa.top + 8.0, h - sa.bottom - panelH - 10.0);
    _panelView.frame = CGRectMake(sa.left + margin, panelY, panelW, panelH);

    CGFloat pad = 10.0;
    CGFloat innerW = panelW - pad * 2.0;
    CGFloat gap = 6.0;
    CGFloat chipW = (innerW - gap * 2.0) / 3.0;
    _wireframeToggleButton.frame = CGRectMake(pad, 10.0, chipW, 30.0);
    _inspectToggleButton.frame = CGRectMake(pad + chipW + gap, 10.0, chipW, 30.0);
    _auditToggleButton.frame = CGRectMake(pad + (chipW + gap) * 2.0, 10.0, chipW, 30.0);

    _inspectorLabel.frame = CGRectMake(pad, 46.0, innerW, 56.0);
    _darkSegmented.frame = CGRectMake(pad, 108.0, innerW, 28.0);
    _fontScaleSegmented.frame = CGRectMake(pad, 144.0, innerW, 28.0);

    CGFloat actW = (innerW - gap) * 0.5;
    _reloadButton.frame = CGRectMake(pad, 182.0, actW, 34.0);
    _resetButton.frame = CGRectMake(pad + actW + gap, 182.0, actW, 34.0);
}

- (nullable UIView *)hitTest:(CGPoint)point withEvent:(nullable UIEvent *)event {
    if (self.hidden || self.alpha <= kBasisUIDevVisibleAlphaThreshold) {
        return nil;
    }
    if (!self.capsuleButton.hidden) {
        CGPoint capPt = [self.capsuleButton convertPoint:point fromView:self];
        if ([self.capsuleButton pointInside:capPt withEvent:event]) {
            return [self.capsuleButton hitTest:capPt withEvent:event] ?: self.capsuleButton;
        }
    }
    if (self.mode == BasisUIDevHUDModeCollapsed) {
        return nil;
    }
    if (!self.panelView.hidden) {
        CGPoint panPt = [self.panelView convertPoint:point fromView:self];
        if ([self.panelView pointInside:panPt withEvent:event]) {
            return [self.panelView hitTest:panPt withEvent:event] ?: self.panelView;
        }
    }
    if (self.mode == BasisUIDevHUDModeInspect) {
        return self;
    }
    return nil;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (self.mode != BasisUIDevHUDModeInspect) {
        [super touchesEnded:touches withEvent:event];
        return;
    }
    UITouch *touch = touches.anyObject;
    if (touch == nil) {
        return;
    }
    UIView *container = [self.delegate devHUDBusinessContainerView:self];
    if (container == nil) {
        return;
    }
    CGPoint pt = [touch locationInView:container];
    (void)[self inspectAtPointInContainer:pt];
}

- (void)setMode:(BasisUIDevHUDMode)mode {
    _mode = mode;
    if (mode == BasisUIDevHUDModeAudit) {
        _auditEnabled = YES;
    }
    [self syncPanelAndOverlayVisibility];
    [self refreshOverlaysAndReadout];
}

- (void)setWireframesEnabled:(BOOL)wireframesEnabled {
    _wireframesEnabled = wireframesEnabled;
    [self syncPanelAndOverlayVisibility];
    [self refreshOverlaysAndReadout];
}

- (void)setAuditEnabled:(BOOL)auditEnabled {
    _auditEnabled = auditEnabled;
    [self syncPanelAndOverlayVisibility];
    [self refreshOverlaysAndReadout];
}

- (void)setDarkModeOverride:(BasisUIDevDarkModeOverride)darkModeOverride {
    _darkModeOverride = darkModeOverride;
    self.updatingControls = YES;
    self.darkSegmented.selectedSegmentIndex = (NSInteger)darkModeOverride;
    self.updatingControls = NO;
}

- (void)setFontScaleOverride:(double)fontScaleOverride {
    _fontScaleOverride = (fontScaleOverride > 0.0 && isfinite(fontScaleOverride))
                             ? MIN(fontScaleOverride, BASIS_UI_MAX_FONT_SCALE)
                             : 0.0;
    NSInteger matchIdx = 0;
    for (NSInteger i = 0; i < kBasisUIDevFontScalePresetCount; i++) {
        if (fabs(_fontScaleOverride - (double)kBasisUIDevFontScalePresets[i]) < 0.01) {
            matchIdx = i;
            break;
        }
    }
    self.updatingControls = YES;
    self.fontScaleSegmented.selectedSegmentIndex = matchIdx;
    self.updatingControls = NO;
}

- (void)syncButton:(UIButton *)btn active:(BOOL)active activeColor:(UIColor *)activeColor {
    btn.backgroundColor = active ? activeColor : [UIColor colorWithWhite:1.0 alpha:0.12];
}

- (void)syncPanelAndOverlayVisibility {
    BOOL expanded = (self.mode != BasisUIDevHUDModeCollapsed);
    self.panelView.hidden = !expanded;
    [self.capsuleButton setTitle:(expanded ? @"HIDE" : @"DEV") forState:UIControlStateNormal];
    [self syncButton:self.wireframeToggleButton
              active:self.wireframesEnabled
         activeColor:[UIColor colorWithRed:0.08 green:0.52 blue:0.78 alpha:0.95]];
    [self syncButton:self.inspectToggleButton
              active:(self.mode == BasisUIDevHUDModeInspect)
         activeColor:[UIColor colorWithRed:0.06 green:0.62 blue:0.76 alpha:0.95]];
    [self syncButton:self.auditToggleButton
              active:self.auditEnabled
         activeColor:[UIColor colorWithRed:0.80 green:0.18 blue:0.18 alpha:0.95]];
    self.overlayView.showWireframes = self.wireframesEnabled;
    self.overlayView.showAudit = self.auditEnabled;
}

- (void)handleCapsuleTapped:(UIButton *)sender {
    (void)sender;
    if (self.mode == BasisUIDevHUDModeCollapsed) {
        self.mode = BasisUIDevHUDModeExpanded;
    } else {
        self.mode = BasisUIDevHUDModeCollapsed;
    }
}

- (void)handleWireframeTapped:(UIButton *)sender {
    (void)sender;
    self.wireframesEnabled = !self.wireframesEnabled;
}

- (void)handleInspectTapped:(UIButton *)sender {
    (void)sender;
    self.mode = (self.mode == BasisUIDevHUDModeInspect)
                    ? BasisUIDevHUDModeExpanded
                    : BasisUIDevHUDModeInspect;
}

- (void)handleAuditTapped:(UIButton *)sender {
    (void)sender;
    self.auditEnabled = !self.auditEnabled;
    if (self.auditEnabled) {
        (void)[self runTouchTargetAudit];
    }
}

- (void)handleDarkModeChanged:(UISegmentedControl *)sender {
    if (self.updatingControls) {
        return;
    }
    BasisUIDevDarkModeOverride next = BasisUIDevDarkModeOverrideAuto;
    if (sender.selectedSegmentIndex == 1) {
        next = BasisUIDevDarkModeOverrideLight;
    } else if (sender.selectedSegmentIndex == 2) {
        next = BasisUIDevDarkModeOverrideDark;
    }
    _darkModeOverride = next;
    [self.delegate devHUD:self didChangeDarkModeOverride:next];
}

- (void)handleFontScaleChanged:(UISegmentedControl *)sender {
    if (self.updatingControls) {
        return;
    }
    NSInteger idx = sender.selectedSegmentIndex;
    double scale = 0.0;
    if (idx >= 0 && idx < kBasisUIDevFontScalePresetCount) {
        scale = (double)kBasisUIDevFontScalePresets[idx];
    }
    _fontScaleOverride = scale;
    [self.delegate devHUD:self didChangeFontScaleOverride:scale];
}

- (void)handleReloadTapped:(UIButton *)sender {
    (void)sender;
    [self.delegate devHUDDidRequestReload:self];
}

- (void)handleResetTapped:(UIButton *)sender {
    (void)sender;
    [self.delegate devHUDDidRequestResetState:self];
}

- (NSString *)inspectorSummaryText {
    return self.inspectorLabel.text ?: @"";
}

- (void)updateInspectorLabelForInspection:(BasisUIDevHUDNodeInspection * _Nullable)info {
    if (info == nil) {
        self.inspectorLabel.text =
            @"Tap Inspect then tap any view to inspect frame, spacing & CoreText.";
        return;
    }
    NSMutableString *s = [NSMutableString stringWithCapacity:256];
    [s appendFormat:@"#%d %@ (%@)\n",
                    (int)info.viewId,
                    info.viewKindName,
                    info.a11yLabel.length > 0U ? info.a11yLabel : @"-"];
    [s appendFormat:@"frame (%.1f,%.1f %.1fx%.1f)  insets T%.0f L%.0f B%.0f R%.0f\n",
                    (double)info.frame.origin.x,
                    (double)info.frame.origin.y,
                    (double)info.frame.size.width,
                    (double)info.frame.size.height,
                    (double)info.parentInsets.top,
                    (double)info.parentInsets.left,
                    (double)info.parentInsets.bottom,
                    (double)info.parentInsets.right];
    [s appendFormat:@"bg=#%08x border=#%08x(%.1f) r=%.1f a=%.2f",
                    (unsigned int)info.bgRGBA,
                    (unsigned int)info.borderRGBA,
                    info.borderWidth,
                    info.cornerRadius,
                    info.opacity];
    if (info.hasTextMetrics) {
        [s appendFormat:@"\nCoreText %.1fpt %dl %.1fx%.1f w=%d",
                        info.fontSize,
                        (int)info.lineCount,
                        info.textWidth,
                        info.textHeight,
                        (int)info.fontWeight];
    }
    self.inspectorLabel.text = s;
}

- (nullable BasisUIDevHUDNodeInspection *)inspectNode:(BasisUINodeView *)node {
    if (node == nil) {
        return nil;
    }
    BasisUIHost *host = [self.delegate devHUDActiveHost:self];
    UIView *container = [self.delegate devHUDBusinessContainerView:self];
    BasisUIDevHUDNodeInspection *info =
        [BasisUIDevHUDView inspectNode:node host:host container:container];
    self.selectedInspection = info;
    self.selectedViewId = info.viewId;
    self.overlayView.selectedInspection = info;
    if (container != nil && node.superview != nil) {
        self.overlayView.selectedParentRect =
            [node.superview convertRect:node.superview.bounds toView:container];
    } else {
        self.overlayView.selectedParentRect = CGRectZero;
    }
    [self updateInspectorLabelForInspection:info];
    [self.overlayView setNeedsDisplay];
    return info;
}

- (nullable BasisUIDevHUDNodeInspection *)inspectNodeWithViewId:(int32_t)viewId {
    BasisUIHost *host = [self.delegate devHUDActiveHost:self];
    if (host == nil || viewId <= 0) {
        return nil;
    }
    BasisUINodeView *node = [host viewForId:viewId];
    if (node == nil) {
        return nil;
    }
    return [self inspectNode:node];
}

- (nullable BasisUIDevHUDNodeInspection *)inspectNodeWithLabel:(NSString *)label {
    BasisUIHost *host = [self.delegate devHUDActiveHost:self];
    if (host == nil || label.length == 0U) {
        return nil;
    }
    BasisUINodeView *node = [host viewWithAccessibilityLabel:label];
    if (node == nil) {
        return nil;
    }
    return [self inspectNode:node];
}

- (nullable BasisUIDevHUDNodeInspection *)inspectAtPointInContainer:(CGPoint)pointInContainer {
    UIView *container = [self.delegate devHUDBusinessContainerView:self];
    BasisUINodeView *node =
        [BasisUIDevHUDView deepestVisibleNodeAtPoint:pointInContainer inContainer:container];
    if (node == nil) {
        return nil;
    }
    return [self inspectNode:node];
}

- (void)clearSelection {
    self.selectedInspection = nil;
    self.selectedViewId = 0;
    self.overlayView.selectedInspection = nil;
    self.overlayView.selectedParentRect = CGRectZero;
    [self updateInspectorLabelForInspection:nil];
    [self.overlayView setNeedsDisplay];
}

- (NSArray<BasisUIDevHUDAuditViolation *> *)runTouchTargetAudit {
    UIView *container = [self.delegate devHUDBusinessContainerView:self];
    NSArray<BasisUIDevHUDAuditViolation *> *violations =
        [BasisUIDevHUDView auditTouchTargetsInContainer:container];
    self.auditViolations = violations;
    self.overlayView.auditViolations = violations;
    NSString *title = violations.count > 0U
                          ? [NSString stringWithFormat:@"Audit (%lu)", (unsigned long)violations.count]
                          : @"Audit <44pt";
    [self.auditToggleButton setTitle:title forState:UIControlStateNormal];
    [self.overlayView setNeedsDisplay];
    return violations;
}

- (void)refreshOverlaysAndReadout {
    UIView *container = [self.delegate devHUDBusinessContainerView:self];
    BasisUIHost *host = [self.delegate devHUDActiveHost:self];

    if (self.wireframesEnabled && container != nil) {
        NSMutableArray<NSValue *> *rects = [NSMutableArray array];
        hudWalkActiveBusinessViews(container, nil, ^(BasisUINodeView *node) {
            CGRect r = [node convertRect:node.bounds toView:container];
            [rects addObject:[NSValue valueWithCGRect:r]];
        });
        self.overlayView.wireframeRects = rects;
    } else {
        self.overlayView.wireframeRects = @[];
    }

    if (self.auditEnabled) {
        (void)[self runTouchTargetAudit];
    } else {
        self.overlayView.auditViolations = @[];
    }

    if (self.selectedViewId > 0 && host != nil) {
        BasisUINodeView *cur = [host viewForId:self.selectedViewId];
        if (cur != nil) {
            BasisUIDevHUDNodeInspection *info =
                [BasisUIDevHUDView inspectNode:cur host:host container:container];
            self.selectedInspection = info;
            self.overlayView.selectedInspection = info;
            if (container != nil && cur.superview != nil) {
                self.overlayView.selectedParentRect =
                    [cur.superview convertRect:cur.superview.bounds toView:container];
            } else {
                self.overlayView.selectedParentRect = CGRectZero;
            }
            [self updateInspectorLabelForInspection:info];
        } else {
            [self clearSelection];
        }
    }

    self.overlayView.showWireframes = self.wireframesEnabled;
    self.overlayView.showAudit = self.auditEnabled;
    [self.overlayView setNeedsDisplay];
}

- (void)appendStateJSON:(NSMutableString *)out {
    BOOL effDark = [self.delegate devHUDEffectiveDarkMode:self];
    double effScale = [self.delegate devHUDEffectiveFontScale:self];
    [out appendString:@"{\"mounted\":true,\"mode\":"];
    hudAppendJSONString(out, BasisUIDevHUDModeName(self.mode));
    [out appendFormat:@",\"wireframes\":%s,\"audit_active\":%s,\"dark_override\":",
                      self.wireframesEnabled ? "true" : "false",
                      self.auditEnabled ? "true" : "false"];
    hudAppendJSONString(out, BasisUIDevDarkModeOverrideName(self.darkModeOverride));
    [out appendString:@",\"font_scale_override\":"];
    hudAppendFixed2(out, self.fontScaleOverride);
    [out appendFormat:@",\"effective_dark\":%s,\"effective_font_scale\":",
                      effDark ? "true" : "false"];
    hudAppendFixed2(out, effScale);
    [out appendFormat:@",\"audit_count\":%lu,\"selected\":",
                      (unsigned long)self.auditViolations.count];
    if (self.selectedInspection != nil) {
        [self.selectedInspection appendJSON:out];
    } else {
        [out appendString:@"null"];
    }
    [out appendString:@",\"audit_violations\":["];
    for (NSUInteger i = 0U; i < self.auditViolations.count; i++) {
        if (i > 0U) {
            [out appendString:@","];
        }
        [self.auditViolations[i] appendJSON:out];
    }
    [out appendString:@"]}"];
}

@end

#endif /* TARGET_OS_SIMULATOR */
