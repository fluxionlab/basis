// Test-only observation. Both variants use the same XCUITest taps, key and edge drags.
#import <CoreHaptics/CoreHaptics.h>

@interface TimedArticle : CounterController
@property(nonatomic) double input, updateStart, updateEnd;
@property(nonatomic) NSMutableArray *batches;
@property(nonatomic) int initialRows;
@end
@implementation TimedArticle
- (BOOL)sendDocument:(EditorEvent)event {
    if (event == EDITOR_RELEASE) _input = uptime();
    return [super sendDocument:event];
}

- (BOOL)flush {
    BOOL opening = _input && !_updateStart;
    if (opening) _updateStart = uptime();
    BOOL ok = [super flush];
    if (opening) _updateEnd = uptime();
    if (!ok) abort();
    if (!_batches) {
        // EDITOR_INDEXED counts work, including subsequent image re-indexing.
        _initialRows = [self stat:EDITOR_INDEXED];
        _batches = [NSMutableArray array];
    }
    [_batches addObject:@[@([self stat:BASIS_COMMANDS]), @([self stat:BASIS_BYTES]),
                          @([self stat:BASIS_COMMITS])]];
    return ok;
}
@end

@interface ArticleField : UITextField
@property(nonatomic) NSUInteger layouts, measures;
@end
@implementation ArticleField
- (CGSize)intrinsicContentSize { _measures++; return [super intrinsicContentSize]; }
- (CGSize)sizeThatFits:(CGSize)size { _measures++; return [super sizeThatFits:size]; }
- (void)layoutSubviews { [super layoutSubviews]; _layouts++; }
@end

@interface ArticlePreview : UIButton
@property(nonatomic) NSUInteger layouts, measures;
@end
@implementation ArticlePreview
- (CGSize)intrinsicContentSize { _measures++; return [super intrinsicContentSize]; }
- (CGSize)sizeThatFits:(CGSize)size { _measures++; return [super sizeThatFits:size]; }
- (void)layoutSubviews { [super layoutSubviews]; _layouts++; }
@end

// Independent UIKit page. Materialize the 32 fixed rows in a native scroll view.
@interface UIKitArticle : UIViewController
@property(nonatomic) TimedLabel *heading;
@property(nonatomic) ArticlePreview *preview;
@property(nonatomic) UIScrollView *list;
@property(nonatomic) UIImageView *picture;
@property(nonatomic) NSMutableArray<ArticleField *> *fields;
@property(nonatomic) UIView *detail, *sheet;
@property(nonatomic) UIButton *back;
@property(nonatomic) UILabel *excerpt;
@property(nonatomic) UIScreenEdgePanGestureRecognizer *edge;
@property(nonatomic) double input, updateStart, updateEnd;
@property(nonatomic) NSUInteger opens, attempts, closes, feedback;
@end
@implementation UIKitArticle
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    _heading = [TimedLabel new];
    NSMutableAttributedString *title = [[NSMutableAttributedString alloc] initWithString:@"A中文🙂"
        attributes:@{NSFontAttributeName:[UIFont systemFontOfSize:16]}];
    [title addAttribute:NSFontAttributeName value:[UIFont boldSystemFontOfSize:18] range:NSMakeRange(1, 2)];
    _heading.attributedText = title;
    [self.view addSubview:_heading];
    _preview = [ArticlePreview buttonWithType:UIButtonTypeCustom];
    [_preview setTitle:@"预览" forState:UIControlStateNormal];
    [_preview setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    _preview.backgroundColor = [UIColor colorWithRed:0.08 green:0.29 blue:0.65 alpha:1];
    [_preview addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_preview];
    _list = [UIScrollView new];
    _list.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_list];
    NSURL *url = [NSBundle.mainBundle URLForResource:@"Article" withExtension:@"png"];
    _picture = [[UIImageView alloc] initWithImage:[UIImage imageWithContentsOfFile:url.path]];
    [_list addSubview:_picture];
    _fields = [NSMutableArray array];
    for (int i = 1; i <= 32; i++) {
        ArticleField *field = [ArticleField new];
        field.text = [NSString stringWithFormat:@"行%d·5", i];
        field.font = [UIFont systemFontOfSize:16];
        field.borderStyle = UITextBorderStyleRoundedRect;
        [_list addSubview:field];
        [_fields addObject:field];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect safe = self.view.safeAreaLayoutGuide.layoutFrame;
    CGFloat w = safe.size.width;
    [_heading sizeThatFits:safe.size];
    _heading.frame = CGRectMake(safe.origin.x, safe.origin.y, w - 64, 48);
    _preview.frame = CGRectMake(CGRectGetMaxX(safe) - 64, safe.origin.y, 64, 48);
    CGFloat top = safe.origin.y + 48;
    CGFloat bottom = MIN(CGRectGetMaxY(safe), self.view.keyboardLayoutGuide.layoutFrame.origin.y);
    _list.frame = CGRectMake(safe.origin.x, top, w, MAX(0, bottom - top));
    _picture.frame = CGRectMake(0, 0, 288, 96);
    CGFloat y = 96;
    for (ArticleField *field in _fields) {
        field.frame = CGRectMake(0, y, w, 48);
        y += 48;
    }
    _list.contentSize = CGSizeMake(w, y);
}

