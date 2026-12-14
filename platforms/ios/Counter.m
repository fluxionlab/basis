#import "Counter.h"
#import "PasskeyLogin.h"
@import CoreHaptics;
#import <ImageIO/ImageIO.h>
#include "basis.h"

#ifndef BASIS_ROOT
#error Build the selected Basis sample with scripts/test-ios.sh first
#endif

@interface Paragraph ()
@property(nonatomic) NSInteger token, drawings;
@property(nonatomic) BOOL chartHeld;
@property(nonatomic) NSUInteger draws;
- (instancetype)initWithText:(NSString *)text size:(CGFloat)size runs:(const BasisRun *)runs count:(int32_t)count;
@end

@implementation Paragraph
- (instancetype)initWithText:(NSString *)text size:(CGFloat)size {
    return [self initWithText:text size:size runs:NULL count:0];
}
- (instancetype)initWithText:(NSString *)text size:(CGFloat)size runs:(const BasisRun *)runs count:(int32_t)count {
    if ((self = [super init])) {
        _size = size;
        _text = [text copy];
        NSDictionary *attrs = @{
            NSFontAttributeName: [UIFont systemFontOfSize:size],
            (__bridge NSString *)kCTForegroundColorFromContextAttributeName: @YES
        };
        NSMutableAttributedString *styled = [[NSMutableAttributedString alloc] initWithString:text attributes:attrs];
        for (int32_t i = 0; i < count; ++i) {
            BasisRun r = runs[i];
            UIFont *font = [UIFont fontWithName:r.bold ? @"HelveticaNeue-Bold" : @"HelveticaNeue"
                                           size:r.size * size / 16];
            [styled addAttribute:NSFontAttributeName value:font range:NSMakeRange(r.start, r.end-r.start)];
        }
        _styled = styled.copy;
        _line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)_styled);
        CGFloat ascent = 0;
        CTLineGetTypographicBounds(_line, &ascent, NULL, NULL);
        _baseline = ceil(ascent);
    }
    return self;
}
- (void)dealloc { CFRelease(_line); }
@end

@implementation CounterLabel
- (void)layoutSubviews {
    [super layoutSubviews];
    _layouts++;
}
- (void)drawRect:(CGRect)rect {
    Paragraph *p = self.paragraph;
    if (!p) return;
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    CGContextSetTextMatrix(context, CGAffineTransformIdentity);
    CGContextTranslateCTM(context, 0, p.baseline);
    CGContextScaleCTM(context, 1, -1);
    CGContextSetTextPosition(context, 0, 0);
    UIColor *ink = self.tinted ? UIColor.blueColor : UIColor.blackColor;
    CGContextSetFillColorWithColor(context, ink.CGColor);
    CTLineDraw(p.line, context);
    CGContextRestoreGState(context);
    _draws++;
}
@end

// A scheduled frame must not keep the controller alive after disconnection.
@interface FrameTarget : NSObject
@property(nonatomic, weak) CounterController *controller;
@end
@implementation FrameTarget
- (void)tick:(CADisplayLink *)sender {
    [sender invalidate];
    [self.controller flush];
}
@end

// A queued action has the identity of the binding that installed it.
@interface ButtonTarget : NSObject
@property(nonatomic, weak) CounterController *controller;
@property(nonatomic) uint32_t generation, tag;
@end
@implementation ButtonTarget
- (void)press {
    [self.controller sendButton:BASIS_PRESS generation:self.generation tag:self.tag sequence:0];
}
- (void)cancel {
    [self.controller sendButton:BASIS_CANCEL generation:self.generation tag:self.tag sequence:0];
}
@end

@interface DocumentTitle : UILabel
@property(nonatomic) Paragraph *paragraph;
@property(nonatomic) NSUInteger layouts, measures, draws;
@end
@implementation DocumentTitle
- (void)drawRect:(CGRect)rect {
    if (!_paragraph) { [super drawRect:rect]; return; }
    CGFloat descent = 0;
    CTLineGetTypographicBounds(_paragraph.line, NULL, &descent, NULL);
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGContextSaveGState(c);
    CGContextSetTextMatrix(c, CGAffineTransformIdentity);
    CGFloat y = floor((self.bounds.size.height - _paragraph.baseline - descent) / 2);
    CGContextTranslateCTM(c, 0, y + _paragraph.baseline);
    CGContextScaleCTM(c, 1, -1);
    CGContextSetTextPosition(c, 0, 0);
    CGContextSetFillColorWithColor(c, self.textColor.CGColor);
    CTLineDraw(_paragraph.line, c);
    _paragraph.draws++;
    CGContextRestoreGState(c);
    _draws++;
}
- (void)layoutSubviews { [super layoutSubviews]; _layouts++; }
- (CGSize)intrinsicContentSize { _measures++; return [super intrinsicContentSize]; }
- (CGSize)sizeThatFits:(CGSize)size { _measures++; return [super sizeThatFits:size]; }
@end

@interface PreviewButton : UIButton
@property(nonatomic, weak) CounterController *owner;
@property(nonatomic) NSUInteger layouts, measures;
@end
@implementation PreviewButton
- (void)layoutSubviews { [super layoutSubviews]; _layouts++; }
- (CGSize)intrinsicContentSize { _measures++; return [super intrinsicContentSize]; }
- (CGSize)sizeThatFits:(CGSize)size { _measures++; return [super sizeThatFits:size]; }
- (BOOL)accessibilityActivate {
    return _owner.preview == self && [_owner sendDocument:EDITOR_ACTIVATE];
}
@end

@interface CounterController (Navigation)
- (int32_t)beginBackFor:(ArticleDetail *)detail;
- (BOOL)sendBack:(EditorEvent)kind detail:(ArticleDetail *)detail
      transaction:(int32_t)transaction progress:(CGFloat)progress;
@end

@interface NavigationButton : UIButton
@end
@implementation NavigationButton
- (BOOL)accessibilityActivate {
    if (!self.enabled || !self.window || !self.allControlEvents) return NO;
    [self sendActionsForControlEvents:UIControlEventTouchUpInside];
    return YES;
}
@end

@implementation ArticleDetail {
    int32_t _active;
    __weak UIPanGestureRecognizer *_source;
    __weak UITouch *_edgeTouch;
    __weak UITouch *_dragTouch;
    CGPoint _edgeOrigin;
    CGPoint _dragOrigin;
}

