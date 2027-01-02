#import "BasisUIViews.h"

#include <limits.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

UIColor *BasisUIColorFromRGBA(uint32_t rgba) {
    CGFloat r = (CGFloat)((rgba >> 24) & 0xffU) / 255.0;
    CGFloat g = (CGFloat)((rgba >> 16) & 0xffU) / 255.0;
    CGFloat b = (CGFloat)((rgba >> 8) & 0xffU) / 255.0;
    CGFloat a = (CGFloat)(rgba & 0xffU) / 255.0;
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

static double sanitizeNonNegDouble(double value) {
    return (isfinite(value) && value > 0.0) ? value : 0.0;
}

static int32_t clampI32(int32_t value, int32_t lo, int32_t hi) {
    if (value < lo) {
        return lo;
    }
    if (value > hi) {
        return hi;
    }
    return value;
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

static void releaseNativeFocusForIsolationInSubtree(UIView * _Nullable root) {
    if (root == nil) {
        return;
    }
    if ([root isKindOfClass:[BasisUITextInputNodeView class]]) {
        [(BasisUITextInputNodeView *)root releaseNativeFocusForIsolation];
    }
    for (UIView *sub in root.subviews) {
        releaseNativeFocusForIsolationInSubtree(sub);
    }
}

static double sanitizePressedOpacity(double value) {
    if (!isfinite(value)) {
        return 1.0;
    }
    if (value < 0.0) {
        return 0.0;
    }
    if (value > 1.0) {
        return 1.0;
    }
    return value;
}

static UIEdgeInsets sanitizeHitSlop(UIEdgeInsets insets) {
    return UIEdgeInsetsMake(
        (CGFloat)sanitizeNonNegDouble((double)insets.top),
        (CGFloat)sanitizeNonNegDouble((double)insets.left),
        (CGFloat)sanitizeNonNegDouble((double)insets.bottom),
        (CGFloat)sanitizeNonNegDouble((double)insets.right));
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
        _baseOpacity = 1.0;
        _pressedOpacity = 1.0;
        _hitSlop = UIEdgeInsetsZero;
        _testId = @"";
        _hostSink = hostSink;
        self.opaque = NO;
        self.backgroundColor = BasisUIColorFromRGBA(0U);
        self.layer.borderColor = BasisUIColorFromRGBA(0U).CGColor;
        self.layer.borderWidth = 0.0;
        self.layer.cornerRadius = 0.0;
        self.alpha = 1.0;
        self.accessibilityLabel = @"";
        self.accessibilityIdentifier = nil;
        self.isAccessibilityElement = NO;
        self.accessibilityTraits = UIAccessibilityTraitNone;
    }
    return self;
}

- (BOOL)defaultUserInteractionEnabledWhenUnisolated {
    return YES;
}

- (void)syncEffectiveHiddenAndA11y {
    self.hidden = _styleHidden || _overlayHidden;
    self.accessibilityElementsHidden = _styleHidden || _a11yIsolated;
}

- (void)syncEffectiveOpacity {
    self.alpha = _baseOpacity;
}

- (void)setA11yIsolated:(BOOL)a11yIsolated {
    BOOL wasIsolated = _a11yIsolated;
    _a11yIsolated = a11yIsolated;
    [self syncEffectiveHiddenAndA11y];
    self.userInteractionEnabled =
        a11yIsolated ? NO : [self defaultUserInteractionEnabledWhenUnisolated];
    if (!wasIsolated && a11yIsolated) {
        releaseNativeFocusForIsolationInSubtree(self);
    }
}

- (void)setStyleHidden:(BOOL)styleHidden {
    BOOL wasHidden = _styleHidden;
    _styleHidden = styleHidden;
    [self syncEffectiveHiddenAndA11y];
    if (!wasHidden && styleHidden) {
        releaseNativeFocusForIsolationInSubtree(self);
    }
}

- (void)setOverlayHidden:(BOOL)overlayHidden {
    _overlayHidden = overlayHidden;
    [self syncEffectiveHiddenAndA11y];
}

- (UIView *)contentContainerView {
    return self;
}

- (void)applyLayoutFrame:(CGRect)frame {
    self.frame = frame;
}

- (void)detachFromHost {
    self.hostSink = nil;
}

- (BOOL)wantsDirectTouchHits {
    return self.pointerEventsEnabled || self.blocksPointerEvents;
}

- (CGRect)effectiveHitBounds {
    CGRect b = self.bounds;
    return CGRectMake(
        b.origin.x - _hitSlop.left,
        b.origin.y - _hitSlop.top,
        b.size.width + _hitSlop.left + _hitSlop.right,
        b.size.height + _hitSlop.top + _hitSlop.bottom);
}

- (CGSize)effectiveTouchTargetSize {
    CGRect b = self.bounds;
    return CGSizeMake(
        b.size.width + _hitSlop.left + _hitSlop.right,
        b.size.height + _hitSlop.top + _hitSlop.bottom);
}

- (BOOL)pointInside:(CGPoint)point withEvent:(nullable UIEvent *)event {
    if (self.hidden || self.alpha <= 0.01 || !self.userInteractionEnabled) {
        return NO;
    }
    if (!UIEdgeInsetsEqualToEdgeInsets(_hitSlop, UIEdgeInsetsZero)) {
        return CGRectContainsPoint([self effectiveHitBounds], point);
    }
    return [super pointInside:point withEvent:event];
}

- (nullable UIView *)hitTest:(CGPoint)point withEvent:(nullable UIEvent *)event {
    if (self.hidden || self.alpha <= 0.01 || !self.userInteractionEnabled) {
        return nil;
    }
    if (![self pointInside:point withEvent:event]) {
        if (!self.clipsToBounds && self.subviews.count > 0U) {
            for (UIView *sub in [self.subviews reverseObjectEnumerator]) {
                CGPoint subPt = [sub convertPoint:point fromView:self];
                UIView *subHit = [sub hitTest:subPt withEvent:event];
                if (subHit != nil) {
                    return subHit;
                }
            }
        }
        return nil;
    }
    for (UIView *sub in [self.subviews reverseObjectEnumerator]) {
        CGPoint subPt = [sub convertPoint:point fromView:self];
        UIView *subHit = [sub hitTest:subPt withEvent:event];
        if (subHit != nil) {
            return subHit;
        }
    }
    return [self wantsDirectTouchHits] ? self : nil;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!self.pointerEventsEnabled) {
        if (self.blocksPointerEvents) {
            return;
        }
        [super touchesBegan:touches withEvent:event];
        return;
    }
    UITouch *touch = touches.anyObject;
    CGPoint pt = touch != nil ? [touch locationInView:self] : CGPointZero;
    [self.hostSink dispatchPointerKind:BASIS_UI_UPLINK_POINTER_DOWN viewId:self.viewId point:pt];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!self.pointerEventsEnabled) {
        if (self.blocksPointerEvents) {
            return;
        }
        [super touchesMoved:touches withEvent:event];
        return;
    }
    (void)touches;
    (void)event;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!self.pointerEventsEnabled) {
        if (self.blocksPointerEvents) {
            return;
        }
        [super touchesEnded:touches withEvent:event];
        return;
    }
    UITouch *touch = touches.anyObject;
    CGPoint pt = touch != nil ? [touch locationInView:self] : CGPointZero;
    [self.hostSink dispatchPointerKind:BASIS_UI_UPLINK_POINTER_UP viewId:self.viewId point:pt];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!self.pointerEventsEnabled) {
        if (self.blocksPointerEvents) {
            return;
        }
        [super touchesCancelled:touches withEvent:event];
        return;
    }
    UITouch *touch = touches.anyObject;
    CGPoint pt = touch != nil ? [touch locationInView:self] : CGPointZero;
    [self.hostSink dispatchPointerKind:BASIS_UI_UPLINK_POINTER_CANCEL viewId:self.viewId point:pt];
}

- (void)applyBoxStyleWithBgRGBA:(uint32_t)bgRGBA
                     borderRGBA:(uint32_t)borderRGBA
                    borderWidth:(double)borderWidth
                   cornerRadius:(double)cornerRadius
                        opacity:(double)opacity
                       a11yRole:(basis_ui_a11y_role_t)a11yRole
                      a11yLabel:(NSString *)a11yLabel
                  boxStyleFlags:(int32_t)boxStyleFlags {
    [self applyBoxStyleWithBgRGBA:bgRGBA
                       borderRGBA:borderRGBA
                      borderWidth:borderWidth
                     cornerRadius:cornerRadius
                          opacity:opacity
                         a11yRole:a11yRole
                        a11yLabel:a11yLabel
                    boxStyleFlags:boxStyleFlags
                          hitSlop:UIEdgeInsetsZero
                   pressedOpacity:1.0
                           testId:@""];
}

- (void)applyBoxStyleWithBgRGBA:(uint32_t)bgRGBA
                     borderRGBA:(uint32_t)borderRGBA
                    borderWidth:(double)borderWidth
                   cornerRadius:(double)cornerRadius
                        opacity:(double)opacity
                       a11yRole:(basis_ui_a11y_role_t)a11yRole
                      a11yLabel:(NSString *)a11yLabel
                  boxStyleFlags:(int32_t)boxStyleFlags
                        hitSlop:(UIEdgeInsets)hitSlop
                 pressedOpacity:(double)pressedOpacity
                         testId:(NSString *)testId {
    double safeCornerRadius = sanitizeNonNegDouble(cornerRadius);
    self.backgroundColor = BasisUIColorFromRGBA(bgRGBA);
    self.layer.borderColor = BasisUIColorFromRGBA(borderRGBA).CGColor;
    self.layer.borderWidth = (CGFloat)borderWidth;
    self.layer.cornerRadius = (CGFloat)safeCornerRadius;
    _baseOpacity = isfinite(opacity) ? (CGFloat)opacity : 1.0;
    _pressedOpacity = sanitizePressedOpacity(pressedOpacity);
    _hitSlop = sanitizeHitSlop(hitSlop);
    self.a11yRole = a11yRole;
    self.accessibilityLabel = a11yLabel ?: @"";
    _testId = [testId ?: @"" copy];
    self.accessibilityIdentifier = (_testId.length > 0U) ? _testId : nil;
    self.pointerEventsEnabled = (boxStyleFlags & BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS) != 0;
    self.blocksPointerEvents = (boxStyleFlags & BASIS_UI_BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS) != 0;
    self.disabled = (boxStyleFlags & BASIS_UI_BOX_STYLE_FLAG_DISABLED) != 0;
    self.styleHidden = (boxStyleFlags & BASIS_UI_BOX_STYLE_FLAG_HIDDEN) != 0;
    [self syncEffectiveOpacity];
    BOOL wantClipsToBounds = (boxStyleFlags & BASIS_UI_BOX_STYLE_FLAG_CLIPS_TO_BOUNDS) != 0;
    BOOL hasCornerRadius = safeCornerRadius > 0.0;
    switch (self.viewKind) {
        case BASIS_UI_VIEW_COLUMN:
        case BASIS_UI_VIEW_ROW:
        case BASIS_UI_VIEW_STACK:
        case BASIS_UI_VIEW_BOX:
        case BASIS_UI_VIEW_PRESSABLE:
            // Containers rely on CALayer background/border rounding without masksToBounds
            // unless explicit child clipping is requested via boxStyleFlags.
            self.clipsToBounds = wantClipsToBounds;
            self.layer.masksToBounds = wantClipsToBounds;
            break;
        case BASIS_UI_VIEW_TEXT:
        case BASIS_UI_VIEW_BUTTON:
        case BASIS_UI_VIEW_IMAGE:
        case BASIS_UI_VIEW_TEXT_FIELD:
        case BASIS_UI_VIEW_MULTILINE_TEXT_FIELD: {
            // drawRect: views (Text, Button, Image) paint background and content into the
            // rectangular layer backing store, and text input wrappers host inner controls
            // filling bounds; mask to bounds whenever cornerRadius > 0 (or clip flag is set).
            BOOL shouldClip = wantClipsToBounds || hasCornerRadius;
            self.clipsToBounds = shouldClip;
            self.layer.masksToBounds = shouldClip;
            break;
        }
        case BASIS_UI_VIEW_SCROLL_VIEW:
        case BASIS_UI_VIEW_NAVIGATION_STACK:
        case BASIS_UI_VIEW_BOTTOM_SHEET:
        case BASIS_UI_VIEW_MODAL_DIALOG:
        case BASIS_UI_VIEW_CANVAS_VIEW:
            // Always initialized with clipsToBounds = YES so viewport, overlay, and canvas
            // backing contents remain clipped at both cornerRadius == 0 and cornerRadius > 0.
            break;
    }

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
        case BASIS_UI_A11Y_CANVAS:
            self.isAccessibilityElement = NO;
            self.accessibilityTraits = UIAccessibilityTraitNone;
            break;
        case BASIS_UI_A11Y_ADJUSTABLE:
            self.isAccessibilityElement = YES;
            self.accessibilityTraits = UIAccessibilityTraitAdjustable;
            break;
        case BASIS_UI_A11Y_SHEET:
            self.isAccessibilityElement = NO;
            self.accessibilityTraits = UIAccessibilityTraitNone;
            break;
        case BASIS_UI_A11Y_DIALOG:
            self.isAccessibilityElement = NO;
            self.accessibilityTraits = UIAccessibilityTraitNone;
            break;
        case BASIS_UI_A11Y_ALERT:
            self.isAccessibilityElement = NO;
            self.accessibilityTraits = UIAccessibilityTraitNone;
            break;
    }
    if (self.isDisabled) {
        self.accessibilityTraits |= UIAccessibilityTraitNotEnabled;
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

@implementation BasisUIPressableView {
    BOOL _pressed;
}

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        self.a11yRole = BASIS_UI_A11Y_BUTTON;
        self.userInteractionEnabled = YES;
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

- (BOOL)isPressed {
    return _pressed;
}

- (void)syncEffectiveOpacity {
    CGFloat factor = (_pressed && !self.isDisabled) ? (CGFloat)self.pressedOpacity : 1.0;
    self.alpha = self.baseOpacity * factor;
}

- (void)setPressedState:(BOOL)pressed {
    BOOL next = pressed && !self.isDisabled && !self.styleHidden;
    if (_pressed != next) {
        _pressed = next;
    }
    [self syncEffectiveOpacity];
}

- (void)setDisabled:(BOOL)disabled {
    [super setDisabled:disabled];
    if (disabled && _pressed) {
        _pressed = NO;
    }
    [self syncEffectiveOpacity];
}

- (void)setStyleHidden:(BOOL)styleHidden {
    if (styleHidden && _pressed) {
        _pressed = NO;
    }
    [super setStyleHidden:styleHidden];
    [self syncEffectiveOpacity];
}

- (BOOL)wantsDirectTouchHits {
    return YES;
}

- (BOOL)triggerPress {
    if (self.isDisabled || self.styleHidden || self.overlayHidden || self.a11yIsolated) {
        return NO;
    }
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
    if (self.isDisabled) {
        [self setPressedState:NO];
        return;
    }
    [self setPressedState:YES];
    if (self.pointerEventsEnabled) {
        UITouch *touch = touches.anyObject;
        CGPoint pt = touch != nil ? [touch locationInView:self] : CGPointZero;
        [self.hostSink dispatchPointerKind:BASIS_UI_UPLINK_POINTER_DOWN viewId:self.viewId point:pt];
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    if (self.isDisabled) {
        [self setPressedState:NO];
        return;
    }
    UITouch *touch = touches.anyObject;
    if (touch != nil) {
        CGPoint pt = [touch locationInView:self];
        [self setPressedState:CGRectContainsPoint([self effectiveHitBounds], pt)];
    }
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    BOOL wasPressed = _pressed;
    [self setPressedState:NO];
    if (self.isDisabled) {
        return;
    }
    UITouch *touch = touches.anyObject;
    CGPoint pt = touch != nil ? [touch locationInView:self] : CGPointZero;
    if (self.pointerEventsEnabled) {
        [self.hostSink dispatchPointerKind:BASIS_UI_UPLINK_POINTER_UP viewId:self.viewId point:pt];
    }
    if (wasPressed && (touch == nil || CGRectContainsPoint([self effectiveHitBounds], pt))) {
        [self.hostSink dispatchPressForViewId:self.viewId];
    }
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    [self setPressedState:NO];
    if (self.isDisabled) {
        return;
    }
    if (self.pointerEventsEnabled) {
        UITouch *touch = touches.anyObject;
        CGPoint pt = touch != nil ? [touch locationInView:self] : CGPointZero;
        [self.hostSink dispatchPointerKind:BASIS_UI_UPLINK_POINTER_CANCEL viewId:self.viewId point:pt];
    }
}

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

@implementation BasisUIButtonView {
    BOOL _pressed;
}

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

- (BOOL)isPressed {
    return _pressed;
}

- (void)syncEffectiveOpacity {
    CGFloat factor = (_pressed && !self.isDisabled) ? (CGFloat)self.pressedOpacity : 1.0;
    self.alpha = self.baseOpacity * factor;
}

- (void)setPressedState:(BOOL)pressed {
    BOOL next = pressed && !self.isDisabled && !self.styleHidden;
    if (_pressed != next) {
        _pressed = next;
    }
    [self syncEffectiveOpacity];
}

- (void)setDisabled:(BOOL)disabled {
    [super setDisabled:disabled];
    if (disabled && _pressed) {
        _pressed = NO;
    }
    [self syncEffectiveOpacity];
}

- (void)setStyleHidden:(BOOL)styleHidden {
    if (styleHidden && _pressed) {
        _pressed = NO;
    }
    [super setStyleHidden:styleHidden];
    [self syncEffectiveOpacity];
}

- (BOOL)wantsDirectTouchHits {
    return YES;
}

- (BOOL)triggerPress {
    if (self.isDisabled || self.styleHidden || self.overlayHidden || self.a11yIsolated) {
        return NO;
    }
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
    if (self.isDisabled) {
        [self setPressedState:NO];
        return;
    }
    [self setPressedState:YES];
    UITouch *touch = touches.anyObject;
    CGPoint pt = touch != nil ? [touch locationInView:self] : CGPointZero;
    [self.hostSink dispatchPointerKind:BASIS_UI_UPLINK_POINTER_DOWN viewId:self.viewId point:pt];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    if (self.isDisabled) {
        [self setPressedState:NO];
        return;
    }
    UITouch *touch = touches.anyObject;
    if (touch != nil) {
        CGPoint pt = [touch locationInView:self];
        [self setPressedState:CGRectContainsPoint([self effectiveHitBounds], pt)];
    }
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    BOOL wasPressed = _pressed;
    [self setPressedState:NO];
    if (self.isDisabled) {
        return;
    }
    UITouch *touch = touches.anyObject;
    CGPoint pt = touch != nil ? [touch locationInView:self] : CGPointZero;
    [self.hostSink dispatchPointerKind:BASIS_UI_UPLINK_POINTER_UP viewId:self.viewId point:pt];
    if (wasPressed && (touch == nil || CGRectContainsPoint([self effectiveHitBounds], pt))) {
        [self.hostSink dispatchPressForViewId:self.viewId];
    }
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    [self setPressedState:NO];
    if (self.isDisabled) {
        return;
    }
    UITouch *touch = touches.anyObject;
    CGPoint pt = touch != nil ? [touch locationInView:self] : CGPointZero;
    [self.hostSink dispatchPointerKind:BASIS_UI_UPLINK_POINTER_CANCEL viewId:self.viewId point:pt];
}

@end

@implementation BasisUIImageView {
    BOOL _hasAppliedImageRequest;
}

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

- (BOOL)applyImageRequestId:(int32_t)requestId
                   tintRGBA:(uint32_t)tintRGBA
                     source:(NSString *)source {
    NSString *safeSource = source ?: @"";
    BOOL sourceChanged =
        (!_hasAppliedImageRequest || self.imageRequestId != requestId ||
         ![self.imageSource isEqualToString:safeSource]);
    _hasAppliedImageRequest = YES;
    self.imageRequestId = requestId;
    self.imageTintRGBA = tintRGBA;
    self.imageSource = safeSource;
    if (sourceChanged) {
        self.loadedImage = nil;
    }
    [self setNeedsDisplay];
    return sourceChanged;
}

- (void)drawRect:(CGRect)rect {
    (void)rect;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (ctx == NULL || self.loadedImage == nil) {
        // Unified unloaded semantics: never paint tintRGBA as a solid placeholder block.
        return;
    }
    CGRect bounds = self.bounds;
    if (bounds.size.width <= 0.0 || bounds.size.height <= 0.0) {
        return;
    }
    if ((self.imageTintRGBA & 0xffU) != 0U) {
        // Unified SRC_IN tint semantics matching Android PorterDuff.Mode.SRC_IN.
        CGContextSaveGState(ctx);
        CGContextBeginTransparencyLayerWithRect(ctx, bounds, NULL);
        [self.loadedImage drawInRect:bounds];
        CGContextSetBlendMode(ctx, kCGBlendModeSourceIn);
        CGContextSetFillColorWithColor(ctx, BasisUIColorFromRGBA(self.imageTintRGBA).CGColor);
        CGContextFillRect(ctx, bounds);
        CGContextEndTransparencyLayer(ctx);
        CGContextRestoreGState(ctx);
    } else {
        [self.loadedImage drawInRect:bounds];
    }
}

- (void)detachFromHost {
    self.loadedImage = nil;
    [super detachFromHost];
}

@end

#pragma mark - ScrollView

@interface BasisUIInnerScrollView : UIScrollView
@property (nonatomic, assign) BOOL lockOrigin;
@property (nonatomic, assign) CGPoint lockedOrigin;
@property (nonatomic, assign) BOOL horizontalEnabled;
@property (nonatomic, assign) BOOL verticalEnabled;
- (CGPoint)sanitizeAndLockOffset:(CGPoint)offset;
@end

@implementation BasisUIInnerScrollView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _horizontalEnabled = YES;
        _verticalEnabled = YES;
    }
    return self;
}

