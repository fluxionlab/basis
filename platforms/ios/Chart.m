#import "Counter.h"

@interface ChartElement : UIAccessibilityElement
@property(nonatomic, weak) CounterController *controller;
@property(nonatomic) int tag, item;
@property(nonatomic) uint32_t generation;
@end

@implementation ChartElement

- (BOOL)apply:(CanvasInput)kind x:(int)x y:(int)y {
    Chart *owner = self.accessibilityContainer;
    CounterController *host = self.controller;
    if (!host || ![owner.accessibilityElements containsObject:self]) return NO;
    int flags = self.tag == CANVAS_CHART ?
        [host chartInput:kind generation:self.generation pointer:self.item x:x y:y] :
        [host boardInput:kind generation:self.generation pointer:self.item x:x y:y];
    return flags == CANVAS_CONSUMED;
}

- (void)accessibilityIncrement {
    if (self.tag == CANVAS_CHART) [self apply:CANVAS_ADJUST x:0 y:16];
}
- (void)accessibilityDecrement {
    if (self.tag == CANVAS_CHART) [self apply:CANVAS_ADJUST x:0 y:-16];
}
- (BOOL)accessibilityActivate {
    return self.tag == CANVAS_BOARD && !self.item && [self apply:CANVAS_RED x:0 y:0];
}
@end

// Keep element identity while moving it. An old accessibility reference
// cannot act on a later insertion of the same tool.
static NSArray *shapeActions(ChartElement *element) {
    __weak ChartElement *item = element;
    return @[
        [[UIAccessibilityCustomAction alloc] initWithName:@"向右移动" actionHandler:^BOOL(UIAccessibilityCustomAction *a) {
            return [item apply:CANVAS_ADJUST x:8 y:0];
        }],
        [[UIAccessibilityCustomAction alloc] initWithName:@"向左移动" actionHandler:^BOOL(UIAccessibilityCustomAction *a) {
            return [item apply:CANVAS_ADJUST x:-8 y:0];
        }],
        [[UIAccessibilityCustomAction alloc] initWithName:@"向上移动" actionHandler:^BOOL(UIAccessibilityCustomAction *a) {
            return [item apply:CANVAS_ADJUST x:0 y:-8];
        }],
        [[UIAccessibilityCustomAction alloc] initWithName:@"向下移动" actionHandler:^BOOL(UIAccessibilityCustomAction *a) {
            return [item apply:CANVAS_ADJUST x:0 y:8];
        }],
        [[UIAccessibilityCustomAction alloc] initWithName:@"删除" actionHandler:^BOOL(UIAccessibilityCustomAction *a) {
            return [item apply:CANVAS_ERASE x:0 y:0];
        }]
    ];
}

@implementation Chart {
    __weak CounterController *_controller;
    uint32_t _generation;
    CGContextRef _pixels;
    CGImageRef _staged;
    int _tag;
    NSMapTable<UITouch *, NSNumber *> *_contactsByTouch;
    int _nextPointer;
}

- (instancetype)initWithController:(CounterController *)controller tag:(int)tag {
    if ((self = [super initWithFrame:CGRectZero])) {
        _controller = controller;
        _tag = tag;
        _generation = controller.generation;
        _contactsByTouch = NSMapTable.weakToStrongObjectsMapTable;
        self.multipleTouchEnabled = YES;
        self.isAccessibilityElement = NO;
        self.accessibilityIdentifier = tag == CANVAS_CHART ? @"chart" : @"board";
        self.accessibilityLabel = tag == CANVAS_CHART ? @"图表" : @"白板";
        if (tag == CANVAS_BOARD) {
            self.layer.borderWidth = 1;
            self.layer.borderColor = UIColor.separatorColor.CGColor;
        }
    }
    return self;
}