- (instancetype)initWithOwner:(CounterController *)owner navigation:(const EditorNavigation *)navigation drawer:(BOOL)drawer {
    if ((self = [super initWithFrame:owner.view.bounds])) {
        _owner = owner;
        _page = drawer ? navigation->drawer : navigation->page;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.accessibilityViewIsModal = YES;
        _sheet = [UIView new];
        _sheet.backgroundColor = UIColor.systemBackgroundColor;
        [self addSubview:_sheet];
        _back = [NavigationButton buttonWithType:UIButtonTypeSystem];
        [_back setTitle:drawer ? @"关闭抽屉" : @"返回列表" forState:UIControlStateNormal];
        _back.accessibilityLabel = _back.currentTitle;
        [_back addTarget:self action:@selector(dismiss:) forControlEvents:UIControlEventTouchUpInside];
        [_sheet addSubview:_back];
        if (drawer) {
            self.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.32];
            _sheet.layer.cornerRadius = 20;
            _sheet.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
            _drag = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)];
            _drag.delegate = self;
            [_sheet addGestureRecognizer:_drag];
        } else {
            _openDrawer = [NavigationButton buttonWithType:UIButtonTypeSystem];
            [_openDrawer setTitle:@"文章信息" forState:UIControlStateNormal];
            _openDrawer.accessibilityLabel = _openDrawer.currentTitle;
            [_openDrawer addTarget:self action:@selector(open:) forControlEvents:UIControlEventTouchUpInside];
            [_sheet addSubview:_openDrawer];
        }
        _excerpt = [UILabel new];
        _excerpt.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
        _excerpt.adjustsFontForContentSizeCategory = YES;
        _excerpt.numberOfLines = 0;
        NSString *text = [[NSString alloc] initWithCharacters:navigation->text length:navigation->units];
        _excerpt.text = drawer ? [@"文章信息\n" stringByAppendingString:text] : text;
        [_sheet addSubview:_excerpt];
        _edge = [[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)];
        _edge.edges = UIRectEdgeLeft;
        _edge.delegate = self;
        [self addGestureRecognizer:_edge];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    UIEdgeInsets safe = [_owner editorSafeArea];
    CGFloat bottom = CGRectGetMaxY(b);
    if (_drag) {
        CGFloat keyboard = [_owner editorKeyboardOverlap];
        if (keyboard > safe.bottom) {
            bottom -= keyboard;
            safe.bottom = 0;
        }
        b.size.height = MIN(320, MAX(0, bottom - safe.top));
        safe.top = 12;
    }
    _sheet.bounds = b;
    _sheet.center = CGPointMake(CGRectGetMidX(b), bottom - b.size.height * 0.5);
    [self translate];
    CGFloat left = safe.left + 16, width = MAX(0, b.size.width - left - safe.right - 16);
    CGFloat buttonWidth = MIN(width / 2, 96);
    _back.frame = CGRectMake(left, safe.top, buttonWidth, 48);
    _openDrawer.frame = CGRectMake(left + width - buttonWidth, safe.top, buttonWidth, 48);
    _excerpt.frame = CGRectMake(left, safe.top + 64, width,
        MAX(0, b.size.height - safe.top - safe.bottom - 80));
}

- (void)present:(const EditorNavigation *)nav {
    _transaction = nav->transaction;
    _progress = nav->progress;
    [self translate];
}

- (void)translate {
    _sheet.transform = _drag ? CGAffineTransformMakeTranslation(0, _progress * _sheet.bounds.size.height)
        : CGAffineTransformMakeTranslation(_progress * self.bounds.size.width, 0);
}

- (void)setCovered:(BOOL)covered {
    // Opening the drawer can win the same frame as a local edge start.
    // Invalidate it before disabling the recognizer can deliver cancellation.
    if (covered) {
        _active = 0;
        _source = nil;
        _edgeTouch = nil;
        _dragTouch = nil;
    }
    _edge.enabled = !covered;
    self.accessibilityElementsHidden = covered;
    self.userInteractionEnabled = _back.enabled = _openDrawer.enabled = !covered;
}

- (BOOL)beginBack {
    if (_active || !self.userInteractionEnabled) return NO;
    _active = [_owner beginBackFor:self];
    return _active != 0;
}

- (BOOL)progressBack:(CGFloat)fraction {
    return _active && [_owner sendBack:EDITOR_BACKPROGRESS detail:self transaction:_active progress:fraction];
}

- (BOOL)endBack:(BOOL)commit {
    if (!_active || ![_owner sendBack:commit ? EDITOR_BACKCOMMIT : EDITOR_BACKCANCEL
                                 detail:self transaction:_active progress:0]) return NO;
    _active = 0;
    _source = nil;
    return YES;
}

- (void)dismiss:(UIButton *)sender {
    if (sender == _back && [self beginBack]) [self endBack:YES];
}

- (void)open:(UIButton *)sender {
    if (sender == _openDrawer && !_active && self.userInteractionEnabled)
        [_owner sendBack:EDITOR_OPENDRAWER detail:self transaction:0 progress:0];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    if (gesture == _edge && gesture.numberOfTouches == 0) {
        _edgeTouch = touch;
        _edgeOrigin = [touch locationInView:self];
    } else if (gesture == _drag && gesture.numberOfTouches == 0) {
        _dragTouch = touch;
        _dragOrigin = [touch locationInView:self];
    }
    return YES;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (gesture != _edge && gesture != _drag) return YES;
    // Lock the direction before either recognizer can start a transaction.
    // UIScreenEdgePanGestureRecognizer can query the delegate before
    // UIPanGestureRecognizer updates its velocity or centroid for the
    // triggering move, so inspect live touch displacement first.
    UITouch *touch = gesture == _edge ? _edgeTouch : _dragTouch;
    CGPoint origin = gesture == _edge ? _edgeOrigin : _dragOrigin;
    CGPoint d = CGPointZero;
    if (touch && touch.window && touch.phase != UITouchPhaseEnded && touch.phase != UITouchPhaseCancelled) {
        CGPoint loc = [touch locationInView:self];
        d = CGPointMake(loc.x - origin.x, loc.y - origin.y);
    }
    if (d.x == 0 && d.y == 0) {
        d = [(UIPanGestureRecognizer *)gesture translationInView:self];
        if (d.x == 0 && d.y == 0) d = [(UIPanGestureRecognizer *)gesture velocityInView:self];
    }
    return gesture == _edge ? d.x > fabs(d.y) : d.y > fabs(d.x);
}

- (void)pan:(UIPanGestureRecognizer *)gesture {
    if (gesture == _edge) [self routeEdge:gesture.state translation:[gesture translationInView:self]];
    if (gesture == _drag) [self routeDrag:gesture.state translation:[gesture translationInView:self]];
}

- (BOOL)routeDrag:(UIGestureRecognizerState)state translation:(CGPoint)translation {
    if (_drag.view != _sheet || !_sheet.bounds.size.height) return NO;
    return [self route:state from:_drag fraction:translation.y / _sheet.bounds.size.height];
}

- (BOOL)routeEdge:(UIGestureRecognizerState)state translation:(CGPoint)translation {
    if (_edge.view != self || !self.bounds.size.width) return NO;
    return [self route:state from:_edge fraction:translation.x / self.bounds.size.width];
}

- (BOOL)route:(UIGestureRecognizerState)state from:(UIPanGestureRecognizer *)source fraction:(CGFloat)x {
    if (state == UIGestureRecognizerStateBegan) {
        if (![self beginBack]) return NO;
        _source = source;
        return YES;
    }
    if (source != _source) return NO;
    switch (state) {
        case UIGestureRecognizerStateChanged: return [self progressBack:MIN(1, MAX(0, x))];
        case UIGestureRecognizerStateEnded: return [self endBack:x > 0.5];
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: return [self endBack:NO];
        default: return NO;
    }
}