- (CGPoint)sanitizeAndLockOffset:(CGPoint)offset {
    double maxX = fmax(0.0, (double)self.contentSize.width - (double)self.bounds.size.width);
    double maxY = fmax(0.0, (double)self.contentSize.height - (double)self.bounds.size.height);
    double x = self.horizontalEnabled ? sanitizeNonNegDouble((double)offset.x) : 0.0;
    double y = self.verticalEnabled ? sanitizeNonNegDouble((double)offset.y) : 0.0;
    if (x > maxX) {
        x = maxX;
    }
    if (y > maxY) {
        y = maxY;
    }
    return CGPointMake((CGFloat)x, (CGFloat)y);
}

- (BOOL)touchesShouldCancelInContentView:(UIView *)view {
    if ([view isKindOfClass:[BasisUIPressableView class]] ||
        [view isKindOfClass:[BasisUIButtonView class]]) {
        return YES;
    }
    return [super touchesShouldCancelInContentView:view];
}

- (void)scrollRectToVisible:(CGRect)rect animated:(BOOL)animated {
    (void)rect;
    (void)animated;
    // Controlled by Basis layout & user gesture; never let offscreen pinned inputs hijack offset.
}

- (void)setContentOffset:(CGPoint)contentOffset {
    if (self.lockOrigin) {
        if (!CGPointEqualToPoint(contentOffset, self.lockedOrigin)) {
            [super setContentOffset:self.lockedOrigin];
        }
        return;
    }
    [super setContentOffset:[self sanitizeAndLockOffset:contentOffset]];
}

- (void)setContentOffset:(CGPoint)contentOffset animated:(BOOL)animated {
    if (self.lockOrigin) {
        if (!CGPointEqualToPoint(contentOffset, self.lockedOrigin)) {
            [super setContentOffset:self.lockedOrigin animated:NO];
        }
        return;
    }
    [super setContentOffset:[self sanitizeAndLockOffset:contentOffset] animated:animated];
}

@end

@interface BasisUIScrollView () {
    BasisUIInnerScrollView *_innerScrollView;
    UIView *_contentView;
    BOOL _installingGeometry;
    BOOL _overrideScrollFlags;
    BOOL _overrideDragging;
    BOOL _overrideDecelerating;
    BOOL _scrollAllowedByProps;
    NSInteger _canvasPreemptCount;
}

@property (nonatomic, assign, readwrite) BOOL hasScrollProps;
@property (nonatomic, assign, readwrite) int32_t scrollFlags;
@property (nonatomic, assign, readwrite) NSUInteger offsetResetCount;
@property (nonatomic, assign, readwrite) NSUInteger scrollEventCount;

- (void)beginOriginLock;
- (void)endOriginLock;

@end

@implementation BasisUIScrollView

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        self.clipsToBounds = YES;
        _innerScrollView = [[BasisUIInnerScrollView alloc] initWithFrame:CGRectZero];
        _innerScrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _innerScrollView.bounces = NO;
        _innerScrollView.alwaysBounceHorizontal = NO;
        _innerScrollView.alwaysBounceVertical = NO;
        _innerScrollView.clipsToBounds = YES;
        _innerScrollView.opaque = NO;
        _innerScrollView.backgroundColor = UIColor.clearColor;
        _innerScrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
        _innerScrollView.delegate = self;
        _scrollAllowedByProps = YES;
        _canvasPreemptCount = 0;

        _contentView = [[UIView alloc] initWithFrame:CGRectZero];
        _contentView.opaque = NO;
        _contentView.backgroundColor = UIColor.clearColor;
        [_innerScrollView addSubview:_contentView];
        [self addSubview:_innerScrollView];
    }
    return self;
}

- (UIScrollView *)scrollView {
    return _innerScrollView;
}

- (UIView *)contentView {
    return _contentView;
}

- (UIView *)contentContainerView {
    return _contentView;
}

- (void)beginOriginLock {
    _innerScrollView.lockedOrigin = _innerScrollView.bounds.origin;
    _innerScrollView.lockOrigin = YES;
}

- (void)endOriginLock {
    CGPoint locked = _innerScrollView.lockedOrigin;
    _innerScrollView.lockOrigin = NO;
    if (!CGPointEqualToPoint(_innerScrollView.bounds.origin, locked)) {
        BOOL prev = _installingGeometry;
        _installingGeometry = YES;
        CGRect b = _innerScrollView.bounds;
        b.origin = locked;
        _innerScrollView.bounds = b;
        _installingGeometry = prev;
    }
}

- (void)syncScrollViewportPreservingOrigin {
    BOOL prevInstalling = _installingGeometry;
    _installingGeometry = YES;
    CGPoint savedOrigin = _innerScrollView.bounds.origin;
    _innerScrollView.lockedOrigin = savedOrigin;
    _innerScrollView.lockOrigin = YES;

    CGRect sb = _innerScrollView.bounds;
    sb.origin = savedOrigin;
    if (!CGSizeEqualToSize(sb.size, self.bounds.size)) {
        sb.size = self.bounds.size;
        _innerScrollView.bounds = sb;
    }
    CGPoint center = CGPointMake(self.bounds.size.width * 0.5, self.bounds.size.height * 0.5);
    if (!CGPointEqualToPoint(_innerScrollView.center, center)) {
        _innerScrollView.center = center;
    }
    _innerScrollView.lockOrigin = NO;
    if (!CGPointEqualToPoint(_innerScrollView.bounds.origin, savedOrigin)) {
        CGRect restore = _innerScrollView.bounds;
        restore.origin = savedOrigin;
        _innerScrollView.bounds = restore;
    }
    _installingGeometry = prevInstalling;
}

- (void)applyLayoutFrame:(CGRect)frame {
    [super applyLayoutFrame:frame];
    [self syncScrollViewportPreservingOrigin];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self syncScrollViewportPreservingOrigin];
}

- (void)applyScrollPropsWithFlags:(int32_t)scrollFlags
                     contentWidth:(double)contentWidth
                    contentHeight:(double)contentHeight
                          offsetX:(double)offsetX
                          offsetY:(double)offsetY {
    self.hasScrollProps = YES;
    self.scrollFlags = scrollFlags;

    BOOL applyCorrection = (scrollFlags & BASIS_UI_SCROLL_FLAG_APPLY_OFFSET_CORRECTION) != 0;
    BOOL horiz = (scrollFlags & BASIS_UI_SCROLL_FLAG_HORIZONTAL_ENABLED) != 0;
    BOOL vert = (scrollFlags & BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED) != 0;

    CGSize nextContentSize = CGSizeMake(
        (CGFloat)sanitizeNonNegDouble(contentWidth),
        (CGFloat)sanitizeNonNegDouble(contentHeight));
    CGPoint savedOrigin = _innerScrollView.bounds.origin;
    CGPoint lockedSavedOrigin = CGPointMake(
        horiz ? savedOrigin.x : 0.0,
        vert ? savedOrigin.y : 0.0);

    _installingGeometry = YES;
    _innerScrollView.horizontalEnabled = horiz;
    _innerScrollView.verticalEnabled = vert;
    _innerScrollView.directionalLockEnabled = (horiz && vert);
    _scrollAllowedByProps = (horiz || vert);
    _innerScrollView.scrollEnabled = _scrollAllowedByProps && (_canvasPreemptCount == 0);
    if (!applyCorrection) {
        _innerScrollView.lockedOrigin = lockedSavedOrigin;
        _innerScrollView.lockOrigin = YES;
    } else {
        _innerScrollView.lockOrigin = NO;
    }

    if (!CGSizeEqualToSize(_innerScrollView.contentSize, nextContentSize)) {
        _innerScrollView.contentSize = nextContentSize;
    }
    CGRect contentFrame = CGRectMake(0.0, 0.0, nextContentSize.width, nextContentSize.height);
    if (!CGRectEqualToRect(_contentView.frame, contentFrame)) {
        _contentView.frame = contentFrame;
    }

    if (applyCorrection) {
        CGPoint target = [_innerScrollView sanitizeAndLockOffset:CGPointMake(
            (CGFloat)sanitizeNonNegDouble(offsetX),
            (CGFloat)sanitizeNonNegDouble(offsetY))];
        CGPoint cur = _innerScrollView.bounds.origin;
        if (fabs((double)cur.x - (double)target.x) > 0.001 ||
            fabs((double)cur.y - (double)target.y) > 0.001) {
            self.offsetResetCount += 1;
            [_innerScrollView setContentOffset:target animated:NO];
        }
    } else {
        _innerScrollView.lockOrigin = NO;
        CGPoint clampedSaved = [_innerScrollView sanitizeAndLockOffset:lockedSavedOrigin];
        if (!CGPointEqualToPoint(_innerScrollView.bounds.origin, clampedSaved)) {
            CGRect restore = _innerScrollView.bounds;
            restore.origin = clampedSaved;
            _innerScrollView.bounds = restore;
        }
    }
    _installingGeometry = NO;
}

- (void)setScrollOffset:(CGPoint)offset
               dragging:(BOOL)dragging
           decelerating:(BOOL)decelerating {
    CGPoint target = [_innerScrollView sanitizeAndLockOffset:offset];
    CGPoint cur = _innerScrollView.bounds.origin;
    _overrideScrollFlags = YES;
    _overrideDragging = dragging;
    _overrideDecelerating = decelerating;
    if (CGPointEqualToPoint(cur, target)) {
        [self scrollViewDidScroll:_innerScrollView];
    } else {
        [_innerScrollView setContentOffset:target animated:NO];
    }
    _overrideScrollFlags = NO;
}

#if TARGET_OS_SIMULATOR
- (void)applyReplayScrollOffset:(CGPoint)offset {
    _installingGeometry = YES;
    CGPoint target = [_innerScrollView sanitizeAndLockOffset:offset];
    if (fabs((double)_innerScrollView.bounds.origin.x - (double)target.x) > 0.001 ||
        fabs((double)_innerScrollView.bounds.origin.y - (double)target.y) > 0.001) {
        [_innerScrollView setContentOffset:target animated:NO];
    }
    _installingGeometry = NO;
}
#endif

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (_installingGeometry || scrollView != _innerScrollView) {
        return;
    }
    CGPoint rawOrigin = scrollView.bounds.origin;
    CGPoint lockedOrigin = [_innerScrollView sanitizeAndLockOffset:rawOrigin];
    if (fabs((double)rawOrigin.x - (double)lockedOrigin.x) > 0.001 ||
        fabs((double)rawOrigin.y - (double)lockedOrigin.y) > 0.001) {
        _installingGeometry = YES;
        CGRect b = scrollView.bounds;
        b.origin = lockedOrigin;
        scrollView.bounds = b;
        _installingGeometry = NO;
    }
    BOOL horiz = _innerScrollView.horizontalEnabled;
    BOOL vert = _innerScrollView.verticalEnabled;
    double ox = horiz ? sanitizeNonNegDouble((double)lockedOrigin.x) : 0.0;
    double oy = vert ? sanitizeNonNegDouble((double)lockedOrigin.y) : 0.0;
    double vw = sanitizeNonNegDouble((double)scrollView.bounds.size.width);
    double vh = sanitizeNonNegDouble((double)scrollView.bounds.size.height);
    BOOL dragging = _overrideScrollFlags ? _overrideDragging : (scrollView.isDragging || scrollView.isTracking);
    BOOL decelerating = _overrideScrollFlags ? _overrideDecelerating : scrollView.isDecelerating;
    self.scrollEventCount += 1;
    [self.hostSink dispatchScrollForViewId:self.viewId
                                   offsetX:ox
                                   offsetY:oy
                                 viewportW:vw
                                 viewportH:vh
                                  dragging:dragging
                              decelerating:decelerating];
}

- (void)setCanvasPreemptingScroll:(BOOL)preempting {
    if (preempting) {
        NSInteger prev = _canvasPreemptCount;
        _canvasPreemptCount += 1;
        if (prev == 0) {
            _innerScrollView.scrollEnabled = NO;
            if (_innerScrollView.panGestureRecognizer.enabled) {
                // Cancel any pan gesture that already started before preemption (R-04).
                _innerScrollView.panGestureRecognizer.enabled = NO;
                _innerScrollView.panGestureRecognizer.enabled = YES;
            }
        }
    } else if (_canvasPreemptCount > 0) {
        _canvasPreemptCount -= 1;
        if (_canvasPreemptCount == 0) {
            _innerScrollView.scrollEnabled = _scrollAllowedByProps;
        }
    }
}

- (void)detachFromHost {
    _installingGeometry = YES;
    _innerScrollView.lockOrigin = NO;
    _innerScrollView.delegate = nil;
    [_innerScrollView removeFromSuperview];
    [super detachFromHost];
}

- (void)dealloc {
    _innerScrollView.delegate = nil;
}

@end

#pragma mark - Text Input Base & Subclasses

@implementation BasisUITextInputSnapshot

- (instancetype)initWithText:(NSString *)text
                    selStart:(int32_t)selStart
                      selEnd:(int32_t)selEnd
                 markedStart:(int32_t)markedStart
                   markedEnd:(int32_t)markedEnd
                     focused:(BOOL)focused {
    self = [super init];
    if (self != nil) {
        _text = [text ?: @"" copy];
        _selStart = selStart;
        _selEnd = selEnd;
        _markedStart = markedStart;
        _markedEnd = markedEnd;
        _focused = focused;
    }
    return self;
}

@end

@interface BasisUITextInputNodeView () {
@protected
    BOOL _installing;
    int32_t _cachedSelStart;
    int32_t _cachedSelEnd;
    NSString *_lastText;
    int32_t _lastSelStart;
    int32_t _lastSelEnd;
    int32_t _lastMarkedStart;
    int32_t _lastMarkedEnd;
    BOOL _lastFocused;
}

@property (nonatomic, assign, readwrite) BOOL hasTextInputProps;
@property (nonatomic, assign, readwrite) int32_t localVersion;
@property (nonatomic, assign, readwrite) basis_ui_autofill_kind_t autofillKind;
@property (nonatomic, assign, readwrite) basis_ui_keyboard_type_t keyboardType;
@property (nonatomic, assign, readwrite) basis_ui_return_key_type_t returnKeyType;
@property (nonatomic, assign, readwrite) BOOL isMultiline;
@property (nonatomic, assign, readwrite) BOOL editable;
@property (nonatomic, assign, readwrite) BOOL secure;
@property (nonatomic, assign, readwrite) BOOL autocorrect;
@property (nonatomic, assign, readwrite) uint32_t textRGBA;
@property (nonatomic, assign, readwrite) double fontSize;
@property (nonatomic, copy, readwrite) NSString *placeholderText;
@property (nonatomic, assign, readwrite) NSUInteger appliedWriteCount;
@property (nonatomic, assign, readwrite) NSUInteger ignoredStaleWriteCount;
@property (nonatomic, assign, readwrite) BOOL needsFocusCorrection;
@property (nonatomic, assign, readwrite) NSUInteger focusCorrectionCount;

