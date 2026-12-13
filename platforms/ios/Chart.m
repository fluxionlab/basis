#import "Counter.h"

@implementation Chart {
    __weak CounterController *_controller;
    uint32_t _generation;
    CGContextRef _pixels;
    NSMapTable<UITouch *, NSNumber *> *_contactsByTouch;
    int _nextPointer;
}

- (instancetype)initWithController:(CounterController *)controller {
    if ((self = [super initWithFrame:CGRectZero])) {
        _controller = controller;
        _generation = controller.generation;
        _contactsByTouch = NSMapTable.weakToStrongObjectsMapTable;
        self.multipleTouchEnabled = YES;
        self.isAccessibilityElement = YES;
        self.accessibilityIdentifier = @"chart";
        self.accessibilityLabel = @"图表";
    }
    return self;
}

- (void)dealloc { if (_pixels) CGContextRelease(_pixels); }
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

- (BOOL)present:(const CanvasBatch *)b {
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
    CGContextRestoreGState(_pixels);
    CGImageRef image = CGBitmapContextCreateImage(_pixels);
    if (!image) return NO;
    CGRect frame = CGRectMake(r.x, r.y, r.width, r.height);
    if (!CGRectEqualToRect(frame, self.frame)) self.frame = frame;
    self.layer.contentsScale = b->scale;
    self.layer.contents = (__bridge id)image;
    CGImageRelease(image);
    _presentations++;
    return YES;
}

- (int)route:(CanvasInput)kind pointer:(int)pointer local:(CGPoint)point {
    CounterController *owner = _controller;
    if (!owner || !_pixels) return -1;
    int flags = [owner chartInput:kind generation:_generation pointer:pointer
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
        if (kind == CANVAS_DOWN && !pointer) {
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
    [_contactsByTouch removeAllObjects];
    ((UIScrollView *)self.superview).scrollEnabled = YES;
    [self removeFromSuperview];
    self.layer.contents = nil;
    if (_pixels) CGContextRelease(_pixels);
    _pixels = NULL;
}
@end