- (void)refreshElements {
    CounterController *host = _controller;
    if (!host || host.generation != _generation) return;
    NSMutableArray *elements = [NSMutableArray array];
    for (int key = _tag == CANVAS_CHART ? 1 : 0; key <= 2; key++) {
        CGRect frame;
        NSString *label, *value = nil, *identifier;
        if (_tag == CANVAS_CHART) {
            int y = [host stat:key == 1 ? CANVAS_VALUE : CANVAS_Q];
            frame = CGRectMake(key == 1 ? 52 : 180, y - 12, 24, 24);
            identifier = key == 1 ? @"P" : @"Q";
            label = [@"标记 " stringByAppendingString:identifier];
            value = [@(y) stringValue];
        } else if (!key) {
            frame = CGRectMake(0, 0, 256, 40);
            identifier = @"B";
            label = @"白板操作区";
        } else {
            int field = key == 1 ? CANVAS_RED_X : CANVAS_BLUE_X;
            int x = [host stat:field];
            if (x < 0) continue;
            int y = [host stat:field+1];
            frame = CGRectMake(x, y, 48, 48);
            identifier = key == 1 ? @"R" : @"Blue";
            label = key == 1 ? @"红色方块" : @"蓝色方块";
            value = [NSString stringWithFormat:@"%d, %d", x, y];
        }
        ChartElement *element = nil;
        for (ChartElement *old in self.accessibilityElements)
            if (old.item == key) element = old;
        if (!element) {
            element = [[ChartElement alloc] initWithAccessibilityContainer:self];
            element.controller = host;
            element.generation = _generation;
            element.tag = _tag;
            element.item = key;
            element.accessibilityIdentifier = identifier;
            element.accessibilityLabel = label;
            if (_tag == CANVAS_CHART) {
                element.accessibilityTraits = UIAccessibilityTraitAdjustable;
            } else if (!key) {
                element.accessibilityTraits = UIAccessibilityTraitButton;
                element.accessibilityHint = @"轻点两下添加红块";
            } else {
                element.accessibilityCustomActions = shapeActions(element);
            }
        }
        element.accessibilityValue = value;
        element.accessibilityFrameInContainerSpace = CGRectApplyAffineTransform(frame,
            CGAffineTransformMakeScale(self.bounds.size.width/256, self.bounds.size.height/160));
        [elements addObject:element];
    }
    if ([elements isEqualToArray:self.accessibilityElements]) return;
    BOOL removed = NO;
    for (ChartElement *old in self.accessibilityElements) {
        if (![elements containsObject:old]) {
            removed = YES;
            old.controller = nil;
            old.isAccessibilityElement = NO;
        }
    }
    self.accessibilityElements = elements;
    if (removed) [self focusOperations];
}

- (void)focusOperations {
    [_controller announceCanvasElement:self.accessibilityElements.firstObject];
}

- (void)dealloc {
    if (_pixels) CGContextRelease(_pixels);
    if (_staged) CGImageRelease(_staged);
}
- (void)discardBacking {
    if (_pixels) CGContextRelease(_pixels);
    if (_staged) CGImageRelease(_staged);
    _pixels = NULL;
    _staged = NULL;
}
- (BOOL)hasBacking { return _pixels != NULL; }
- (NSUInteger)contacts { return _contactsByTouch.count; }
- (void)layoutSubviews { [super layoutSubviews]; _layouts++; }
- (CGSize)sizeThatFits:(CGSize)size { _measures++; return [super sizeThatFits:size]; }
- (CGSize)intrinsicContentSize { _measures++; return [super intrinsicContentSize]; }

// Resolve both edges on the same pixel grid. Unions are a single nonzero
// winding clip, including where multiple dirty rectangles overlap.
static CGRect physical(CanvasRect r, double sx, double sy) {
    double x = round(r.x * sx), y = round(r.y * sy);
    return CGRectMake(x, y, round((r.x + r.width) * sx) - x, round((r.y + r.height) * sy) - y);
}