- (void)handleNativeInputChanged;
- (NSString *)nativeText;
- (void)setNativeText:(NSString *)text;
- (BOOL)isNativeFirstResponder;
- (BOOL)becomeNativeFirstResponder;
- (void)resignNativeFirstResponder;
- (BOOL)hasLiveMarkedTextRange;
- (void)applyNativeSelectionStart:(int32_t)start end:(int32_t)end;
- (void)installMarkedTextFromFullText:(NSString *)fullText
                          markedStart:(int32_t)markedStart
                            markedEnd:(int32_t)markedEnd
                             selStart:(int32_t)selStart
                               selEnd:(int32_t)selEnd;
- (void)applyNativeVisualPropsWithAutofill:(basis_ui_autofill_kind_t)autofillKind
                              keyboardType:(basis_ui_keyboard_type_t)keyboardType
                             returnKeyType:(basis_ui_return_key_type_t)returnKeyType
                                  editable:(BOOL)editable
                                    secure:(BOOL)secure
                               autocorrect:(BOOL)autocorrect
                                  textRGBA:(uint32_t)textRGBA
                                  fontSize:(double)fontSize
                               placeholder:(NSString *)placeholder;

@end

@implementation BasisUITextInputNodeView

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        _isMultiline = (kind == BASIS_UI_VIEW_MULTILINE_TEXT_FIELD);
        _editable = YES;
        _secure = NO;
        _autocorrect = NO;
        _autofillKind = BASIS_UI_AUTOFILL_NONE;
        _keyboardType = BASIS_UI_KEYBOARD_DEFAULT;
        _returnKeyType = BASIS_UI_RETURN_KEY_DEFAULT;
        _textRGBA = 0x0f172affU;
        _fontSize = 14.0;
        _placeholderText = @"";
        _lastText = @"";
        _lastSelStart = 0;
        _lastSelEnd = 0;
        _lastMarkedStart = -1;
        _lastMarkedEnd = -1;
        _lastFocused = NO;
        _cachedSelStart = 0;
        _cachedSelEnd = 0;
    }
    return self;
}

- (BOOL)isInIsolatedSubtree {
    UIView *cur = self;
    while (cur != nil) {
        if ([cur isKindOfClass:[BasisUINodeView class]]) {
            BasisUINodeView *node = (BasisUINodeView *)cur;
            if (node.a11yIsolated || node.styleHidden) {
                return YES;
            }
        }
        cur = cur.superview;
    }
    return NO;
}

- (void)releaseNativeFocusForIsolation {
    if (![self isNativeFirstResponder]) {
        return;
    }
    _installing = YES;
    (void)[self captureLiveSnapshot];
    _lastFocused = YES;
    [self resignNativeFirstResponder];
    _installing = NO;
}

- (void)restoreSavedFocusIfNeeded {
    if (!_lastFocused || [self isInIsolatedSubtree]) {
        return;
    }
    _installing = YES;
    NSArray<BasisUIScrollView *> *ancestors = [self ancestorScrollViews];
    for (BasisUIScrollView *sv in ancestors) {
        [sv beginOriginLock];
    }
    int32_t savedStart = _cachedSelStart;
    int32_t savedEnd = _cachedSelEnd;
    if (![self isNativeFirstResponder]) {
        (void)[self becomeNativeFirstResponder];
    }
    if ([self isNativeFirstResponder]) {
        [self applyNativeSelectionStart:savedStart end:savedEnd];
    }
    for (BasisUIScrollView *sv in ancestors) {
        [sv endOriginLock];
    }
    _installing = NO;
}

- (void)handleNativeInputChanged {
    if (_installing || [self isInIsolatedSubtree]) {
        return;
    }
    [self.hostSink noteTextInputDirty:self];
}

- (NSString *)nativeText {
    return @"";
}

- (void)setNativeText:(NSString *)text {
    (void)text;
}

- (BOOL)isNativeFirstResponder {
    return NO;
}

- (BOOL)becomeNativeFirstResponder {
    return NO;
}

- (void)resignNativeFirstResponder {
}

- (BOOL)hasLiveMarkedTextRange {
    return NO;
}

- (void)applyNativeSelectionStart:(int32_t)start end:(int32_t)end {
    (void)start;
    (void)end;
}

- (void)installMarkedTextFromFullText:(NSString *)fullText
                          markedStart:(int32_t)markedStart
                            markedEnd:(int32_t)markedEnd
                             selStart:(int32_t)selStart
                               selEnd:(int32_t)selEnd {
    (void)fullText;
    (void)markedStart;
    (void)markedEnd;
    (void)selStart;
    (void)selEnd;
}

static UITextContentType _Nullable basisUITextContentTypeFromAutofill(
    basis_ui_autofill_kind_t kind) {
    switch (kind) {
        case BASIS_UI_AUTOFILL_NONE:
            return nil;
        case BASIS_UI_AUTOFILL_ONE_TIME_CODE:
            return UITextContentTypeOneTimeCode;
        case BASIS_UI_AUTOFILL_USERNAME:
            return UITextContentTypeUsername;
        case BASIS_UI_AUTOFILL_PASSWORD:
            return UITextContentTypePassword;
        case BASIS_UI_AUTOFILL_EMAIL:
            return UITextContentTypeEmailAddress;
    }
}

static basis_ui_autofill_kind_t basisUIAutofillFromTextContentType(
    UITextContentType _Nullable contentType) {
    if (contentType == nil) {
        return BASIS_UI_AUTOFILL_NONE;
    }
    if ([contentType isEqualToString:UITextContentTypeOneTimeCode]) {
        return BASIS_UI_AUTOFILL_ONE_TIME_CODE;
    }
    if ([contentType isEqualToString:UITextContentTypeUsername]) {
        return BASIS_UI_AUTOFILL_USERNAME;
    }
    if ([contentType isEqualToString:UITextContentTypePassword]) {
        return BASIS_UI_AUTOFILL_PASSWORD;
    }
    if ([contentType isEqualToString:UITextContentTypeEmailAddress]) {
        return BASIS_UI_AUTOFILL_EMAIL;
    }
    return BASIS_UI_AUTOFILL_NONE;
}

static UIKeyboardType basisUIKeyboardTypeFromWire(basis_ui_keyboard_type_t kind) {
    switch (kind) {
        case BASIS_UI_KEYBOARD_DEFAULT:
            return UIKeyboardTypeDefault;
        case BASIS_UI_KEYBOARD_EMAIL:
            return UIKeyboardTypeEmailAddress;
        case BASIS_UI_KEYBOARD_NUMBER:
            return UIKeyboardTypeNumberPad;
        case BASIS_UI_KEYBOARD_DECIMAL:
            return UIKeyboardTypeDecimalPad;
        case BASIS_UI_KEYBOARD_PHONE:
            return UIKeyboardTypePhonePad;
        case BASIS_UI_KEYBOARD_URL:
            return UIKeyboardTypeURL;
    }
}

static UIReturnKeyType basisUIReturnKeyTypeFromWire(basis_ui_return_key_type_t kind) {
    switch (kind) {
        case BASIS_UI_RETURN_KEY_DEFAULT:
            return UIReturnKeyDefault;
        case BASIS_UI_RETURN_KEY_DONE:
            return UIReturnKeyDone;
        case BASIS_UI_RETURN_KEY_GO:
            return UIReturnKeyGo;
        case BASIS_UI_RETURN_KEY_NEXT:
            return UIReturnKeyNext;
        case BASIS_UI_RETURN_KEY_SEARCH:
            return UIReturnKeySearch;
        case BASIS_UI_RETURN_KEY_SEND:
            return UIReturnKeySend;
    }
}

- (void)applyNativeVisualPropsWithAutofill:(basis_ui_autofill_kind_t)autofillKind
                              keyboardType:(basis_ui_keyboard_type_t)keyboardType
                             returnKeyType:(basis_ui_return_key_type_t)returnKeyType
                                  editable:(BOOL)editable
                                    secure:(BOOL)secure
                               autocorrect:(BOOL)autocorrect
                                  textRGBA:(uint32_t)textRGBA
                                  fontSize:(double)fontSize
                               placeholder:(NSString *)placeholder {
    (void)autofillKind;
    (void)keyboardType;
    (void)returnKeyType;
    (void)editable;
    (void)secure;
    (void)autocorrect;
    (void)textRGBA;
    (void)fontSize;
    (void)placeholder;
}

- (basis_ui_autofill_kind_t)liveAutofillKind {
    return self.autofillKind;
}

- (BasisUITextInputSnapshot *)captureLiveSnapshot {
    return [[BasisUITextInputSnapshot alloc] initWithText:@""
                                                 selStart:0
                                                   selEnd:0
                                              markedStart:-1
                                                markedEnd:-1
                                                  focused:NO];
}

- (NSArray<BasisUIScrollView *> *)ancestorScrollViews {
    NSMutableArray<BasisUIScrollView *> *ancestors = [NSMutableArray array];
    UIView *cur = self.superview;
    while (cur != nil) {
        if ([cur isKindOfClass:[BasisUIScrollView class]]) {
            [ancestors addObject:(BasisUIScrollView *)cur];
        }
        cur = cur.superview;
    }
    return ancestors;
}

- (void)recordLastSnapshotFromLive {
    BasisUITextInputSnapshot *live = [self captureLiveSnapshot];
    _lastText = [live.text copy];
    _lastSelStart = live.selStart;
    _lastSelEnd = live.selEnd;
    _lastMarkedStart = live.markedStart;
    _lastMarkedEnd = live.markedEnd;
    _lastFocused = live.focused;
}

- (BOOL)synchronizeDirtyState {
    if (_installing) {
        return YES;
    }
    BasisUITextInputSnapshot *live = [self captureLiveSnapshot];
    BOOL textChanged = ![live.text isEqualToString:_lastText];
    BOOL selChanged = (live.selStart != _lastSelStart || live.selEnd != _lastSelEnd);
    BOOL markedChanged = (live.markedStart != _lastMarkedStart || live.markedEnd != _lastMarkedEnd);
    BOOL focusChanged = (live.focused != _lastFocused);
    if (!textChanged && !selChanged && !markedChanged && !focusChanged) {
        return YES;
    }

    id<BasisUIHostSink> sink = self.hostSink;
    BOOL ok = YES;
    if (textChanged || selChanged || markedChanged) {
        if (self.localVersion < INT32_MAX) {
            self.localVersion += 1;
        }
        if (sink != nil) {
            ok = [sink dispatchTextInputSnapshotForViewId:self.viewId
                                                  version:self.localVersion
                                                     text:live.text
                                                 selStart:live.selStart
                                                   selEnd:live.selEnd
                                              markedStart:live.markedStart
                                                markedEnd:live.markedEnd
                                                  focused:live.focused];
        }
    } else if (focusChanged) {
        if (sink != nil) {
            ok = [sink dispatchTextInputFocusForViewId:self.viewId focused:live.focused];
        }
    }
    if (ok) {
        _lastText = [live.text copy];
        _lastSelStart = live.selStart;
        _lastSelEnd = live.selEnd;
        _lastMarkedStart = live.markedStart;
        _lastMarkedEnd = live.markedEnd;
        _lastFocused = live.focused;
    }
    return ok;
}

- (BOOL)emitFocusCorrectionIfNeeded {
    if (!self.needsFocusCorrection) {
        return NO;
    }
    self.needsFocusCorrection = NO;
    if ([self isInIsolatedSubtree]) {
        _lastFocused = YES;
        return NO;
    }
    if ([self isNativeFirstResponder]) {
        _lastFocused = YES;
        return NO;
    }
    _lastFocused = NO;
    self.focusCorrectionCount += 1;
    id<BasisUIHostSink> sink = self.hostSink;
    if (sink == nil) {
        return NO;
    }
    return [sink dispatchTextInputFocusForViewId:self.viewId focused:NO];
}

- (void)applyTextInputPropsWithBasisVersion:(int32_t)basisVersion
                                   selStart:(int32_t)selStart
                                     selEnd:(int32_t)selEnd
                                markedStart:(int32_t)markedStart
                                  markedEnd:(int32_t)markedEnd
                                 inputFlags:(int32_t)inputFlags
                               autofillKind:(basis_ui_autofill_kind_t)autofillKind
                               keyboardType:(basis_ui_keyboard_type_t)keyboardType
                              returnKeyType:(basis_ui_return_key_type_t)returnKeyType
                                   textRGBA:(uint32_t)textRGBA
                                   fontSize:(double)fontSize
                                       text:(NSString *)text
                                placeholder:(NSString *)placeholder
                                 isFullSync:(BOOL)isFullSync {
    _installing = YES;
    self.needsFocusCorrection = NO;
    self.hasTextInputProps = YES;
    self.autofillKind = autofillKind;
    self.keyboardType = keyboardType;
    self.returnKeyType = returnKeyType;
    self.isMultiline = (inputFlags & BASIS_UI_TEXT_INPUT_FLAG_MULTILINE) != 0;
    self.editable = (inputFlags & BASIS_UI_TEXT_INPUT_FLAG_EDITABLE) != 0;
    self.secure = (inputFlags & BASIS_UI_TEXT_INPUT_FLAG_SECURE) != 0;
    self.autocorrect = (inputFlags & BASIS_UI_TEXT_INPUT_FLAG_AUTOCORRECT) != 0;
    self.textRGBA = textRGBA;
    self.fontSize = fontSize;
    self.placeholderText = placeholder ?: @"";

    [self applyNativeVisualPropsWithAutofill:autofillKind
                                keyboardType:keyboardType
                               returnKeyType:returnKeyType
                                    editable:self.editable
                                      secure:self.secure
                                 autocorrect:self.autocorrect
                                    textRGBA:textRGBA
                                    fontSize:fontSize
                                 placeholder:self.placeholderText];

    if (isFullSync) {
        self.localVersion = basisVersion;
    }

    BOOL wantFocused = (inputFlags & BASIS_UI_TEXT_INPUT_FLAG_FOCUSED) != 0;
    if (isFullSync || basisVersion >= self.localVersion) {
        if ([self isInIsolatedSubtree]) {
            _lastFocused = wantFocused;
        } else {
            NSArray<BasisUIScrollView *> *ancestors = [self ancestorScrollViews];
            for (BasisUIScrollView *sv in ancestors) {
                [sv beginOriginLock];
            }
            if (wantFocused) {
                if (![self isNativeFirstResponder]) {
                    (void)[self becomeNativeFirstResponder];
                }
            } else {
                if ([self isNativeFirstResponder]) {
                    [self resignNativeFirstResponder];
                }
            }
            for (BasisUIScrollView *sv in ancestors) {
                [sv endOriginLock];
            }
            BOOL isNowFocused = [self isNativeFirstResponder];
            _lastFocused = isNowFocused;
            if (wantFocused && !isNowFocused) {
                self.needsFocusCorrection = YES;
            }
        }
    }

    BOOL applyTextSel = (inputFlags & BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION) != 0;
    if (applyTextSel) {
        BOOL hasLiveMarked = [self hasLiveMarkedTextRange];
        if (isFullSync || (basisVersion >= self.localVersion && !hasLiveMarked)) {
            NSString *safeText = text ?: @"";
            if (isFullSync && markedStart >= 0 && markedEnd >= markedStart &&
                markedEnd <= (int32_t)safeText.length && [self isNativeFirstResponder]) {
                [self installMarkedTextFromFullText:safeText
                                        markedStart:markedStart
                                          markedEnd:markedEnd
                                           selStart:selStart
                                             selEnd:selEnd];
                _cachedSelStart = selStart;
                _cachedSelEnd = selEnd;
            } else {
                NSString *curText = [self nativeText];
                if (isFullSync || ![curText isEqualToString:safeText]) {
                    [self setNativeText:safeText];
                    if (!isFullSync) {
                        self.appliedWriteCount += 1;
                    }
                }
                _cachedSelStart = selStart;
                _cachedSelEnd = selEnd;
                if ([self isNativeFirstResponder] || self.isMultiline) {
                    BasisUITextInputSnapshot *curSnap = [self captureLiveSnapshot];
                    if (curSnap.selStart != selStart || curSnap.selEnd != selEnd) {
                        [self applyNativeSelectionStart:selStart end:selEnd];
                    }
                }
            }
            [self recordLastSnapshotFromLive];
        } else {
            self.ignoredStaleWriteCount += 1;
        }
    }

    _installing = NO;
    if (self.needsFocusCorrection) {
        id<BasisUIHostSink> sink = self.hostSink;
        if (sink == nil || ![sink isApplyingDownlinkFrame]) {
            (void)[self emitFocusCorrectionIfNeeded];
        }
    }
}

#if TARGET_OS_SIMULATOR
- (void)applyReplayTextSnapshotWithVersion:(int32_t)version
                                      text:(NSString *)text
                                  selStart:(int32_t)selStart
                                    selEnd:(int32_t)selEnd
                               markedStart:(int32_t)markedStart
                                 markedEnd:(int32_t)markedEnd
                                   focused:(BOOL)focused {
    _installing = YES;
    self.needsFocusCorrection = NO;
    self.localVersion = version;
    NSString *safeText = text ?: @"";
    int32_t len = (int32_t)safeText.length;
    int32_t cs = clampI32(selStart, 0, len);
    int32_t ce = clampI32(selEnd, cs, len);
    if (markedStart >= 0 && markedEnd >= markedStart && markedEnd <= len &&
        [self isNativeFirstResponder]) {
        [self installMarkedTextFromFullText:safeText
                                markedStart:markedStart
                                  markedEnd:markedEnd
                                   selStart:cs
                                     selEnd:ce];
    } else {
        if (![[self nativeText] isEqualToString:safeText]) {
            [self setNativeText:safeText];
        }
        _cachedSelStart = cs;
        _cachedSelEnd = ce;
        if ([self isNativeFirstResponder] || self.isMultiline) {
            [self applyNativeSelectionStart:cs end:ce];
        }
    }
    if (![self isInIsolatedSubtree]) {
        if (focused) {
            if (![self isNativeFirstResponder]) {
                (void)[self becomeNativeFirstResponder];
            }
        } else if ([self isNativeFirstResponder]) {
            [self resignNativeFirstResponder];
        }
    }
    [self recordLastSnapshotFromLive];
    _lastFocused = [self isInIsolatedSubtree] ? focused : [self isNativeFirstResponder];
    _installing = NO;
}
#endif

@end

#pragma mark - Single-Line UITextField

@interface BasisUIInnerTextField : UITextField
@property (nonatomic, weak, nullable) BasisUITextInputNodeView *ownerView;
@end

@implementation BasisUIInnerTextField

- (void)setText:(NSString *)text {
    [super setText:text];
    [self.ownerView handleNativeInputChanged];
}