- (void)detach {
    _owner = nil;
    _active = 0;
    _source = nil;
    _edgeTouch = nil;
    _dragTouch = nil;
    [_openDrawer removeTarget:self action:NULL forControlEvents:UIControlEventAllEvents];
    if (_drag) {
        _drag.delegate = nil;
        [_drag removeTarget:self action:@selector(pan:)];
        [_sheet removeGestureRecognizer:_drag];
    }
    _edge.delegate = nil;
    [_edge removeTarget:self action:@selector(pan:)];
    [self removeGestureRecognizer:_edge];
    [_back removeTarget:self action:NULL forControlEvents:UIControlEventAllEvents];
    [self removeFromSuperview];
}
@end

@implementation CounterController {
    PasskeyLogin *_login;
    int32_t _lastBack;
    int32_t _stagedToken, _stagedTag;
#if BASIS_ARTICLE
    int32_t _requestedTag;
#endif
    BOOL _reportedDark;
    int32_t _reportedFont;
    id _appearance;
    BasisHost _host;
    NSMutableDictionary<NSNumber *, Paragraph *> *_pool;
    CADisplayLink *_pending;
    BOOL _opened;
    BOOL _badRelease;
    ButtonTarget *_target;
    CGSize _viewport;
    CGFloat _scale, _keyboard;
    UIEdgeInsets _safe;
    BOOL _observingKeyboard;
    BOOL _flushing;
    NSMutableDictionary<NSNumber *, Paragraph *> *_resources;
}

- (ASAuthorizationController *)passkeyController:(ASAuthorizationRequest *)request {
    return [[ASAuthorizationController alloc] initWithAuthorizationRequests:@[request]];
}

- (void)setOneTimeCodeKey:(int32_t)key {
    NSAssert(NSThread.isMainThread, @"Configure editor hints on the UI thread");
    if (key < 0 || _oneTimeCodeKey == key) return;
    _oneTimeCodeKey = key;
    [_editors updateOneTimeCodeKey:key];
}

- (BOOL)passkeyActive { return _login != nil; }