- (void)open {
    _input = _updateStart = uptime();
    _opens++;
    _detail = [[UIView alloc] initWithFrame:self.view.bounds];
    _detail.accessibilityViewIsModal = YES;
    _sheet = [[UIView alloc] initWithFrame:_detail.bounds];
    _sheet.backgroundColor = UIColor.systemBackgroundColor;
    [_detail addSubview:_sheet];
    CGRect safe = self.view.safeAreaLayoutGuide.layoutFrame;
    for (NSString *text in @[@"返回列表", @"文章信息"]) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        [button setTitle:text forState:UIControlStateNormal];
        CGFloat x = [text isEqual:@"返回列表"] ? safe.origin.x + 16 : CGRectGetMaxX(safe) - 112;
        button.frame = CGRectMake(x, safe.origin.y, 96, 48);
        if ([text isEqual:@"返回列表"]) _back = button;
        [_sheet addSubview:button];
    }
    _excerpt = [[UILabel alloc] initWithFrame:CGRectInset(safe, 16, 64)];
    _excerpt.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];
    for (UITextField *field in _fields) if (field.isFirstResponder) _excerpt.text = field.text;
    [_sheet addSubview:_excerpt];
    _edge = [[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)];
    _edge.edges = UIRectEdgeLeft;
    [_detail addGestureRecognizer:_edge];
    [self.view addSubview:_detail];
    _updateEnd = uptime();
}

- (void)pan:(UIScreenEdgePanGestureRecognizer *)gesture {
    CGFloat x = MAX(0, [gesture translationInView:_detail].x);
    if (gesture.state == UIGestureRecognizerStateBegan) _attempts++;
    if (gesture.state == UIGestureRecognizerStateChanged) {
        _sheet.transform = CGAffineTransformMakeTranslation(x, 0);
    } else if (gesture.state == UIGestureRecognizerStateEnded && x > _detail.bounds.size.width / 2) {
        [_detail removeFromSuperview];
        _detail = _sheet = nil;
        _back = nil;
        _closes++;
        if (CHHapticEngine.capabilitiesForHardware.supportsHaptics) {
            _feedback++;
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        }
    } else _sheet.transform = CGAffineTransformIdentity;
}
@end

@interface ArticleBenchmark : BenchmarkPage
@end
@implementation ArticleBenchmark {
    TimedArticle *_basis;
    UIKitArticle *_native;
    __weak UIViewController *_page;
    __weak UIView *_sheet;
    __weak UITextField *_field;
    __weak UIButton *_preview;
    double _edited, _drag, _peak;
    int _stage;
    BOOL _visible;
}

- (UIViewController *)makePage:(BOOL)basis {
    _stage = 0;
    _visible = NO;
    _edited = _drag = _peak = 0;
    if (basis) _basis = [TimedArticle new];
    else _native = [UIKitArticle new];
    _page = _basis ?: (UIViewController *)_native;
    return _page;
}

- (NSUInteger)retainedViews {
    return (_page != nil) + (_sheet != nil) + (_field != nil) + (_preview != nil);
}

- (void)changed {
    if (!_edited) _edited = uptime();
}

- (void)drag:(UIPanGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) _drag = uptime();
}