- (void)insertText:(NSString *)text {
    [super insertText:text];
    [self.ownerView handleNativeInputChanged];
}

- (void)deleteBackward {
    [super deleteBackward];
    [self.ownerView handleNativeInputChanged];
}

- (void)replaceRange:(UITextRange *)range withText:(NSString *)text {
    [super replaceRange:range withText:text];
    [self.ownerView handleNativeInputChanged];
}

- (void)setMarkedText:(NSString *)markedText selectedRange:(NSRange)selectedRange {
    [super setMarkedText:markedText selectedRange:selectedRange];
    [self.ownerView handleNativeInputChanged];
}

- (void)unmarkText {
    [super unmarkText];
    [self.ownerView handleNativeInputChanged];
}

- (void)setSelectedTextRange:(UITextRange *)selectedTextRange {
    [super setSelectedTextRange:selectedTextRange];
    [self.ownerView handleNativeInputChanged];
}

- (BOOL)becomeFirstResponder {
    BOOL ok = [super becomeFirstResponder];
    if (ok) {
        [self.ownerView handleNativeInputChanged];
    }
    return ok;
}

- (BOOL)resignFirstResponder {
    BOOL ok = [super resignFirstResponder];
    if (ok) {
        [self.ownerView handleNativeInputChanged];
    }
    return ok;
}

@end

@implementation BasisUITextFieldView {
    BasisUIInnerTextField *_innerField;
}

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        _innerField = [[BasisUIInnerTextField alloc] initWithFrame:CGRectZero];
        _innerField.ownerView = self;
        _innerField.delegate = self;
        _innerField.backgroundColor = UIColor.clearColor;
        _innerField.borderStyle = UITextBorderStyleNone;
        _innerField.autocorrectionType = UITextAutocorrectionTypeNo;
        _innerField.spellCheckingType = UITextSpellCheckingTypeNo;
        [_innerField addTarget:self
                        action:@selector(editingControlEventChanged)
              forControlEvents:UIControlEventAllEditingEvents];
        [self addSubview:_innerField];
    }
    return self;
}

- (UITextField *)textField {
    return _innerField;
}

- (void)editingControlEventChanged {
    [self handleNativeInputChanged];
}

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    (void)textField;
    [self handleNativeInputChanged];
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    (void)textField;
    [self handleNativeInputChanged];
}

- (void)textFieldDidChangeSelection:(UITextField *)textField {
    (void)textField;
    [self handleNativeInputChanged];
}

- (BOOL)textField:(UITextField *)textField
    shouldChangeCharactersInRange:(NSRange)range
                replacementString:(NSString *)string {
    (void)textField;
    (void)range;
    (void)string;
    return self.editable;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    (void)textField;
    if (_installing || [self isInIsolatedSubtree]) {
        return YES;
    }
    (void)[self synchronizeDirtyState];
    id<BasisUIHostSink> sink = self.hostSink;
    if (sink != nil) {
        (void)[sink dispatchTextInputSubmitForViewId:self.viewId];
    }
    return YES;
}

- (void)applyLayoutFrame:(CGRect)frame {
    [super applyLayoutFrame:frame];
    BOOL prev = _installing;
    _installing = YES;
    _innerField.frame = self.bounds;
    _installing = prev;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGRectEqualToRect(_innerField.frame, self.bounds)) {
        BOOL prev = _installing;
        _installing = YES;
        _innerField.frame = self.bounds;
        _installing = prev;
    }
}

- (void)applyBoxStyleWithBgRGBA:(uint32_t)bgRGBA
                     borderRGBA:(uint32_t)borderRGBA
                    borderWidth:(double)borderWidth
                   cornerRadius:(double)cornerRadius
                        opacity:(double)opacity
                       a11yRole:(basis_ui_a11y_role_t)a11yRole
                      a11yLabel:(NSString *)a11yLabel
                  boxStyleFlags:(int32_t)boxStyleFlags
                        hitSlop:(UIEdgeInsets)hitSlop
                 pressedOpacity:(double)pressedOpacity
                         testId:(NSString *)testId {
    [super applyBoxStyleWithBgRGBA:bgRGBA
                        borderRGBA:borderRGBA
                       borderWidth:borderWidth
                      cornerRadius:cornerRadius
                           opacity:opacity
                          a11yRole:a11yRole
                         a11yLabel:a11yLabel
                     boxStyleFlags:boxStyleFlags
                           hitSlop:hitSlop
                    pressedOpacity:pressedOpacity
                            testId:testId];
    _innerField.accessibilityLabel = a11yLabel ?: @"";
    _innerField.accessibilityIdentifier = (testId != nil && testId.length > 0U) ? testId : nil;
}

- (NSString *)nativeText {
    return _innerField.text ?: @"";
}

- (void)setNativeText:(NSString *)text {
    _innerField.text = text ?: @"";
}

- (BOOL)isNativeFirstResponder {
    return _innerField.isFirstResponder;
}

- (BOOL)becomeNativeFirstResponder {
    return [_innerField becomeFirstResponder];
}

- (void)resignNativeFirstResponder {
    [_innerField resignFirstResponder];
}

- (BOOL)hasLiveMarkedTextRange {
    return _innerField.markedTextRange != nil;
}

- (basis_ui_autofill_kind_t)liveAutofillKind {
    return basisUIAutofillFromTextContentType(_innerField.textContentType);
}

- (void)applyNativeSelectionStart:(int32_t)start end:(int32_t)end {
    [_innerField layoutIfNeeded];
    UITextPosition *origin = _innerField.beginningOfDocument;
    if (origin == nil) {
        return;
    }
    int32_t len = (int32_t)(_innerField.text ?: @"").length;
    int32_t s = clampI32(start, 0, len);
    int32_t e = clampI32(end, s, len);
    UITextPosition *a = [_innerField positionFromPosition:origin offset:s];
    UITextPosition *b = [_innerField positionFromPosition:origin offset:e];
    if (a != nil && b != nil) {
        _innerField.selectedTextRange = [_innerField textRangeFromPosition:a toPosition:b];
    }
}

- (void)installMarkedTextFromFullText:(NSString *)fullText
                          markedStart:(int32_t)markedStart
                            markedEnd:(int32_t)markedEnd
                             selStart:(int32_t)selStart
                               selEnd:(int32_t)selEnd {
    NSRange markRange = NSMakeRange((NSUInteger)markedStart, (NSUInteger)(markedEnd - markedStart));
    NSString *committed = [fullText stringByReplacingCharactersInRange:markRange withString:@""];
    _innerField.text = committed;
    [self applyNativeSelectionStart:markedStart end:markedStart];
    NSString *markedSub = [fullText substringWithRange:markRange];
    NSRange relSel;
    if (selStart >= markedStart && selEnd <= markedEnd) {
        relSel = NSMakeRange((NSUInteger)(selStart - markedStart), (NSUInteger)(selEnd - selStart));
    } else {
        relSel = NSMakeRange(markedSub.length, 0U);
    }
    [_innerField setMarkedText:markedSub selectedRange:relSel];
}

- (void)applyNativeVisualPropsWithAutofill:(basis_ui_autofill_kind_t)autofillKind
                              keyboardType:(basis_ui_keyboard_type_t)keyboardType
                             returnKeyType:(basis_ui_return_key_type_t)returnKeyType
                                  editable:(BOOL)editable
                                    secure:(BOOL)secure
                               autocorrect:(BOOL)autocorrect
                                  textRGBA:(uint32_t)textRGBA
                                  fontSize:(double)fontSize
                               placeholder:(NSString *)placeholder {
    _innerField.textContentType = basisUITextContentTypeFromAutofill(autofillKind);
    _innerField.keyboardType = basisUIKeyboardTypeFromWire(keyboardType);
    _innerField.returnKeyType = basisUIReturnKeyTypeFromWire(returnKeyType);
    _innerField.autocorrectionType =
        autocorrect ? UITextAutocorrectionTypeYes : UITextAutocorrectionTypeNo;
    _innerField.spellCheckingType =
        autocorrect ? UITextSpellCheckingTypeYes : UITextSpellCheckingTypeNo;
    if (_innerField.secureTextEntry != secure) {
        _innerField.secureTextEntry = secure;
    }
    _innerField.enabled = editable;
    _innerField.textColor = BasisUIColorFromRGBA(textRGBA);
    _innerField.font = [UIFont systemFontOfSize:(CGFloat)fontSize];
    _innerField.placeholder = placeholder ?: @"";
}

- (BasisUITextInputSnapshot *)captureLiveSnapshot {
    NSString *text = _innerField.text ?: @"";
    int32_t len = (int32_t)text.length;
    BOOL liveFirstResp = _innerField.isFirstResponder;
    BOOL focused = [self isInIsolatedSubtree] ? _lastFocused : liveFirstResp;
    UITextPosition *origin = _innerField.beginningOfDocument;
    UITextRange *selected = _innerField.selectedTextRange;
    int32_t selStart = clampI32(_cachedSelStart, 0, len);
    int32_t selEnd = clampI32(_cachedSelEnd, selStart, len);
    if (liveFirstResp && selected != nil && origin != nil) {
        selStart = clampI32(
            (int32_t)[_innerField offsetFromPosition:origin toPosition:selected.start], 0, len);
        selEnd = clampI32(
            (int32_t)[_innerField offsetFromPosition:origin toPosition:selected.end], selStart, len);
        _cachedSelStart = selStart;
        _cachedSelEnd = selEnd;
    }
    UITextRange *marked = _innerField.markedTextRange;
    int32_t markedStart = -1;
    int32_t markedEnd = -1;
    if (marked != nil && origin != nil) {
        markedStart = clampI32(
            (int32_t)[_innerField offsetFromPosition:origin toPosition:marked.start], 0, len);
        markedEnd = clampI32(
            (int32_t)[_innerField offsetFromPosition:origin toPosition:marked.end], markedStart, len);
    }
    return [[BasisUITextInputSnapshot alloc] initWithText:text
                                                 selStart:selStart
                                                   selEnd:selEnd
                                              markedStart:markedStart
                                                markedEnd:markedEnd
                                                  focused:focused];
}

- (void)detachFromHost {
    _installing = YES;
    [super detachFromHost];
    _innerField.ownerView = nil;
    _innerField.delegate = nil;
    [_innerField removeTarget:self action:NULL forControlEvents:UIControlEventAllEvents];
    if (_innerField.isFirstResponder) {
        [_innerField resignFirstResponder];
    }
    [_innerField removeFromSuperview];
}

- (void)dealloc {
    _innerField.ownerView = nil;
    _innerField.delegate = nil;
}

@end

#pragma mark - Multiline UITextView

@interface BasisUIInnerTextView : UITextView
@property (nonatomic, weak, nullable) BasisUITextInputNodeView *ownerView;
@end

@implementation BasisUIInnerTextView

- (void)setText:(NSString *)text {
    [super setText:text];
    [self.ownerView handleNativeInputChanged];
}

- (void)insertText:(NSString *)text {
    [super insertText:text];
    [self.ownerView handleNativeInputChanged];
}

- (void)deleteBackward {
    [super deleteBackward];
    [self.ownerView handleNativeInputChanged];
}

- (void)replaceRange:(UITextRange *)range withText:(NSString *)text {
    [super replaceRange:range withText:text];
    [self.ownerView handleNativeInputChanged];
}

- (void)setMarkedText:(NSString *)markedText selectedRange:(NSRange)selectedRange {
    [super setMarkedText:markedText selectedRange:selectedRange];
    [self.ownerView handleNativeInputChanged];
}

- (void)unmarkText {
    [super unmarkText];
    [self.ownerView handleNativeInputChanged];
}

- (void)setSelectedTextRange:(UITextRange *)selectedTextRange {
    [super setSelectedTextRange:selectedTextRange];
    [self.ownerView handleNativeInputChanged];
}

- (BOOL)becomeFirstResponder {
    BOOL ok = [super becomeFirstResponder];
    if (ok) {
        [self.ownerView handleNativeInputChanged];
    }
    return ok;
}

- (BOOL)resignFirstResponder {
    BOOL ok = [super resignFirstResponder];
    if (ok) {
        [self.ownerView handleNativeInputChanged];
    }
    return ok;
}

@end

@implementation BasisUIMultilineTextFieldView {
    BasisUIInnerTextView *_innerTextView;
    UILabel *_placeholderLabel;
}

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        _innerTextView = [[BasisUIInnerTextView alloc] initWithFrame:CGRectZero];
        _innerTextView.ownerView = self;
        _innerTextView.delegate = self;
        _innerTextView.backgroundColor = UIColor.clearColor;
        _innerTextView.autocorrectionType = UITextAutocorrectionTypeNo;
        _innerTextView.spellCheckingType = UITextSpellCheckingTypeNo;
        _innerTextView.textContainerInset = UIEdgeInsetsMake(4.0, 4.0, 4.0, 4.0);
        [self addSubview:_innerTextView];

        _placeholderLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _placeholderLabel.backgroundColor = UIColor.clearColor;
        _placeholderLabel.textColor = [UIColor placeholderTextColor];
        _placeholderLabel.numberOfLines = 0;
        _placeholderLabel.lineBreakMode = NSLineBreakByWordWrapping;
        _placeholderLabel.userInteractionEnabled = NO;
        _placeholderLabel.isAccessibilityElement = NO;
        _placeholderLabel.font = [UIFont systemFontOfSize:(CGFloat)self.fontSize];
        _placeholderLabel.text = @"";
        _placeholderLabel.hidden = YES;
        [self addSubview:_placeholderLabel];
    }
    return self;
}

- (UITextView *)textView {
    return _innerTextView;
}

- (UILabel *)placeholderLabel {
    return _placeholderLabel;
}

- (void)layoutPlaceholderLabel {
    UIEdgeInsets inset = _innerTextView.textContainerInset;
    CGFloat pad = _innerTextView.textContainer.lineFragmentPadding;
    CGFloat left = inset.left + pad;
    CGFloat right = inset.right + pad;
    CGFloat top = inset.top;
    CGFloat bottom = inset.bottom;
    CGFloat availW = fmax(0.0, self.bounds.size.width - left - right);
    CGFloat availH = fmax(0.0, self.bounds.size.height - top - bottom);
    CGSize fit = [_placeholderLabel sizeThatFits:CGSizeMake(availW, availH > 0.0 ? availH : CGFLOAT_MAX)];
    CGFloat h = (availH > 0.0) ? fmin(fit.height, availH) : fit.height;
    _placeholderLabel.frame = CGRectMake(left, top, availW, h);
}

- (void)updatePlaceholderVisibility {
    BOOL hasText = (_innerTextView.text.length > 0U) || (_innerTextView.markedTextRange != nil);
    BOOL hasPlaceholder = (_placeholderLabel.text.length > 0U);
    _placeholderLabel.hidden = hasText || !hasPlaceholder;
}

- (void)handleNativeInputChanged {
    [self updatePlaceholderVisibility];
    [super handleNativeInputChanged];
}

- (void)textViewDidBeginEditing:(UITextView *)textView {
    (void)textView;
    [self handleNativeInputChanged];
}

- (void)textViewDidEndEditing:(UITextView *)textView {
    (void)textView;
    [self handleNativeInputChanged];
}

- (void)textViewDidChange:(UITextView *)textView {
    (void)textView;
    [self handleNativeInputChanged];
}

- (void)textViewDidChangeSelection:(UITextView *)textView {
    (void)textView;
    [self handleNativeInputChanged];
}

- (void)applyLayoutFrame:(CGRect)frame {
    [super applyLayoutFrame:frame];
    BOOL prev = _installing;
    _installing = YES;
    _innerTextView.frame = self.bounds;
    [self layoutPlaceholderLabel];
    _installing = prev;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGRectEqualToRect(_innerTextView.frame, self.bounds)) {
        BOOL prev = _installing;
        _installing = YES;
        _innerTextView.frame = self.bounds;
        _installing = prev;
    }
    [self layoutPlaceholderLabel];
}

- (void)applyBoxStyleWithBgRGBA:(uint32_t)bgRGBA
                     borderRGBA:(uint32_t)borderRGBA
                    borderWidth:(double)borderWidth
                   cornerRadius:(double)cornerRadius
                        opacity:(double)opacity
                       a11yRole:(basis_ui_a11y_role_t)a11yRole
                      a11yLabel:(NSString *)a11yLabel
                  boxStyleFlags:(int32_t)boxStyleFlags
                        hitSlop:(UIEdgeInsets)hitSlop
                 pressedOpacity:(double)pressedOpacity
                         testId:(NSString *)testId {
    [super applyBoxStyleWithBgRGBA:bgRGBA
                        borderRGBA:borderRGBA
                       borderWidth:borderWidth
                      cornerRadius:cornerRadius
                           opacity:opacity
                          a11yRole:a11yRole
                         a11yLabel:a11yLabel
                     boxStyleFlags:boxStyleFlags
                           hitSlop:hitSlop
                    pressedOpacity:pressedOpacity
                            testId:testId];
    _innerTextView.accessibilityLabel = a11yLabel ?: @"";
    _innerTextView.accessibilityIdentifier = (testId != nil && testId.length > 0U) ? testId : nil;
}

- (NSString *)nativeText {
    return _innerTextView.text ?: @"";
}

- (void)setNativeText:(NSString *)text {
    _innerTextView.text = text ?: @"";
    [self updatePlaceholderVisibility];
}

- (BOOL)isNativeFirstResponder {
    return _innerTextView.isFirstResponder;
}

- (BOOL)becomeNativeFirstResponder {
    return [_innerTextView becomeFirstResponder];
}

- (void)resignNativeFirstResponder {
    [_innerTextView resignFirstResponder];
}

- (BOOL)hasLiveMarkedTextRange {
    return _innerTextView.markedTextRange != nil;
}

- (basis_ui_autofill_kind_t)liveAutofillKind {
    return basisUIAutofillFromTextContentType(_innerTextView.textContentType);
}

- (void)applyNativeSelectionStart:(int32_t)start end:(int32_t)end {
    UITextPosition *origin = _innerTextView.beginningOfDocument;
    if (origin == nil) {
        return;
    }
    int32_t len = (int32_t)(_innerTextView.text ?: @"").length;
    int32_t s = clampI32(start, 0, len);
    int32_t e = clampI32(end, s, len);
    UITextPosition *a = [_innerTextView positionFromPosition:origin offset:s];
    UITextPosition *b = [_innerTextView positionFromPosition:origin offset:e];
    if (a != nil && b != nil) {
        _innerTextView.selectedTextRange = [_innerTextView textRangeFromPosition:a toPosition:b];
    }
}