- (BOOL)stage:(const CanvasSurface *)b {
    if (b->tag != _tag || _staged) return NO;
    Paragraph *line = b->paragraph ? _controller.canvasCandidate : nil;
    if (b->paragraph && (!line || line.token != b->paragraph)) return NO;
    CanvasRect r = b->frame;
    CGRect box = physical(r, b->scale, b->scale);
    if (box.size.width < 1 || box.size.height < 1 || box.size.width > 16384 || box.size.height > 10240)
        return NO;
    size_t w = box.size.width, h = box.size.height;
    BOOL resize = !_pixels || CGBitmapContextGetWidth(_pixels) != w || CGBitmapContextGetHeight(_pixels) != h;
    if (resize) {
        if (b->damage_count != 1 || b->damage[0].width != 256 || b->damage[0].height != 160) return NO;
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef next = CGBitmapContextCreate(NULL, w, h, 8, w*4, space,
                                                 kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(space);
        if (!next) return NO;
        if (_pixels) CGContextRelease(_pixels);
        _pixels = next;
        CGContextTranslateCTM(_pixels, 0, h);
        CGContextScaleCTM(_pixels, 1, -1);
    }
    double sx = w/256., sy = h/160.;
    CGContextSaveGState(_pixels);
    CGContextBeginPath(_pixels);
    for (int i = 0; i < b->damage_count; i++)
        CGContextAddRect(_pixels, physical(b->damage[i], sx, sy));
    CGContextClip(_pixels);
    CGContextClearRect(_pixels, CGRectMake(0, 0, w, h));
    for (int i = 0; i < b->fill_count; i++) {
        CanvasFill fill = b->fills[i];
        uint32_t v = fill.rgba;
        CGContextSetRGBFillColor(_pixels, (v >> 24)/255., ((v >> 16)&255)/255.,
                                 ((v >> 8)&255)/255., (v&255)/255.);
        CGContextFillRect(_pixels, physical(fill.rect, sx, sy));
    }
    if (line) {
        CGContextSetRGBFillColor(_pixels, 0, 0, 0, 1);
        CGContextSetTextMatrix(_pixels, CGAffineTransformIdentity);
        CGContextTranslateCTM(_pixels, b->ink.x * sx, (b->ink.y + line.baseline) * sy);
        CGContextScaleCTM(_pixels, sx, -sy);
        CGContextSetTextPosition(_pixels, 0, 0);
        CTLineDraw(line.line, _pixels);
        _textDraws++;
    }
    CGContextRestoreGState(_pixels);
    _staged = CGBitmapContextCreateImage(_pixels);
    return _staged != NULL;
}

- (void)publish:(const CanvasSurface *)b {
    CanvasRect r = b->frame;
    CGRect frame = CGRectMake(r.x, r.y, r.width, r.height);
    if (!CGRectEqualToRect(frame, self.frame)) self.frame = frame;
    self.layer.contentsScale = b->scale;
    self.layer.contents = (__bridge id)_staged;
    CGImageRelease(_staged);
    _staged = NULL;
    _presentations++;
}

- (int)route:(CanvasInput)kind pointer:(int)pointer local:(CGPoint)point {
    CounterController *owner = _controller;
    if (!owner || !self.layer.contents) return -1;
    int flags = _tag == CANVAS_BOARD ?
        [owner boardInput:kind generation:_generation pointer:pointer
                        x:point.x * 256 / self.bounds.size.width
                        y:point.y * 160 / self.bounds.size.height] :
        [owner chartInput:kind generation:_generation pointer:pointer
                               x:point.x * 256 / self.bounds.size.width
                               y:point.y * 160 / self.bounds.size.height];
    if (flags >= 0) {
        UIScrollView *page = (UIScrollView *)self.superview;
        BOOL enabled = !(flags & CANVAS_PREVENT_PARENT);
        if (enabled != page.scrollEnabled) page.scrollEnabled = enabled;
    }
    return flags;
}

- (void)dispatch:(NSSet<UITouch *> *)touches kind:(CanvasInput)kind {
    for (UITouch *touch in touches) {
        NSNumber *pointer = [_contactsByTouch objectForKey:touch];
        if (kind == CANVAS_DOWN) {
            // Reject duplicate begins without discarding the live binding.
            if (pointer) continue;
            if (_nextPointer == INT32_MAX) _nextPointer = 0;
            pointer = @(++_nextPointer);
            [_contactsByTouch setObject:pointer forKey:touch];
        }
        if (!pointer) continue;
        int flags = [self route:kind pointer:pointer.intValue local:[touch locationInView:self]];
        if (kind == CANVAS_UP || kind == CANVAS_CANCEL || flags < 0)
            [_contactsByTouch removeObjectForKey:touch];
    }
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event { [self dispatch:touches kind:CANVAS_DOWN]; }
- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event { [self dispatch:touches kind:CANVAS_MOVE]; }
- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event { [self dispatch:touches kind:CANVAS_UP]; }
- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event { [self dispatch:touches kind:CANVAS_CANCEL]; }

- (void)detach {
    _controller = nil;
    for (ChartElement *element in self.accessibilityElements) {
        element.controller = nil;
        element.isAccessibilityElement = NO;
    }
    self.accessibilityElements = @[];
    [_contactsByTouch removeAllObjects];

    [self removeFromSuperview];
    self.layer.contents = nil;
    [self discardBacking];
}
@end
