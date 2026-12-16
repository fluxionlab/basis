#import "BasisUIViews.h"

#include <math.h>

UIColor *BasisUIColorFromRGBA(uint32_t rgba) {
    CGFloat r = (CGFloat)((rgba >> 24) & 0xffU) / 255.0;
    CGFloat g = (CGFloat)((rgba >> 16) & 0xffU) / 255.0;
    CGFloat b = (CGFloat)((rgba >> 8) & 0xffU) / 255.0;
    CGFloat a = (CGFloat)(rgba & 0xffU) / 255.0;
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

static uint32_t clampByte(CGFloat component) {
    if (!isfinite(component) || component <= 0.0) {
        return 0U;
    }
    if (component >= 1.0) {
        return 255U;
    }
    long long v = llround(component * 255.0);
    if (v < 0) {
        return 0U;
    }
    if (v > 255) {
        return 255U;
    }
    return (uint32_t)v;
}

uint32_t BasisUIRGBAFromUIColor(UIColor *color) {
    if (color == nil) {
        return 0U;
    }
    CGFloat r = 0.0, g = 0.0, b = 0.0, a = 0.0;
    if ([color getRed:&r green:&g blue:&b alpha:&a]) {
        return (clampByte(r) << 24) | (clampByte(g) << 16) | (clampByte(b) << 8) | clampByte(a);
    }
    CGFloat white = 0.0;
    if ([color getWhite:&white alpha:&a]) {
        uint32_t w = clampByte(white);
        return (w << 24) | (w << 16) | (w << 8) | clampByte(a);
    }
    return BasisUIRGBAFromCGColor(color.CGColor);
}

uint32_t BasisUIRGBAFromCGColor(CGColorRef cgColor) {
    if (cgColor == NULL) {
        return 0U;
    }
    size_t count = CGColorGetNumberOfComponents(cgColor);
    const CGFloat *comps = CGColorGetComponents(cgColor);
    if (comps == NULL) {
        return 0U;
    }
    if (count >= 4) {
        return (clampByte(comps[0]) << 24) | (clampByte(comps[1]) << 16) |
               (clampByte(comps[2]) << 8) | clampByte(comps[3]);
    }
    if (count == 2) {
        uint32_t w = clampByte(comps[0]);
        return (w << 24) | (w << 16) | (w << 8) | clampByte(comps[1]);
    }
    return 0U;
}

@implementation BasisUINodeView

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithFrame:CGRectZero];
    if (self != nil) {
        _viewId = viewId;
        _viewKind = kind;
        _parentViewId = -1;
        _a11yRole = BASIS_UI_A11Y_NONE;
        _hostSink = hostSink;
        self.opaque = NO;
        self.backgroundColor = BasisUIColorFromRGBA(0U);
        self.layer.borderColor = BasisUIColorFromRGBA(0U).CGColor;
        self.layer.borderWidth = 0.0;
        self.layer.cornerRadius = 0.0;
        self.alpha = 1.0;
        self.accessibilityLabel = @"";
        self.isAccessibilityElement = NO;
        self.accessibilityTraits = UIAccessibilityTraitNone;
    }
    return self;
}

- (void)applyBoxStyleWithBgRGBA:(uint32_t)bgRGBA
                     borderRGBA:(uint32_t)borderRGBA
                    borderWidth:(double)borderWidth
                   cornerRadius:(double)cornerRadius
                        opacity:(double)opacity
                       a11yRole:(basis_ui_a11y_role_t)a11yRole
                      a11yLabel:(NSString *)a11yLabel {
    self.backgroundColor = BasisUIColorFromRGBA(bgRGBA);
    self.layer.borderColor = BasisUIColorFromRGBA(borderRGBA).CGColor;
    self.layer.borderWidth = (CGFloat)borderWidth;
    self.layer.cornerRadius = (CGFloat)cornerRadius;
    self.alpha = (CGFloat)opacity;
    self.a11yRole = a11yRole;
    self.accessibilityLabel = a11yLabel ?: @"";

    switch (a11yRole) {
        case BASIS_UI_A11Y_NONE:
            self.isAccessibilityElement = NO;
            self.accessibilityTraits = UIAccessibilityTraitNone;
            break;
        case BASIS_UI_A11Y_GROUP:
            self.isAccessibilityElement = NO;
            self.accessibilityTraits = UIAccessibilityTraitNone;
            break;
        case BASIS_UI_A11Y_TEXT:
            self.isAccessibilityElement = YES;
            self.accessibilityTraits = UIAccessibilityTraitStaticText;
            break;
        case BASIS_UI_A11Y_BUTTON:
            self.isAccessibilityElement = YES;
            self.accessibilityTraits = UIAccessibilityTraitButton;
            break;
        case BASIS_UI_A11Y_IMAGE:
            self.isAccessibilityElement = YES;
            self.accessibilityTraits = UIAccessibilityTraitImage;
            break;
        case BASIS_UI_A11Y_HEADER:
            self.isAccessibilityElement = YES;
            self.accessibilityTraits = UIAccessibilityTraitHeader;
            break;
        case BASIS_UI_A11Y_TEXT_FIELD:
            self.isAccessibilityElement = YES;
            self.accessibilityTraits = UIAccessibilityTraitNone;
            break;
        case BASIS_UI_A11Y_SCROLL_AREA:
            self.isAccessibilityElement = NO;
            self.accessibilityTraits = UIAccessibilityTraitNone;
            break;
    }
}