- (void)installMarkedTextFromFullText:(NSString *)fullText
                          markedStart:(int32_t)markedStart
                            markedEnd:(int32_t)markedEnd
                             selStart:(int32_t)selStart
                               selEnd:(int32_t)selEnd {
    NSRange markRange = NSMakeRange((NSUInteger)markedStart, (NSUInteger)(markedEnd - markedStart));
    NSString *committed = [fullText stringByReplacingCharactersInRange:markRange withString:@""];
    _innerTextView.text = committed;
    [self applyNativeSelectionStart:markedStart end:markedStart];
    NSString *markedSub = [fullText substringWithRange:markRange];
    NSRange relSel;
    if (selStart >= markedStart && selEnd <= markedEnd) {
        relSel = NSMakeRange((NSUInteger)(selStart - markedStart), (NSUInteger)(selEnd - selStart));
    } else {
        relSel = NSMakeRange(markedSub.length, 0U);
    }
    [_innerTextView setMarkedText:markedSub selectedRange:relSel];
    [self updatePlaceholderVisibility];
}

- (void)applyNativeVisualPropsWithAutofill:(basis_ui_autofill_kind_t)autofillKind
                              keyboardType:(basis_ui_keyboard_type_t)keyboardType
                             returnKeyType:(basis_ui_return_key_type_t)returnKeyType
                                  editable:(BOOL)editable
                                    secure:(BOOL)secure
                               autocorrect:(BOOL)autocorrect
                                  textRGBA:(uint32_t)textRGBA
                                  fontSize:(double)fontSize
                               placeholder:(NSString *)placeholder {
    _innerTextView.textContentType = basisUITextContentTypeFromAutofill(autofillKind);
    _innerTextView.keyboardType = basisUIKeyboardTypeFromWire(keyboardType);
    _innerTextView.returnKeyType = basisUIReturnKeyTypeFromWire(returnKeyType);
    _innerTextView.autocorrectionType =
        autocorrect ? UITextAutocorrectionTypeYes : UITextAutocorrectionTypeNo;
    _innerTextView.spellCheckingType =
        autocorrect ? UITextSpellCheckingTypeYes : UITextSpellCheckingTypeNo;
    if (_innerTextView.secureTextEntry != secure) {
        _innerTextView.secureTextEntry = secure;
    }
    _innerTextView.editable = editable;
    _innerTextView.textColor = BasisUIColorFromRGBA(textRGBA);
    UIFont *font = [UIFont systemFontOfSize:(CGFloat)fontSize];
    _innerTextView.font = font;
    _innerTextView.accessibilityHint = placeholder ?: @"";
    _placeholderLabel.font = font;
    _placeholderLabel.text = placeholder ?: @"";
    [self layoutPlaceholderLabel];
    [self updatePlaceholderVisibility];
}

- (BasisUITextInputSnapshot *)captureLiveSnapshot {
    NSString *text = _innerTextView.text ?: @"";
    int32_t len = (int32_t)text.length;
    BOOL liveFirstResp = _innerTextView.isFirstResponder;
    BOOL focused = [self isInIsolatedSubtree] ? _lastFocused : liveFirstResp;
    UITextPosition *origin = _innerTextView.beginningOfDocument;
    UITextRange *selected = _innerTextView.selectedTextRange;
    int32_t selStart = clampI32(_cachedSelStart, 0, len);
    int32_t selEnd = clampI32(_cachedSelEnd, selStart, len);
    if (liveFirstResp && selected != nil && origin != nil) {
        selStart = clampI32(
            (int32_t)[_innerTextView offsetFromPosition:origin toPosition:selected.start], 0, len);
        selEnd = clampI32(
            (int32_t)[_innerTextView offsetFromPosition:origin toPosition:selected.end], selStart, len);
        _cachedSelStart = selStart;
        _cachedSelEnd = selEnd;
    }
    UITextRange *marked = _innerTextView.markedTextRange;
    int32_t markedStart = -1;
    int32_t markedEnd = -1;
    if (marked != nil && origin != nil) {
        markedStart = clampI32(
            (int32_t)[_innerTextView offsetFromPosition:origin toPosition:marked.start], 0, len);
        markedEnd = clampI32(
            (int32_t)[_innerTextView offsetFromPosition:origin toPosition:marked.end], markedStart, len);
    }
    return [[BasisUITextInputSnapshot alloc] initWithText:text
                                                 selStart:selStart
                                                   selEnd:selEnd
                                              markedStart:markedStart
                                                markedEnd:markedEnd
                                                  focused:focused];
}

- (void)detachFromHost {
    _installing = YES;
    [super detachFromHost];
    _innerTextView.ownerView = nil;
    _innerTextView.delegate = nil;
    if (_innerTextView.isFirstResponder) {
        [_innerTextView resignFirstResponder];
    }
    [_placeholderLabel removeFromSuperview];
    [_innerTextView removeFromSuperview];
}

- (void)dealloc {
    _innerTextView.ownerView = nil;
    _innerTextView.delegate = nil;
}

@end

#pragma mark - NavigationStack & BottomSheet Overlays

static NSString *basisUIStringFromUTF16LE(const uint8_t *bytes, int32_t units) {
    if (bytes == NULL || units <= 0) {
        return @"";
    }
    uint16_t stackBuf[128];
    uint16_t *buf = (units <= 128) ? stackBuf : (uint16_t *)malloc((size_t)units * sizeof(uint16_t));
    if (buf == NULL) {
        return @"";
    }
    for (int32_t i = 0; i < units; i++) {
        buf[i] = basis_ui_wire_read_u16_le(bytes + (size_t)i * 2U);
    }
    NSString *str = [[NSString alloc] initWithCharacters:buf length:(NSUInteger)units];
    if (buf != stackBuf) {
        free(buf);
    }
    return str ?: @"";
}

static double clampUnitProgress(double progress) {
    if (!isfinite(progress) || progress <= 0.0) {
        return 0.0;
    }
    if (progress >= 1.0) {
        return 1.0;
    }
    return progress;
}

@interface BasisUINavOverlayNodeView ()

@property (nonatomic, assign, readwrite) BOOL hasNavOverlayProps;
@property (nonatomic, assign, readwrite) int32_t navActivePageViewId;
@property (nonatomic, assign, readwrite) int32_t navTransactionId;
@property (nonatomic, assign, readwrite) int32_t navFlags;
@property (nonatomic, assign, readwrite) double navProgress;
@property (nonatomic, assign, readwrite) int32_t focusRestoreCount;
@property (nonatomic, assign, readwrite) int32_t activeGestureTransactionId;

- (void)syncOverlayAccessibilityAndFocus;
- (void)syncTransitionVisualTransform;

@end

@implementation BasisUINavOverlayNodeView

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        _activeGestureTransactionId = 0;
        self.clipsToBounds = YES;
    }
    return self;
}

- (void)applyLayoutFrame:(CGRect)frame {
    [super applyLayoutFrame:frame];
    if (self.hasNavOverlayProps) {
        [self syncTransitionVisualTransform];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.hasNavOverlayProps) {
        [self syncTransitionVisualTransform];
    }
}

- (void)applyNavOverlayPropsWithActivePageViewId:(int32_t)activePageViewId
                                   transactionId:(int32_t)transactionId
                                           flags:(int32_t)flags
                                        progress:(double)progress {
    self.hasNavOverlayProps = YES;
    self.navActivePageViewId = activePageViewId;
    self.navTransactionId = transactionId;
    self.navFlags = flags;
    self.navProgress = clampUnitProgress(progress);
    [self.hostSink noteObservedNavTransactionId:transactionId forViewId:self.viewId];
    if ((flags & BASIS_UI_NAV_FLAG_RESTORE_FOCUS) != 0) {
        self.focusRestoreCount += 1;
    }
    [self syncOverlayAccessibilityAndFocus];
    [self syncTransitionVisualTransform];
}

- (void)syncOverlayAccessibilityAndFocus {
    // Subclasses implement UIKit accessibility isolation, modal flags, and focus restoration.
}

- (void)syncTransitionVisualTransform {
    // Subclasses implement pure geometric transition sublayerTransform without side effects.
}

- (int32_t)beginInteractiveTransaction {
    id<BasisUIHostSink> sink = self.hostSink;
    if (sink == nil || self.activeGestureTransactionId > 0) {
        return 0;
    }
    int32_t txId = [sink nextNavTransactionIdForViewId:self.viewId];
    if (txId <= 0) {
        return 0;
    }
    if ([sink dispatchNavTransactionForViewId:self.viewId
                                        phase:BASIS_UI_NAV_TX_START
                                transactionId:txId
                                     progress:0.0]) {
        self.activeGestureTransactionId = txId;
        return txId;
    }
    return 0;
}

- (BOOL)updateInteractiveTransactionProgress:(double)progress {
    id<BasisUIHostSink> sink = self.hostSink;
    if (sink == nil || self.activeGestureTransactionId <= 0) {
        return NO;
    }
    return [sink dispatchNavTransactionForViewId:self.viewId
                                           phase:BASIS_UI_NAV_TX_PROGRESS
                                   transactionId:self.activeGestureTransactionId
                                        progress:clampUnitProgress(progress)];
}

- (BOOL)cancelInteractiveTransaction {
    id<BasisUIHostSink> sink = self.hostSink;
    int32_t txId = self.activeGestureTransactionId;
    self.activeGestureTransactionId = 0;
    if (sink == nil || txId <= 0) {
        return NO;
    }
    return [sink dispatchNavTransactionForViewId:self.viewId
                                           phase:BASIS_UI_NAV_TX_CANCEL
                                   transactionId:txId
                                        progress:0.0];
}

- (BOOL)commitInteractiveTransaction {
    id<BasisUIHostSink> sink = self.hostSink;
    int32_t txId = self.activeGestureTransactionId;
    self.activeGestureTransactionId = 0;
    if (sink == nil || txId <= 0) {
        return NO;
    }
    return [sink dispatchNavTransactionForViewId:self.viewId
                                           phase:BASIS_UI_NAV_TX_COMMIT
                                   transactionId:txId
                                        progress:0.0];
}

- (void)detachFromHost {
    self.activeGestureTransactionId = 0;
    self.accessibilityViewIsModal = NO;
    self.layer.sublayerTransform = CATransform3DIdentity;
    [super detachFromHost];
}

@end

@implementation BasisUINavStackView {
    UIScreenEdgePanGestureRecognizer *_backEdgePanGesture;
}

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        _backEdgePanGesture = [[UIScreenEdgePanGestureRecognizer alloc]
            initWithTarget:self
                    action:@selector(handleBackEdgePan:)];
        _backEdgePanGesture.edges = UIRectEdgeLeft;
        [self addGestureRecognizer:_backEdgePanGesture];
    }
    return self;
}

- (BOOL)wantsDirectTouchHits {
    return YES;
}

- (UIScreenEdgePanGestureRecognizer *)backEdgePanGesture {
    return _backEdgePanGesture;
}

- (void)handleBackEdgePan:(UIScreenEdgePanGestureRecognizer *)gesture {
    CGFloat w = self.bounds.size.width > 1.0 ? self.bounds.size.width : 390.0;
    CGPoint tr = [gesture translationInView:self];
    double progress = clampUnitProgress((double)tr.x / (double)w);
    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
            (void)[self beginInteractiveTransaction];
            if (progress > 0.0) {
                (void)[self updateInteractiveTransactionProgress:progress];
            }
            break;
        case UIGestureRecognizerStateChanged:
            (void)[self updateInteractiveTransactionProgress:progress];
            break;
        case UIGestureRecognizerStateEnded:
            if (progress >= 0.5 || [gesture velocityInView:self].x >= 600.0) {
                (void)[self commitInteractiveTransaction];
            } else {
                (void)[self cancelInteractiveTransaction];
            }
            break;
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            (void)[self cancelInteractiveTransaction];
            break;
        case UIGestureRecognizerStatePossible:
            break;
    }
}

static void restoreSavedFocusInSubtree(UIView *root) {
    if (root == nil) {
        return;
    }
    if ([root isKindOfClass:[BasisUITextInputNodeView class]]) {
        [(BasisUITextInputNodeView *)root restoreSavedFocusIfNeeded];
    }
    for (UIView *sub in root.subviews) {
        restoreSavedFocusInSubtree(sub);
    }
}

- (void)syncOverlayAccessibilityAndFocus {
    BOOL isolate = (self.navFlags & BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE) != 0;
    BOOL restoreFocus = (self.navFlags & BASIS_UI_NAV_FLAG_RESTORE_FOCUS) != 0;
    BasisUINodeView *activeView = nil;
    for (UIView *sub in self.contentContainerView.subviews) {
        if (![sub isKindOfClass:[BasisUINodeView class]]) {
            continue;
        }
        BasisUINodeView *child = (BasisUINodeView *)sub;
        BOOL isActive = (child.viewId == self.navActivePageViewId);
        child.a11yIsolated = (isolate && !isActive);
        child.accessibilityViewIsModal = (isolate && isActive);
        if (isActive) {
            activeView = child;
        }
    }
    if (restoreFocus && activeView != nil) {
        restoreSavedFocusInSubtree(activeView);
        UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, activeView);
    }
}

- (void)syncTransitionVisualTransform {
    CGFloat shiftX = (self.navProgress > 0.0 && self.bounds.size.width > 0.0)
                         ? (CGFloat)(self.navProgress * (double)self.bounds.size.width)
                         : 0.0;
    for (UIView *sub in self.contentContainerView.subviews) {
        if (![sub isKindOfClass:[BasisUINodeView class]]) {
            continue;
        }
        BasisUINodeView *child = (BasisUINodeView *)sub;
        BOOL isActive = (child.viewId == self.navActivePageViewId);
        child.layer.sublayerTransform =
            (isActive && shiftX > 0.0) ? CATransform3DMakeTranslation(shiftX, 0.0, 0.0)
                                       : CATransform3DIdentity;
    }
}

- (void)detachFromHost {
    if (_backEdgePanGesture != nil) {
        [self removeGestureRecognizer:_backEdgePanGesture];
        [_backEdgePanGesture removeTarget:self action:NULL];
        _backEdgePanGesture = nil;
    }
    [super detachFromHost];
}

@end

@interface BasisUIBottomSheetView ()
@property (nonatomic, readonly) BOOL isActivelyIsolatingSiblings;
- (void)syncDirectChildPagesIsolationExcluding:(UIView * _Nullable)excludingView;
@end

@interface BasisUIModalDialogView ()
@property (nonatomic, readonly) BOOL isActivelyIsolatingSiblings;
- (void)syncDirectChildPagesIsolationExcluding:(UIView * _Nullable)excludingView;
@end

static void syncOverlayDirectChildPages(
    BasisUINavOverlayNodeView *overlay,
    BOOL hideInactive,
    UIView * _Nullable excludingView) {
    if (overlay == nil || !overlay.hasNavOverlayProps) {
        return;
    }
    BOOL isolate = (overlay.navFlags & BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE) != 0;
    for (UIView *sub in overlay.contentContainerView.subviews) {
        if (sub == excludingView || ![sub isKindOfClass:[BasisUINodeView class]]) {
            continue;
        }
        BasisUINodeView *child = (BasisUINodeView *)sub;
        BOOL isActive = (child.viewId == overlay.navActivePageViewId);
        BOOL shouldIsolate = (isolate && !isActive);
        child.a11yIsolated = shouldIsolate;
        if (hideInactive) {
            child.overlayHidden = shouldIsolate;
        }
    }
}

static BOOL isClosedModalOrSheet(UIView *view) {
    if ([view isKindOfClass:[BasisUIModalDialogView class]]) {
        return !((BasisUIModalDialogView *)view).isModalOpen;
    }
    if ([view isKindOfClass:[BasisUIBottomSheetView class]]) {
        return (((BasisUIBottomSheetView *)view).navFlags & BASIS_UI_NAV_FLAG_SHEET_OPEN) == 0;
    }
    return NO;
}

static void restoreFocusAfterOverlayClose(
    UIView *parent,
    UIView *closingView,
    BOOL hasAnyIsolating) {
    if (parent == nil) {
        return;
    }
    if (hasAnyIsolating) {
        BasisUINodeView *topOverlay = nil;
        for (UIView *sub in parent.subviews) {
            if (sub == closingView) {
                continue;
            }
            if ([sub isKindOfClass:[BasisUIModalDialogView class]]) {
                BasisUIModalDialogView *modal = (BasisUIModalDialogView *)sub;
                if (modal.isActivelyIsolatingSiblings && !modal.a11yIsolated) {
                    topOverlay = modal;
                }
            } else if ([sub isKindOfClass:[BasisUIBottomSheetView class]]) {
                BasisUIBottomSheetView *sheet = (BasisUIBottomSheetView *)sub;
                if (sheet.isActivelyIsolatingSiblings && !sheet.a11yIsolated) {
                    topOverlay = sheet;
                }
            }
        }
        if (topOverlay != nil) {
            restoreSavedFocusInSubtree(topOverlay);
            UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, topOverlay);
        }
        return;
    }
    NSMutableArray<BasisUINodeView *> *siblings = [NSMutableArray array];
    for (UIView *sub in parent.subviews) {
        if (sub != closingView && [sub isKindOfClass:[BasisUINodeView class]]) {
            BasisUINodeView *sib = (BasisUINodeView *)sub;
            if (!sib.a11yIsolated && !isClosedModalOrSheet(sib)) {
                [siblings addObject:sib];
            }
        }
    }
    [siblings sortUsingComparator:^NSComparisonResult(
        BasisUINodeView *a, BasisUINodeView *b) {
        if (a.viewId < b.viewId) {
            return NSOrderedAscending;
        }
        if (a.viewId > b.viewId) {
            return NSOrderedDescending;
        }
        return NSOrderedSame;
    }];
    for (BasisUINodeView *sib in siblings) {
        restoreSavedFocusInSubtree(sib);
    }
    if (siblings.count > 0U) {
        UIAccessibilityPostNotification(
            UIAccessibilityScreenChangedNotification, siblings.firstObject);
    }
}