- (void)signInWithDomain:(NSString *)domain application:(NSString *)bundleID
                 service:(id<BasisPasskeyService>)service completion:(BasisPasskeyCompletion)completion {
    NSAssert(NSThread.isMainThread, @"Passkey login requires the main thread");
    if (_login || !_opened || !_editors || !self.viewIfLoaded.window ||
        ![domain stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length ||
        ![bundleID isEqualToString:NSBundle.mainBundle.bundleIdentifier] || !service ||
        ![service availableForDomain:domain application:bundleID]) {
        completion(BasisPasskeyUnavailable);
        return;
    }
    __weak CounterController *owner = self;
    _login = [PasskeyLogin new];
    [_login start:self domain:domain service:service completion:^(BasisPasskeyResult result) {
        CounterController *host = owner;
        if (!host) return;
        host->_login = nil;
        if (host->_opened) completion(result);
    }];
}

- (void)cancelPasskey {
    NSAssert(NSThread.isMainThread, @"Passkey login requires the main thread");
    [_login cancel];
}

- (uint32_t)generation { return _opened ? _host.generation : 0; }

// Layout retirement only removes a tree hold. Sweep after the outer tick
// returns, when its candidate and the previous presentation are no longer
// needed. In-flight readers can finish independently even after close.
- (void)collect {
    if (_flushing) return;
    for (NSNumber *token in _resources.allKeys) {
        Paragraph *p = _resources[token];
        if (!_pool[token] && p != _label.paragraph && p != _sharedTitle && !p.chartHeld && p != _canvasCandidate && !p.drawings) {
            [_resources removeObjectForKey:token];
            _freed++;
        }
    }
}

- (BOOL)beginDraw:(Paragraph *)p {
    if (!p || (p != _label.paragraph && p != _sharedTitle)) return NO;
    p.drawings++;
    return YES;
}

- (BOOL)endDraw:(Paragraph *)p {
    if (!p.drawings || _resources[@(p.token)] != p) return NO;
    p.drawings--;
    [self collect];
    return YES;
}

- (NSDictionary *)paragraphs { return _pool; }
- (int)stat:(int)field { return _opened ? basis_stat(_host.instance, field) : -1; }
- (NSUInteger)commits { return _host.base; }
- (BOOL)scheduled { return _pending != nil; }

static BasisShape measureRuns(void *context, const uint16_t *chars, int32_t length, double size,
                              const BasisRun *runs, int32_t count) {
    CounterController *owner = (__bridge CounterController *)context;
    if (owner->_measured == INT32_MAX) return (BasisShape){0};
    NSString *text = [[NSString alloc] initWithCharacters:chars length:(NSUInteger)length];
    int32_t token = (int32_t)++owner->_measured;
    Paragraph *p = nil;
    for (NSNumber *key in owner->_resources) {
        Paragraph *held = owner->_resources[key];
        if (!count && !owner->_pool[key] && held.size == size && [held.text isEqual:text]) {
            p = held;
            token = key.intValue;
            break;
        }
    }
    if (!p) {
        p = [[Paragraph alloc] initWithText:text size:size runs:runs count:count];
        p.token = token;
        owner->_resources[@(token)] = p;
    }
    owner->_pool[@(token)] = p;
    CGFloat descent = 0, leading = 0;
    double width = CTLineGetTypographicBounds(p.line, NULL, &descent, &leading);
    return (BasisShape){token, ceil(width), p.baseline + ceil(descent + leading), p.baseline};
}

static BasisShape measure(void *context, const uint16_t *chars, int32_t length, double size) {
    return measureRuns(context, chars, length, size, NULL, 0);
}

static void retire(void *context, int32_t token) {
    CounterController *owner = (__bridge CounterController *)context;
    if (!owner->_pool[@(token)]) owner->_badRelease = YES;
    // Retiring the tree's reference leaves the view's strong reference intact.
    [owner->_pool removeObjectForKey:@(token)];
    owner->_retired++;
}

static CGRect rect(BasisView view) {
    return CGRectMake(view.x, view.y, view.width, view.height);
}

static int apply(void *context, const BasisBatch *batch) {
    CounterController *owner = (__bridge CounterController *)context;
    return [owner applyBatch:batch];
}

- (BOOL)stageParagraph:(Paragraph *)paragraph {
    _label.paragraph = paragraph;
    return YES;
}

- (BOOL)applyBatch:(const BasisBatch *)batch {
    Paragraph *next = _pool[@(batch->views[BASIS_LABEL].paragraph)];
    if ((batch->changed & (1u << BASIS_LABEL)) && !next) return 0;
    Paragraph *title = batch->shared ? (next ?: self.label.paragraph) : nil;
    if (batch->shared && !title) return 0;
    // The only fallible mutation on an existing label-only update comes
    // before geometry, accessibility, title and ink. Its undo is one pointer.
    BOOL staged = next && _host.base && !batch->structure;
    if (staged) {
        Paragraph *previous = _label.paragraph;
        if (![self stageParagraph:next]) {
            _label.paragraph = previous;
            return NO;
        }
    }
    if (!_column) {
        _column = [[UIView alloc] init];
        [self.view addSubview:_column];
    }
    if (batch->label && !_label) {
        _label = [[CounterLabel alloc] init];
        _label.backgroundColor = UIColor.whiteColor;
        _label.isAccessibilityElement = YES;
        [_column addSubview:_label];
    }
    if (batch->button_tag && !_button) {
        _button = [UIButton buttonWithType:UIButtonTypeSystem];
        [_button setTitle:@"Increment" forState:UIControlStateNormal];
        [_column addSubview:_button];
    }
    if (batch->structure || !_host.base) {
        if (batch->button_tag && _target.tag != batch->button_tag) {
            [_button removeTarget:_target action:NULL forControlEvents:UIControlEventAllEvents];
            if (_button.tracking) [_button cancelTrackingWithEvent:nil];
            _target = [ButtonTarget new];
            _target.controller = self;
            _target.generation = _host.generation;
            _target.tag = batch->button_tag;
            [_button addTarget:_target action:@selector(press) forControlEvents:UIControlEventTouchUpInside];
            [_button addTarget:_target action:@selector(cancel) forControlEvents:UIControlEventTouchCancel];
        }
        self.button.hidden = batch->hidden;
        self.button.tag = batch->button_tag;
        if (batch->button_tag && batch->label) {
            UIView *last = batch->reverse ? (UIView *)self.label : self.button;
            if (self.column.subviews.lastObject != last) [self.column bringSubviewToFront:last];
        }
    }
    if (title != _sharedTitle) {
        _sharedTitle = title;
        [self.button setTitle:(title.text ?: @"Increment") forState:UIControlStateNormal];
    }
    if (batch->changed & (1u << BASIS_COLUMN)) {
        self.column.frame = rect(batch->views[BASIS_COLUMN]);
        _frameWrites++;
    }
    if (next) {
        if (!staged) self.label.paragraph = next;
        self.label.accessibilityLabel = next.text;
        self.label.frame = rect(batch->views[BASIS_LABEL]);
        _frameWrites++;
        [self.label setNeedsDisplay];
    }
    if (batch->changed & (1u << BASIS_BUTTON)) {
        self.button.frame = rect(batch->views[BASIS_BUTTON]);
        _frameWrites++;
    }
    if (batch->ink_changed) {
        self.label.tinted = batch->tinted;
        _inkWrites++;
        [self.label setNeedsDisplay];
    }
    if (!batch->button_tag && _button) {
        [self.button removeTarget:_target action:NULL forControlEvents:UIControlEventAllEvents];
        _target = nil;
        [self.button removeFromSuperview];
        _button = nil;
    }
    if (!batch->label && _label) {
        [self.label removeFromSuperview];
        self.label.paragraph = nil;
        _label = nil;
    }
    return 1;
}

- (void)schedule {
    if (!_opened || _pending) return;
    FrameTarget *target = [[FrameTarget alloc] init];
    target.controller = self;
    _pending = [CADisplayLink displayLinkWithTarget:target selector:@selector(tick:)];
    [_pending addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (int32_t)instance { return _host.instance; }

- (BOOL)move:(BasisEditorField *)field to:(int32_t)index {
    if (!_opened || ![_editors synchronize] ||
        !editor_send(&_host, field.generation, (int32_t)field.tag, EDITOR_MOVE, NULL, index)) return NO;
    [self schedule];
    return YES;
}

- (BOOL)sendSnapshot:(const EditorValue *)value generation:(uint32_t)generation tag:(int32_t)tag {
    if (!_opened || !editor_send(&_host, generation, tag, EDITOR_SNAPSHOT, value, 0)) return NO;
    [self schedule];
    return YES;
}

// The foreground is a non-interactive sibling, so the sole native target
// receives both ordinary touches and assistive activation.
- (BOOL)sendDocument:(EditorEvent)event {
    if (!_opened || !_preview || !editor_send(&_host, _host.generation, 0, event, NULL, 0)) return NO;
    [self schedule];
    return YES;
}

- (void)pressPreview:(UIButton *)sender {
    if (sender == _preview) [self sendDocument:EDITOR_DOWN];
}
- (void)releasePreview:(UIButton *)sender {
    if (sender == _preview) [self sendDocument:EDITOR_RELEASE];
}
- (void)cancelPreview:(UIButton *)sender {
    if (sender == _preview) [self sendDocument:EDITOR_CANCEL];
}

- (void)sceneInactive:(NSNotification *)note {
    [(_drawer ?: _detail) endBack:NO];
    [self sendDocument:EDITOR_BACKGROUND];
}

- (void)sceneActive:(NSNotification *)note {
    [self sendDocument:EDITOR_FOREGROUND];
}

- (int32_t)editorFontScale {
    UIFontMetrics *body = [UIFontMetrics metricsForTextStyle:UIFontTextStyleBody];
    CGFloat size = [body scaledValueForValue:16 compatibleWithTraitCollection:self.view.traitCollection];
    return (int32_t)lround(size * 1000 / 16);
}

- (BOOL)sendFontScale:(int32_t)permille {
    if (!_opened || !editor_send(&_host, _host.generation, 0, EDITOR_FONTSCALE, NULL, permille)) return NO;
    _reportedFont = permille;
    [self schedule];
    return YES;
}

- (void)updateAppearance {
    if (!_preview) return;
    if (_host.rich_title) {
        int32_t scale = [self editorFontScale];
        if (scale != _reportedFont) [self sendFontScale:scale];
    }
    BOOL dark = self.view.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    if (dark != _reportedDark && [self sendDocument:dark ? EDITOR_DARK : EDITOR_LIGHT]) _reportedDark = dark;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    [super traitCollectionDidChange:previous];
#pragma clang diagnostic pop
    [self updateAppearance];
}

- (void)removeToolbar {
    if (!_preview) return;
    for (NSNotificationName name in @[UISceneWillDeactivateNotification, UISceneDidActivateNotification])
        [NSNotificationCenter.defaultCenter removeObserver:self name:name object:nil];
    [_preview removeTarget:self action:NULL forControlEvents:UIControlEventAllEvents];
    if (@available(iOS 17.0, *)) {
        if (_appearance) [self.view unregisterForTraitChanges:_appearance];
        _appearance = nil;
    }
    _editors.visibilityChanged = nil;
    self.view.accessibilityElements = nil;
    if (_opened) {
        self.view.backgroundColor = UIColor.whiteColor;
        _editors.backgroundColor = nil;
        for (BasisEditorField *field in _editors.orderedFields) {
            field.accessibilityElementsHidden = NO;
            field.isAccessibilityElement = YES;
            field.textColor = UIColor.labelColor;
            field.backgroundColor = nil;
        }
    }
    [_preview removeFromSuperview];
    ((DocumentTitle *)_headline).paragraph = nil;
    _sharedTitle = nil;
    [_headline removeFromSuperview];
    [_indicator removeFromSuperview];
    _preview = nil;
    _headline = nil;
    _indicator = nil;
    _reportedDark = NO;
}

// The worker captures a copy of the file and scalar identity only. Marshal
// the independently decoded pixels back to the owning main queue before
// consulting the host. A detached or replaced controller may be gone.
- (void)deliverPicture:(id)pixels completion:(void (^)(CounterController *, id))completion {
    completion(self, pixels);
}

- (void)discardCandidate {
    _stagedImage = nil;
    _stagedToken = _stagedTag = 0;
}

- (BOOL)loadPicture:(NSData *)data request:(int32_t)request {
    if (!NSThread.isMainThread || !_opened || _flushing || !data) return NO;
    int32_t instance = _host.instance, tag = 0;
    uint32_t generation = _host.generation;
    for (BasisEditorField *field in _editors.orderedFields)
        if (field.key == 1) tag = (int32_t)field.tag;
    if (!tag || !editor_picture(&_host, instance, generation, tag, EDITOR_REQUEST, request, 0, 0)) return NO;
    [self discardCandidate];
    [self schedule];
    NSData *bytes = [data copy];
    __weak CounterController *owner = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        BOOL background = !NSThread.isMainThread;
        CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)bytes, NULL);
        id pixels = nil;
        if (source) {
            if (CGImageSourceGetCount(source) && CGImageSourceGetStatus(source) == kCGImageStatusComplete) {
                NSDictionary *options = @{(__bridge NSString *)kCGImageSourceShouldCacheImmediately: @YES};
                pixels = CFBridgingRelease(CGImageSourceCreateImageAtIndex(source, 0, (__bridge CFDictionaryRef)options));
            }
            CFRelease(source);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [owner deliverPicture:pixels completion:^(CounterController *host, id decoded) {
                if (!host || !NSThread.isMainThread || !host->_opened) return;
                CGImageRef cg = (__bridge CGImageRef)decoded;
                size_t w = cg ? CGImageGetWidth(cg) : 0, h = cg ? CGImageGetHeight(cg) : 0;
                if (w > 16384 || h > 16384) w = h = 0;
                if (!editor_picture(&host->_host, instance, generation, tag,
                                    EDITOR_DECODED, request, (int32_t)w, (int32_t)h)) return;
                host->_backgroundDecodes += background;
                host->_uiDeliveries++;
                host->_stagedImage = w ? [UIImage imageWithCGImage:cg] : nil;
                host->_stagedToken = w ? request : 0;
                host->_stagedTag = w ? tag : 0;
                [host schedule];
            }];
        });
    });
    return YES;
}