@end

@implementation BasisUIColumnView
@end

@implementation BasisUIRowView
@end

@implementation BasisUIStackView
@end

@implementation BasisUIBoxView
@end

@implementation BasisUITextView

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        _renderedText = @"";
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)applyShapedTextId:(int32_t)shapedTextId
                 textRGBA:(uint32_t)textRGBA
                 fontSize:(double)fontSize
                     text:(NSString *)text {
    self.hasShapedText = YES;
    self.shapedTextId = shapedTextId;
    self.textRGBA = textRGBA;
    self.fontSize = fontSize;
    self.renderedText = text ?: @"";
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    (void)rect;
    if (!self.hasShapedText || self.shapedTextId <= 0) {
        return;
    }
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx == NULL) {
        return;
    }
    id<BasisUIHostSink> sink = self.hostSink;
    if (sink != nil) {
        BOOL centered = (self.viewKind == BASIS_UI_VIEW_BUTTON);
        if ([sink drawShapedTextId:self.shapedTextId
                         inContext:ctx
                            bounds:self.bounds
                             color:BasisUIColorFromRGBA(self.textRGBA)
                          centered:centered]) {
            self.drawCount += 1;
        }
    }
}

@end

@implementation BasisUIButtonView

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        self.userInteractionEnabled = YES;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

- (BOOL)triggerPress {
    id<BasisUIHostSink> sink = self.hostSink;
    if (sink == nil) {
        return NO;
    }
    return [sink dispatchPressForViewId:self.viewId];
}

- (BOOL)accessibilityActivate {
    return [self triggerPress];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    UITouch *touch = touches.anyObject;
    CGPoint pt = touch != nil ? [touch locationInView:self] : CGPointZero;
    [self.hostSink dispatchPointerKind:BASIS_UI_UPLINK_POINTER_DOWN viewId:self.viewId point:pt];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    UITouch *touch = touches.anyObject;
    CGPoint pt = touch != nil ? [touch locationInView:self] : CGPointZero;
    [self.hostSink dispatchPointerKind:BASIS_UI_UPLINK_POINTER_UP viewId:self.viewId point:pt];
    if (touch == nil || CGRectContainsPoint(self.bounds, pt)) {
        [self.hostSink dispatchPressForViewId:self.viewId];
    }
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    UITouch *touch = touches.anyObject;
    CGPoint pt = touch != nil ? [touch locationInView:self] : CGPointZero;
    [self.hostSink dispatchPointerKind:BASIS_UI_UPLINK_POINTER_CANCEL viewId:self.viewId point:pt];
}

@end

@implementation BasisUIImageView

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        _imageSource = @"";
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)applyImageRequestId:(int32_t)requestId
                   tintRGBA:(uint32_t)tintRGBA
                     source:(NSString *)source {
    self.imageRequestId = requestId;
    self.imageTintRGBA = tintRGBA;
    self.imageSource = source ?: @"";
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    (void)rect;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx == NULL) {
        return;
    }
    if (self.loadedImage != nil) {
        [self.loadedImage drawInRect:self.bounds];
    } else if (self.imageTintRGBA != 0U) {
        CGContextSetFillColorWithColor(ctx, BasisUIColorFromRGBA(self.imageTintRGBA).CGColor);
        CGContextFillRect(ctx, self.bounds);
    }
}

@end

BasisUINodeView *BasisUICreateViewForKind(
    int32_t viewId,
    basis_ui_view_kind_t kind,
    id<BasisUIHostSink> hostSink) {
    switch (kind) {
        case BASIS_UI_VIEW_COLUMN:
            return [[BasisUIColumnView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_ROW:
            return [[BasisUIRowView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_STACK:
            return [[BasisUIStackView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_BOX:
            return [[BasisUIBoxView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_TEXT:
            return [[BasisUITextView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_BUTTON:
            return [[BasisUIButtonView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_IMAGE:
            return [[BasisUIImageView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_SCROLL_VIEW:
        case BASIS_UI_VIEW_TEXT_FIELD:
        case BASIS_UI_VIEW_MULTILINE_TEXT_FIELD:
            return [[BasisUIBoxView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
    }
}
