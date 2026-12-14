// Dedicated benchmark only. The two pages share clocks but no marker state.
@interface DragTrace : NSObject
@property(nonatomic) double began, input, start, end;
@property(nonatomic) NSUInteger moves, ups;
@end
@implementation DragTrace
- (void)event:(CanvasInput)kind time:(double)time {
    if (kind == CANVAS_DOWN && !_began) _began = time;
    else if (kind == CANVAS_MOVE && _began) {
        if (!_input) _input = time;
        _moves++;
    } else if (kind == CANVAS_UP && _began) _ups++;
    else {
        NSLog(@"DragTrace unexpected event kind=%d began=%.6f moves=%lu ups=%lu",
              kind, _began, (unsigned long)_moves, (unsigned long)_ups);
        abort();
    }
}
@end

@interface TimedCanvas : CounterController
@property(nonatomic) DragTrace *trace;
@property(nonatomic) NSMutableArray *batches;
@end
@implementation TimedCanvas
- (int)chartInput:(CanvasInput)kind generation:(uint32_t)generation pointer:(int)pointer
                x:(double)x y:(double)y {
    double time = uptime();
    int flags = [super chartInput:kind generation:generation pointer:pointer x:x y:y];
    if (kind != CANVAS_CAPTION) {
        if (flags != (kind == CANVAS_UP ? 1 : 7)) abort();
        [_trace event:kind time:time];
    }
    return flags;
}
- (BOOL)flush {
    NSUInteger draws = self.chart.presentations;
    double start = uptime();
    BOOL ok = [super flush];
    double end = uptime();
    if (!ok) abort();
    if (_trace.input && !_trace.end && self.chart.presentations > draws) {
        _trace.start = start;
        _trace.end = end;
    }
    [_batches addObject:@[@([self stat:BASIS_COMMANDS]), @([self stat:BASIS_BYTES]),
                          @([self stat:BASIS_COMMITS])]];
    return ok;
}
@end

// Plain UIKit redraw of the complete chart. The board is empty for this load.
@interface DragChart : UIView
@property(nonatomic) DragTrace *trace;
@property(nonatomic) NSUInteger layouts, measures, draws;
@property(nonatomic) CGFloat p;
@end
@implementation DragChart
- (void)layoutSubviews { [super layoutSubviews]; _layouts++; }
- (CGSize)sizeThatFits:(CGSize)size { _measures++; return [super sizeThatFits:size]; }
- (CGSize)intrinsicContentSize { _measures++; return [super intrinsicContentSize]; }
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _p = 80;
        NSMutableArray *elements = [NSMutableArray array];
        for (NSString *name in @[@"P",@"Q"]) {
            UIAccessibilityElement *item = [[UIAccessibilityElement alloc] initWithAccessibilityContainer:self];
            item.accessibilityIdentifier = name;
            item.accessibilityLabel = [@"标记 " stringByAppendingString:name];
            item.accessibilityValue = @"80";
            item.accessibilityFrameInContainerSpace = CGRectMake(elements.count ? 180 : 52, 68, 24, 24);
            [elements addObject:item];
        }
        self.accessibilityElements = elements;
    }
    return self;
}
- (void)drawRect:(CGRect)rect {
    double start = uptime();
    [[UIColor colorWithRed:234/255. green:241/255. blue:250/255. alpha:1] setFill];
    UIRectFill(self.bounds);
    for (int x = 64; x <= 192; x += 128) {
        [[UIColor colorWithRed:147/255. green:171/255. blue:201/255. alpha:1] setFill];
        UIRectFill(CGRectMake(x-2, 8, 4, 144));
        [[UIColor colorWithRed:23/255. green:104/255. blue:234/255. alpha:1] setFill];
        UIRectFill(CGRectMake(x-12, (x == 64 ? _p : 80)-12, 24, 24));
    }
    [@"甲" drawAtPoint:CGPointMake(112,16) withAttributes:@{NSFontAttributeName:[UIFont systemFontOfSize:16]}];
    UIAccessibilityElement *p = self.accessibilityElements.firstObject;
    p.accessibilityFrameInContainerSpace = CGRectMake(52, _p-12, 24, 24);
    p.accessibilityValue = @((int)_p).stringValue;
    _draws++;
    if (_trace.input && !_trace.end) {
        _trace.start = start;
        _trace.end = uptime();
    }
}
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [_trace event:CANVAS_DOWN time:uptime()];
    if (!CGRectContainsPoint(CGRectMake(52, _p-12, 24, 24), [touches.anyObject locationInView:self])) abort();
    ((UIScrollView *)self.superview).scrollEnabled = NO;
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [_trace event:CANVAS_MOVE time:uptime()];
    _p = MAX(12, MIN(148, [touches.anyObject locationInView:self].y));
    [self setNeedsDisplay];
}
- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    [_trace event:CANVAS_UP time:uptime()];
    ((UIScrollView *)self.superview).scrollEnabled = YES;
}
@end