- (void)installPicture:(EditorPicture)image pixels:(UIImage *)pixels {
    _shownImage = pixels;
    _imageToken = image.token;
    [self discardCandidate];
    if (!image.tag) {
        _illustration.image = nil;
        [_illustration removeFromSuperview];
        _illustration = nil;
        return;
    }
    if (!_illustration) {
        _illustration = [UIImageView new];
        _illustration.backgroundColor = UIColor.systemGrayColor;
        _illustration.accessibilityTraits = UIAccessibilityTraitImage;
        _illustration.accessibilityLabel = @"插图";
        [_editors.scrollView addSubview:_illustration];
    }
    _illustration.frame = CGRectMake(0, image.y, image.width, image.height);
    _illustration.image = pixels;
}

- (void)updateReadingOrder {
    if (_drawer) {
        self.view.accessibilityElements = @[_drawer.back, _drawer.excerpt];
        return;
    }
    if (_detail) {
        self.view.accessibilityElements = @[_detail.back, _detail.openDrawer, _detail.excerpt];
        return;
    }
    if (!_preview) return;
    NSMutableArray *elements = [NSMutableArray arrayWithObjects:_headline, _preview, nil];
    CGRect visible = _editors.scrollView.bounds;
    for (BasisEditorField *field in _editors.orderedFields) {
        if (field.key == 1 && _illustration) {
            BOOL shown = CGRectIntersectsRect(_illustration.frame, visible);
            _illustration.isAccessibilityElement = shown;
            _illustration.accessibilityElementsHidden = !shown;
            if (shown) [elements addObject:_illustration];
        }
        BOOL shown = CGRectIntersectsRect(field.frame, visible);
        field.accessibilityElementsHidden = !shown;
        field.isAccessibilityElement = shown;
        if (shown) [elements addObject:field];
    }
    if (![self.view.accessibilityElements isEqual:elements]) self.view.accessibilityElements = elements;
}

