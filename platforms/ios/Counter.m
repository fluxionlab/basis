#import "Counter.h"
#include "basis.h"

@implementation Paragraph
- (instancetype)initWithText:(NSString *)text size:(CGFloat)size {
    if ((self = [super init])) {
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

@implementation CounterController {
    BasisHost _host;
    NSMutableDictionary<NSNumber *, Paragraph *> *_pool;
    CADisplayLink *_pending;
    BOOL _opened;
    BOOL _badRelease;
    Paragraph *_title;
}

- (NSDictionary *)paragraphs { return _pool; }
- (int)stat:(int)field { return _opened ? basis_stat(_host.instance, field) : -1; }
- (NSUInteger)commits { return _host.base; }
- (BOOL)scheduled { return _pending != nil; }

static BasisShape measure(void *context, const uint16_t *chars, int32_t length, double size) {
    CounterController *owner = (__bridge CounterController *)context;
    if (owner->_measured == INT32_MAX) return (BasisShape){0};
    NSString *text = [[NSString alloc] initWithCharacters:chars length:(NSUInteger)length];
    Paragraph *p = [[Paragraph alloc] initWithText:text size:size];
    int32_t token = (int32_t)++owner->_measured;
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
    Paragraph *next = owner->_pool[@(batch->views[BASIS_LABEL].paragraph)];
    if ((batch->changed & (1u << BASIS_LABEL)) && !next) return 0;
    Paragraph *title = batch->shared ? (next ?: owner.label.paragraph) : nil;
    if (batch->shared && !title) return 0;
    if (!owner->_column) {
        owner->_column = [[UIView alloc] init];
        [owner.view addSubview:owner->_column];
    }
    if (batch->label && !owner->_label) {
        owner->_label = [[CounterLabel alloc] init];
        owner->_label.backgroundColor = UIColor.whiteColor;
        owner->_label.isAccessibilityElement = YES;
        [owner->_column addSubview:owner->_label];
    }
    if (batch->button_tag && !owner->_button) {
        owner->_button = [UIButton buttonWithType:UIButtonTypeSystem];
        [owner->_button setTitle:@"Increment" forState:UIControlStateNormal];
        [owner->_button addTarget:owner action:@selector(press) forControlEvents:UIControlEventTouchUpInside];
        [owner->_button addTarget:owner action:@selector(cancel) forControlEvents:UIControlEventTouchCancel];
        [owner->_column addSubview:owner->_button];
    }
    if (batch->structure || !owner->_host.base) {
        owner.button.hidden = batch->hidden;
        owner.button.tag = batch->button_tag;
        if (batch->button_tag && batch->label) {
            UIView *last = batch->reverse ? (UIView *)owner.label : owner.button;
            if (owner.column.subviews.lastObject != last) [owner.column bringSubviewToFront:last];
        }
    }
    if (title != owner->_title) {
        owner->_title = title;
        [owner.button setTitle:(title.text ?: @"Increment") forState:UIControlStateNormal];
    }
    if (batch->changed & (1u << BASIS_COLUMN)) {
        owner.column.frame = rect(batch->views[BASIS_COLUMN]);
        owner->_frameWrites++;
    }
    if (next) {
        owner.label.paragraph = next;
        owner.label.accessibilityLabel = next.text;
        owner.label.frame = rect(batch->views[BASIS_LABEL]);
        owner->_frameWrites++;
        [owner.label setNeedsDisplay];
    }
    if (batch->changed & (1u << BASIS_BUTTON)) {
        owner.button.frame = rect(batch->views[BASIS_BUTTON]);
        owner->_frameWrites++;
    }
    if (batch->ink_changed) {
        owner.label.tinted = batch->tinted;
        owner->_inkWrites++;
        [owner.label setNeedsDisplay];
    }
    if (!batch->button_tag && owner->_button) {
        [owner.button removeTarget:owner action:NULL forControlEvents:UIControlEventAllEvents];
        [owner.button removeFromSuperview];
        owner->_button = nil;
    }
    if (!batch->label && owner->_label) {
        [owner.label removeFromSuperview];
        owner.label.paragraph = nil;
        owner->_label = nil;
    }
    return 1;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_opened) return;
    self.view.backgroundColor = UIColor.whiteColor;
    _pool = [NSMutableDictionary dictionary];
    _host = (BasisHost){.context = (__bridge void *)self, .measure = measure, .release = retire, .apply = apply};
    CGSize size = self.view.bounds.size;
    _opened = basis_open(&_host, size.width, size.height, self.view.traitCollection.displayScale);
    if (!_opened || ![self flush]) NSLog(@"Basis initial frame failed");
}

- (void)dispatchEvent:(BasisEvent)event {
    int accepted = event == BASIS_PRESS || event == BASIS_CANCEL
        ? basis_send_tagged(&_host, _host.generation, _host.sequence + 1,
                            (uint32_t)_button.tag, event, NULL, 0)
        : basis_send(&_host, event, NULL, 0);
    if (!accepted || _pending) return;
    FrameTarget *target = [[FrameTarget alloc] init];
    target.controller = self;
    _pending = [CADisplayLink displayLinkWithTarget:target selector:@selector(tick:)];
    [_pending addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)press { [self dispatchEvent:BASIS_PRESS]; }
- (void)cancel { [self dispatchEvent:BASIS_CANCEL]; }
- (void)tint { [self dispatchEvent:BASIS_TINT]; }

- (BOOL)flush {
    [_pending invalidate];
    _pending = nil;
    return basis_tick(&_host);
}

- (BOOL)close {
    [_pending invalidate];
    _pending = nil;
    if (!_opened) return NO;
    BOOL clean = basis_close(&_host);
    _opened = NO;
    [_button removeTarget:self action:@selector(press) forControlEvents:UIControlEventTouchUpInside];
    [_button removeTarget:self action:@selector(cancel) forControlEvents:UIControlEventTouchCancel];
    [_column removeFromSuperview];
    [_label removeFromSuperview];
    [_button removeFromSuperview];
    _label.paragraph = nil;
    _title = nil;
    _column = nil;
    _label = nil;
    _button = nil;
    return clean && !_badRelease && !_pool.count && _measured == _retired;
}
@end