BOOL BasisUISyncParentBottomSheetIsolation(
    UIView * _Nullable parentContainer,
    UIView * _Nullable excludingView) {
    if (parentContainer == nil) {
        return NO;
    }
    if ([parentContainer isKindOfClass:[BasisUINavStackView class]]) {
        syncOverlayDirectChildPages(
            (BasisUINavOverlayNodeView *)parentContainer, NO, excludingView);
        return NO;
    }
    if ([parentContainer isKindOfClass:[BasisUIBottomSheetView class]] ||
        [parentContainer isKindOfClass:[BasisUIModalDialogView class]]) {
        syncOverlayDirectChildPages(
            (BasisUINavOverlayNodeView *)parentContainer, YES, excludingView);
        return NO;
    }
    BasisUIModalDialogView *topmostModal = nil;
    for (UIView *sub in parentContainer.subviews) {
        if (sub == excludingView) {
            continue;
        }
        if ([sub isKindOfClass:[BasisUIModalDialogView class]]) {
            BasisUIModalDialogView *modal = (BasisUIModalDialogView *)sub;
            if (modal.isActivelyIsolatingSiblings) {
                topmostModal = modal;
            }
        }
    }
    if (topmostModal != nil) {
        for (UIView *sub in parentContainer.subviews) {
            if (sub == excludingView || ![sub isKindOfClass:[BasisUINodeView class]]) {
                continue;
            }
            BasisUINodeView *child = (BasisUINodeView *)sub;
            BOOL isTop = (child == topmostModal);
            child.a11yIsolated = !isTop;
            if ([child isKindOfClass:[BasisUIModalDialogView class]] ||
                [child isKindOfClass:[BasisUIBottomSheetView class]]) {
                child.accessibilityViewIsModal = isTop;
            }
        }
        return YES;
    }
    BOOL hasIsolatingSheet = NO;
    for (UIView *sub in parentContainer.subviews) {
        if (sub == excludingView) {
            continue;
        }
        if ([sub isKindOfClass:[BasisUIBottomSheetView class]]) {
            BasisUIBottomSheetView *sheet = (BasisUIBottomSheetView *)sub;
            if (sheet.isActivelyIsolatingSiblings) {
                hasIsolatingSheet = YES;
                break;
            }
        }
    }
    for (UIView *sub in parentContainer.subviews) {
        if (sub == excludingView || ![sub isKindOfClass:[BasisUINodeView class]]) {
            continue;
        }
        BasisUINodeView *child = (BasisUINodeView *)sub;
        BOOL isIsolatingSelf =
            [child isKindOfClass:[BasisUIBottomSheetView class]] &&
            ((BasisUIBottomSheetView *)child).isActivelyIsolatingSiblings;
        child.a11yIsolated = isIsolatingSelf ? NO : hasIsolatingSheet;
        if ([child isKindOfClass:[BasisUIBottomSheetView class]]) {
            child.accessibilityViewIsModal = isIsolatingSelf;
        } else if ([child isKindOfClass:[BasisUIModalDialogView class]]) {
            child.accessibilityViewIsModal = NO;
        }
    }
    return hasIsolatingSheet;
}

@implementation BasisUIBottomSheetView {
    UIPanGestureRecognizer *_dismissPanGesture;
    BOOL _detached;
}

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        self.userInteractionEnabled = NO;
        _detached = NO;
        _dismissPanGesture = [[UIPanGestureRecognizer alloc]
            initWithTarget:self
                    action:@selector(handleDismissPan:)];
        [self addGestureRecognizer:_dismissPanGesture];
    }
    return self;
}

- (BOOL)defaultUserInteractionEnabledWhenUnisolated {
    return (self.navFlags & BASIS_UI_NAV_FLAG_SHEET_OPEN) != 0;
}

- (BOOL)wantsDirectTouchHits {
    return ((self.navFlags & BASIS_UI_NAV_FLAG_SHEET_OPEN) != 0) || self.pointerEventsEnabled;
}

- (UIPanGestureRecognizer *)dismissPanGesture {
    return _dismissPanGesture;
}

- (BOOL)isActivelyIsolatingSiblings {
    if (_detached || self.superview == nil) {
        return NO;
    }
    BOOL isOpen = (self.navFlags & BASIS_UI_NAV_FLAG_SHEET_OPEN) != 0;
    BOOL isolate = (self.navFlags & BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE) != 0;
    return isOpen && isolate;
}

- (void)handleDismissPan:(UIPanGestureRecognizer *)gesture {
    CGFloat h = self.bounds.size.height > 1.0 ? self.bounds.size.height : 300.0;
    CGPoint tr = [gesture translationInView:self];
    double progress = clampUnitProgress((double)tr.y / (double)h);
    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
            (void)[self beginInteractiveTransaction];
            if (progress > 0.0) {
                (void)[self updateInteractiveTransactionProgress:progress];
            }
            break;
        case UIGestureRecognizerStateChanged:
            (void)[self updateInteractiveTransactionProgress:progress];
            break;
        case UIGestureRecognizerStateEnded:
            if (progress >= 0.45 || [gesture velocityInView:self].y >= 600.0) {
                (void)[self commitInteractiveTransaction];
            } else {
                (void)[self cancelInteractiveTransaction];
            }
            break;
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            (void)[self cancelInteractiveTransaction];
            break;
        case UIGestureRecognizerStatePossible:
            break;
    }
}

- (void)syncDirectChildPagesIsolationExcluding:(UIView * _Nullable)excludingView {
    syncOverlayDirectChildPages(self, YES, excludingView);
}

- (void)syncOverlayAccessibilityAndFocus {
    BOOL isOpen = (self.navFlags & BASIS_UI_NAV_FLAG_SHEET_OPEN) != 0;
    BOOL isolate = ((self.navFlags & BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE) != 0) && isOpen;
    BOOL restoreFocus = (self.navFlags & BASIS_UI_NAV_FLAG_RESTORE_FOCUS) != 0;

    [self syncDirectChildPagesIsolationExcluding:nil];
    self.accessibilityViewIsModal = isolate;
    UIView *parent = self.superview;
    if (parent != nil && ![parent isKindOfClass:[BasisUINavStackView class]]) {
        BOOL hasAnyIsolating = BasisUISyncParentBottomSheetIsolation(parent, nil);
        if (!isOpen && !hasAnyIsolating && restoreFocus) {
            restoreFocusAfterOverlayClose(parent, self, NO);
        }
    } else {
        self.a11yIsolated = NO;
        self.userInteractionEnabled = isOpen;
    }
}

- (void)syncTransitionVisualTransform {
    BOOL isOpen = (self.navFlags & BASIS_UI_NAV_FLAG_SHEET_OPEN) != 0;
    CGFloat shiftY = (isOpen && self.navProgress > 0.0 && self.bounds.size.height > 0.0)
                         ? (CGFloat)(self.navProgress * (double)self.bounds.size.height)
                         : 0.0;
    self.layer.sublayerTransform =
        (shiftY > 0.0) ? CATransform3DMakeTranslation(0.0, shiftY, 0.0) : CATransform3DIdentity;
}

- (void)willMoveToSuperview:(UIView *)newSuperview {
    [super willMoveToSuperview:newSuperview];
    if (newSuperview == nil && !_detached && self.superview != nil) {
        (void)BasisUISyncParentBottomSheetIsolation(self.superview, self);
    }
}

- (void)didMoveToSuperview {
    [super didMoveToSuperview];
    if (!_detached && self.superview != nil) {
        (void)BasisUISyncParentBottomSheetIsolation(self.superview, nil);
    }
}

- (void)detachFromHost {
    _detached = YES;
    if (self.superview != nil) {
        (void)BasisUISyncParentBottomSheetIsolation(self.superview, self);
    }
    if (_dismissPanGesture != nil) {
        [self removeGestureRecognizer:_dismissPanGesture];
        [_dismissPanGesture removeTarget:self action:NULL];
        _dismissPanGesture = nil;
    }
    [super detachFromHost];
}

@end

@implementation BasisUIModalDialogView {
    BOOL _detached;
}

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        self.userInteractionEnabled = NO;
        _detached = NO;
    }
    return self;
}

- (BOOL)isModalOpen {
    return self.navActivePageViewId > 0;
}

- (BOOL)defaultUserInteractionEnabledWhenUnisolated {
    return self.isModalOpen;
}

- (BOOL)wantsDirectTouchHits {
    return self.isModalOpen || self.pointerEventsEnabled;
}

- (BOOL)isActivelyIsolatingSiblings {
    if (_detached || self.superview == nil) {
        return NO;
    }
    BOOL isolate = (self.navFlags & BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE) != 0;
    return self.isModalOpen && isolate;
}

- (void)syncDirectChildPagesIsolationExcluding:(UIView * _Nullable)excludingView {
    syncOverlayDirectChildPages(self, YES, excludingView);
}

- (void)syncOverlayAccessibilityAndFocus {
    BOOL isOpen = self.isModalOpen;
    BOOL isolate = ((self.navFlags & BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE) != 0) && isOpen;
    BOOL restoreFocus = (self.navFlags & BASIS_UI_NAV_FLAG_RESTORE_FOCUS) != 0;

    [self syncDirectChildPagesIsolationExcluding:nil];
    self.accessibilityViewIsModal = isolate;
    UIView *parent = self.superview;
    if (parent != nil && ![parent isKindOfClass:[BasisUINavStackView class]]) {
        BOOL hasAnyIsolating = BasisUISyncParentBottomSheetIsolation(parent, nil);
        if (!isOpen && restoreFocus) {
            restoreFocusAfterOverlayClose(parent, self, hasAnyIsolating);
        }
    } else {
        self.a11yIsolated = NO;
        self.userInteractionEnabled = isOpen;
    }
}

- (void)syncTransitionVisualTransform {
    // ModalDialog does not apply vertical drag translation animation.
    self.layer.sublayerTransform = CATransform3DIdentity;
}

- (BOOL)accessibilityPerformEscape {
    if (!self.isModalOpen || self.a11yIsolated || self.hostSink == nil) {
        return NO;
    }
    int32_t txId = [self beginInteractiveTransaction];
    if (txId <= 0) {
        return NO;
    }
    return [self commitInteractiveTransaction];
}

- (void)willMoveToSuperview:(UIView *)newSuperview {
    [super willMoveToSuperview:newSuperview];
    if (newSuperview == nil && !_detached && self.superview != nil) {
        (void)BasisUISyncParentBottomSheetIsolation(self.superview, self);
    }
}

- (void)didMoveToSuperview {
    [super didMoveToSuperview];
    if (!_detached && self.superview != nil) {
        (void)BasisUISyncParentBottomSheetIsolation(self.superview, nil);
    }
}

- (void)detachFromHost {
    _detached = YES;
    if (self.superview != nil) {
        (void)BasisUISyncParentBottomSheetIsolation(self.superview, self);
    }
    [super detachFromHost];
}

@end

#pragma mark - CanvasView Virtual Accessibility & CGBitmapContext Backing

@interface BasisUICanvasA11yElement ()
@property (nonatomic, assign, readwrite) int32_t itemId;
@property (nonatomic, assign, readwrite) basis_ui_a11y_role_t nodeRole;
@property (nonatomic, assign, readwrite) int32_t actionsMask;
@property (nonatomic, assign, readwrite) CGRect logicalFrame;
@property (nonatomic, copy, readwrite) NSString *nodeLabel;
@property (nonatomic, copy, readwrite) NSString *nodeValue;
@end

@implementation BasisUICanvasA11yElement

- (instancetype)initWithAccessibilityContainer:(id)container itemId:(int32_t)itemId {
    self = [super initWithAccessibilityContainer:container];
    if (self != nil) {
        _itemId = itemId;
        _nodeLabel = @"";
        _nodeValue = @"";
        self.isAccessibilityElement = YES;
    }
    return self;
}

- (BOOL)isStillAttached {
    BasisUICanvasView *owner = self.ownerCanvas;
    return owner != nil && [owner.accessibilityElements containsObject:self];
}

- (BOOL)accessibilityActivate {
    if (![self isStillAttached] ||
        (self.actionsMask & BASIS_UI_CANVAS_A11Y_ACTION_ACTIVATE) == 0) {
        return NO;
    }
    return [self.ownerCanvas dispatchA11yAction:BASIS_UI_CANVAS_ACTION_ACTIVATE itemId:self.itemId];
}

- (void)accessibilityIncrement {
    if (![self isStillAttached] ||
        (self.actionsMask & BASIS_UI_CANVAS_A11Y_ACTION_INCREMENT) == 0) {
        return;
    }
    (void)[self.ownerCanvas dispatchA11yAction:BASIS_UI_CANVAS_ACTION_INCREMENT itemId:self.itemId];
}

- (void)accessibilityDecrement {
    if (![self isStillAttached] ||
        (self.actionsMask & BASIS_UI_CANVAS_A11Y_ACTION_DECREMENT) == 0) {
        return;
    }
    (void)[self.ownerCanvas dispatchA11yAction:BASIS_UI_CANVAS_ACTION_DECREMENT itemId:self.itemId];
}

- (BOOL)performDeleteAction {
    if (![self isStillAttached] ||
        (self.actionsMask & BASIS_UI_CANVAS_A11Y_ACTION_DELETE) == 0) {
        return NO;
    }
    return [self.ownerCanvas dispatchA11yAction:BASIS_UI_CANVAS_ACTION_DELETE itemId:self.itemId];
}

- (void)updateWithRole:(basis_ui_a11y_role_t)role
           actionsMask:(int32_t)actionsMask
                 frame:(CGRect)frame
                 label:(NSString *)label
                 value:(NSString *)value {
    self.nodeRole = role;
    self.actionsMask = actionsMask;
    self.logicalFrame = frame;
    self.nodeLabel = label ?: @"";
    self.nodeValue = value ?: @"";
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = self.nodeLabel;
    self.accessibilityValue = self.nodeValue;
    self.accessibilityFrameInContainerSpace = frame;

    UIAccessibilityTraits traits = UIAccessibilityTraitNone;
    switch (role) {
        case BASIS_UI_A11Y_ADJUSTABLE:
            traits = UIAccessibilityTraitAdjustable;
            break;
        case BASIS_UI_A11Y_BUTTON:
            traits = UIAccessibilityTraitButton;
            break;
        case BASIS_UI_A11Y_HEADER:
            traits = UIAccessibilityTraitHeader;
            break;
        case BASIS_UI_A11Y_IMAGE:
            traits = UIAccessibilityTraitImage;
            break;
        case BASIS_UI_A11Y_TEXT:
            traits = UIAccessibilityTraitStaticText;
            break;
        case BASIS_UI_A11Y_NONE:
        case BASIS_UI_A11Y_GROUP:
        case BASIS_UI_A11Y_TEXT_FIELD:
        case BASIS_UI_A11Y_SCROLL_AREA:
        case BASIS_UI_A11Y_CANVAS:
        case BASIS_UI_A11Y_SHEET:
        case BASIS_UI_A11Y_DIALOG:
        case BASIS_UI_A11Y_ALERT:
            traits = UIAccessibilityTraitNone;
            break;
    }
    self.accessibilityTraits = traits;

    if ((actionsMask & BASIS_UI_CANVAS_A11Y_ACTION_DELETE) != 0) {
        __weak typeof(self) weakSelf = self;
        UIAccessibilityCustomAction *delAction = [[UIAccessibilityCustomAction alloc]
            initWithName:@"Delete"
           actionHandler:^BOOL(UIAccessibilityCustomAction *action) {
               (void)action;
               BasisUICanvasA11yElement *strongSelf = weakSelf;
               return strongSelf != nil ? [strongSelf performDeleteAction] : NO;
           }];
        self.accessibilityCustomActions = @[ delAction ];
    } else {
        self.accessibilityCustomActions = nil;
    }
}

@end

static int32_t canvasSatFloorI32(double v, int32_t lo, int32_t hi) {
    if (isnan(v) || v <= (double)lo) {
        return lo;
    }
    if (v >= (double)hi) {
        return hi;
    }
    double f = floor(v);
    if (isnan(f) || f <= (double)lo) {
        return lo;
    }
    if (f >= (double)hi) {
        return hi;
    }
    return (int32_t)f;
}

static int32_t canvasSatCeilI32(double v, int32_t lo, int32_t hi) {
    if (isnan(v) || v <= (double)lo) {
        return lo;
    }
    if (v >= (double)hi) {
        return hi;
    }
    double c = ceil(v);
    if (isnan(c) || c <= (double)lo) {
        return lo;
    }
    if (c >= (double)hi) {
        return hi;
    }
    return (int32_t)c;
}

static CGFloat clampCanvasCoord(double v) {
    if (!isfinite(v)) {
        return 0.0;
    }
    if (v < -100000.0) {
        return -100000.0;
    }
    if (v > 100000.0) {
        return 100000.0;
    }
    return (CGFloat)v;
}

static CGRect safeCGRectFromLocusRect(const basis_locus_rect_t *r) {
    CGFloat x0 = clampCanvasCoord(r->x);
    CGFloat y0 = clampCanvasCoord(r->y);
    CGFloat x1 = clampCanvasCoord(r->x + r->width);
    CGFloat y1 = clampCanvasCoord(r->y + r->height);
    if (x1 < x0) {
        x1 = x0;
    }
    if (y1 < y0) {
        y1 = y0;
    }
    return CGRectMake(x0, y0, x1 - x0, y1 - y0);
}

static CGPathRef createRoundedRectCGPath(
    const basis_locus_rect_t *r,
    const basis_locus_radii_t *rad) {
    CGRect box = safeCGRectFromLocusRect(r);
    CGMutablePathRef path = CGPathCreateMutable();
    if (path == NULL) {
        return NULL;
    }
    CGFloat w = box.size.width;
    CGFloat h = box.size.height;
    if (w <= 0.0 || h <= 0.0) {
        return path;
    }
    CGFloat maxR = (w < h ? w : h) * 0.5;
    CGFloat tl = (CGFloat)fmin(fmin(rad->tl_x, rad->tl_y), (double)maxR);
    CGFloat tr = (CGFloat)fmin(fmin(rad->tr_x, rad->tr_y), (double)maxR);
    CGFloat br = (CGFloat)fmin(fmin(rad->br_x, rad->br_y), (double)maxR);
    CGFloat bl = (CGFloat)fmin(fmin(rad->bl_x, rad->bl_y), (double)maxR);
    if (tl < 0.0) tl = 0.0;
    if (tr < 0.0) tr = 0.0;
    if (br < 0.0) br = 0.0;
    if (bl < 0.0) bl = 0.0;

    CGFloat x0 = box.origin.x;
    CGFloat y0 = box.origin.y;
    CGFloat x1 = x0 + w;
    CGFloat y1 = y0 + h;

    CGPathMoveToPoint(path, NULL, x0 + tl, y0);
    CGPathAddLineToPoint(path, NULL, x1 - tr, y0);
    if (tr > 0.0) {
        CGPathAddArcToPoint(path, NULL, x1, y0, x1, y0 + tr, tr);
    }
    CGPathAddLineToPoint(path, NULL, x1, y1 - br);
    if (br > 0.0) {
        CGPathAddArcToPoint(path, NULL, x1, y1, x1 - br, y1, br);
    }
    CGPathAddLineToPoint(path, NULL, x0 + bl, y1);
    if (bl > 0.0) {
        CGPathAddArcToPoint(path, NULL, x0, y1, x0, y1 - bl, bl);
    }
    CGPathAddLineToPoint(path, NULL, x0, y0 + tl);
    if (tl > 0.0) {
        CGPathAddArcToPoint(path, NULL, x0, y0, x0 + tl, y0, tl);
    }
    CGPathCloseSubpath(path);
    return path;
}