- (void)applyToolbar:(const EditorBatch *)batch {
    EditorToolbar bar = batch->toolbar;
    int old = _host.toolbar;
    int flags = bar.changed ? bar.flags : old;
    if (!flags) {
        [self removeToolbar];
        return;
    }
    if (!_preview) {
        // A replacement scene may have a different style from the one
        // retained by the business session. Reconcile after confirmation.
        _reportedDark = !!(flags & TOOLBAR_DARK);
        _headline = [DocumentTitle new];
        if (!bar.paragraph) _headline.text = @"文章";
        _reportedFont = bar.permille;
        _headline.isAccessibilityElement = YES;
        _headline.accessibilityTraits = UIAccessibilityTraitStaticText;
        _headline.accessibilityLabel = _headline.text;
        _preview = [PreviewButton buttonWithType:UIButtonTypeCustom];
        ((PreviewButton *)_preview).owner = self;
        [_preview setTitle:@"预览" forState:UIControlStateNormal];
        // UIButton's title-color setter invalidates its layout. Keep the
        // high-contrast action stable across appearance changes.
        _preview.backgroundColor = [UIColor colorWithRed:0.08 green:0.29 blue:0.65 alpha:1];
        [_preview setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
        _preview.accessibilityLabel = _preview.currentTitle;
        _preview.isAccessibilityElement = YES;
        _preview.accessibilityTraits = UIAccessibilityTraitButton;
        [_preview addTarget:self action:@selector(pressPreview:) forControlEvents:UIControlEventTouchDown];
        [_preview addTarget:self action:@selector(releasePreview:) forControlEvents:UIControlEventTouchUpInside];
        [_preview addTarget:self action:@selector(cancelPreview:) forControlEvents:UIControlEventTouchCancel | UIControlEventTouchUpOutside];
        _indicator = [UIView new];
        _indicator.userInteractionEnabled = NO;
        _indicator.isAccessibilityElement = NO;
        _indicator.backgroundColor = [UIColor.systemBlueColor colorWithAlphaComponent:0.25];
        [self.view addSubview:_headline];
        [self.view addSubview:_preview];
        [self.view addSubview:_indicator];
        __weak CounterController *owner = self;
        _editors.visibilityChanged = ^{ [owner updateReadingOrder]; };
        if (@available(iOS 17.0, *)) {
            _appearance = [self.view registerForTraitChanges:@[UITraitUserInterfaceStyle.class, UITraitPreferredContentSizeCategory.class]
                withHandler:^(__kindof id<UITraitEnvironment> view, UITraitCollection *previous) {
                    [owner updateAppearance];
                }];
        }
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        UIScene *scene = self.view.window.windowScene;
        [center addObserver:self selector:@selector(sceneInactive:) name:UISceneWillDeactivateNotification object:scene];
        [center addObserver:self selector:@selector(sceneActive:) name:UISceneDidActivateNotification object:scene];
    }
    if (bar.changed) {
        CGRect title = CGRectMake(bar.x, bar.y, bar.split-bar.x, bar.bottom-bar.y);
        CGRect preview = CGRectMake(bar.split, bar.y, bar.right-bar.split, bar.bottom-bar.y);
        if (!CGRectEqualToRect(title, _headline.frame)) _headline.frame = title;
        if (!CGRectEqualToRect(preview, _preview.frame)) _indicator.frame = _preview.frame = preview;
    }
    BOOL changedTitle = bar.paragraph && _sharedTitle != _pool[@(bar.paragraph)];
    if (changedTitle) {
        _sharedTitle = _pool[@(bar.paragraph)];
        ((DocumentTitle *)_headline).paragraph = _sharedTitle;
        _headline.accessibilityLabel = _sharedTitle.text;
        [_headline setNeedsDisplay];
        _titleAdoptions++;
    }
    if (_sharedTitle && (changedTitle || batch->reordered)) {
        for (BasisEditorField *field in _editors.orderedFields) {
            if (field.font.pointSize != _sharedTitle.size)
                field.font = [UIFont systemFontOfSize:_sharedTitle.size];
        }
    }
    BOOL dark = flags & TOOLBAR_DARK, accent = flags & TOOLBAR_ACCENT;
    if (!old || ((flags ^ old) & TOOLBAR_PRESSED)) _indicator.hidden = !(flags & TOOLBAR_PRESSED);
    if (!old || ((flags ^ old) & (TOOLBAR_ACCENT | TOOLBAR_DARK))) {
        _headline.textColor = accent ? (dark ? UIColor.cyanColor : UIColor.blueColor)
                                     : (dark ? UIColor.whiteColor : UIColor.blackColor);
        if (_sharedTitle) [_headline setNeedsDisplay];
        _inkWrites++;
    }
    if (!old || ((flags ^ old) & TOOLBAR_DARK)) {
        self.view.backgroundColor = _editors.backgroundColor = dark ? UIColor.blackColor : UIColor.whiteColor;
    }
    if (!old || ((flags ^ old) & TOOLBAR_DARK) || batch->reordered) {
        for (BasisEditorField *field in _editors.orderedFields) {
            UIColor *ink = dark ? UIColor.whiteColor : UIColor.blackColor;
            if (![ink isEqual:field.textColor]) field.textColor = ink;
            UIColor *fill = dark ? UIColor.darkGrayColor : UIColor.whiteColor;
            if (![fill isEqual:field.backgroundColor]) field.backgroundColor = fill;
        }
    }
    if (!old || batch->reordered || batch->column.changed || batch->picture.changed || batch->correct_offset) [self updateReadingOrder];
}

- (NSUInteger)titleDraws { return ((DocumentTitle *)_headline).draws; }
- (NSUInteger)paragraphCount { return _resources.count; }

- (NSUInteger)toolbarLayouts {
    return ((DocumentTitle *)_headline).layouts + ((PreviewButton *)_preview).layouts;
}

- (NSUInteger)toolbarMeasures {
    return ((DocumentTitle *)_headline).measures + ((PreviewButton *)_preview).measures;
}

- (BOOL)sendBack:(EditorEvent)kind detail:(ArticleDetail *)detail
      transaction:(int32_t)transaction progress:(CGFloat)progress {
    return (_drawer ?: _detail) == detail &&
        [self sendBack:kind generation:_host.generation page:detail.page transaction:transaction
              progress:progress sequence:0];
}

- (BOOL)sendBack:(EditorEvent)kind generation:(uint32_t)generation page:(int32_t)page
      transaction:(int32_t)transaction progress:(CGFloat)progress sequence:(uint32_t)sequence {
    if (!_opened || !editor_back_at(&_host, _host.instance, generation, page, kind, transaction, progress, sequence))
        return NO;
    [self schedule];
    return YES;
}

- (int32_t)beginBackFor:(ArticleDetail *)detail {
    _backDecisions++;
    if (_lastBack == INT32_MAX ||
        ![self sendBack:EDITOR_BACKSTART detail:detail transaction:_lastBack + 1 progress:0]) return 0;
    return ++_lastBack;
}

- (BOOL)hasHaptics { return CHHapticEngine.capabilitiesForHardware.supportsHaptics; }

- (void)playFeedback {
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}

static void feedback(void *context) {
    CounterController *owner = (__bridge CounterController *)context;
    if ([owner hasHaptics]) {
        owner->_feedbackRequests++;
        [owner playFeedback];
    }
}

- (void)removeDetail {
    if (!_detail) return;
    [_drawer detach];
    _drawer = nil;
    [_detail detach];
    _detail = nil;
    _column.accessibilityElementsHidden = _preview.accessibilityElementsHidden =
        _headline.accessibilityElementsHidden = NO;
    [self updateReadingOrder];
}

- (void)announceNavigation:(UIButton *)target {
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, target);
}

- (void)applyNavigation:(const EditorNavigation *)navigation {
    if (!navigation->changed) return;
    if (!navigation->page) {
        [self removeDetail];
        [self announceNavigation:_preview];
        return;
    }
    UIButton *focus = nil;
    if (!_detail) {
        _detail = [[ArticleDetail alloc] initWithOwner:self navigation:navigation drawer:NO];
        [self.view addSubview:_detail];
        _column.accessibilityElementsHidden = _preview.accessibilityElementsHidden =
            _headline.accessibilityElementsHidden = YES;
        focus = _detail.back;
    }
    if (navigation->drawer && !_drawer) {
        _drawer = [[ArticleDetail alloc] initWithOwner:self navigation:navigation drawer:YES];
        [self.view addSubview:_drawer];
        [_detail setCovered:YES];
        focus = _drawer.back;
    } else if (!navigation->drawer && _drawer) {
        [_drawer detach];
        _drawer = nil;
        [_detail setCovered:NO];
        focus = _detail.openDrawer;
    }
    [(_drawer ?: _detail) present:navigation];
    if (focus) {
        [self updateReadingOrder];
        [self announceNavigation:focus];
    }
}

static int applyEditors(void *context, const EditorBatch *batch) {
    CounterController *owner = (__bridge CounterController *)context;
    return [owner applyEditors:batch];
}

- (BOOL)applyEditors:(const EditorBatch *)batch {
    if (batch->command_mask == (1u << EDITOR_NAVIGATION)) {
        [self applyNavigation:&batch->navigation];
        return YES;
    }
    EditorPicture image = batch->picture;
    UIImage *pixels = nil;
    if (image.token) {
        if (image.token == _stagedToken) pixels = _stagedImage;
        else if (image.token == _imageToken) pixels = _shownImage;
        if (!pixels) return NO;
    }
    if (batch->toolbar.paragraph) {
        Paragraph *p = _pool[@(batch->toolbar.paragraph)];
        if (!p || p.size != 16.0 * batch->toolbar.permille / 1000) return NO;
    }
    if (!_editors) {
        _editors = [EditorColumn new];
        [_editors updateOneTimeCodeKey:_oneTimeCodeKey];
        __weak CounterController *owner = self;
        _editors.schedule = ^{ [owner schedule]; };
        _column = [_editors containerForWindow:batch->correct_offset];
        [self.view addSubview:_column];
    }
    if ([_editors apply:batch host:&_host]) {
        if (image.changed) [self installPicture:image pixels:pixels];
        [self applyToolbar:batch];
        [self applyNavigation:&batch->navigation];
        // A decode can be followed by removal before any illustration
        // was published. Only a committed loss of its owner cancels it.
        if (_stagedImage && (!_preview || ![_editors fieldForTag:_stagedTag]))
            [self discardCandidate];
        return YES;
    }
    if (_host.base) return NO;
    [_editors detach];
    [_column removeFromSuperview];
    _editors = nil;
    _column = nil;
    return NO;
}