@interface UIKitCanvas : UIViewController
@property(nonatomic) UIScrollView *page;
@property(nonatomic) DragChart *chart;
@property(nonatomic) UIView *board;
@property(nonatomic) UILabel *caption;
@end
@implementation UIKitCanvas
- (void)viewDidLoad {
    [super viewDidLoad];
    CGFloat width = self.view.bounds.size.width, x = (width - 256)/2;
    _page = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _page.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _page.delaysContentTouches = NO;
    _page.backgroundColor = UIColor.whiteColor;
    _page.contentSize = CGSizeMake(width, MAX(640, self.view.bounds.size.height+64));
    [self.view addSubview:_page];
    _chart = [[DragChart alloc] initWithFrame:CGRectMake(x,48,256,160)];
    [_page addSubview:_chart];
    UIStackView *tools = [[UIStackView alloc] initWithFrame:CGRectMake(x,236,256,48)];
    tools.distribution = UIStackViewDistributionFillEqually;
    for (NSString *title in @[@"底图", @"红块", @"蓝块", @"撤销"]) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        [button setTitle:title forState:UIControlStateNormal];
        [tools addArrangedSubview:button];
    }
    [_page addSubview:tools];
    _board = [[UIView alloc] initWithFrame:CGRectMake(x,304,256,160)];
    _board.layer.borderWidth = 1;
    _board.layer.borderColor = UIColor.separatorColor.CGColor;
    [_page addSubview:_board];
    _caption = [[UILabel alloc] initWithFrame:CGRectMake(16,488,32,32)];
    _caption.text = @"甲";
    _caption.font = [UIFont systemFontOfSize:16];
    [_page addSubview:_caption];
}
@end