static CGPathRef createVectorCGPath(const uint8_t *bytes, size_t len) {
    CGMutablePathRef path = CGPathCreateMutable();
    if (path == NULL) {
        return NULL;
    }
    size_t off = 0U;
    basis_locus_path_cmd_t pc;
    while (basis_locus_path_next_cmd(bytes, len, &off, &pc) == 1) {
        switch (pc.tag) {
            case 0:
                CGPathMoveToPoint(
                    path, NULL, clampCanvasCoord(pc.pts[0]), clampCanvasCoord(pc.pts[1]));
                break;
            case 1:
                CGPathAddLineToPoint(
                    path, NULL, clampCanvasCoord(pc.pts[0]), clampCanvasCoord(pc.pts[1]));
                break;
            case 2:
                CGPathAddQuadCurveToPoint(
                    path,
                    NULL,
                    clampCanvasCoord(pc.pts[0]),
                    clampCanvasCoord(pc.pts[1]),
                    clampCanvasCoord(pc.pts[2]),
                    clampCanvasCoord(pc.pts[3]));
                break;
            case 3:
                CGPathAddCurveToPoint(
                    path,
                    NULL,
                    clampCanvasCoord(pc.pts[0]),
                    clampCanvasCoord(pc.pts[1]),
                    clampCanvasCoord(pc.pts[2]),
                    clampCanvasCoord(pc.pts[3]),
                    clampCanvasCoord(pc.pts[4]),
                    clampCanvasCoord(pc.pts[5]));
                break;
            case 4:
                CGPathCloseSubpath(path);
                break;
            default:
                break;
        }
    }
    return path;
}

static void configureCGStroke(CGContextRef ctx, const basis_locus_cmd_t *cmd) {
    double sw = isfinite(cmd->stroke_width) && cmd->stroke_width > 0.0 ? cmd->stroke_width : 0.0;
    if (sw > 32768.0) {
        sw = 32768.0;
    }
    CGContextSetLineWidth(ctx, (CGFloat)sw);
    CGContextSetMiterLimit(
        ctx, (CGFloat)(isfinite(cmd->stroke_miter) && cmd->stroke_miter > 0.0 ? cmd->stroke_miter : 4.0));
    CGLineCap cap = kCGLineCapButt;
    if (cmd->stroke_cap == 1) {
        cap = kCGLineCapRound;
    } else if (cmd->stroke_cap == 2) {
        cap = kCGLineCapSquare;
    }
    CGContextSetLineCap(ctx, cap);
    CGLineJoin join = kCGLineJoinMiter;
    if (cmd->stroke_join == 1) {
        join = kCGLineJoinRound;
    } else if (cmd->stroke_join == 2) {
        join = kCGLineJoinBevel;
    }
    CGContextSetLineJoin(ctx, join);
}

@interface BasisUICanvasView () {
    CGContextRef _backingContext;
    CGColorSpaceRef _colorSpace;
    int32_t *_heldTextIds;
    size_t _heldTextCount;
    NSMapTable<UITouch *, NSNumber *> *_touchToPointerId;
    int32_t _nextPointerId;
    NSHashTable<BasisUIScrollView *> *_blockedAncestors;
}

@property (nonatomic, assign, readwrite) BOOL hasCanvasFrame;
@property (nonatomic, assign, readwrite) int32_t backingWidthPx;
@property (nonatomic, assign, readwrite) int32_t backingHeightPx;
@property (nonatomic, assign, readwrite) double backingScale;
@property (nonatomic, assign, readwrite) double canvasLogicalWidth;
@property (nonatomic, assign, readwrite) double canvasLogicalHeight;
@property (nonatomic, assign, readwrite) int32_t canvasFrameCount;
@property (nonatomic, assign, readwrite) int32_t canvasRedrawCount;
@property (nonatomic, assign, readwrite) int32_t canvasFullRedrawCount;
@property (nonatomic, assign, readwrite) BOOL preventingParentScroll;

@end

@implementation BasisUICanvasView

- (instancetype)initWithViewId:(int32_t)viewId
                          kind:(basis_ui_view_kind_t)kind
                      hostSink:(id<BasisUIHostSink>)hostSink {
    self = [super initWithViewId:viewId kind:kind hostSink:hostSink];
    if (self != nil) {
        self.multipleTouchEnabled = YES;
        self.userInteractionEnabled = YES;
        self.isAccessibilityElement = NO;
        self.clipsToBounds = YES;
        _touchToPointerId = [NSMapTable weakToStrongObjectsMapTable];
        _blockedAncestors = [NSHashTable weakObjectsHashTable];
        _nextPointerId = 0;
        _backingScale = 1.0;
    }
    return self;
}

- (BOOL)wantsDirectTouchHits {
    return YES;
}

- (BOOL)hasBacking {
    return _backingContext != NULL;
}

- (size_t)heldTextCount {
    return _heldTextCount;
}

- (const int32_t *)heldTextIds {
    return _heldTextIds;
}

- (NSUInteger)activeTouchCount {
    return _touchToPointerId.count;
}

- (void)replaceHeldTextIds:(const int32_t *)ids count:(size_t)count {
    free(_heldTextIds);
    _heldTextIds = NULL;
    _heldTextCount = 0U;
    if (ids != NULL && count > 0U) {
        int32_t *copy = (int32_t *)malloc(count * sizeof(int32_t));
        if (copy != NULL) {
            memcpy(copy, ids, count * sizeof(int32_t));
            _heldTextIds = copy;
            _heldTextCount = count;
        }
    }
}

- (void)discardBacking {
    if (_backingContext != NULL) {
        CGContextRelease(_backingContext);
        _backingContext = NULL;
        [self.hostSink noteCanvasBackingReleased];
    }
    if (_colorSpace != NULL) {
        CGColorSpaceRelease(_colorSpace);
        _colorSpace = NULL;
    }
    _backingWidthPx = 0;
    _backingHeightPx = 0;
    self.layer.contents = nil;
}

- (BOOL)notifyBackingLost {
    [self discardBacking];
    id<BasisUIHostSink> sink = self.hostSink;
    if (sink == nil) {
        return NO;
    }
    return [sink dispatchCanvasBackingLostForViewId:self.viewId];
}

