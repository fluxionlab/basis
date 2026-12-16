#import "BasisUIViews.h"

#include <math.h>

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

- (UIView *)contentContainerView {
    return self;
}

- (void)applyLayoutFrame:(CGRect)frame {
    self.frame = frame;
}

- (void)detachFromHost {
    self.hostSink = nil;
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

#pragma mark - ScrollView

@interface BasisUIInnerScrollView : UIScrollView
@property (nonatomic, assign) BOOL lockOrigin;
@property (nonatomic, assign) CGPoint lockedOrigin;
@end

@implementation BasisUIInnerScrollView

- (void)scrollRectToVisible:(CGRect)rect animated:(BOOL)animated {
    (void)rect;
    (void)animated;
    // Controlled by Basis layout & user gesture; never let offscreen pinned inputs hijack offset.
}

- (void)setContentOffset:(CGPoint)contentOffset {
    if (self.lockOrigin && !CGPointEqualToPoint(contentOffset, self.lockedOrigin)) {
        [super setContentOffset:self.lockedOrigin];
        return;
    }
    [super setContentOffset:contentOffset];
}

- (void)setContentOffset:(CGPoint)contentOffset animated:(BOOL)animated {
    if (self.lockOrigin && !CGPointEqualToPoint(contentOffset, self.lockedOrigin)) {
        [super setContentOffset:self.lockedOrigin animated:NO];
        return;
    }
    [super setContentOffset:contentOffset animated:animated];
}

@end

@interface BasisUIScrollView () {
    BasisUIInnerScrollView *_innerScrollView;
    UIView *_contentView;
    BOOL _installingGeometry;
    BOOL _overrideScrollFlags;
    BOOL _overrideDragging;
    BOOL _overrideDecelerating;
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
        _innerScrollView.delegate = self;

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

    _installingGeometry = YES;
    _innerScrollView.scrollEnabled = (horiz || vert);
    if (!applyCorrection) {
        _innerScrollView.lockedOrigin = savedOrigin;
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
        CGPoint target = CGPointMake(
            (CGFloat)sanitizeNonNegDouble(offsetX),
            (CGFloat)sanitizeNonNegDouble(offsetY));
        CGPoint cur = _innerScrollView.bounds.origin;
        if (fabs((double)cur.x - (double)target.x) > 0.001 ||
            fabs((double)cur.y - (double)target.y) > 0.001) {
            self.offsetResetCount += 1;
            [_innerScrollView setContentOffset:target animated:NO];
        }
    } else {
        _innerScrollView.lockOrigin = NO;
        if (!CGPointEqualToPoint(_innerScrollView.bounds.origin, savedOrigin)) {
            CGRect restore = _innerScrollView.bounds;
            restore.origin = savedOrigin;
            _innerScrollView.bounds = restore;
        }
    }
    _installingGeometry = NO;
}

- (void)setScrollOffset:(CGPoint)offset
               dragging:(BOOL)dragging
           decelerating:(BOOL)decelerating {
    CGPoint cur = _innerScrollView.bounds.origin;
    _overrideScrollFlags = YES;
    _overrideDragging = dragging;
    _overrideDecelerating = decelerating;
    if (CGPointEqualToPoint(cur, offset)) {
        [self scrollViewDidScroll:_innerScrollView];
    } else {
        [_innerScrollView setContentOffset:offset animated:NO];
    }
    _overrideScrollFlags = NO;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (_installingGeometry || scrollView != _innerScrollView) {
        return;
    }
    double ox = sanitizeNonNegDouble((double)scrollView.bounds.origin.x);
    double oy = sanitizeNonNegDouble((double)scrollView.bounds.origin.y);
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
@property (nonatomic, assign, readwrite) BOOL isMultiline;
@property (nonatomic, assign, readwrite) BOOL editable;
@property (nonatomic, assign, readwrite) uint32_t textRGBA;
@property (nonatomic, assign, readwrite) double fontSize;
@property (nonatomic, copy, readwrite) NSString *placeholderText;
@property (nonatomic, assign, readwrite) NSUInteger appliedWriteCount;
@property (nonatomic, assign, readwrite) NSUInteger ignoredStaleWriteCount;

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
                                  editable:(BOOL)editable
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
        _autofillKind = BASIS_UI_AUTOFILL_NONE;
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

- (void)handleNativeInputChanged {
    if (_installing) {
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

- (void)applyNativeVisualPropsWithAutofill:(basis_ui_autofill_kind_t)autofillKind
                                  editable:(BOOL)editable
                                  textRGBA:(uint32_t)textRGBA
                                  fontSize:(double)fontSize
                               placeholder:(NSString *)placeholder {
    (void)autofillKind;
    (void)editable;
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

- (void)applyTextInputPropsWithBasisVersion:(int32_t)basisVersion
                                   selStart:(int32_t)selStart
                                     selEnd:(int32_t)selEnd
                                markedStart:(int32_t)markedStart
                                  markedEnd:(int32_t)markedEnd
                                 inputFlags:(int32_t)inputFlags
                               autofillKind:(basis_ui_autofill_kind_t)autofillKind
                                   textRGBA:(uint32_t)textRGBA
                                   fontSize:(double)fontSize
                                       text:(NSString *)text
                                placeholder:(NSString *)placeholder
                                 isFullSync:(BOOL)isFullSync {
    _installing = YES;
    self.hasTextInputProps = YES;
    self.autofillKind = autofillKind;
    self.isMultiline = (inputFlags & BASIS_UI_TEXT_INPUT_FLAG_MULTILINE) != 0;
    self.editable = (inputFlags & BASIS_UI_TEXT_INPUT_FLAG_EDITABLE) != 0;
    self.textRGBA = textRGBA;
    self.fontSize = fontSize;
    self.placeholderText = placeholder ?: @"";

    [self applyNativeVisualPropsWithAutofill:autofillKind
                                    editable:self.editable
                                    textRGBA:textRGBA
                                    fontSize:fontSize
                                 placeholder:self.placeholderText];

    if (isFullSync) {
        self.localVersion = basisVersion;
    }

    BOOL wantFocused = (inputFlags & BASIS_UI_TEXT_INPUT_FLAG_FOCUSED) != 0;
    if (isFullSync || basisVersion >= self.localVersion) {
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
        _lastFocused = [self isNativeFirstResponder];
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
}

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
                      a11yLabel:(NSString *)a11yLabel {
    [super applyBoxStyleWithBgRGBA:bgRGBA
                        borderRGBA:borderRGBA
                       borderWidth:borderWidth
                      cornerRadius:cornerRadius
                           opacity:opacity
                          a11yRole:a11yRole
                         a11yLabel:a11yLabel];
    _innerField.accessibilityLabel = a11yLabel ?: @"";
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
    if ([_innerField.textContentType isEqualToString:UITextContentTypeOneTimeCode]) {
        return BASIS_UI_AUTOFILL_ONE_TIME_CODE;
    }
    return BASIS_UI_AUTOFILL_NONE;
}

- (void)applyNativeSelectionStart:(int32_t)start end:(int32_t)end {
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
                                  editable:(BOOL)editable
                                  textRGBA:(uint32_t)textRGBA
                                  fontSize:(double)fontSize
                               placeholder:(NSString *)placeholder {
    _innerField.textContentType =
        (autofillKind == BASIS_UI_AUTOFILL_ONE_TIME_CODE) ? UITextContentTypeOneTimeCode : nil;
    _innerField.enabled = editable;
    _innerField.textColor = BasisUIColorFromRGBA(textRGBA);
    _innerField.font = [UIFont systemFontOfSize:(CGFloat)fontSize];
    _innerField.placeholder = placeholder ?: @"";
}

- (BasisUITextInputSnapshot *)captureLiveSnapshot {
    NSString *text = _innerField.text ?: @"";
    int32_t len = (int32_t)text.length;
    BOOL focused = _innerField.isFirstResponder;
    UITextPosition *origin = _innerField.beginningOfDocument;
    UITextRange *selected = _innerField.selectedTextRange;
    int32_t selStart = clampI32(_cachedSelStart, 0, len);
    int32_t selEnd = clampI32(_cachedSelEnd, selStart, len);
    if (focused && selected != nil && origin != nil) {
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
    }
    return self;
}

- (UITextView *)textView {
    return _innerTextView;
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
}

- (void)applyBoxStyleWithBgRGBA:(uint32_t)bgRGBA
                     borderRGBA:(uint32_t)borderRGBA
                    borderWidth:(double)borderWidth
                   cornerRadius:(double)cornerRadius
                        opacity:(double)opacity
                       a11yRole:(basis_ui_a11y_role_t)a11yRole
                      a11yLabel:(NSString *)a11yLabel {
    [super applyBoxStyleWithBgRGBA:bgRGBA
                        borderRGBA:borderRGBA
                       borderWidth:borderWidth
                      cornerRadius:cornerRadius
                           opacity:opacity
                          a11yRole:a11yRole
                         a11yLabel:a11yLabel];
    _innerTextView.accessibilityLabel = a11yLabel ?: @"";
}

- (NSString *)nativeText {
    return _innerTextView.text ?: @"";
}

- (void)setNativeText:(NSString *)text {
    _innerTextView.text = text ?: @"";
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
    if ([_innerTextView.textContentType isEqualToString:UITextContentTypeOneTimeCode]) {
        return BASIS_UI_AUTOFILL_ONE_TIME_CODE;
    }
    return BASIS_UI_AUTOFILL_NONE;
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
}

- (void)applyNativeVisualPropsWithAutofill:(basis_ui_autofill_kind_t)autofillKind
                                  editable:(BOOL)editable
                                  textRGBA:(uint32_t)textRGBA
                                  fontSize:(double)fontSize
                               placeholder:(NSString *)placeholder {
    _innerTextView.textContentType =
        (autofillKind == BASIS_UI_AUTOFILL_ONE_TIME_CODE) ? UITextContentTypeOneTimeCode : nil;
    _innerTextView.editable = editable;
    _innerTextView.textColor = BasisUIColorFromRGBA(textRGBA);
    _innerTextView.font = [UIFont systemFontOfSize:(CGFloat)fontSize];
    _innerTextView.accessibilityHint = placeholder ?: @"";
}

- (BasisUITextInputSnapshot *)captureLiveSnapshot {
    NSString *text = _innerTextView.text ?: @"";
    int32_t len = (int32_t)text.length;
    BOOL focused = _innerTextView.isFirstResponder;
    UITextPosition *origin = _innerTextView.beginningOfDocument;
    UITextRange *selected = _innerTextView.selectedTextRange;
    int32_t selStart = clampI32(_cachedSelStart, 0, len);
    int32_t selEnd = clampI32(_cachedSelEnd, selStart, len);
    if (focused && selected != nil && origin != nil) {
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
    [_innerTextView removeFromSuperview];
}

- (void)dealloc {
    _innerTextView.ownerView = nil;
    _innerTextView.delegate = nil;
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
    }
}