@interface CanvasBenchmark : BenchmarkPage
@end
@implementation CanvasBenchmark {
    TimedCanvas *_basis;
    UIKitCanvas *_native;
    DragTrace *_trace;
    __weak UIViewController *_page;
    __weak UIView *_chart;
    __weak UIView *_board;
    __weak UIView *_label;
    NSUInteger _leg;
}
- (NSUInteger)retainedViews {
    return (_page != nil) + (_chart != nil) + (_board != nil) + (_label != nil);
}
- (UIViewController *)makePage:(BOOL)basis {
    _leg = 0;
    _trace = [DragTrace new];
    if (basis) {
        _basis = [TimedCanvas new];
        _basis.trace = _trace;
        _basis.batches = [NSMutableArray array];
        return _page = _basis;
    }
    _native = [UIKitCanvas new];
    [_native loadViewIfNeeded];
    _native.chart.trace = _trace;
    return _page = _native;
}
- (void)sample:(CADisplayLink *)link {
    double now = uptime();
    [self observe:link active:_trace.began != 0];
    UIScrollView *page = _basis ? _basis.chartPage : _native.page;
    UIView *chart = _basis ? (UIView *)_basis.chart : _native.chart;
    NSUInteger draws = _basis ? _basis.chart.presentations : _native.chart.draws;
    NSString *p = [chart.accessibilityElements.firstObject accessibilityValue];
    NSString *q = [chart.accessibilityElements.lastObject accessibilityValue];
    if (!_ready) {
        if (!draws || !chart.window || !page.scrollEnabled) return;
        _chart = chart;
        _board = _basis ? (UIView *)_basis.board : _native.board;
        _label = _basis ? (UIView *)_basis.label : _native.caption;
        if (!_board.window || !_label.window || ![q isEqual:@"80"]) abort();
        _ready = now;
        [self beginRecord:p basis:_basis != nil];
        CGRect box = chart.frame;
        _record[@"chart"] = @[@(box.origin.x),@(box.origin.y),@(box.size.width),@(box.size.height)];
        page.accessibilityIdentifier = @"benchReady";
        return;
    }
    if (_trace.end && !_record[@"input_us"]) {
        _record[@"queue_us"] = micros(_trace.start - _trace.input);
        _record[@"update_us"] = micros(_trace.end - _trace.start);
        _record[@"paint_us"] = micros(now - _trace.end);
        _record[@"input_us"] = micros(now - _trace.input);
    }
    if (_trace.ups <= _leg || _basis.scheduled) return;
    if (!page.scrollEnabled || page.contentOffset.y || _basis.chart.contacts ||
        ![q isEqual:@"80"] || !_trace.moves || _trace.ups != _leg+1) {
        NSLog(@"CanvasBenchmark leg=%lu invalid state scrollEnabled=%d y=%.2f contacts=%lu q=%@ moves=%lu ups=%lu",
              (unsigned long)_leg, page.scrollEnabled, page.contentOffset.y,
              (unsigned long)_basis.chart.contacts, q, (unsigned long)_trace.moves, (unsigned long)_trace.ups);
        abort();
    }
    _record[_leg ? @"return_us" : @"outbound_us"] = micros(now - _trace.began);
    _record[_leg ? @"return_moves" : @"outbound_moves"] = @(_trace.moves);
    if (!_leg++) {
        _record[@"turn"] = p;
        _trace.moves = _trace.began = 0;
        page.accessibilityIdentifier = @"benchReturn";
        return;
    }
    _record[@"end"] = p;
    _record[@"q"] = q;
    _record[@"ups"] = @(_trace.ups);
    _record[@"scroll"] = @(page.contentOffset.y);
    _record[@"draws"] = @(draws);
    _record[@"measures"] = @(_basis ? _basis.chart.measures : _native.chart.measures);
    _record[@"layouts"] = @(_basis ? _basis.chart.layouts : _native.chart.layouts);
    if (_basis) {
        _record[@"paragraphs"] = @(_basis.measured);
        _record[@"batches"] = _basis.batches;
        NSMutableArray *stats = [NSMutableArray array];
        for (int i = 0; i < CANVAS_STAT_COUNT; i++) [stats addObject:@([_basis stat:i])];
        _record[@"stats"] = stats;
    }
    [link invalidate];
    _link = nil;
    NSNumber *before = resident();
    double release = uptime();
    [_page willMoveToParentViewController:nil];
    [_page.view removeFromSuperview];
    [_page removeFromParentViewController];
    if (_basis && (![_basis close] || _basis.scheduled || _basis.paragraphs.count ||
                   _basis.graphReads != _basis.graphDrops || _basis.freed != _basis.measured ||
                   _basis.generation || _basis.chart || _basis.board || _basis.chartPage || _basis.label)) abort();
    _trace = nil;
    _basis = nil;
    _native = nil;
    _record[@"release_us"] = micros(uptime() - release);
    _record[@"release_rss"] = @[before, resident()];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 3), dispatch_get_main_queue(), ^{
        [self finishSample];
    });
}
@end
