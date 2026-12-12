#import "Counter.h"
#include "basis.h"

#ifndef BASIS_ROOT
#define BASIS_ROOT 1
#endif

@interface Paragraph ()
@property(nonatomic) NSInteger token, drawings;
@property(nonatomic) CGFloat size;
@end

@implementation Paragraph
- (instancetype)initWithText:(NSString *)text size:(CGFloat)size {
    if ((self = [super init])) {
        _size = size;
        _text = [text copy];
        NSDictionary *attrs = @{
            NSFontAttributeName: [UIFont systemFontOfSize:size],
            (__bridge NSString *)kCTForegroundColorFromContextAttributeName: @YES
        };
        NSAttributedString *run = [[NSAttributedString alloc] initWithString:text attributes:attrs];
        _line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)run);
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

@implementation CounterController {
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

- (uint32_t)generation { return _opened ? _host.generation : 0; }

// Layout retirement only removes a tree hold. Sweep after the outer tick
// returns, when its candidate and the previous presentation are no longer
// needed. In-flight readers can finish independently even after close.
- (void)collect {
    if (_flushing) return;
    for (NSNumber *token in _resources.allKeys) {
        Paragraph *p = _resources[token];
        if (!_pool[token] && p != _label.paragraph && p != _sharedTitle && !p.drawings) {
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

static BasisShape measure(void *context, const uint16_t *chars, int32_t length, double size) {
    CounterController *owner = (__bridge CounterController *)context;
    if (owner->_measured == INT32_MAX) return (BasisShape){0};
    NSString *text = [[NSString alloc] initWithCharacters:chars length:(NSUInteger)length];
    int32_t token = (int32_t)++owner->_measured;
    Paragraph *p = nil;
    for (NSNumber *key in owner->_resources) {
        Paragraph *held = owner->_resources[key];
        if (!owner->_pool[key] && held.size == size && [held.text isEqual:text]) {
            p = held;
            token = key.intValue;
            break;
        }
    }
    if (!p) {
        p = [[Paragraph alloc] initWithText:text size:size];
        p.token = token;
        owner->_resources[@(token)] = p;
    }
    owner->_pool[@(token)] = p;
    CGFloat descent = 0, leading = 0;
    double width = CTLineGetTypographicBounds(p.line, NULL, &descent, &leading);
    return (BasisShape){token, ceil(width), p.baseline + ceil(descent + leading), p.baseline};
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

static int applyEditors(void *context, const EditorBatch *batch) {
    CounterController *owner = (__bridge CounterController *)context;
    return [owner applyEditors:batch];
}

- (BOOL)applyEditors:(const EditorBatch *)batch {
    if (!_editors) {
        _editors = [EditorColumn new];
        __weak CounterController *owner = self;
        _editors.schedule = ^{ [owner schedule]; };
        _column = [_editors containerForWindow:batch->correct_offset];
        [self.view addSubview:_column];
    }
    if ([_editors apply:batch host:&_host]) return YES;
    [_editors detach];
    [_column removeFromSuperview];
    _editors = nil;
    _column = nil;
    return NO;
}

- (void)prepare {
    _pool = [NSMutableDictionary dictionary];
    _resources = [NSMutableDictionary dictionary];
    _host = (BasisHost){.context = (__bridge void *)self, .measure = measure, .release = retire,
                        .apply = BASIS_ROOT == 3 ? NULL : apply,
                        .apply_editors = BASIS_ROOT == 3 ? applyEditors : NULL};
}

- (BOOL)detach {
    [_pending invalidate];
    _pending = nil;
    _opened = NO;
    [_button removeTarget:_target action:NULL forControlEvents:UIControlEventAllEvents];
    _target = nil;
    if (_observingKeyboard) {
        [NSNotificationCenter.defaultCenter removeObserver:self name:UIKeyboardWillChangeFrameNotification object:nil];
        [NSNotificationCenter.defaultCenter removeObserver:self name:UIKeyboardDidChangeFrameNotification object:nil];
        _observingKeyboard = NO;
    }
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
    return !_badRelease && !_pool.count && _measured == _retired;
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

- (void)updateViewport {
    if (!_opened) return;
    CGSize size = self.view.bounds.size;
    CGFloat scale = self.view.traitCollection.displayScale;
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
        [self schedule];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self updateViewport];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    self.view.backgroundColor = UIColor.whiteColor;
    if (!_pool) {
        [self prepare];
        _viewport = self.view.bounds.size;
        _scale = self.view.traitCollection.displayScale;
        _opened = basis_open(&_host, _viewport.width, _viewport.height, _scale);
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

- (BOOL)flush {
    if (!_opened || _flushing) return NO;
    if (_host.apply_editors) [self updateViewport];
    [_pending invalidate];
    _pending = nil;
    _flushing = YES;
    BOOL accepted = (!_editors || [_editors synchronize]) && basis_tick(&_host);
    _flushing = NO;
    [self collect];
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