- (BOOL)ensureBackingForWidth:(int32_t)targetW
                       height:(int32_t)targetH
                        scale:(double)targetScale
                  didRecreate:(BOOL *)outDidRecreate {
    if (_backingContext != NULL && _backingWidthPx == targetW && _backingHeightPx == targetH &&
        _backingScale == targetScale) {
        if (outDidRecreate != NULL) {
            *outDidRecreate = NO;
        }
        return YES;
    }
    [self discardBacking];
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (cs == NULL) {
        return NO;
    }
    CGBitmapInfo info = (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big;
    CGContextRef ctx = CGBitmapContextCreate(
        NULL, (size_t)targetW, (size_t)targetH, 8U, (size_t)targetW * 4U, cs, info);
    if (ctx == NULL) {
        CGColorSpaceRelease(cs);
        return NO;
    }
    // Flip to top-left origin so row 0 in CGBitmapContextGetData corresponds to logical y = 0.
    CGContextTranslateCTM(ctx, 0.0, (CGFloat)targetH);
    CGContextScaleCTM(ctx, 1.0, -1.0);
    CGContextSetFillColorSpace(ctx, cs);
    CGContextSetStrokeColorSpace(ctx, cs);

    _colorSpace = cs;
    _backingContext = ctx;
    _backingWidthPx = targetW;
    _backingHeightPx = targetH;
    _backingScale = targetScale;
    [self.hostSink noteCanvasBackingAllocated];
    if (outDidRecreate != NULL) {
        *outDidRecreate = YES;
    }
    return YES;
}

- (void)publishBackingImage {
    if (_backingContext == NULL) {
        self.layer.contents = nil;
        return;
    }
    CGImageRef snapshot = CGBitmapContextCreateImage(_backingContext);
    if (snapshot != NULL) {
        self.layer.contentsScale = (CGFloat)_backingScale;
        self.layer.contents = (__bridge id)snapshot;
        CGImageRelease(snapshot);
    }
}

- (BOOL)applyCanvasFrameWithFlags:(int32_t)canvasFlags
                     logicalWidth:(double)logicalWidth
                    logicalHeight:(double)logicalHeight
                            scale:(double)scale
                        wireBytes:(const uint8_t *)wireBytes
                          wireLen:(size_t)wireLen {
    self.hasCanvasFrame = YES;
    self.canvasLogicalWidth = logicalWidth;
    self.canvasLogicalHeight = logicalHeight;
    self.canvasFrameCount += 1;

    if (wireLen == 0U) {
        if ((canvasFlags & BASIS_UI_CANVAS_FLAG_FULL_REDRAW) != 0 && _backingContext != NULL) {
            CGContextClearRect(
                _backingContext,
                CGRectMake(0.0, 0.0, (CGFloat)_backingWidthPx, (CGFloat)_backingHeightPx));
            [self publishBackingImage];
        }
        return YES;
    }

    int32_t targetW = 0;
    int32_t targetH = 0;
    double targetScale = 1.0;
    if (!basis_ui_canvas_compute_backing_size(
            logicalWidth, logicalHeight, scale, &targetW, &targetH, &targetScale)) {
        [self discardBacking];
        return NO;
    }

    BOOL fullRedraw = (canvasFlags & BASIS_UI_CANVAS_FLAG_FULL_REDRAW) != 0;
    BOOL recreated = NO;
    if (![self ensureBackingForWidth:targetW
                              height:targetH
                               scale:targetScale
                         didRecreate:&recreated]) {
        return NO;
    }
    if (recreated) {
        fullRedraw = YES;
    }

    basis_locus_wire_cursor_t cur;
    if (basis_locus_wire_cursor_init(&cur, wireBytes, wireLen) != BASIS_LOCUS_OK) {
        return NO;
    }

    if (fullRedraw) {
        CGContextClearRect(
            _backingContext, CGRectMake(0.0, 0.0, (CGFloat)targetW, (CGFloat)targetH));
    }

    if (cur.header.damage_count > 0) {
        CGContextSaveGState(_backingContext);
        CGContextBeginPath(_backingContext);
        int32_t nonEmptyDamage = 0;
        basis_locus_rect_t dr;
        while (basis_locus_wire_next_damage(&cur, &dr) == 1) {
            int32_t rx0 = canvasSatFloorI32(dr.x * targetScale, 0, targetW);
            int32_t ry0 = canvasSatFloorI32(dr.y * targetScale, 0, targetH);
            int32_t rx1 = canvasSatCeilI32((dr.x + dr.width) * targetScale, 0, targetW);
            int32_t ry1 = canvasSatCeilI32((dr.y + dr.height) * targetScale, 0, targetH);
            if (rx0 < rx1 && ry0 < ry1) {
                CGContextAddRect(
                    _backingContext,
                    CGRectMake((CGFloat)rx0, (CGFloat)ry0, (CGFloat)(rx1 - rx0), (CGFloat)(ry1 - ry0)));
                nonEmptyDamage += 1;
            }
        }

        if (nonEmptyDamage > 0) {
            // Nonzero winding clip over all physical damage rectangles = exact set union (no hole wipe).
            CGContextClip(_backingContext);
            CGContextClearRect(
                _backingContext, CGRectMake(0.0, 0.0, (CGFloat)targetW, (CGFloat)targetH));

            if (cur.header.command_count > 0) {
                CGContextScaleCTM(_backingContext, (CGFloat)targetScale, (CGFloat)targetScale);
                CGContextSetFillColorSpace(_backingContext, _colorSpace);
                CGContextSetStrokeColorSpace(_backingContext, _colorSpace);

                basis_locus_cmd_t cmd;
                while (basis_locus_wire_next_cmd(&cur, &cmd) == 1) {
                    switch (cmd.op) {
                        case BASIS_LOCUS_OP_PUSH_TRANSFORM: {
                            CGContextSaveGState(_backingContext);
                            CGAffineTransform m = CGAffineTransformMake(
                                (CGFloat)cmd.transform.a,
                                (CGFloat)cmd.transform.b,
                                (CGFloat)cmd.transform.c,
                                (CGFloat)cmd.transform.d,
                                (CGFloat)cmd.transform.e,
                                (CGFloat)cmd.transform.f);
                            CGContextConcatCTM(_backingContext, m);
                            break;
                        }
                        case BASIS_LOCUS_OP_POP_TRANSFORM:
                            CGContextRestoreGState(_backingContext);
                            break;
                        case BASIS_LOCUS_OP_PUSH_CLIP_RECT:
                            CGContextSaveGState(_backingContext);
                            CGContextClipToRect(_backingContext, safeCGRectFromLocusRect(&cmd.rect));
                            break;
                        case BASIS_LOCUS_OP_PUSH_CLIP_ROUNDED_RECT: {
                            CGContextSaveGState(_backingContext);
                            CGPathRef p = createRoundedRectCGPath(&cmd.rect, &cmd.radii);
                            if (p != NULL) {
                                CGContextAddPath(_backingContext, p);
                                CGContextClip(_backingContext);
                                CGPathRelease(p);
                            }
                            break;
                        }
                        case BASIS_LOCUS_OP_PUSH_CLIP_PATH: {
                            CGContextSaveGState(_backingContext);
                            CGPathRef p = createVectorCGPath(
                                cmd.path_cmds_bytes, cmd.path_cmds_bytes_len);
                            if (p != NULL) {
                                CGContextAddPath(_backingContext, p);
                                if (cmd.path_fill_rule == 1) {
                                    CGContextEOClip(_backingContext);
                                } else {
                                    CGContextClip(_backingContext);
                                }
                                CGPathRelease(p);
                            }
                            break;
                        }
                        case BASIS_LOCUS_OP_POP_CLIP:
                            CGContextRestoreGState(_backingContext);
                            break;
                        case BASIS_LOCUS_OP_PUSH_OPACITY_LAYER: {
                            CGContextSaveGState(_backingContext);
                            double opv = clampUnitProgress(cmd.opacity);
                            CGContextSetAlpha(_backingContext, (CGFloat)opv);
                            CGContextBeginTransparencyLayer(_backingContext, NULL);
                            break;
                        }
                        case BASIS_LOCUS_OP_POP_OPACITY_LAYER:
                            CGContextEndTransparencyLayer(_backingContext);
                            CGContextRestoreGState(_backingContext);
                            break;
                        case BASIS_LOCUS_OP_DRAW_RECT_FILL:
                            if (cmd.has_color) {
                                CGFloat comps[4] = {
                                    (CGFloat)cmd.color.r,
                                    (CGFloat)cmd.color.g,
                                    (CGFloat)cmd.color.b,
                                    (CGFloat)cmd.color.a};
                                CGContextSetFillColor(_backingContext, comps);
                                CGContextFillRect(_backingContext, safeCGRectFromLocusRect(&cmd.rect));
                            }
                            break;
                        case BASIS_LOCUS_OP_DRAW_RECT_STROKE:
                            if (cmd.has_color && cmd.stroke_width > 0.0) {
                                CGContextSaveGState(_backingContext);
                                configureCGStroke(_backingContext, &cmd);
                                CGFloat comps[4] = {
                                    (CGFloat)cmd.color.r,
                                    (CGFloat)cmd.color.g,
                                    (CGFloat)cmd.color.b,
                                    (CGFloat)cmd.color.a};
                                CGContextSetStrokeColor(_backingContext, comps);
                                CGRect rect = safeCGRectFromLocusRect(&cmd.rect);
                                CGFloat half = (CGFloat)(cmd.stroke_width * 0.5);
                                if (cmd.stroke_align == 1) {
                                    rect = CGRectInset(rect, half, half);
                                } else if (cmd.stroke_align == 2) {
                                    rect = CGRectInset(rect, -half, -half);
                                }
                                CGContextStrokeRect(_backingContext, rect);
                                CGContextRestoreGState(_backingContext);
                            }
                            break;
                        case BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_FILL:
                            if (cmd.has_color) {
                                CGPathRef p = createRoundedRectCGPath(&cmd.rect, &cmd.radii);
                                if (p != NULL) {
                                    CGFloat comps[4] = {
                                        (CGFloat)cmd.color.r,
                                        (CGFloat)cmd.color.g,
                                        (CGFloat)cmd.color.b,
                                        (CGFloat)cmd.color.a};
                                    CGContextSetFillColor(_backingContext, comps);
                                    CGContextAddPath(_backingContext, p);
                                    CGContextFillPath(_backingContext);
                                    CGPathRelease(p);
                                }
                            }
                            break;
                        case BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_STROKE:
                            if (cmd.has_color && cmd.stroke_width > 0.0) {
                                CGPathRef p = createRoundedRectCGPath(&cmd.rect, &cmd.radii);
                                if (p != NULL) {
                                    CGContextSaveGState(_backingContext);
                                    configureCGStroke(_backingContext, &cmd);
                                    CGFloat comps[4] = {
                                        (CGFloat)cmd.color.r,
                                        (CGFloat)cmd.color.g,
                                        (CGFloat)cmd.color.b,
                                        (CGFloat)cmd.color.a};
                                    CGContextSetStrokeColor(_backingContext, comps);
                                    CGContextAddPath(_backingContext, p);
                                    CGContextStrokePath(_backingContext);
                                    CGContextRestoreGState(_backingContext);
                                    CGPathRelease(p);
                                }
                            }
                            break;
                        case BASIS_LOCUS_OP_DRAW_PATH_FILL:
                            if (cmd.has_color) {
                                CGPathRef p = createVectorCGPath(
                                    cmd.path_cmds_bytes, cmd.path_cmds_bytes_len);
                                if (p != NULL) {
                                    CGFloat comps[4] = {
                                        (CGFloat)cmd.color.r,
                                        (CGFloat)cmd.color.g,
                                        (CGFloat)cmd.color.b,
                                        (CGFloat)cmd.color.a};
                                    CGContextSetFillColor(_backingContext, comps);
                                    CGContextAddPath(_backingContext, p);
                                    if (cmd.path_fill_rule == 1) {
                                        CGContextEOFillPath(_backingContext);
                                    } else {
                                        CGContextFillPath(_backingContext);
                                    }
                                    CGPathRelease(p);
                                }
                            }
                            break;
                        case BASIS_LOCUS_OP_DRAW_PATH_STROKE:
                            if (cmd.has_color && cmd.stroke_width > 0.0) {
                                CGPathRef p = createVectorCGPath(
                                    cmd.path_cmds_bytes, cmd.path_cmds_bytes_len);
                                if (p != NULL) {
                                    CGContextSaveGState(_backingContext);
                                    configureCGStroke(_backingContext, &cmd);
                                    CGFloat comps[4] = {
                                        (CGFloat)cmd.color.r,
                                        (CGFloat)cmd.color.g,
                                        (CGFloat)cmd.color.b,
                                        (CGFloat)cmd.color.a};
                                    CGContextSetStrokeColor(_backingContext, comps);
                                    CGContextAddPath(_backingContext, p);
                                    CGContextStrokePath(_backingContext);
                                    CGContextRestoreGState(_backingContext);
                                    CGPathRelease(p);
                                }
                            }
                            break;
                        case BASIS_LOCUS_OP_DRAW_TEXT_RUN: {
                            CGRect clipRect = safeCGRectFromLocusRect(&cmd.rect);
                            if (cmd.shaped_text_id > 0) {
                                id<BasisUIHostSink> sink = self.hostSink;
                                if (sink != nil) {
                                    UIColor *tc = [UIColor colorWithRed:(CGFloat)cmd.color.r
                                                                  green:(CGFloat)cmd.color.g
                                                                   blue:(CGFloat)cmd.color.b
                                                                  alpha:(CGFloat)cmd.color.a];
                                    (void)[sink drawShapedTextId:cmd.shaped_text_id
                                                       inContext:_backingContext
                                                          origin:clipRect.origin
                                                        clipRect:clipRect
                                                           color:tc];
                                }
                            }
                            break;
                        }
                        case BASIS_LOCUS_OP_DRAW_BOX_SHADOW:
                            break;
                        case BASIS_LOCUS_OP_DRAW_IMAGE: {
                            id<BasisUIHostSink> sink = self.hostSink;
                            UIImage *regImg =
                                (sink != nil && cmd.image_id > 0)
                                    ? [sink registeredImageForId:cmd.image_id]
                                    : nil;
                            CGImageRef cgImg = regImg.CGImage;
                            CGRect destRect = safeCGRectFromLocusRect(&cmd.rect);
                            if (cgImg != NULL &&
                                destRect.size.width > 0.0 &&
                                destRect.size.height > 0.0) {
                                double iw = (double)CGImageGetWidth(cgImg);
                                double ih = (double)CGImageGetHeight(cgImg);
                                double sx0 = 0.0;
                                double sy0 = 0.0;
                                double sw = iw;
                                double sh = ih;
                                CGImageRef croppedImg = NULL;
                                CGImageRef drawCgImg = cgImg;
                                if (cmd.has_source_rect) {
                                    sx0 = fmax(0.0, fmin(iw, cmd.source_rect.x));
                                    sy0 = fmax(0.0, fmin(ih, cmd.source_rect.y));
                                    double sx1 = fmax(sx0, fmin(iw, cmd.source_rect.x + cmd.source_rect.width));
                                    double sy1 = fmax(sy0, fmin(ih, cmd.source_rect.y + cmd.source_rect.height));
                                    sw = sx1 - sx0;
                                    sh = sy1 - sy0;
                                    if (sw > 0.0 && sh > 0.0) {
                                        croppedImg = CGImageCreateWithImageInRect(
                                            cgImg,
                                            CGRectMake((CGFloat)sx0, (CGFloat)sy0, (CGFloat)sw, (CGFloat)sh));
                                        drawCgImg = croppedImg;
                                    } else {
                                        drawCgImg = NULL;
                                    }
                                }
                                if (drawCgImg != NULL && sw > 0.0 && sh > 0.0) {
                                    double dw = (double)destRect.size.width;
                                    double dh = (double)destRect.size.height;
                                    double drawX = (double)destRect.origin.x;
                                    double drawY = (double)destRect.origin.y;
                                    double drawW = dw;
                                    double drawH = dh;
                                    if (cmd.image_fit == 1) {
                                        // Contain
                                        double s = fmin(dw / sw, dh / sh);
                                        drawW = sw * s;
                                        drawH = sh * s;
                                        drawX = (double)destRect.origin.x + (dw - drawW) * 0.5;
                                        drawY = (double)destRect.origin.y + (dh - drawH) * 0.5;
                                    } else if (cmd.image_fit == 2) {
                                        // Cover
                                        double s = fmax(dw / sw, dh / sh);
                                        drawW = sw * s;
                                        drawH = sh * s;
                                        drawX = (double)destRect.origin.x + (dw - drawW) * 0.5;
                                        drawY = (double)destRect.origin.y + (dh - drawH) * 0.5;
                                    } else if (cmd.image_fit == 3) {
                                        // ScaleDown
                                        double s = fmin(1.0, fmin(dw / sw, dh / sh));
                                        drawW = sw * s;
                                        drawH = sh * s;
                                        drawX = (double)destRect.origin.x + (dw - drawW) * 0.5;
                                        drawY = (double)destRect.origin.y + (dh - drawH) * 0.5;
                                    } else if (cmd.image_fit == 4) {
                                        // None
                                        drawW = sw;
                                        drawH = sh;
                                        drawX = (double)destRect.origin.x + (dw - drawW) * 0.5;
                                        drawY = (double)destRect.origin.y + (dh - drawH) * 0.5;
                                    }

                                    CGContextSaveGState(_backingContext);
                                    BOOL hasRadius =
                                        (cmd.radii.tl_x > 0.0 && cmd.radii.tl_y > 0.0) ||
                                        (cmd.radii.tr_x > 0.0 && cmd.radii.tr_y > 0.0) ||
                                        (cmd.radii.br_x > 0.0 && cmd.radii.br_y > 0.0) ||
                                        (cmd.radii.bl_x > 0.0 && cmd.radii.bl_y > 0.0);
                                    if (hasRadius) {
                                        CGPathRef rp = createRoundedRectCGPath(&cmd.rect, &cmd.radii);
                                        if (rp != NULL) {
                                            CGContextAddPath(_backingContext, rp);
                                            CGContextClip(_backingContext);
                                            CGPathRelease(rp);
                                        }
                                    } else {
                                        CGContextClipToRect(_backingContext, destRect);
                                    }
                                    // Flip Y around drawRect because _backingContext has top-left origin.
                                    CGContextSetInterpolationQuality(_backingContext, kCGInterpolationNone);
                                    CGContextTranslateCTM(
                                        _backingContext, (CGFloat)drawX, (CGFloat)(drawY + drawH));
                                    CGContextScaleCTM(_backingContext, 1.0, -1.0);
                                    CGContextDrawImage(
                                        _backingContext,
                                        CGRectMake(0.0, 0.0, (CGFloat)drawW, (CGFloat)drawH),
                                        drawCgImg);
                                    CGContextRestoreGState(_backingContext);
                                }
                                if (croppedImg != NULL) {
                                    CGImageRelease(croppedImg);
                                }
                            }
                            break;
                        }
                    }
                }
            }
        }
        CGContextRestoreGState(_backingContext);
    }

    [self publishBackingImage];
    self.canvasRedrawCount += 1;
    if (fullRedraw) {
        self.canvasFullRedrawCount += 1;
    }
    return YES;
}

- (void)applyCanvasA11yNodesFromBytes:(const uint8_t *)bytes
                               length:(size_t)length
                                count:(int32_t)count {
    NSMutableDictionary<NSNumber *, BasisUICanvasA11yElement *> *existingById =
        [NSMutableDictionary dictionary];
    for (id obj in self.accessibilityElements) {
        if ([obj isKindOfClass:[BasisUICanvasA11yElement class]]) {
            BasisUICanvasA11yElement *el = (BasisUICanvasA11yElement *)obj;
            existingById[@(el.itemId)] = el;
        }
    }

    NSMutableArray<BasisUICanvasA11yElement *> *nextElements =
        [NSMutableArray arrayWithCapacity:(NSUInteger)(count > 0 ? count : 0)];
    NSMutableSet<NSNumber *> *keptIds = [NSMutableSet set];

    if (bytes != NULL && count > 0) {
        size_t off = 0U;
        for (int32_t i = 0; i < count; i++) {
            basis_ui_canvas_a11y_node_view_t nv;
            if (basis_ui_wire_next_canvas_a11y_node(bytes, length, &off, &nv) != 1) {
                break;
            }
            NSNumber *key = @(nv.item_id);
            BasisUICanvasA11yElement *el = existingById[key];
            if (el == nil) {
                el = [[BasisUICanvasA11yElement alloc] initWithAccessibilityContainer:self
                                                                              itemId:nv.item_id];
            }
            el.ownerCanvas = self;
            NSString *label = basisUIStringFromUTF16LE(nv.label_utf16le_bytes, nv.label_utf16_units);
            NSString *value = basisUIStringFromUTF16LE(nv.value_utf16le_bytes, nv.value_utf16_units);
            [el updateWithRole:nv.role
                   actionsMask:nv.actions_mask
                         frame:CGRectMake(
                                   (CGFloat)nv.x,
                                   (CGFloat)nv.y,
                                   (CGFloat)nv.width,
                                   (CGFloat)nv.height)
                         label:label
                         value:value];
            [nextElements addObject:el];
            [keptIds addObject:key];
        }
    }

    for (NSNumber *oldKey in existingById) {
        if (![keptIds containsObject:oldKey]) {
            BasisUICanvasA11yElement *removed = existingById[oldKey];
            removed.ownerCanvas = nil;
            removed.isAccessibilityElement = NO;
            removed.accessibilityCustomActions = nil;
        }
    }
    self.accessibilityElements = nextElements;
}

- (void)updateAncestorScrollPreemption:(BOOL)prevent {
    if (prevent == self.preventingParentScroll) {
        return;
    }
    self.preventingParentScroll = prevent;
    if (prevent) {
        UIView *cur = self.superview;
        while (cur != nil) {
            if ([cur isKindOfClass:[BasisUIScrollView class]]) {
                BasisUIScrollView *sv = (BasisUIScrollView *)cur;
                if (![_blockedAncestors containsObject:sv]) {
                    [_blockedAncestors addObject:sv];
                    [sv setCanvasPreemptingScroll:YES];
                }
            }
            cur = cur.superview;
        }
    } else {
        for (BasisUIScrollView *sv in [_blockedAncestors allObjects]) {
            [sv setCanvasPreemptingScroll:NO];
        }
        [_blockedAncestors removeAllObjects];
    }
}

- (int32_t)dispatchSyncPointerId:(int32_t)pointerId
                            kind:(int32_t)kind
                           point:(CGPoint)point {
    id<BasisUIHostSink> sink = self.hostSink;
    if (sink == nil) {
        return -1;
    }
    int32_t flags = [sink dispatchCanvasPointerForViewId:self.viewId
                                               pointerId:pointerId
                                                    kind:kind
                                                   point:point];
    if (flags >= 0) {
        BOOL wantPrevent = (flags & BASIS_UI_CANVAS_ARBITRATION_PREVENT_PARENT) != 0;
        [self updateAncestorScrollPreemption:wantPrevent];
    }
    return flags;
}

- (void)dispatchTouches:(NSSet<UITouch *> *)touches kind:(int32_t)kind {
    for (UITouch *touch in touches) {
        NSNumber *pidObj = [_touchToPointerId objectForKey:touch];
        if (kind == BASIS_UI_CANVAS_POINTER_DOWN) {
            if (pidObj != nil) {
                continue;
            }
            if (_nextPointerId == INT32_MAX) {
                _nextPointerId = 0;
            }
            pidObj = @(++_nextPointerId);
            [_touchToPointerId setObject:pidObj forKey:touch];
        }
        if (pidObj == nil) {
            continue;
        }
        CGPoint pt = [touch locationInView:self];
        int32_t flags = [self dispatchSyncPointerId:pidObj.intValue kind:kind point:pt];
        if (kind == BASIS_UI_CANVAS_POINTER_UP || kind == BASIS_UI_CANVAS_POINTER_CANCEL || flags < 0) {
            [_touchToPointerId removeObjectForKey:touch];
        }
    }
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    [self dispatchTouches:touches kind:BASIS_UI_CANVAS_POINTER_DOWN];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    [self dispatchTouches:touches kind:BASIS_UI_CANVAS_POINTER_MOVE];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    [self dispatchTouches:touches kind:BASIS_UI_CANVAS_POINTER_UP];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    [self dispatchTouches:touches kind:BASIS_UI_CANVAS_POINTER_CANCEL];
}

- (BOOL)dispatchA11yAction:(basis_ui_canvas_a11y_action_t)action itemId:(int32_t)itemId {
    id<BasisUIHostSink> sink = self.hostSink;
    if (sink == nil) {
        return NO;
    }
    return [sink dispatchCanvasA11yActionForViewId:self.viewId action:action itemId:itemId];
}

- (uint32_t)samplePhysicalRGBAWithX:(int32_t)px y:(int32_t)py {
    if (_backingContext == NULL || px < 0 || px >= _backingWidthPx || py < 0 || py >= _backingHeightPx) {
        return 0U;
    }
    const uint8_t *data = (const uint8_t *)CGBitmapContextGetData(_backingContext);
    if (data == NULL) {
        return 0U;
    }
    size_t rowBytes = CGBitmapContextGetBytesPerRow(_backingContext);
    const uint8_t *p = data + (size_t)py * rowBytes + (size_t)px * 4U;
    uint32_t r = (uint32_t)p[0];
    uint32_t g = (uint32_t)p[1];
    uint32_t b = (uint32_t)p[2];
    uint32_t a = (uint32_t)p[3];
    if (a == 0U) {
        return 0U;
    }
    if (a == 255U) {
        return (r << 24) | (g << 16) | (b << 8) | 255U;
    }
    uint32_t ur = (r * 255U + a / 2U) / a;
    uint32_t ug = (g * 255U + a / 2U) / a;
    uint32_t ub = (b * 255U + a / 2U) / a;
    if (ur > 255U) ur = 255U;
    if (ug > 255U) ug = 255U;
    if (ub > 255U) ub = 255U;
    return (ur << 24) | (ug << 16) | (ub << 8) | a;
}

- (uint32_t)sampleLogicalRGBAWithX:(double)lx y:(double)ly {
    if (_backingContext == NULL || !isfinite(lx) || !isfinite(ly)) {
        return 0U;
    }
    double pxD = floor(lx * _backingScale);
    double pyD = floor(ly * _backingScale);
    if (!isfinite(pxD) || !isfinite(pyD) ||
        pxD < 0.0 || pxD >= (double)_backingWidthPx ||
        pyD < 0.0 || pyD >= (double)_backingHeightPx) {
        return 0U;
    }
    return [self samplePhysicalRGBAWithX:(int32_t)pxD y:(int32_t)pyD];
}

- (int32_t)diffPixelsAgainstCanvas:(BasisUICanvasView *)other {
    if (other == nil || _backingContext == NULL || other->_backingContext == NULL) {
        return -1;
    }
    if (_backingWidthPx != other->_backingWidthPx || _backingHeightPx != other->_backingHeightPx) {
        int32_t pa = _backingWidthPx * _backingHeightPx;
        int32_t pb = other->_backingWidthPx * other->_backingHeightPx;
        return pa > pb ? pa : pb;
    }
    const uint8_t *aData = (const uint8_t *)CGBitmapContextGetData(_backingContext);
    const uint8_t *bData = (const uint8_t *)CGBitmapContextGetData(other->_backingContext);
    if (aData == NULL || bData == NULL) {
        return -1;
    }
    size_t aStride = CGBitmapContextGetBytesPerRow(_backingContext);
    size_t bStride = CGBitmapContextGetBytesPerRow(other->_backingContext);
    int32_t diffs = 0;
    for (int32_t y = 0; y < _backingHeightPx; y++) {
        const uint8_t *aRow = aData + (size_t)y * aStride;
        const uint8_t *bRow = bData + (size_t)y * bStride;
        for (int32_t x = 0; x < _backingWidthPx; x++) {
            size_t i = (size_t)x * 4U;
            if (aRow[i + 0] != bRow[i + 0] ||
                aRow[i + 1] != bRow[i + 1] ||
                aRow[i + 2] != bRow[i + 2] ||
                aRow[i + 3] != bRow[i + 3]) {
                diffs += 1;
            }
        }
    }
    return diffs;
}

- (void)detachFromHost {
    [self updateAncestorScrollPreemption:NO];
    [_touchToPointerId removeAllObjects];
    for (id obj in self.accessibilityElements) {
        if ([obj isKindOfClass:[BasisUICanvasA11yElement class]]) {
            BasisUICanvasA11yElement *el = (BasisUICanvasA11yElement *)obj;
            el.ownerCanvas = nil;
            el.isAccessibilityElement = NO;
            el.accessibilityCustomActions = nil;
        }
    }
    self.accessibilityElements = @[];
    [self discardBacking];
    free(_heldTextIds);
    _heldTextIds = NULL;
    _heldTextCount = 0U;
    [super detachFromHost];
}

- (void)dealloc {
    if (_backingContext != NULL) {
        CGContextRelease(_backingContext);
        _backingContext = NULL;
    }
    if (_colorSpace != NULL) {
        CGColorSpaceRelease(_colorSpace);
        _colorSpace = NULL;
    }
    free(_heldTextIds);
    _heldTextIds = NULL;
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
            return [[BasisUIScrollView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_TEXT_FIELD:
            return [[BasisUITextFieldView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_MULTILINE_TEXT_FIELD:
            return [[BasisUIMultilineTextFieldView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_NAVIGATION_STACK:
            return [[BasisUINavStackView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_BOTTOM_SHEET:
            return [[BasisUIBottomSheetView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_MODAL_DIALOG:
            return [[BasisUIModalDialogView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_CANVAS_VIEW:
            return [[BasisUICanvasView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
        case BASIS_UI_VIEW_PRESSABLE:
            return [[BasisUIPressableView alloc] initWithViewId:viewId kind:kind hostSink:hostSink];
    }
}