static void chartHold(void *context, int32_t change) {
    CounterController *host = (__bridge CounterController *)context;
    Paragraph *line = host->_resources[@(abs(change))];
    if (!line || line.chartHeld == (change > 0) || (change > 0 && host->_pool[@(change)] != line)) {
        host->_badRelease = YES;
        return;
    }
    line.chartHeld = change > 0;
    if (line.chartHeld) host->_graphReads++;
    else host->_graphDrops++;
}

static int applyCanvas(void *context, const CanvasBatch *batch) {
    CounterController *owner = (__bridge CounterController *)context;
    CanvasCaption c = batch->caption;
    Paragraph *line = owner->_resources[@(c.paragraph)];
    if (c.tag && (!line.chartHeld || (c.label && owner->_pool[@(c.label)] != line))) return 0;
    owner->_canvasCandidate = line;
    BOOL ok = [owner applyCanvas:batch];
    owner->_canvasCandidate = nil;
    return ok;
}

- (BOOL)applyCanvas:(const CanvasBatch *)batch {
    Chart *chart = batch->board_only ? nil : (_chart ?: [[Chart alloc] initWithController:self tag:CANVAS_CHART]);
    Chart *board = _board ?: [[Chart alloc] initWithController:self tag:CANVAS_BOARD];
    // Layer contents remain the last confirmed images until all allocations
    // succeed. An abandoned working bitmap is rebuilt on the full retry.
    for (int i = 0; i < batch->count; ++i) {
        const CanvasSurface *b = &batch->items[i];
        Chart *surface = b->tag == CANVAS_CHART ? chart : board;
        if (![surface stage:b]) {
            [chart discardBacking];
            [board discardBacking];
            return NO;
        }
    }
    for (int i = 0; i < batch->count; ++i) {
        const CanvasSurface *b = &batch->items[i];
        [(b->tag == CANVAS_CHART ? chart : board) publish:b];
    }
    if (batch->board_only && _chart) {
        [_chart detach];
        _chart = nil;
        _chartPage.accessibilityElements = @[_board, _boardTools];
    }
    if (!_chartPage) {
        _chartPage = [[UIScrollView alloc] initWithFrame:self.view.bounds];
        _chartPage.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _chartPage.delaysContentTouches = NO;
        _chartPage.accessibilityIdentifier = @"chartPage";
        _chart = chart;
        _board = board;
        _boardTools = [UIStackView new];
        _boardTools.distribution = UIStackViewDistributionFillEqually;
        int kind = CANVAS_GREY;
        for (NSString *title in @[@"底图", @"红块", @"蓝块", @"撤销"]) {
            UIButton *tool = [UIButton buttonWithType:UIButtonTypeSystem];
            tool.tag = kind++;
            [tool setTitle:title forState:UIControlStateNormal];
            [tool addTarget:self action:@selector(boardAction:) forControlEvents:UIControlEventTouchUpInside];
            [_boardTools addArrangedSubview:tool];
        }
        if (chart) [_chartPage addSubview:chart];
        [_chartPage addSubview:_boardTools];
        [_chartPage addSubview:board];
        _chartPage.accessibilityElements = chart ? @[chart, board, _boardTools] : @[board, _boardTools];
        [self.view addSubview:_chartPage];
    }
    CanvasCaption caption = batch->caption;
    if (caption.label) {
        if (!_label) {
            _label = [CounterLabel new];
            _label.backgroundColor = UIColor.clearColor;
            _label.isAccessibilityElement = YES;
            _label.accessibilityIdentifier = @"chartCaption";
            [_chartPage addSubview:_label];
            _chartPage.accessibilityElements = @[chart, board, _boardTools, _label];
        }
        CanvasRect box = caption.frame;
        CGRect frame = CGRectMake(box.x, box.y, box.width, box.height);
        if (!CGRectEqualToRect(_label.frame, frame)) _label.frame = frame;
        _label.tag = caption.tag;
        if (_label.paragraph != _canvasCandidate) {
            _label.paragraph = _canvasCandidate;
            _label.accessibilityLabel = _canvasCandidate.text;
            [_label setNeedsDisplay];
        }
    } else if (_label) {
        _label.paragraph = nil;
        [_label removeFromSuperview];
        _label = nil;
        _chartPage.accessibilityElements = chart ? @[chart, board, _boardTools] : @[board, _boardTools];
    }
    if (!batch->count) return YES;
    CGRect r = board.frame;
    _boardTools.frame = CGRectMake(r.origin.x, r.origin.y - 68, r.size.width, 48);
    CGSize page = CGSizeMake(batch->items[0].content_width, batch->items[0].content_height);
    if (!CGRectEqualToRect(_chartPage.frame, self.view.bounds)) _chartPage.frame = self.view.bounds;
    if (!CGSizeEqualToSize(page, _chartPage.contentSize)) _chartPage.contentSize = page;
    return YES;
}

- (void)boardAction:(UIButton *)tool {
    if ([_boardTools.arrangedSubviews containsObject:tool])
        [self boardInput:(CanvasInput)tool.tag generation:self.generation pointer:0 x:0 y:0];
}

- (int)boardInput:(CanvasInput)kind generation:(uint32_t)generation pointer:(int)pointer x:(double)x y:(double)y {
    int flags = canvas_input(&_host, generation, CANVAS_BOARD, pointer, kind, x, y);
    if (flags >= 0 && (flags & CANVAS_CONSUMED)) [self schedule];
    return flags;
}

- (void)announceCanvasElement:(UIAccessibilityElement *)element {
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, element);
}

- (BOOL)loseBoard {
    if ([self boardInput:CANVAS_LOST generation:self.generation pointer:0 x:0 y:0] < 0) return NO;
    [_board discardBacking];
    return YES;
}

- (void)didReceiveMemoryWarning {
    [super didReceiveMemoryWarning];
    if (_board) [self loseBoard];
}

- (int)chartInput:(CanvasInput)kind generation:(uint32_t)generation pointer:(int)pointer x:(double)x y:(double)y {
    int flags = canvas_input(&_host, generation, CANVAS_CHART, pointer, kind, x, y);
    if (flags >= 0 && (flags & CANVAS_CONSUMED)) [self schedule];
    return flags;
}

- (BOOL)wantsChartCaption { return YES; }

- (int)captionInput:(CanvasInput)kind generation:(uint32_t)generation tag:(int)tag {
    int flags = canvas_input(&_host, generation, tag, 0, kind, 0, 0);
    if (flags >= 0) [self schedule];
    return flags;
}

- (void)prepare {
    _pool = [NSMutableDictionary dictionary];
    _resources = [NSMutableDictionary dictionary];
    _host = (BasisHost){.context = (__bridge void *)self, .measure = measure, .rich = measureRuns, .release = retire,
                        .apply = BASIS_ROOT < 3 ? apply : NULL,
                        .apply_canvas = BASIS_ROOT == 5 ? applyCanvas : NULL, .canvas_hold = chartHold,
                        .apply_editors = BASIS_ROOT == 3 ? applyEditors : NULL, .feedback = feedback};
}

