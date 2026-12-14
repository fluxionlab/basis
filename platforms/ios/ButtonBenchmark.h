// Only compiled into the dedicated XCUITest build.
#import <mach/mach.h>
#import <malloc/malloc.h>
#import <sys/resource.h>

static double benchmarkMain;
static double uptime(void) { return NSProcessInfo.processInfo.systemUptime; }
static NSNumber *micros(double seconds) { return @(llround(seconds * 1e6)); }

static NSNumber *resident(void) {
    mach_task_basic_info_data_t info;
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), MACH_TASK_BASIC_INFO, (task_info_t)&info, &count) != KERN_SUCCESS)
        abort();
    return @(info.resident_size);
}

// Observe the ordinary control action and the scheduled flush at their boundaries.
@interface TimedCounter : CounterController
@property(nonatomic) double input, updateStart, updateEnd;
@end
@implementation TimedCounter
- (BOOL)sendButton:(BasisEvent)kind generation:(uint32_t)generation
               tag:(uint32_t)tag sequence:(uint32_t)sequence {
    if (kind == BASIS_PRESS) _input = uptime();
    return [super sendButton:kind generation:generation tag:tag sequence:sequence];
}
- (BOOL)flush {
    if (_input) _updateStart = uptime();
    BOOL ok = [super flush];
    if (_input) _updateEnd = uptime();
    return ok;
}
@end

@interface TimedLabel : UILabel
@property(nonatomic) NSUInteger layouts, measures, draws;
@end
@implementation TimedLabel
- (void)layoutSubviews { [super layoutSubviews]; ++_layouts; }
- (CGSize)sizeThatFits:(CGSize)size { ++_measures; return [super sizeThatFits:size]; }
- (void)drawTextInRect:(CGRect)rect { [super drawTextInRect:rect]; ++_draws; }
@end

// Independent UIKit implementation. No bridge, layout engine or shared state.
@interface UIKitCounter : UIViewController
@property(nonatomic) TimedLabel *label;
@property(nonatomic) UIButton *button;
@property(nonatomic) NSInteger value;
@property(nonatomic) double input, updateStart, updateEnd;
@end
@implementation UIKitCounter
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.whiteColor;
    _label = [TimedLabel new];
    _label.font = [UIFont systemFontOfSize:36];
    _label.textColor = UIColor.blackColor;
    _label.text = @"0";
    _button = [UIButton buttonWithType:UIButtonTypeSystem];
    [_button setTitle:@"Increment" forState:UIControlStateNormal];
    [_button addTarget:self action:@selector(increment) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_label];
    [self.view addSubview:_button];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize size = [_label sizeThatFits:self.view.bounds.size];
    CGFloat x = CGRectGetMidX(self.view.bounds);
    CGFloat top = CGRectGetMidY(self.view.bounds) - (size.height + 56) / 2;
    _label.frame = CGRectMake(x - size.width / 2, top, size.width, size.height);
    _button.frame = CGRectMake(x - 80, top + size.height, 160, 56);
}
- (void)increment {
    _input = _updateStart = uptime();
    _label.text = @(++_value).stringValue;
    [self.view setNeedsLayout];
    _updateEnd = uptime();
}
@end

// Every scene uses the same launch clock, active display intervals and
// post-detach heap observation. The child owns all scene-specific state.
@interface BenchmarkPage : UIViewController {
@protected
    CADisplayLink *_link;
    UIButton *_report;
    NSMutableDictionary *_record;
    NSMutableArray *_intervals;
    double _launch, _mount, _ready, _previous, _budget;
    NSUInteger _round;
}
- (UIViewController *)makePage:(BOOL)basis;
- (NSUInteger)retainedViews;
@end
@implementation BenchmarkPage
- (UIViewController *)makePage:(BOOL)basis { abort(); }
- (NSUInteger)retainedViews { abort(); }
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!_round) [self mount];
}