- (void)sample:(CADisplayLink *)link {
    double now = uptime();
    double input = _basis ? _basis.input : _native.input;
    [self observe:link active:(_edited && !_stage) || (input && _stage == 1) || _drag];
    if (!_ready) {
        _preview = _basis ? _basis.preview : _native.preview;
        UIImageView *picture = _basis ? _basis.illustration : _native.picture;
        if (!picture.image || !_preview.window || !_preview.enabled ||
            !(_basis ? _basis.titleDraws : _native.heading.draws)) return;
        if (_basis) {
            for (BasisEditorField *field in _basis.editors.orderedFields)
                if (field.key == 3) _field = field;
        } else _field = _native.fields[2];
        if (!_field.window || !CGSizeEqualToSize(picture.image.size, CGSizeMake(288, 96))) abort();
        _ready = now;
        [self beginRecord:_field.text basis:_basis != nil];
        _record[@"rows"] = @(_basis ? _basis.initialRows : _native.fields.count);
        _record[@"font"] = self.traitCollection.preferredContentSizeCategory;
        _record[@"dark"] = @((BOOL)(self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark));
        [_field addTarget:self action:@selector(changed) forControlEvents:UIControlEventEditingChanged];
        _field.accessibilityIdentifier = @"benchReady";
        return;
    }
    if (!_stage) {
        if (!_edited || ![_field.text isEqual:@"行3·57"] || _basis.scheduled) return;
        _record[@"edit_us"] = micros(now - _edited);
        _record[@"edited"] = _field.text;
        _preview.accessibilityIdentifier = @"benchOpen";
        _stage++;
        return;
    }
    UIView *detail = _basis ? _basis.detail : _native.detail;
    if (_stage == 1) {
        if (!input || !detail.window || detail.bounds.size.width == 0) return;
        _sheet = _basis ? _basis.detail.sheet : _native.sheet;
        UILabel *excerpt = _basis ? _basis.detail.excerpt : _native.excerpt;
        if (CGRectIsEmpty(excerpt.frame)) return;
        // Wait past one complete display interval with laid-out content.
        if (!_visible) { _visible = YES; return; }
        double start = _basis ? _basis.updateStart : _native.updateStart;
        double end = _basis ? _basis.updateEnd : _native.updateEnd;
        _record[@"queue_us"] = micros(start - input);
        _record[@"update_us"] = micros(end - start);
        _record[@"paint_us"] = micros(now - end);
        _record[@"input_us"] = micros(now - input);
        _record[@"excerpt"] = excerpt.text;
        [(_basis ? _basis.detail.edge : _native.edge) addTarget:self action:@selector(drag:)];
        (_basis ? _basis.detail.back : _native.back).accessibilityIdentifier = @"benchCancel";
        _stage++;
        return;
    }
    if (_stage == 2) {
        if (!detail.window || _sheet != (_basis ? _basis.detail.sheet : _native.sheet)) {
            NSLog(@"ArticleBenchmark stage=2 detail lost before cancel completed drag=%.6f peak=%.4f tx=%.2f txid=%d",
                  _drag, _peak, _sheet.transform.tx, _basis ? _basis.detail.transaction : 0);
            abort();
        }
        if (!_drag) return;
        _peak = MAX(_peak, _sheet.transform.tx / self.view.bounds.size.width);
        if (!_peak || _sheet.transform.tx || _basis.detail.transaction) return;
        _record[@"cancel_us"] = micros(now - _drag);
        _record[@"cancel_peak"] = @(_peak);
        _record[@"restored"] = (_basis ? _basis.detail.excerpt : _native.excerpt).text;
        _peak = _drag = 0;
        (_basis ? _basis.detail.back : _native.back).accessibilityIdentifier = @"benchCommit";
        _stage++;
        return;
    }
    if (!_drag) return;
    _peak = MAX(_peak, _sheet.transform.tx / self.view.bounds.size.width);
    if (detail) return;
    if (!_field.isFirstResponder || !_field.window || !_preview.window || !_preview.enabled) abort();
    _record[@"commit_us"] = micros(now - _drag);
    _record[@"commit_peak"] = @(_peak);
    _record[@"end"] = _field.text;
    if (![_field.selectedTextRange isEmpty]) abort();
    _record[@"caret"] = @([_field offsetFromPosition:_field.beginningOfDocument toPosition:_field.selectedTextRange.start]);
    _record[@"attempts"] = @(_basis ? _basis.backDecisions : _native.attempts);
    _record[@"opens"] = @(_basis ? [_basis stat:EDITOR_PAGE_MOUNTS] : _native.opens);
    _record[@"closes"] = @(_basis ? [_basis stat:EDITOR_CLOSES] : _native.closes);
    _record[@"capable"] = @(CHHapticEngine.capabilitiesForHardware.supportsHaptics);
    _record[@"feedback"] = @(_basis ? _basis.feedbackRequests : _native.feedback);
    _record[@"draws"] = @(_basis ? _basis.titleDraws : _native.heading.draws);
    if (_basis) {
        _record[@"measures"] = @(_basis.editors.nativeMeasures + _basis.toolbarMeasures);
        _record[@"layouts"] = @(_basis.editors.layouts + _basis.toolbarLayouts);
        _record[@"paragraphs"] = @(_basis.measured);
        _record[@"batches"] = _basis.batches;
        NSMutableArray *stats = [NSMutableArray array];
        for (int i = 0; i <= EDITOR_TRANSACTION; i++) [stats addObject:@([_basis stat:i])];
        _record[@"stats"] = stats;
    } else {
        NSUInteger measures = _native.heading.measures + _native.preview.measures;
        NSUInteger layouts = _native.heading.layouts + _native.preview.layouts;
        for (ArticleField *field in _native.fields) {
            measures += field.measures;
            layouts += field.layouts;
        }
        _record[@"measures"] = @(measures);
        _record[@"layouts"] = @(layouts);
    }
    [link invalidate];
    _link = nil;
    NSNumber *before = resident();
    double release = uptime();
    [_page willMoveToParentViewController:nil];
    [_page.view removeFromSuperview];
    [_page removeFromParentViewController];
    if (_basis && (![_basis close] || _basis.scheduled || _basis.paragraphCount ||
                   _basis.freed != _basis.measured || _basis.generation || _basis.editors ||
                   _basis.shownImage || _basis.stagedImage || _basis.detail)) abort();
    _basis = nil;
    _native = nil;
    _record[@"release_us"] = micros(uptime() - release);
    _record[@"release_rss"] = @[before, resident()];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 3), dispatch_get_main_queue(), ^{
        [self finishSample];
    });
}
@end