- (BOOL)detach {
    [_pending invalidate];
    _pending = nil;
    _opened = NO;
    [self cancelPasskey];
    [self removeDetail];
    [self installPicture:(EditorPicture){0} pixels:nil];
    [self removeToolbar];
    [_button removeTarget:_target action:NULL forControlEvents:UIControlEventAllEvents];
    _target = nil;
    if (_observingKeyboard) {
        [NSNotificationCenter.defaultCenter removeObserver:self name:UIKeyboardWillChangeFrameNotification object:nil];
        [NSNotificationCenter.defaultCenter removeObserver:self name:UIKeyboardDidChangeFrameNotification object:nil];
        _observingKeyboard = NO;
    }
    for (UIButton *tool in _boardTools.arrangedSubviews)
        [tool removeTarget:self action:NULL forControlEvents:UIControlEventAllEvents];
    [_boardTools removeFromSuperview];
    _boardTools = nil;
    [_board detach];
    _board = nil;
    [_chart detach];
    _chart = nil;
    _chartPage.scrollEnabled = YES;
    _chartPage.accessibilityElements = nil;
    [_chartPage removeFromSuperview];
    _chartPage = nil;
    [_editors detach];
    _editors = nil;
    [_column removeFromSuperview];
    [_label removeFromSuperview];
    [_button removeFromSuperview];
    _label.paragraph = nil;
    _sharedTitle = nil;
    _column = nil;
    _label = nil;
    _button = nil;
    [self collect];
    return !_badRelease && !_pool.count && _measured == _retired &&
        !_canvasCandidate && _graphReads == _graphDrops;
}

// A disconnected scene parks only the logical session. The new tree has
// no view or measured text until the next window supplies its viewport.
- (BOOL)inheritSession:(CounterController *)old {
    if (!old || !old->_opened || _pool || old->_flushing) return NO;
    if (old.editors && ![old.editors synchronize]) return NO;
    [self prepare];
    _viewport = old->_viewport;
    _scale = old->_scale;
    if (!basis_replace(&old->_host, &_host, _viewport.width, _viewport.height, _scale)) return NO;
    _oneTimeCodeKey = old.oneTimeCodeKey;
    _opened = YES;
    if ([old detach]) return YES;
    [self close];
    return NO;
}

- (UIEdgeInsets)editorSafeArea { return self.view.safeAreaInsets; }

- (CGFloat)editorKeyboardOverlap {
    // UIKit keeps the guide in this view's coordinates through rotation.
    // With no docked keyboard its top may coincide with the safe bottom.
    CGRect frame = self.view.keyboardLayoutGuide.layoutFrame;
    if (CGRectIsEmpty(frame)) return 0;
    return MAX(0, CGRectGetMaxY(self.view.bounds) - CGRectGetMinY(frame));
}

- (void)keyboardGeometryChanged:(NSNotification *)notification {
    // The keyboard guide may change without laying out our controller.
    // Sample the local guide with the latest safe area at the next tick.
    [self schedule];
}

- (CGFloat)displayScale { return self.view.traitCollection.displayScale; }

- (void)updateViewport {
    if (!_opened) return;
    CGSize size = self.view.bounds.size;
    CGFloat scale = self.displayScale;
    UIEdgeInsets safe = _host.apply_editors ? [self editorSafeArea] : UIEdgeInsetsZero;
    CGFloat keyboard = _host.apply_editors ? [self editorKeyboardOverlap] : 0;
    if (_host.base && CGSizeEqualToSize(size, _viewport) && _scale == scale &&
        UIEdgeInsetsEqualToEdgeInsets(safe, _safe) && keyboard == _keyboard) return;
    if (_host.apply_editors
        ? basis_editor_viewport(&_host, size.width, size.height, scale,
                                safe.left, safe.top, safe.right, safe.bottom, keyboard)
        : basis_viewport(&_host, size.width, size.height, scale)) {
        _safe = safe;
        _keyboard = keyboard;
        _viewport = size;
        _scale = scale;
        [_drawer setNeedsLayout];
        [self schedule];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self updateViewport];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!_preview) self.view.backgroundColor = UIColor.whiteColor;
    if (!_pool) {
        [self prepare];
        _viewport = self.view.bounds.size;
        _scale = self.displayScale;
        _opened = basis_open(&_host, _viewport.width, _viewport.height, _scale);
        if (_opened && _host.apply_canvas && self.wantsChartCaption &&
            [self chartInput:CANVAS_CAPTION generation:self.generation pointer:0 x:0 y:0] < 0)
            [self close];
    }
    if (_opened && !_host.base) {
        if (_host.apply_editors && !_observingKeyboard) {
            _observingKeyboard = YES;
            for (NSNotificationName name in @[UIKeyboardWillChangeFrameNotification, UIKeyboardDidChangeFrameNotification])
                [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardGeometryChanged:)
                                                           name:name object:nil];
        }
        [self.view setNeedsLayout];
        [self.view layoutIfNeeded];
        [self flush];
    }
}

- (BOOL)sendButton:(BasisEvent)kind generation:(uint32_t)generation
               tag:(uint32_t)tag sequence:(uint32_t)sequence {
    if (!_opened || (kind != BASIS_PRESS && kind != BASIS_CANCEL) ||
        !basis_send_tagged(&_host, generation, sequence ?: _host.sequence + 1, tag, kind, NULL, 0)) return NO;
    [self schedule];
    return YES;
}

- (BOOL)send:(BasisEvent)kind caption:(NSString *)text {
    if (!_opened || text.length > 64) return NO;
    uint16_t chars[64];
    [text getCharacters:chars range:NSMakeRange(0, text.length)];
    if (!basis_send(&_host, kind, chars, (int32_t)text.length)) return NO;
    [self schedule];
    return YES;
}

- (void)tint { [self send:BASIS_TINT caption:nil]; }

- (BOOL)loadsSamplePicture { return YES; }

- (BOOL)flush {
    if (!_opened || _flushing) return NO;
    if (_host.apply_editors) { [self updateViewport]; [self updateAppearance]; }
    [_pending invalidate];
    _pending = nil;
    _flushing = YES;
    uint32_t baseline = _host.base;
    BOOL hadChart = _chart != nil;
    BOOL accepted = (!_editors || [_editors synchronize]) && basis_tick(&_host);
    _flushing = NO;
    if (_chartPage && _host.base != baseline) {
        [_chart refreshElements];
        [_board refreshElements];
        if (hadChart && !_chart) {
            _chartPage.scrollEnabled = [self stat:CANVAS_CAPTURES] == 0;
            [_board focusOperations];
        }
    }
    [self updateAppearance];
    [self collect];
#if BASIS_ARTICLE
    // Only a confirmed first row can own the sample image. A cancelled
    // offscreen decode can restart on a new binding or a new scene.
    if (accepted && _host.rich_title && self.loadsSamplePicture && !_shownImage && !_stagedImage &&
        _host.editors.count && _host.editors.rows[0].key == 1) {
        int32_t tag = _host.editors.rows[0].tag;
        if (tag != _requestedTag) {
            NSURL *url = [NSBundle.mainBundle URLForResource:@"Article" withExtension:@"png"];
            NSData *data = url ? [NSData dataWithContentsOfURL:url] : nil;
            if ([self loadPicture:data ?: NSData.data request:tag]) _requestedTag = tag;
        }
    }
#endif
    if (!accepted) [self schedule];
    return accepted;
}

- (BOOL)close {
    if (!_opened || _flushing) return NO;
    BOOL clean = basis_close(&_host);
    if (_host.generation) return NO;
    return [self detach] && clean;
}
@end