- (void)mount {
    [_report removeFromSuperview];
    _report = nil;
    _round++;
    _ready = _previous = 0;
    _intervals = [NSMutableArray array];
    NSProcessInfo *process = NSProcessInfo.processInfo;
    _launch = [process.environment[@"BENCH_START"] doubleValue];
    _mount = uptime();
    BOOL basis = [process.environment[@"BENCH_VARIANT"] isEqual:@"basis"];
    UIViewController *page = [self makePage:basis];
    [self addChildViewController:page];
    page.view.frame = self.view.bounds;
    [self.view addSubview:page.view];
    [page didMoveToParentViewController:self];
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(sample:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)observe:(CADisplayLink *)link active:(BOOL)input {
    if (_previous && (!_ready || input))
        [_intervals addObject:@[micros(link.timestamp - _previous), micros(_budget)]];
    _previous = link.timestamp;
    _budget = link.targetTimestamp - link.timestamp;
}

- (void)beginRecord:(NSString *)text basis:(BOOL)basis {
    UIScreen *screen = self.view.window.windowScene.screen;
    _record = [@{
        @"variant": basis ? @"basis" : @"native", @"platform": @"ios",
        @"system": UIDevice.currentDevice.systemVersion, @"hz": @(screen.maximumFramesPerSecond),
        @"kind": TARGET_OS_SIMULATOR ? @"simulator" : @"device", @"mode": @"Release",
        @"size": @[@(self.view.bounds.size.width), @(self.view.bounds.size.height), @(screen.scale)],
        @"start": text, @"mount_us": micros(_ready - _mount), @"round": @(_round),
        @"frames": _intervals
    } mutableCopy];
    if (_round == 1) {
        _record[@"cold_us"] = micros(benchmarkMain - _launch);
        _record[@"ready_us"] = micros(_ready - _launch);
    }
}

- (void)finishSample {
    malloc_statistics_t heap;
    malloc_zone_statistics(NULL, &heap);
    struct rusage usage;
    if (getrusage(RUSAGE_SELF, &usage)) abort();
    _record[@"peak_rss"] = @(usage.ru_maxrss);
    _record[@"heap"] = @(heap.size_in_use);
    _record[@"refs"] = @(self.retainedViews);
    NSData *json = [NSJSONSerialization dataWithJSONObject:_record options:0 error:nil];
    _record = nil;
    _intervals = nil;
    _report = [UIButton buttonWithType:UIButtonTypeSystem];
    _report.frame = CGRectInset(self.view.bounds, 40, 100);
    _report.accessibilityIdentifier = @"benchReport";
    _report.accessibilityValue = [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding];
    [_report setTitle:@"Repeat" forState:UIControlStateNormal];
    [_report addTarget:self action:@selector(mount) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_report];
}
@end

@interface ButtonBenchmark : BenchmarkPage
@end
@implementation ButtonBenchmark {
    TimedCounter *_basis;
    UIKitCounter *_native;
    __weak UIViewController *_old;
    __weak UIView *_oldLabel;
    __weak UIView *_oldButton;
    NSUInteger _initialDraws;
}

- (NSUInteger)retainedViews {
    return (_old != nil) + (_oldButton != nil) + (_oldLabel != nil);
}

- (UIViewController *)makePage:(BOOL)basis {
    if (basis) return (_basis = [TimedCounter new]);
    return (_native = [UIKitCounter new]);
}

- (void)sample:(CADisplayLink *)link {
    double now = uptime();
    double input = _basis ? _basis.input : _native.input;
    [self observe:link active:input != 0];
    UIButton *button = _basis ? _basis.button : _native.button;
    NSString *text = _basis ? _basis.label.paragraph.text : _native.label.text;
    NSUInteger draws = _basis ? _basis.label.draws : _native.label.draws;
    if (!_ready) {
        if (!draws || !button.window || !button.enabled || button.hidden) return;
        _ready = now;
        _initialDraws = draws;
        button.accessibilityIdentifier = @"benchReady";
        [self beginRecord:text basis:_basis != nil];
        return;
    }
    if (!input || draws <= _initialDraws || [text isEqual:@"0"]) return;
    double start = _basis ? _basis.updateStart : _native.updateStart;
    double end = _basis ? _basis.updateEnd : _native.updateEnd;
    _record[@"end"] = text;
    _record[@"draws"] = @(draws);
    _record[@"queue_us"] = micros(start - input);
    _record[@"update_us"] = micros(end - start);
    _record[@"paint_us"] = micros(now - end);
    _record[@"input_us"] = micros(now - input);
    _record[@"measures"] = @(_basis ? _basis.measured : _native.label.measures);
    _record[@"layouts"] = @(_basis ? _basis.label.layouts : _native.label.layouts);
    if (_basis) {
        NSMutableArray *stats = [NSMutableArray array];
        for (int i = 0; i < BASIS_STAT_COUNT; i++) [stats addObject:@([_basis stat:i])];
        _record[@"stats"] = stats;
    }
    [link invalidate];
    _link = nil;
    _oldButton = button;
    _oldLabel = _basis ? (UIView *)_basis.label : _native.label;
    _old = _basis ?: (UIViewController *)_native;
    NSNumber *before = resident();
    double release = uptime();
    [_old willMoveToParentViewController:nil];
    [_old.view removeFromSuperview];
    [_old removeFromParentViewController];
    if (_basis && (![_basis close] || _basis.scheduled || _basis.paragraphs.count ||
                   _basis.freed != _basis.measured || _basis.generation)) abort();
    _basis = nil;
    _native = nil;
    _record[@"release_us"] = micros(uptime() - release);
    _record[@"release_rss"] = @[before, resident()];
    // Check after the pool drains. The old host receives no more ticks.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 3), dispatch_get_main_queue(), ^{
        [self finishSample];
    });
}

@end
