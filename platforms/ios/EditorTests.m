#if BASIS_ARTICLE
#import "TestWindow.h"

// Exercise the scene opened by the installable root. No fixture selection,
// manual decoding, substitute controller or synthetic viewport.
@interface BenchFakeTouch : NSObject
@property(nonatomic, weak) UIWindow *window;
@property(nonatomic) UITouchPhase phase;
@property(nonatomic) CGPoint point;
@end
@implementation BenchFakeTouch
- (CGPoint)locationInView:(UIView *)view { (void)view; return _point; }
@end

@interface ArticleTests : XCTestCase
@end
@implementation ArticleTests
- (void)directionLock:(CounterController *)h {
    // Zero-velocity direction lock must use live touch displacement rather than dropping valid pans.
    XCTAssertTrue([h.preview accessibilityActivate] && [h flush]);
    [h.view layoutIfNeeded];
    ArticleDetail *detail = h.detail;
    XCTAssertNotNil(detail);
    BenchFakeTouch *touch = [BenchFakeTouch new];
    touch.window = h.view.window;
    touch.phase = UITouchPhaseBegan;
    touch.point = CGPointMake(2, 260);
    XCTAssertTrue([detail gestureRecognizer:detail.edge shouldReceiveTouch:(UITouch *)touch]);
    touch.phase = UITouchPhaseMoved;
    touch.point = CGPointMake(22, 260);
    XCTAssertTrue([detail gestureRecognizerShouldBegin:detail.edge]);
    touch.point = CGPointMake(12, 280);
    XCTAssertFalse([detail gestureRecognizerShouldBegin:detail.edge]);
    touch.point = CGPointMake(0, 260);
    XCTAssertFalse([detail gestureRecognizerShouldBegin:detail.edge]);
    touch.point = CGPointMake(2, 260);
    XCTAssertFalse([detail gestureRecognizerShouldBegin:detail.edge]);
    touch.phase = UITouchPhaseEnded;
    touch.point = CGPointMake(22, 260);
    XCTAssertFalse([detail gestureRecognizerShouldBegin:detail.edge]);
    XCTAssertTrue([detail.openDrawer accessibilityActivate] && [h flush]);
    [h.view layoutIfNeeded];
    ArticleDetail *drawer = h.drawer;
    XCTAssertNotNil(drawer);
    touch.phase = UITouchPhaseBegan;
    touch.point = CGPointMake(2, 600);
    XCTAssertTrue([drawer gestureRecognizer:drawer.edge shouldReceiveTouch:(UITouch *)touch]);
    XCTAssertTrue([drawer gestureRecognizer:drawer.drag shouldReceiveTouch:(UITouch *)touch]);
    touch.phase = UITouchPhaseMoved;
    touch.point = CGPointMake(22, 600);
    XCTAssertTrue([drawer gestureRecognizerShouldBegin:drawer.edge]);
    XCTAssertFalse([drawer gestureRecognizerShouldBegin:drawer.drag]);
    touch.point = CGPointMake(12, 620);
    XCTAssertFalse([drawer gestureRecognizerShouldBegin:drawer.edge]);
    XCTAssertTrue([drawer gestureRecognizerShouldBegin:drawer.drag]);
    touch.point = CGPointMake(2, 580);
    XCTAssertFalse([drawer gestureRecognizerShouldBegin:drawer.drag]);
    touch.point = CGPointMake(2, 600);
    XCTAssertFalse([drawer gestureRecognizerShouldBegin:drawer.drag]);
    XCTAssertTrue([drawer.back accessibilityActivate] && [h flush]);
    XCTAssertNil(h.drawer);
    XCTAssertTrue([detail.back accessibilityActivate] && [h flush]);
    XCTAssertNil(h.detail);
}

- (void)backGestures:(CounterController *)h field:(BasisEditorField *)field {
    // Detail edge, drawer edge and drawer pan each use their own extent.
    for (int route = 0; route < 3; ++route) {
        BOOL pan = route == 2;
        int closed = [h stat:EDITOR_CLOSES], removed = [h stat:EDITOR_PAGE_DISPOSALS];
        NSUInteger starts = h.backDecisions;
        NSUInteger pulses = h.feedbackRequests;
        XCTAssertTrue([h.preview accessibilityActivate] && [h flush]);
        if (route) XCTAssertTrue([h.detail.openDrawer accessibilityActivate] && [h flush]);
        [h.view layoutIfNeeded];
        ArticleDetail *top = h.drawer ?: h.detail;
        XCTAssertEqual(top.edge.delegate, top);
        XCTAssertTrue(top.accessibilityViewIsModal);
        XCTAssertEqual(h.view.accessibilityElements.firstObject, top.back);
        XCTAssertFalse([h.preview accessibilityActivate]);
        if (route) {
            XCTAssertFalse([h.detail.openDrawer accessibilityActivate]);
            XCTAssertFalse([h.detail.back accessibilityActivate]);
        }
        CGFloat extent = pan ? CGRectGetHeight(top.sheet.bounds) : CGRectGetWidth(top.bounds);
        CGRect initial = top.sheet.frame;
        BOOL (^send)(UIGestureRecognizerState, CGFloat) = ^BOOL(UIGestureRecognizerState phase, CGFloat distance) {
            return pan ? [top routeDrag:phase translation:CGPointMake(0, distance)]
                       : [top routeEdge:phase translation:CGPointMake(distance, 0)];
        };
        for (int i = 0; i < 6; ++i) {
            CGFloat half = extent / 2;
            XCTAssertTrue(send(UIGestureRecognizerStateBegan, 0) && [h flush]);
            int tx = top.transaction;
            XCTAssertGreaterThan(tx, 0);
            if (route) {
                // The recognizer that lost arbitration can't drive or finish this drag.
                XCTAssertFalse(pan ? [top routeEdge:UIGestureRecognizerStateChanged translation:CGPointMake(20, 0)]
                                   : [top routeDrag:UIGestureRecognizerStateChanged translation:CGPointMake(0, 20)]);
                XCTAssertFalse(pan ? [top routeEdge:UIGestureRecognizerStateCancelled translation:CGPointZero]
                                   : [top routeDrag:UIGestureRecognizerStateCancelled translation:CGPointZero]);
            }
            XCTAssertTrue(send(UIGestureRecognizerStateChanged, half) && [h flush]);
            XCTAssertEqual(top.transaction, tx);
            XCTAssertEqual(top.progress, 0.5);
            XCTAssertEqualWithAccuracy(route ? CGRectGetMinY(top.sheet.frame) - initial.origin.y
                                              : CGRectGetMinX(top.sheet.frame), route ? initial.size.height / 2 : half, 0.5);
            XCTAssertEqual([h.view hitTest:CGPointMake(8, 100) withEvent:nil], top);
            XCTAssertTrue(field.isFirstResponder);
            XCTAssertEqual(h.feedbackRequests, pulses);
            if (i == 0) {
                NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
                [center postNotificationName:UISceneWillDeactivateNotification object:h.view.window.windowScene];
                XCTAssertTrue([h flush]);
                [center postNotificationName:UISceneDidActivateNotification object:h.view.window.windowScene];
            } else {
                UIGestureRecognizerState terminal = i == 1 ? UIGestureRecognizerStateCancelled :
                    i == 2 ? UIGestureRecognizerStateFailed : UIGestureRecognizerStateEnded;
                XCTAssertTrue(send(terminal, half + (i < 3 ? 1 : i - 4)));
            }
            XCTAssertFalse(send(UIGestureRecognizerStateEnded, extent));
            XCTAssertTrue([h flush]);
            int exits = i == 5;
            XCTAssertEqual([h stat:EDITOR_CLOSES], closed + exits);
            XCTAssertEqual([h stat:EDITOR_PAGE_DISPOSALS], removed + exits);
            XCTAssertEqual(h.feedbackRequests, pulses + (h.hasHaptics ? exits : 0));
            if (!exits) {
                XCTAssertEqual(h.drawer ?: h.detail, top);
                XCTAssertEqual(top.transaction, 0);
                XCTAssertTrue(CGRectEqualToRect(top.sheet.frame, initial));
            }
        }
        XCTAssertNil(top.edge.delegate);
        XCTAssertNil(top.drag.delegate);
        XCTAssertNil(top.superview);
        if (route) {
            XCTAssertNil(h.drawer);
            XCTAssertTrue([h.detail.back accessibilityActivate] && [h flush]);
        }
        XCTAssertNil(h.detail);
        XCTAssertEqual([h stat:EDITOR_PAGE_DISPOSALS], removed + (route ? 2 : 1));
        XCTAssertEqual(h.feedbackRequests, pulses + (h.hasHaptics ? (route ? 2 : 1) : 0));
        XCTAssertTrue(field.isFirstResponder);
        XCTAssertEqual(field.snapshot.start, 1);
        XCTAssertEqual(field.snapshot.end, 4);
        NSLog(@"Article back route=%d starts=%lu removed=%d", route,
              (unsigned long)(h.backDecisions - starts), [h stat:EDITOR_PAGE_DISPOSALS] - removed);
    }
}

- (void)coveredEdge:(CounterController *)h {
    UIGestureRecognizerState ends[] = { UIGestureRecognizerStateCancelled, UIGestureRecognizerStateFailed,
        UIGestureRecognizerStateEnded, UIGestureRecognizerStateEnded };
    // No start, early cancellation, four covered terminals, and a missing terminal.
    for (int i = 0; i < 7; ++i) {
        int closed = [h stat:EDITOR_CLOSES], removed = [h stat:EDITOR_PAGE_DISPOSALS];
        NSUInteger pulses = h.feedbackRequests;
        XCTAssertTrue([h.preview accessibilityActivate] && [h flush]);
        [h.view layoutIfNeeded];
        ArticleDetail *detail = h.detail;
        XCTAssertTrue([detail.openDrawer accessibilityActivate]);
        if (i) XCTAssertTrue([detail routeEdge:UIGestureRecognizerStateBegan translation:CGPointZero]);
        if (i == 1) XCTAssertTrue([detail routeEdge:UIGestureRecognizerStateCancelled translation:CGPointZero]);
        XCTAssertTrue([h flush]);
        [h.view layoutIfNeeded];
        ArticleDetail *drawer = h.drawer;
        XCTAssertNotNil(drawer);
        if (i >= 2 && i <= 5) {
            CGPoint delta = CGPointMake(detail.bounds.size.width * (i == 5 ? 0.75 : 0.25), 0);
            XCTAssertFalse([detail routeEdge:UIGestureRecognizerStateChanged translation:delta]);
            XCTAssertFalse([detail routeEdge:ends[i-2] translation:delta]);
            XCTAssertTrue([h flush]);
        }
        XCTAssertEqual(h.drawer, drawer);
        XCTAssertEqual(h.feedbackRequests, pulses);
        XCTAssertEqual([h stat:EDITOR_CLOSES], closed);
        for (int pass = 1; pass <= 2; ++pass) {
            XCTAssertTrue([h.drawer.back accessibilityActivate] && [h flush]);
            XCTAssertNil(h.drawer);
            XCTAssertEqual(h.detail, detail);
            XCTAssertEqual([h stat:EDITOR_PAGE_DISPOSALS], removed + pass);
            if (pass == 1) {
                XCTAssertTrue([detail.openDrawer accessibilityActivate] && [h flush]);
                XCTAssertNotNil(h.drawer, @"covered edge variant %d", i);
                XCTAssertNotEqual(h.drawer, drawer);
            }
        }
        XCTAssertTrue([detail.back accessibilityActivate] && [h flush]);
        XCTAssertNil(h.detail);
        XCTAssertEqual([h stat:EDITOR_CLOSES], closed + 3);
        XCTAssertEqual([h stat:EDITOR_PAGE_DISPOSALS], removed + 3);
        XCTAssertEqual(h.feedbackRequests, pulses + (h.hasHaptics ? 3 : 0));
    }
}

- (void)dock:(CGFloat)height host:(CounterController *)h field:(BasisEditorField *)field {
    field.inputView = height == 0 ? [UIView new] : [[UIInputView alloc]
        initWithFrame:CGRectMake(0, 0, h.view.bounds.size.width, height) inputViewStyle:UIInputViewStyleKeyboard];
    [field reloadInputViews];
    NSPredicate *ready = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
        CGFloat bottom = h.view.bounds.size.height - MAX(height, h.view.safeAreaInsets.bottom);
        return !h.scheduled && fabs([h editorKeyboardOverlap] - height) <= (height ? 1 : h.view.safeAreaInsets.bottom)
            && fabs(CGRectGetMaxY(h.column.frame) - bottom) < 1;
    }];
    [self expectationForPredicate:ready evaluatedWithObject:h handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    [h.view layoutIfNeeded];
    XCTAssertTrue(field.isFirstResponder);
}

- (void)keyboardDrawer:(CounterController *)h field:(BasisEditorField *)field {
    EditorValue before = field.snapshot;
    XCTAssertEqual(before.start, 1);
    XCTAssertEqual(before.end, 4);
    CGFloat heights[] = {0, 224, 340};
    for (int i = 0; i < 3; ++i) {
        [self dock:heights[i] host:h field:field];
        NSUInteger pulses = h.feedbackRequests;
        int removed = [h stat:EDITOR_PAGE_DISPOSALS];
        XCTAssertTrue([h.preview accessibilityActivate] && [h flush]);
        XCTAssertTrue([h.detail.openDrawer accessibilityActivate] && [h flush]);
        [h.view layoutIfNeeded];
        ArticleDetail *drawer = h.drawer;
        XCTAssertNotNil(drawer);
        for (int j = 0; j < 3; ++j) {
            CGFloat height = heights[(i+j)%3];
            if (j) [self dock:height host:h field:field];
            XCTAssertEqual(h.drawer, drawer);
            CGFloat bottom = h.view.bounds.size.height - height;
            CGRect close = [drawer.back convertRect:drawer.back.bounds toView:h.view];
            CGRect sheet = drawer.sheet.frame;
            XCTAssertEqualWithAccuracy(CGRectGetMaxY(sheet), bottom, 1);
            XCTAssertLessThanOrEqual(CGRectGetMaxY(close), CGRectGetMaxY(h.column.frame) + 0.5);
            XCTAssertEqual([h.view hitTest:CGPointMake(CGRectGetMidX(close), CGRectGetMidY(close))
                      withEvent:nil], drawer.back);
            CGPoint start = CGPointMake(CGRectGetMidX(sheet), CGRectGetMinY(sheet) + 40);
            XCTAssertEqual([h.view hitTest:start withEvent:nil], drawer.sheet);
            XCTAssertEqual(drawer.drag.view, drawer.sheet);
            XCTAssertTrue([drawer routeDrag:UIGestureRecognizerStateBegan translation:CGPointZero] && [h flush]);
            CGPoint delta = CGPointMake(0, sheet.size.height * (j == 2 ? 0.75 : 0.25));
            XCTAssertTrue([drawer routeDrag:UIGestureRecognizerStateChanged translation:delta] && [h flush]);
            XCTAssertEqualWithAccuracy(drawer.sheet.frame.origin.y - sheet.origin.y, delta.y, 0.5);
            XCTAssertTrue([drawer routeDrag:UIGestureRecognizerStateEnded translation:delta] && [h flush]);
            if (j != 2) {
                XCTAssertEqual(h.drawer, drawer);
                XCTAssertEqualWithAccuracy(drawer.sheet.frame.origin.y, sheet.origin.y, 0.5);
                XCTAssertEqual(h.feedbackRequests, pulses);
            }
        }
        XCTAssertNil(h.drawer);
        XCTAssertTrue([h.detail.back accessibilityActivate] && [h flush]);
        XCTAssertNil(h.detail);
        XCTAssertEqual([h stat:EDITOR_PAGE_DISPOSALS], removed + 2);
        XCTAssertEqual(h.feedbackRequests, pulses + (h.hasHaptics ? 2 : 0));
        XCTAssertEqual(h.editors.orderedFields.firstObject, field);
        XCTAssertEqual(field.superview, h.editors);
        XCTAssertTrue(field.isFirstResponder);
        XCTAssertEqualObjects(field.text, @"行1·5好");
        XCTAssertEqual(field.snapshot.start, before.start);
        XCTAssertEqual(field.snapshot.end, before.end);
    }
}

- (void)testArticle {
    self.continueAfterFailure = NO;
    UIWindow *window = awaitWindow(self);
    CounterController *host = (CounterController *)window.rootViewController;
    NSPredicate *loaded = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
        return host.illustration.image && host.titleDraws && host.illustration.window == window;
    }];
    [self expectationForPredicate:loaded evaluatedWithObject:host handler:nil];
    [self waitForExpectationsWithTimeout:10 handler:nil];
    XCTAssertEqualObjects(host.headline.accessibilityLabel, @"A中文🙂");
    XCTAssertEqualObjects(host.preview.accessibilityLabel, @"预览");
    XCTAssertEqualObjects(host.illustration.accessibilityLabel, @"插图");
    XCTAssertEqual(host.backgroundDecodes, 1);
    XCTAssertEqual(host.uiDeliveries, 1);
    XCTAssertEqual(host.shownImage, host.illustration.image);
    XCTAssertTrue(CGSizeEqualToSize(host.shownImage.size, CGSizeMake(288, 96)));
    XCTAssertTrue(CGSizeEqualToSize(host.illustration.frame.size, host.shownImage.size));
    XCTAssertTrue(CGRectContainsRect(host.column.bounds, host.illustration.frame));
    XCTAssertEqualWithAccuracy(host.headline.frame.origin.y, window.safeAreaInsets.top, 0.5);
    BasisEditorField *first = host.editors.subviews.firstObject;
    XCTAssertEqual(first.key, 1);
    XCTAssertEqualObjects(first.text, @"行1·5");
    XCTAssertEqual(CGRectGetMinY(first.frame), CGRectGetMaxY(host.illustration.frame));
    NSArray *order = host.view.accessibilityElements;
    XCTAssertEqualObjects([order subarrayWithRange:NSMakeRange(0, 4)],
                          (@[host.headline,host.preview,host.illustration,first]));
    [host.preview sendActionsForControlEvents:UIControlEventTouchDown];
    XCTAssertTrue([host flush]);
    XCTAssertFalse(host.indicator.hidden);
    [host.preview sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertTrue([host flush]);
    XCTAssertTrue(host.indicator.hidden);
    XCTAssertEqual([host stat:EDITOR_ACTIONS], 1);
    XCTAssertEqual([host stat:EDITOR_PAGE], 1);
    XCTAssertEqualObjects([host.view.accessibilityElements.firstObject accessibilityLabel], @"返回列表");
    XCTAssertEqualObjects(host.detail.excerpt.text, first.text);
    [host.view layoutIfNeeded];
    XCTAssertEqual([host.view hitTest:CGPointMake(32, 320) withEvent:nil], host.detail.sheet);
    [host.detail.back sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertTrue([host flush]);
    XCTAssertNil(host.detail);
    XCTAssertEqual([host stat:EDITOR_CLOSES], 1);
    XCTAssertEqual(host.feedbackRequests, host.hasHaptics ? 1u : 0u);
    XCTAssertTrue([first becomeFirstResponder]);
    first.selectedTextRange = [first textRangeFromPosition:first.endOfDocument toPosition:first.endOfDocument];
    [first insertText:@"好"];
    XCTAssertTrue([host flush]);
    XCTAssertEqual([host stat:EDITOR_ROW + EDITOR_LENGTH], 5);
    UIColor *previous = host.headline.textColor;
    host.overrideUserInterfaceStyle = host.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark
        ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
    [host.view layoutIfNeeded];
    XCTAssertTrue([host flush]);
    XCTAssertNotEqualObjects(previous, host.headline.textColor);
    XCTAssertTrue(first.isFirstResponder);
    XCTAssertEqualObjects(first.text, @"行1·5好");
    XCTAssertEqual(host.editors.subviews.firstObject, first);
    XCTAssertEqual(host.uiDeliveries, 1);
    XCTAssertEqual([host stat:BASIS_BUILDS], 1);
    // A nonempty selection distinguishes preservation from a reset to the end.
    first.selectedTextRange = [first textRangeFromPosition:[first positionFromPosition:first.beginningOfDocument offset:1]
                                               toPosition:[first positionFromPosition:first.beginningOfDocument offset:4]];
    XCTAssertTrue([host flush]);
    [self coveredEdge:host];
    [self keyboardDrawer:host field:first];
    [self directionLock:host];
    [self backGestures:host field:first];
    // Drop the ordinary root with a queued half-drag, without another tick.
    NSUInteger pulses = host.feedbackRequests;
    XCTAssertTrue([host.preview accessibilityActivate]);
    XCTAssertTrue([host flush]);
    ArticleDetail *last = host.detail;
    XCTAssertEqualObjects(last.excerpt.text, first.text);
    XCTAssertTrue([last beginBack]);
    XCTAssertTrue([last progressBack:0.5]);
    XCTAssertTrue(host.scheduled);
    XCTAssertTrue([host close]);
    XCTAssertNil(last.owner);
    XCTAssertNil(last.edge.view);
    XCTAssertNil(last.superview);
    XCTAssertFalse(last.back.allControlEvents);
    XCTAssertFalse([last endBack:YES]);
    XCTAssertEqual(host.feedbackRequests, pulses);
    XCTAssertNil(host.illustration);
    XCTAssertNil(host.shownImage);
    XCTAssertEqual(host.paragraphCount, 0);
    XCTAssertFalse(host.scheduled);
}
@end
#include "navigation_journey.h"

// Hold the optional image source, appearance and safe area fixed for the
// shared 390 x 844 trace. The ordinary root test uses the actual scene.
@interface ArticleReplay : CounterController
@property(nonatomic) BOOL capable;
@property(nonatomic) int calls, mask, pulses, announcements;
@property(nonatomic) int refuse;
@property(nonatomic) BOOL deferred;
@property(nonatomic, weak) UIButton *focusTarget;
@end
@implementation ArticleReplay
- (UIEdgeInsets)editorSafeArea {
    return self.view.bounds.size.width == 844 ? UIEdgeInsetsMake(0, 47, 21, 47) : UIEdgeInsetsMake(47, 0, 34, 0);
}
- (CGFloat)editorKeyboardOverlap { return 0; }
- (int32_t)editorFontScale { return 1000; }
- (BOOL)loadsSamplePicture { return NO; }
- (BOOL)hasHaptics { return _capable; }
- (void)playFeedback { _pulses++; }
- (void)announceNavigation:(UIButton *)target {
    _announcements++;
    _focusTarget = target;
    [super announceNavigation:target];
}
- (BOOL)applyEditors:(const EditorBatch *)batch {
    _calls++;
    _mask |= batch->command_mask;
    if (_refuse) {
        _deferred = batch->navigation.changed && batch->navigation.page == 1 && !batch->navigation.drawer &&
            ![self flush] && [self sendBack:EDITOR_BACKCOMMIT generation:self.generation page:self.drawer.page
                               transaction:_refuse progress:0 sequence:0];
        _refuse = 0;
        return NO;
    }
    return [super applyEditors:batch];
}
@end

static NSString *counters(CounterController *host, int start, int count) {
    NSMutableArray *values = [NSMutableArray array];
    for (int i = 0; i < count; ++i) [values addObject:@([host stat:start + i])];
    return [values componentsJoinedByString:@","];
}

@interface NavigationTests : XCTestCase
@end
@implementation NavigationTests
- (void)testNavigation {
    self.continueAfterFailure = NO;
    __block UIWindow *window;
    NSPredicate *ready = [NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if ([scene isKindOfClass:UIWindowScene.class] && ((UIWindowScene *)scene).keyWindow) {
                window = ((UIWindowScene *)scene).keyWindow;
                return YES;
            }
        }
        return NO;
    }];
    [self expectationForPredicate:ready evaluatedWithObject:self handler:nil];
    [self waitForExpectationsWithTimeout:10 handler:nil];
    [self replay:n1 length:sizeof n1 / sizeof *n1 window:window];
    [self replay:n2 length:sizeof n2 / sizeof *n2 window:window];
    [self replay:n3 length:sizeof n3 / sizeof *n3 window:window];
    [self replay:n4 length:sizeof n4 / sizeof *n4 window:window];
    [self replay:n4_half length:sizeof n4_half / sizeof *n4_half window:window];
    [self replay:n4_refused length:sizeof n4_refused / sizeof *n4_refused window:window];
    [self replay:n4_replace length:sizeof n4_replace / sizeof *n4_replace window:window];
    [self replay:n4_repeat length:sizeof n4_repeat / sizeof *n4_repeat window:window];
}

- (void)replay:(const int (*)[3])journey length:(size_t)length window:(UIWindow *)window {
    BOOL modal = journey != n1, editing = modal && journey != n2;
    NSString *group = journey == n3 ? @"N3" : editing ? @"N4" : modal ? @"N2" : @"N1";
    NSString *excerpt = editing ? @"中🙂文" : @"行1·5";
    for (int cap = 0; cap <= 1; ++cap) {
        ArticleReplay *h = [ArticleReplay new];
        h.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
        h.capable = cap;
        EditorColumn *list = nil;
        NSArray *rows = nil, *base = nil;
        BasisEditorField *third = nil;
        int editedIndex = 2;
        ArticleDetail *page = nil;
        ArticleDetail *drawer = nil, *stale = nil;
        uint32_t oldGeneration = 0;
        NSUInteger removals = 0;
        int restoredLayers = 0;
        for (size_t i = 0; i < length; ++i) {
            int op = journey[i][0], tx = journey[i][1], value = journey[i][2];
            BOOL vertical = journey == n2 && (tx == 1 || tx == 2);
            ArticleDetail *top = h.drawer ?: h.detail;
            h.mask = h.calls = 0;
            if (op == -2) {
                XCTAssertTrue([h close]);
                XCTAssertFalse(h.scheduled);
                XCTAssertNil(top.owner);
                XCTAssertNil(top.edge.view);
                XCTAssertNil(top.drag.view);
                XCTAssertFalse([top endBack:YES]);
                XCTAssertNil(h.detail);
                XCTAssertNil(h.drawer);
                XCTAssertNil(h.preview);
                XCTAssertNil(h.editors);
                XCTAssertNil(list.schedule);
                XCTAssertNil(list.visibilityChanged);
                XCTAssertEqual(list.mounts, list.removals);
                XCTAssertEqual(h.paragraphCount, 0u);
                XCTAssertEqual(h.freed, h.measured);
                XCTAssertEqual(h.retired, h.measured);
                XCTAssertEqual(h.view.subviews.count, 0u);
                [h.view removeFromSuperview];
                NSLog(@"%@ exit cap=%d clean=1 retired=%ld feedback=%d", group, cap, (long)h.retired, h.pulses);
                continue;
            }
            switch (op) {
                case -13: case -14:
                    h.view.frame = op == -13 ? CGRectMake(0, 0, 844, 390) : CGRectMake(0, 0, 390, 844);
                    [h.view layoutIfNeeded];
                    break;
                case -16:
                    XCTAssertFalse([stale endBack:YES]);
                    XCTAssertFalse([h sendBack:EDITOR_BACKCOMMIT generation:oldGeneration page:top.page
                                   transaction:tx progress:0 sequence:0]);
                    break;
                case EDITOR_BACKGROUND: case EDITOR_FOREGROUND:
                    [NSNotificationCenter.defaultCenter postNotificationName:
                        op == EDITOR_BACKGROUND ? UISceneWillDeactivateNotification : UISceneDidActivateNotification
                        object:window.windowScene];
                    break;
                case -15: {
                    ArticleReplay *old = h;
                    oldGeneration = h.generation;
                    restoredLayers = h.drawer ? 2 : 1;
                    stale = top;
                    h = [ArticleReplay new];
                    h.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
                    h.capable = cap;
                    XCTAssertTrue([h inheritSession:old]);
                    XCTAssertEqual(old.instance, h.instance);
                    XCTAssertGreaterThan(h.generation, oldGeneration);
                    XCTAssertFalse(old.scheduled || old.generation || old.pulses);
                    XCTAssertNil(old.detail);
                    XCTAssertNil(old.drawer);
                    XCTAssertNil(old.editors);
                    XCTAssertNil(stale.owner);
                    XCTAssertNil(stale.edge.view);
                    XCTAssertNil(stale.drag.view);
                    XCTAssertNil(list.schedule);
                    XCTAssertNil(list.visibilityChanged);
                    XCTAssertEqual(list.mounts, list.removals);
                    XCTAssertEqual(old.paragraphCount, 0u);
                    XCTAssertEqual(old.freed, old.measured);
                    XCTAssertEqual(old.retired, old.measured);
                    XCTAssertEqual(old.view.subviews.count, 0u);
                    [old.view removeFromSuperview];
                    NSLog(@"N4 detach cap=%d step=%zu clean=1 retired=%ld feedback=%d", cap, i, (long)old.retired, old.pulses);
                    drawer = page = nil;
                    removals = 0;
                }
                    __attribute__((fallthrough));
                case 0:
                    h.view.frame = CGRectMake(0, 0, 390, 844);
                    [h beginAppearanceTransition:YES animated:NO];
                    [window addSubview:h.view];
                    [h endAppearanceTransition];
                    XCTAssertNotNil(h.editors);
                    XCTAssertNotEqual(h.editors, list);
                    list = h.editors;
                    rows = list.orderedFields;
                    XCTAssertNotEqual(third, rows[editedIndex]);
                    third = rows[editedIndex];
                    base = [h.view.subviews subarrayWithRange:NSMakeRange(0, 4)];
                    XCTAssertEqual(rows.count, op == -15 ? 17u : 16u);
                    XCTAssertEqualObjects(base, (@[h.column, h.headline, h.preview, h.indicator]));
                    XCTAssertEqual(h.preview.allControlEvents, UIControlEventTouchDown | UIControlEventTouchUpInside |
                        UIControlEventTouchCancel | UIControlEventTouchUpOutside);
                    XCTAssertEqualObjects(h.preview.allTargets, [NSSet setWithObject:h]);
                    XCTAssertEqualObjects([h.preview actionsForTarget:h forControlEvent:UIControlEventTouchDown],
                                          (@[@"pressPreview:"]));
                    XCTAssertEqualObjects([h.preview actionsForTarget:h forControlEvent:UIControlEventTouchUpInside],
                                          (@[@"releasePreview:"]));
                    XCTAssertEqualObjects([h.preview actionsForTarget:h forControlEvent:UIControlEventTouchCancel],
                                          (@[@"cancelPreview:"]));
                    XCTAssertEqualObjects([h.preview actionsForTarget:h forControlEvent:UIControlEventTouchUpOutside],
                                          (@[@"cancelPreview:"]));
                    break;
                case EDITOR_SNAPSHOT: {
                    XCTAssertEqual(third.key, tx);
                    if (!value) {
                        XCTAssertTrue([third becomeFirstResponder]);
                    } else {
                        [third replaceRange:[third textRangeFromPosition:third.beginningOfDocument
                                                              toPosition:third.endOfDocument] withText:excerpt];
                    }
                    UITextPosition *origin = third.beginningOfDocument;
                    UITextPosition *start = [third positionFromPosition:origin offset:value ? 1 : 0];
                    UITextPosition *end = [third positionFromPosition:origin offset:value ? 3 : 0];
                    third.selectedTextRange = [third textRangeFromPosition:start toPosition:end];
                    break;
                }
                case EDITOR_MOVE: {
                    XCTAssertEqual(third.key, tx);
                    XCTAssertTrue([h move:third to:value]);
                    NSMutableArray *reordered = [rows mutableCopy];
                    [reordered removeObjectAtIndex:editedIndex];
                    [reordered insertObject:third atIndex:value];
                    rows = reordered;
                    editedIndex = value;
                    break;
                }
                case -12: case -10:
                    XCTAssertTrue([top beginBack]);
                    XCTAssertTrue(op == -10 ? [top progressBack:value / 100.0] : [top endBack:NO]);
                    break;
                case -8:
                    h.refuse = tx;
                    XCTAssertTrue([top endBack:YES]);
                    break;
                case -4: case -5: case -6: case -7: case -9: case -11: {
                    int target = op == -5 || op == -11 ? 1 : op == -9 ? 2 : top.page;
                    EditorEvent phase = op == -4 || op == -7 || op == -11 ? EDITOR_BACKPROGRESS : EDITOR_BACKCOMMIT;
                    XCTAssertFalse([h sendBack:phase generation:h.generation + (op == -6) page:target
                                  transaction:tx progress:value / 100.0 sequence:op == -4 ? [h stat:BASIS_INPUTS] : 0]);
                    break;
                }
                case EDITOR_DOWN: [h.preview sendActionsForControlEvents:UIControlEventTouchDown]; break;
                case EDITOR_CANCEL: [h.preview sendActionsForControlEvents:UIControlEventTouchCancel]; break;
                case EDITOR_RELEASE: [h.preview sendActionsForControlEvents:UIControlEventTouchUpInside]; break;
                case EDITOR_SCROLL:
                    list.scrollView.contentOffset = CGPointMake(0, journey[i][2]);
                    break;
                case EDITOR_ACTIVATE: XCTAssertTrue([h.preview accessibilityActivate]); break;
                case EDITOR_OPENDRAWER: XCTAssertTrue([page.openDrawer accessibilityActivate]); break;
                case -3: XCTAssertTrue([top.back accessibilityActivate]); break;
                case EDITOR_BACKSTART:
                case EDITOR_BACKPROGRESS:
                case EDITOR_BACKCANCEL:
                case EDITOR_BACKCOMMIT: {
                    if (editing && op != EDITOR_BACKSTART && tx != top.transaction) {
                        // Valid transport from the visible page, but no matching active transaction.
                        XCTAssertTrue([h sendBack:(EditorEvent)op generation:h.generation page:top.page
                                      transaction:tx progress:value / 100.0 sequence:[h stat:BASIS_INPUTS] + 1]);
                        break;
                    }
                    UIGestureRecognizerState state = op == EDITOR_BACKSTART ? UIGestureRecognizerStateBegan :
                        op == EDITOR_BACKPROGRESS ? UIGestureRecognizerStateChanged :
                        op == EDITOR_BACKCANCEL ? UIGestureRecognizerStateCancelled : UIGestureRecognizerStateEnded;
                    if (vertical) {
                        CGFloat y = 320 * journey[op == EDITOR_BACKCOMMIT ? i-1 : i][2] / 100.0;
                        XCTAssertTrue([top routeDrag:state translation:CGPointMake(0, y)]);
                    } else if (op == EDITOR_BACKCOMMIT) {
                        XCTAssertTrue([top endBack:YES]);
                    } else {
                        CGFloat x = CGRectGetWidth(h.view.bounds) * journey[i][2] / 100.0;
                        XCTAssertTrue([top routeEdge:state translation:CGPointMake(x, 0)]);
                    }
                    break;
                }
                case -1: break;
                default: XCTFail(@"Unexpected input %d", op);
            }
            if (op && op != -15) XCTAssertEqual([h flush], op != -8);
            if (op == -8) XCTAssertTrue(h.deferred && !h.refuse && h.scheduled);
            [h.view layoutIfNeeded];
            XCTAssertEqual(h.editors, list);
            if (op == EDITOR_SCROLL) {
                XCTAssertEqualObjects([list.orderedFields subarrayWithRange:NSMakeRange(0, 16)], rows);
                rows = list.orderedFields;
                XCTAssertEqual(rows.count, 17u);
                XCTAssertEqual(list.scrolls, 1u);
            }
            if (op == -13 || op == -14) {
                if (op == -13) removals += 8;
                XCTAssertEqualObjects([list.orderedFields subarrayWithRange:NSMakeRange(0, 9)],
                                      [rows subarrayWithRange:NSMakeRange(0, 9)]);
                rows = list.orderedFields;
                XCTAssertEqual(rows.count, op == -13 ? 9u : 17u);
            }
            XCTAssertEqualObjects(list.orderedFields, rows);
            if (editing) {
                // UIKit may interleave selection aids with the bound fields.
                NSMutableArray *controls = [NSMutableArray array];
                for (UIView *view in list.subviews)
                    if ([view isKindOfClass:BasisEditorField.class]) [controls addObject:view];
                XCTAssertEqualObjects(controls, rows);
            } else {
                XCTAssertEqualObjects(list.subviews, rows);
            }
            XCTAssertEqual(list.mounts, rows.count + removals);
            XCTAssertEqual(list.removals, removals);
            XCTAssertEqualObjects([rows.firstObject text], @"行1·5");
            XCTAssertEqual(h.feedbackRequests, h.pulses);
            XCTAssertEqual(h.commits, [h stat:BASIS_COMMITS]);
            XCTAssertEqual(h.column.frame.origin.y, h.editorSafeArea.top + 48);
            XCTAssertEqual(h.preview.frame.origin.y, h.editorSafeArea.top);
            CGPoint preview = CGPointMake(CGRectGetMidX(h.preview.frame), CGRectGetMidY(h.preview.frame));
            UIView *hit = [h.view hitTest:preview withEvent:nil];
            ArticleDetail *d = h.detail;
            if (d) {
                if (!page) page = d;
                XCTAssertEqual(page, d);
                NSArray *stack = [base arrayByAddingObject:d];
                if (h.drawer) stack = [stack arrayByAddingObject:h.drawer];
                XCTAssertEqualObjects(h.view.subviews, stack);
                XCTAssertEqualObjects(d.subviews, (@[d.sheet]));
                XCTAssertEqualObjects(d.sheet.subviews, (@[d.back, d.openDrawer, d.excerpt]));
                XCTAssertEqualObjects(d.excerpt.text, excerpt);
                XCTAssertEqualObjects(d.gestureRecognizers, (@[d.edge]));
                XCTAssertEqual(d.edge.delegate, d);
                XCTAssertEqual(d.sheet.gestureRecognizers.count + d.excerpt.gestureRecognizers.count, 0u);
                XCTAssertTrue([d.edge isKindOfClass:UIScreenEdgePanGestureRecognizer.class]);
                XCTAssertEqual(d.edge.edges, UIRectEdgeLeft);
                XCTAssertEqual(d.edge.enabled, h.drawer == nil);
                XCTAssertEqualObjects(d.back.allTargets, [NSSet setWithObject:d]);
                XCTAssertEqual(d.back.allControlEvents, UIControlEventTouchUpInside);
                XCTAssertEqualObjects([d.back actionsForTarget:d forControlEvent:UIControlEventTouchUpInside],
                                      (@[@"dismiss:"]));
                XCTAssertEqualObjects(d.openDrawer.allTargets, [NSSet setWithObject:d]);
                XCTAssertEqual(d.openDrawer.allControlEvents, UIControlEventTouchUpInside);
                XCTAssertEqualObjects([d.openDrawer actionsForTarget:d forControlEvent:UIControlEventTouchUpInside],
                                      (@[@"open:"]));
                XCTAssertTrue(d.accessibilityViewIsModal && h.column.accessibilityElementsHidden);
                XCTAssertTrue(h.preview.accessibilityElementsHidden && h.headline.accessibilityElementsHidden);
                XCTAssertFalse([h.preview accessibilityActivate]);
                ArticleDetail *visible = h.drawer ?: d;
                XCTAssertTrue([hit isDescendantOfView:visible]);
                XCTAssertTrue([[h.view hitTest:CGPointMake(8, 115) withEvent:nil] isDescendantOfView:visible]);
                XCTAssertEqual(visible.transaction, [h stat:EDITOR_TRANSACTION]);
                if (h.drawer) {
                    if (!drawer) drawer = h.drawer;
                    XCTAssertEqual(h.drawer, drawer);
                    XCTAssertTrue(drawer.accessibilityViewIsModal && d.accessibilityElementsHidden);
                    XCTAssertFalse(d.userInteractionEnabled || [d.back accessibilityActivate] ||
                                   [d.openDrawer accessibilityActivate] || [d beginBack]);
                    XCTAssertEqualObjects(h.view.accessibilityElements, (@[drawer.back, drawer.excerpt]));
                    XCTAssertEqualObjects(drawer.subviews, (@[drawer.sheet]));
                    XCTAssertEqualObjects(drawer.sheet.subviews, (@[drawer.back, drawer.excerpt]));
                    XCTAssertEqualObjects(drawer.gestureRecognizers, (@[drawer.edge]));
                    XCTAssertEqualObjects(drawer.sheet.gestureRecognizers, (@[drawer.drag]));
                    XCTAssertEqual(drawer.drag.delegate, drawer);
                    XCTAssertEqual(drawer.edge.delegate, drawer);
                    XCTAssertTrue(drawer.drag.enabled && drawer.edge.enabled);
                    XCTAssertEqualObjects(drawer.back.allTargets, [NSSet setWithObject:drawer]);
                    XCTAssertEqual(drawer.back.allControlEvents, UIControlEventTouchUpInside);
                    XCTAssertEqualObjects([drawer.back actionsForTarget:drawer forControlEvent:UIControlEventTouchUpInside],
                                          (@[@"dismiss:"]));
                    XCTAssertEqualObjects(drawer.back.accessibilityLabel, @"关闭抽屉");
                    XCTAssertEqualObjects(drawer.excerpt.text, [@"文章信息\n" stringByAppendingString:excerpt]);
                    XCTAssertEqual(drawer.sheet.frame.size.height, 320);
                    XCTAssertEqual([h.view hitTest:CGPointMake(48, drawer.sheet.frame.origin.y + 36)
                                         withEvent:nil], drawer.back);
                    XCTAssertEqual(h.focusTarget, drawer.back);
                } else {
                    if (drawer) {
                        XCTAssertNil(drawer.owner);
                        XCTAssertNil(drawer.superview);
                        XCTAssertNil(drawer.drag.view);
                        XCTAssertNil(drawer.edge.view);
                        XCTAssertFalse(drawer.back.allControlEvents || [drawer beginBack]);
                        drawer = nil;
                    }
                    XCTAssertEqual(h.focusTarget, [h stat:EDITOR_CLOSES] >= d.page ? d.openDrawer : d.back);
                    XCTAssertTrue(d.userInteractionEnabled && !d.accessibilityElementsHidden);
                    XCTAssertEqualObjects(h.view.accessibilityElements, (@[d.back, d.openDrawer, d.excerpt]));
                    XCTAssertEqual([h.view hitTest:CGPointMake(CGRectGetMidX(d.back.frame) + d.sheet.frame.origin.x, CGRectGetMidY(d.back.frame)) withEvent:nil], d.back);
                    if (op == EDITOR_BACKPROGRESS)
                        XCTAssertEqual(d.sheet.frame.origin.x, CGRectGetWidth(h.view.bounds) * journey[i][2] / 100.0);
                }
            } else {
                XCTAssertEqualObjects(h.view.subviews, base);
                XCTAssertEqual(hit, h.preview);
                XCTAssertFalse(h.column.accessibilityElementsHidden);
                XCTAssertEqual(h.view.accessibilityElements[1], h.preview);
                if (page) {
                    XCTAssertEqual(h.focusTarget, h.preview);
                    XCTAssertFalse(page.openDrawer.allControlEvents);
                    XCTAssertNil(page.owner);
                    XCTAssertNil(page.superview);
                    XCTAssertNil(page.edge.view);
                    XCTAssertEqual(page.back.allControlEvents, 0u);
                    XCTAssertFalse([page beginBack]);
                    page = nil;
                }
            }
            XCTAssertEqual(h.announcements, [h stat:EDITOR_PAGE_MOUNTS] + [h stat:EDITOR_CLOSES] - (restoredLayers == 2));
            ArticleDetail *current = h.drawer ?: d;
            NSString *extra = modal ? [NSString stringWithFormat:@" drawer=%d,%.0f",
                drawer.page, drawer ? drawer.sheet.frame.origin.y - 524 : 0] : @"";
            NSString *edit = @"";
            if (editing) {
                XCTAssertEqual(rows[editedIndex], third);
                XCTAssertEqual(third.key, 3);
                XCTAssertEqual(third.generation, h.generation);
                EditorValue v = third.snapshot;
                int row = EDITOR_ROW + editedIndex * EDITOR_STRIDE;
                XCTAssertEqual([h stat:row+EDITOR_TAG], third.tag);
                int fields[] = {v.version, v.start, v.end, v.marked_start, v.marked_end, v.focused, v.units};
                for (int j = EDITOR_VERSION; j < EDITOR_TEXT; ++j)
                    XCTAssertEqual([h stat:row+j], fields[j-EDITOR_VERSION]);
                XCTAssertEqual(v.units, 4);
                for (int j = 0; j < v.units; ++j) XCTAssertEqual([h stat:row+EDITOR_TEXT+j], v.text[j]);
                CGFloat offset = list.scrollView.contentOffset.y;
                BasisEditorField *anchor = nil;
                for (BasisEditorField *field in rows)
                    if (CGRectGetMaxY(field.frame) > offset) { anchor = field; break; }
                edit = [NSString stringWithFormat:@" anchor=%d,%.0f edit=%.0f,%@", anchor.key,
                        offset - CGRectGetMinY(anchor.frame), CGRectGetMinY(third.frame),
                        counters(h, row, EDITOR_TEXT+4)];
            }
            NSString *input = editing ? [NSString stringWithFormat:@",%lu,%lu",
                (unsigned long)list.decisions, (unsigned long)list.snapshots] : @"";
            NSLog(@"%@ frame cap=%d step=%zu op=%d calls=%d mask=%d flags=%d page=%d,%d,%.0f,%.0f,%lu%@ feedback=%d offset=%.0f%@ row=%@ work=%@ native=%ld,%lu,%lu,%lu,%lu,%lu%@",
                  group, cap, i, op, h.calls, h.mask, h.indicator.hidden ? 1 : 3,
                  d.page, current.transaction, current.progress*100, d.sheet.frame.origin.x,
                  (unsigned long)d.excerpt.text.length, extra, h.pulses, list.scrollView.contentOffset.y,
                  edit, counters(h, EDITOR_ROW, EDITOR_TEXT),
                  counters(h, 0, (modal ? EDITOR_DRAWER_SCOPE_GEN : EDITOR_LIST_SCOPE_GEN) + 1),
                  (long)h.measured, (unsigned long)list.frameWrites, (unsigned long)list.updates,
                  (unsigned long)h.backDecisions, (unsigned long)(list.nativeMeasures + h.toolbarMeasures),
                  (unsigned long)(list.layouts + h.toolbarLayouts), input);
        }
    }
}
@end

#elif BASIS_ROOT == 3
#import <XCTest/XCTest.h>
#import "TestWindow.h"
#import <objc/runtime.h>
#include "editor_journey.h"
#include "editor_replay.h"

@interface CounterController (PictureDelivery)
- (void)deliverPicture:(id)pixels completion:(void (^)(CounterController *, id))completion;
@end

@interface FaultEditors : CounterController
@property(nonatomic, copy) void (^delivery)(CounterController *);
@property(nonatomic) XCTestExpectation *ready;
@property(nonatomic) BOOL deliveredOnMain;
@property(nonatomic) size_t decodedHeight;
@property(nonatomic) UIEdgeInsets editorSafeArea;
@property(nonatomic) CGFloat editorKeyboardOverlap;
@property(nonatomic) BOOL reject;
@property(nonatomic) int32_t controlledFont;
@property(nonatomic) BOOL rejectedHead;
@property(nonatomic, copy) void (^duringApply)(void);
@property(nonatomic) int calls, boxes, values, candidate;
@end

@implementation FaultEditors
- (void)deliverPicture:(id)pixels completion:(void (^)(CounterController *, id))completion {
    if (!_ready) { [super deliverPicture:pixels completion:completion]; return; }
    _deliveredOnMain = NSThread.isMainThread;
    _decodedHeight = pixels ? CGImageGetHeight((__bridge CGImageRef)pixels) : 0;
    _delivery = ^(CounterController *host) { completion(host, pixels); };
    [_ready fulfill];
}
- (int32_t)editorFontScale { return self.controlledFont ?: [super editorFontScale]; }
@synthesize editorSafeArea = _editorSafeArea, editorKeyboardOverlap = _editorKeyboardOverlap;
- (BOOL)applyEditors:(const EditorBatch *)batch {
    self.calls++;
    self.candidate = batch->toolbar.paragraph;
    if (self.reject && self.editors.scrollView) {
        CGFloat scale = self.editors.traitCollection.displayScale;
        self.rejectedHead = batch->correct_offset && batch->offset == 170 &&
            !batch->reordered && batch->order.count == self.editors.subviews.count &&
            batch->column.content_height == self.editors.contentSize.height + 50;
        for (int i = 0; self.rejectedHead && i < batch->order.count; ++i) {
            BasisEditorField *field = self.editors.subviews[i];
            self.rejectedHead = field.tag == batch->order.rows[i].tag &&
                lround(batch->changes[i].box.y * scale) == lround(field.frame.origin.y * scale) + 50 * scale;
        }
    }
    if (self.duringApply) self.duringApply();
    self.boxes += batch->column.changed;
    for (int i = 0; i < batch->order.count; i++) {
        self.boxes += batch->changes[i].box.changed;
        self.values += batch->changes[i].has_value;
    }
    return !self.reject && [super applyEditors:batch];
}
@end

@interface ManualPictureFrames : FaultEditors
@end
@implementation ManualPictureFrames
- (void)schedule {}
@end

#define ROWS(a) ((int)(sizeof(a)/sizeof((a)[0])))

@interface EditorTests : XCTestCase
@property(nonatomic) UIWindow *window;
@property(nonatomic) NSMutableDictionary *identities;
@end

@implementation EditorTests
- (void)setUp {
    [super setUp];
    self.continueAfterFailure = NO;
    self.window = awaitWindow(self);
    XCTAssertNotNil(self.window);
}

- (void)testAdaptiveWindow {
    XCTAssertTrue(basis_editor_fixture(0, 5));
    FaultEditors *h = [FaultEditors new];
    h.view.traitOverrides.displayScale = 2;
    BasisEditorField *focused = nil;
    for (int step = 0; step < ROWS(a1); step++) {
        const int *v = a1[step];
        h.calls = 0;
        h.reject = v[0] == 2;
        switch (v[0]) {
        case 0: case 2:
            h.editorSafeArea = UIEdgeInsetsMake(v[4], v[3], v[6], v[5]);
            h.editorKeyboardOverlap = v[7];
            h.view.frame = CGRectMake(0, 0, v[1], v[2]);
            [h.view setNeedsLayout];
            if (!step) {
                [h beginAppearanceTransition:YES animated:NO];
                [self.window addSubview:h.view];
                [h endAppearanceTransition];
            }
            [h.view layoutIfNeeded];
            break;
        case 1: {
            focused = h.editors.subviews[13];
            XCTAssertEqual(focused.key, 14);
            XCTAssertTrue([focused becomeFirstResponder]);
            UITextPosition *end = focused.endOfDocument;
            focused.selectedTextRange = [focused textRangeFromPosition:end toPosition:end];
            [focused insertText:@"好"];
            break;
        }
        case 3: break;
        case 4:
            XCTAssertTrue(basis_editor_fixture(h.instance, 16));
            break;
        default: XCTFail(@"Unknown A1 action");
        }
        if (step) XCTAssertEqual([h flush], !h.reject);
        [h.view layoutIfNeeded];
        EditorColumn *column = h.editors;
        UIScrollView *scroll = column.scrollView;
        XCTAssertEqual(scroll, h.column);
        XCTAssertEqual(scroll.delegate, column);
        XCTAssertEqual(scroll.traitCollection.displayScale, 2);
        XCTAssertLessThanOrEqual(h.calls, 1);
        CGRect rect = scroll.frame;
        int first = 0, edit = 0, count = 0;
        for (BasisEditorField *field in column.subviews) {
            XCTAssertEqual(field.class, BasisEditorField.class);
            if (!count) first = field.key;
            XCTAssertEqual(field.key, first + count++);
            XCTAssertTrue(CGRectEqualToRect(field.frame, CGRectMake(0, (field.key-1)*48, rect.size.width, 48)));
            CGRect actual = [field convertRect:field.bounds toView:h.view];
            XCTAssertEqual(actual.origin.x, rect.origin.x);
            XCTAssertEqual(actual.origin.y, rect.origin.y + field.frame.origin.y - scroll.contentOffset.y);
            if (field.key == 14 && focused) {
                XCTAssertEqual(field, focused);
                XCTAssertTrue(field.isFirstResponder && CGRectContainsRect(rect, actual));
                XCTAssertEqualObjects(field.text, @"行14·5好");
                XCTAssertEqual(field.snapshot.start, 6);
                XCTAssertEqual(field.snapshot.end, 6);
                edit = field.key;
            } else {
                XCTAssertEqualObjects(field.text, ([NSString stringWithFormat:@"行%d·5", field.key]));
            }
        }
        if (count) XCTAssertTrue(CGSizeEqualToSize(scroll.contentSize, CGSizeMake(rect.size.width, 32*48)));
        int fields[] = {BASIS_INPUTS, BASIS_TEXT_READS, BASIS_SOLVES, BASIS_HITS, BASIS_MISSES,
                        BASIS_BOXES, BASIS_COMMANDS, BASIS_BYTES, EDITOR_CLEARS, BASIS_SCOPES,
                        BASIS_EFFECTS, BASIS_EDGES, BASIS_NODES, BASIS_PENDING, BASIS_QUEUED};
        NSMutableArray *work = [NSMutableArray array];
        for (int j = 0; j < ROWS(fields); j++) [work addObject:@([h stat:fields[j]])];
        NSLog(@"Adaptive A1 step=%d rect=%.0f,%.0f,%.0f,%.0f offset=%.0f rows=%d,%d focus=%d base=%lu calls=%d work=%@ native=%lu,%lu,%lu",
              step, rect.origin.x, rect.origin.y, rect.size.width, rect.size.height, scroll.contentOffset.y,
              first, count, edit, (unsigned long)h.commits, h.calls, [work componentsJoinedByString:@","],
              (unsigned long)column.nativeMeasures, (unsigned long)column.layouts, (unsigned long)column.decisions);
    }
    [self checkDetached:focused];
    XCTAssertEqual(h.editors.mounts, h.editors.removals);
    XCTAssertEqual([h stat:EDITOR_PARENT_EMPTY], 1);
    [self close:h];
    NSLog(@"Adaptive A1 clean=1");
}

- (void)testDocumentToolbar {
    XCTAssertTrue(basis_editor_fixture(0, 6));
    FaultEditors *h = [FaultEditors new];
    h.view.traitOverrides.displayScale = 2;
    h.view.traitOverrides.userInterfaceStyle = UIUserInterfaceStyleLight;
    UIButton *preview = nil;
    UILabel *title = nil;
    UIView *overlay = nil;
    NSUInteger toolbarMeasures = 0, toolbarLayouts = 0;
    for (int step = 0; step < ROWS(a2); step++) {
        int op = a2[step][0], arg = a2[step][1];
        h.calls = 0;
        h.reject = op == EDITOR_ACCENT;
        NSUInteger priorLayout = h.toolbarLayouts + h.editors.layouts;
        NSUInteger priorMeasure = h.toolbarMeasures + h.editors.nativeMeasures;
        switch (op) {
        case 0:
            h.editorSafeArea = arg == 390 ? UIEdgeInsetsMake(47, 0, 34, 0) : UIEdgeInsetsMake(0, 47, 21, 47);
            h.view.frame = CGRectMake(0, 0, arg, arg == 390 ? 844 : 390);
            [h.view setNeedsLayout];
            if (!step) {
                [h beginAppearanceTransition:YES animated:NO];
                [self.window addSubview:h.view];
                [h endAppearanceTransition];
                preview = h.preview;
                title = h.headline;
                overlay = h.indicator;
            }
            break;
        case 1: break;
        case 2: h.editors.scrollView.contentOffset = CGPointMake(0, arg); break;
        case 3: XCTAssertTrue(basis_editor_fixture(h.instance, 129)); break;
        case EDITOR_DOWN: [preview sendActionsForControlEvents:UIControlEventTouchDown]; break;
        case EDITOR_CANCEL: [preview sendActionsForControlEvents:UIControlEventTouchCancel]; break;
        case EDITOR_RELEASE: [preview sendActionsForControlEvents:UIControlEventTouchUpInside]; break;
        case EDITOR_BACKGROUND: case EDITOR_FOREGROUND:
            [NSNotificationCenter.defaultCenter postNotificationName:
                op == EDITOR_BACKGROUND ? UISceneWillDeactivateNotification : UISceneDidActivateNotification
                object:self.window.windowScene];
            break;
        case EDITOR_ACCENT: case EDITOR_DARK: case EDITOR_LIGHT:
            XCTAssertTrue([h sendDocument:(EditorEvent)op]);
            break;
        default: XCTFail(@"Unknown A2 action");
        }
        if (step) XCTAssertEqual([h flush], !h.reject);
        [h.view layoutIfNeeded];
        EditorColumn *column = h.editors;
        UIScrollView *scroll = column.scrollView;
        CGRect rect = scroll.frame;
        NSMutableArray *visible = [NSMutableArray array];
        int flags = 0;
        CGFloat split = 0;
        if (op != 3) {
            XCTAssertNotNil(preview);
            XCTAssertEqual(h.preview, preview);
            XCTAssertEqual(h.headline, title);
            XCTAssertEqual(h.indicator, overlay);
            XCTAssertEqualObjects(h.view.subviews, (@[scroll, title, preview, overlay]));
            XCTAssertTrue(CGRectEqualToRect(overlay.frame, preview.frame));
            XCTAssertTrue(CGRectEqualToRect(title.frame, CGRectMake(rect.origin.x, rect.origin.y-48, rect.size.width-64, 48)));
            split = CGRectGetMaxX(title.frame);
            XCTAssertTrue(CGRectEqualToRect(preview.frame, CGRectMake(split, rect.origin.y-48, 64, 48)));
            XCTAssertFalse(overlay.userInteractionEnabled || overlay.isAccessibilityElement);
            XCTAssertEqual([h.view hitTest:preview.center withEvent:nil], preview);
            XCTAssertTrue(title.isAccessibilityElement && (title.accessibilityTraits & UIAccessibilityTraitStaticText));
            XCTAssertTrue(preview.isAccessibilityElement && (preview.accessibilityTraits & UIAccessibilityTraitButton));
            XCTAssertEqualObjects(title.accessibilityLabel, @"文章");
            XCTAssertEqualObjects(title.text, title.accessibilityLabel);
            XCTAssertEqualObjects(preview.accessibilityLabel, @"预览");
            XCTAssertEqualObjects(preview.currentTitle, preview.accessibilityLabel);
            NSMutableArray *order = [NSMutableArray arrayWithObjects:title, preview, nil];
            BOOL dark = [column.backgroundColor isEqual:UIColor.blackColor];
            BOOL accent = [title.textColor isEqual:dark ? UIColor.cyanColor : UIColor.blueColor];
            if (!accent) XCTAssertEqualObjects(title.textColor, dark ? UIColor.whiteColor : UIColor.blackColor);
            XCTAssertEqualObjects(column.backgroundColor, dark ? UIColor.blackColor : UIColor.whiteColor);
            XCTAssertEqual(h.inkWrites, 1 + (step >= 11) + (step >= 12) + (step >= 13));
            flags = 1 + 2*!overlay.hidden + 4*accent + 8*dark;
            for (BasisEditorField *row in column.subviews) {
                XCTAssertEqual(row.class, BasisEditorField.class);
                XCTAssertTrue([row isKindOfClass:UITextField.class]);
                XCTAssertEqualObjects(row.text, ([NSString stringWithFormat:@"行%d·5", row.key]));
                XCTAssertEqualObjects(row.backgroundColor, dark ? UIColor.darkGrayColor : UIColor.whiteColor);
                BOOL shown = CGRectIntersectsRect(rect, [row convertRect:row.bounds toView:h.view]);
                XCTAssertEqual(row.isAccessibilityElement, shown);
                XCTAssertEqual(row.accessibilityElementsHidden, !shown);
                if (shown) {
                    XCTAssertEqualObjects(row.accessibilityLabel, row.text);
                    [visible addObject:@(row.key)];
                    [order addObject:row];
                }
            }
            XCTAssertEqualObjects(h.view.accessibilityElements, order);
            if (step >= 10 && step <= 13) {
                XCTAssertEqual(h.toolbarLayouts + column.layouts, priorLayout);
                XCTAssertEqual(h.toolbarMeasures + column.nativeMeasures, priorMeasure);
            }
            toolbarMeasures = h.toolbarMeasures;
            toolbarLayouts = h.toolbarLayouts;
        } else {
            XCTAssertNil(h.preview);
            XCTAssertNil(preview.superview);
            XCTAssertNil(title.superview);
            XCTAssertNil(overlay.superview);
            XCTAssertNil(column.visibilityChanged);
            XCTAssertFalse(preview.allControlEvents);
            XCTAssertFalse([preview accessibilityActivate]);
            XCTAssertFalse(h.view.accessibilityElements.count);
        }
        int fields[] = {1, 2, 3, 44, 45, 4, 5, 6, 7, 8, 9, 27, 11, 12, 13, 14, 15, 16};
        NSMutableArray *work = [NSMutableArray array];
        for (int j = 0; j < ROWS(fields); ++j) [work addObject:@([h stat:fields[j]])];
        NSLog(@"Adaptive A2 step=%d rect=%.0f,%.0f,%.0f,%.0f split=%.0f flags=%d actions=%d offset=%.0f visible=%@ base=%lu calls=%d work=%@ native=%lu,%lu,%lu",
              step, rect.origin.x, rect.origin.y, rect.size.width, rect.size.height, split, flags,
              [h stat:EDITOR_ACTIONS], scroll.contentOffset.y, [visible componentsJoinedByString:@","],
              (unsigned long)h.commits, h.calls, [work componentsJoinedByString:@","],
              (unsigned long)(column.nativeMeasures + toolbarMeasures), (unsigned long)(column.layouts + toolbarLayouts),
              (unsigned long)column.decisions);
    }
    XCTAssertTrue(h.editors.reuses > 0);
    XCTAssertEqual(h.editors.mounts, h.editors.removals);
    XCTAssertEqual([h stat:EDITOR_PARENT_EMPTY], 1);
    [self close:h];
    NSLog(@"Adaptive A2 clean=1");
}

- (void)checkArticle:(FaultEditors *)h size:(CGFloat)size {
    Paragraph *p = h.sharedTitle;
    XCTAssertEqualObjects(p.text, @"A中文🙂");
    XCTAssertEqual(p.text.length, 5);
    XCTAssertEqualObjects(h.headline.accessibilityLabel, p.text);
    XCTAssertTrue(h.headline.isAccessibilityElement && (h.headline.accessibilityTraits & UIAccessibilityTraitStaticText));
    XCTAssertEqual(p.size, size);
    for (int i = 0; i < 5; ++i) {
        NSRange expected = i == 0 ? NSMakeRange(0, 1) : i < 3 ? NSMakeRange(1, 2) : NSMakeRange(3, 2);
        NSRange range;
        UIFont *font = [p.styled attribute:NSFontAttributeName atIndex:i effectiveRange:&range];
        XCTAssertTrue(NSEqualRanges(expected, range));
        XCTAssertEqualObjects(font.fontName, i == 1 || i == 2 ? @"HelveticaNeue-Bold" : @"HelveticaNeue");
        XCTAssertEqual(font.pointSize, expected.location == 1 ? size*18/16 : size);
    }
    CGFloat ascent = 0, descent = 0;
    double width = CTLineGetTypographicBounds(p.line, &ascent, &descent, NULL);
    XCTAssertTrue(width > 0 && width <= h.headline.bounds.size.width);
    XCTAssertLessThanOrEqual(ceil(ascent)+ceil(descent), h.headline.bounds.size.height);
    int units = 0;
    NSMutableArray *names = [NSMutableArray array];
    for (id value in (__bridge NSArray *)CTLineGetGlyphRuns(p.line)) {
        CTRunRef run = (__bridge CTRunRef)value;
        CFRange range = CTRunGetStringRange(run);
        CTFontRef actual = CFDictionaryGetValue(CTRunGetAttributes(run), kCTFontAttributeName);
        NSString *name = CFBridgingRelease(CTFontCopyPostScriptName(actual));
        [names addObject:name];
        XCTAssertEqual(range.location, units);
        if (units == 0) {
            XCTAssertEqualObjects(name, @"HelveticaNeue");
            XCTAssertEqual(range.length, 1);
        } else {
            XCTAssertFalse([name hasPrefix:@"HelveticaNeue"]);
            if (units == 3) {
                XCTAssertEqual(range.length, 2);
                XCTAssertEqual(CTRunGetGlyphCount(run), 1);
            } else {
                XCTAssertLessThanOrEqual(units + range.length, 3);
            }
        }
        units += (int)range.length;
        XCTAssertGreaterThan(CTRunGetGlyphCount(run), 0);
        for (CFIndex j = 0; j < CTRunGetGlyphCount(run); ++j) {
            CGGlyph glyph;
            CTRunGetGlyphs(run, CFRangeMake(j, 1), &glyph);
            XCTAssertNotEqual(glyph, 0);
        }
    }
    XCTAssertEqual(units, 5);
    XCTAssertEqual(CGRectGetMaxY(h.headline.frame), h.editors.scrollView.frame.origin.y);
    XCTAssertEqual(CGRectGetMaxX(h.headline.frame), h.preview.frame.origin.x);
    XCTAssertEqual(h.headline.frame.size.width, 326);
    NSMutableArray *order = [NSMutableArray arrayWithObjects:h.headline, h.preview, nil];
    for (BasisEditorField *row in h.editors.subviews) {
        XCTAssertEqual(row.font.pointSize, size);
        XCTAssertLessThanOrEqual(row.font.lineHeight, [row textRectForBounds:row.bounds].size.height);
        XCTAssertEqualObjects(row.text, ([NSString stringWithFormat:@"行%d·5", row.key]));
        XCTAssertEqual(row.frame.origin.y, (row.key-1)*48);
        XCTAssertEqual(row.frame.size.height, 48);
        BOOL visible = row.key <= 15;
        XCTAssertEqual(row.isAccessibilityElement, visible);
        if (visible) [order addObject:row];
    }
    XCTAssertEqualObjects(h.view.accessibilityElements, order);
    NSLog(@"A3 fonts base=%.3f actual=%@", size, [names componentsJoinedByString:@","]);
}

- (void)testArticleTitle {
    XCTAssertTrue(basis_editor_fixture(0, 7));
    FaultEditors *h = [FaultEditors new];
    h.view.traitOverrides.displayScale = 2;
    h.view.traitOverrides.userInterfaceStyle = UIUserInterfaceStyleLight;
    h.editorSafeArea = UIEdgeInsetsMake(47, 0, 34, 0);
    NSUInteger measures = 0, layouts = 0;
    NSData *initial = nil;
    for (int step = 0; step < ROWS(a3); ++step) {
        int op = a3[step][0], arg = a3[step][1];
        Paragraph *previous = h.sharedTitle;
        h.calls = 0;
        h.reject = op == 1;
        switch (op) {
        case 0:
            h.controlledFont = arg;
            h.view.frame = CGRectMake(0, 0, 390, 844);
            [h beginAppearanceTransition:YES animated:NO];
            [self.window addSubview:h.view];
            [h endAppearanceTransition];
            break;
        case 1: case 3:
            h.controlledFont = arg;
            XCTAssertTrue([h sendFontScale:arg]);
            break;
        case 2: break;
        case 4: XCTAssertTrue(basis_editor_fixture(h.instance, 129)); break;
        default: XCTFail(@"Unknown A3 action");
        }
        if (step) XCTAssertEqual([h flush], !h.reject);
        [h.view layoutIfNeeded];
        EditorColumn *column = h.editors;
        if (op != 4) {
            [self checkArticle:h size:step == 2 ? 20 : 16];
            if (step == 1 || step >= 4) XCTAssertEqual(h.sharedTitle, previous);
            else XCTAssertNotEqual(h.sharedTitle, previous);
            // Observe the backing layer, including on refusal and idle. The
            // initial and restored renderings must match pixel for pixel.
            [h.headline.layer displayIfNeeded];
            XCTAssertGreaterThan(h.titleDraws, 0);
            UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:h.headline.bounds.size];
            NSData *pixels = [renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *ctx) {
                [h.headline.layer renderInContext:ctx.CGContext];
            }];
            if (!step) initial = pixels;
            XCTAssertEqual([pixels isEqual:initial], step != 2);
            measures = h.toolbarMeasures;
            layouts = h.toolbarLayouts;
        } else {
            XCTAssertNil(h.sharedTitle);
            XCTAssertNil(h.headline);
            XCTAssertEqual(h.paragraphCount, 0);
            XCTAssertEqual(column.mounts, column.removals);
        }
        int fields[] = {1,2,3,44,45,4,5,6,7,8,9,27,11,12,13,14,15,16};
        NSMutableArray *work = [NSMutableArray array];
        for (int j = 0; j < ROWS(fields); ++j) [work addObject:@([h stat:fields[j]])];
        NSLog(@"Adaptive A3 step=%d scale=%ld y=%.0f rows=%lu base=%lu calls=%d work=%@ pool=%ld,%ld,%lu native=%lu,%lu,%lu",
              step, lround(h.sharedTitle.size*1000/16), column.scrollView.frame.origin.y,
              (unsigned long)column.subviews.count, (unsigned long)h.commits, h.calls, [work componentsJoinedByString:@","],
              (long)h.measured, (long)h.retired, (unsigned long)h.paragraphCount,
              (unsigned long)(column.nativeMeasures+measures), (unsigned long)(column.layouts+layouts),
              (unsigned long)column.decisions);
    }
    XCTAssertEqual([h stat:EDITOR_PARENT_EMPTY], 1);
    [self close:h];
    NSLog(@"Adaptive A3 clean=1");
}

- (ManualPictureFrames *)manualArticle {
    XCTAssertTrue(basis_editor_fixture(0, 7));
    ManualPictureFrames *h = [ManualPictureFrames new];
    h.controlledFont = 1000;
    h.view.traitOverrides.displayScale = 2;
    h.view.traitOverrides.userInterfaceStyle = UIUserInterfaceStyleLight;
    h.view.frame = CGRectMake(0, 0, 390, 844);
    [h beginAppearanceTransition:YES animated:NO];
    [self.window addSubview:h.view];
    [h endAppearanceTransition];
    return h;
}

- (void)testArticleCoalescedClear {
    // Decode finishes before the first picture frame, followed by a
    // removal in the same tick. No prior image exists to send a removal for.
    ManualPictureFrames *h = [self manualArticle];
    h.ready = [self expectationWithDescription:@"coalesced image"];
    NSString *encoded = [NSString stringWithUTF8String:picture_png[1]];
    NSData *data = [[NSData alloc] initWithBase64EncodedString:encoded options:0];
    XCTAssertTrue([h loadPicture:data request:5]);
    [self waitForExpectations:@[h.ready] timeout:5];
    h.delivery(h);
    h.delivery = nil;
    XCTAssertNotNil(h.stagedImage);
    XCTAssertNil(h.illustration);
    XCTAssertTrue(basis_editor_fixture(h.instance, 129));
    XCTAssertTrue([h flush]);
    XCTAssertEqual([h stat:EDITOR_WANTED_IMAGE], 0);
    XCTAssertNil(h.stagedImage);
    XCTAssertNil(h.shownImage);
    XCTAssertNil(h.illustration);
    [self close:h];
}

- (void)testArticleStagedRelease {
    ManualPictureFrames *h = [self manualArticle];
    // Replace a ready but unconfirmed image, then remove only the rows.
    for (int i = 1; i <= 2; ++i) {
        h.ready = [self expectationWithDescription:@"staged image"];
        NSString *encoded = [NSString stringWithUTF8String:picture_png[i]];
        NSData *data = [[NSData alloc] initWithBase64EncodedString:encoded options:0];
        XCTAssertTrue([h loadPicture:data request:4+i]);
        XCTAssertNil(h.stagedImage);
        [self waitForExpectations:@[h.ready] timeout:5];
        h.delivery(h);
        h.delivery = nil;
        XCTAssertEqual(h.stagedImage.size.height, i == 1 ? 64 : 88);
        XCTAssertNil(h.illustration);
    }
    XCTAssertTrue(basis_editor_fixture(h.instance, 16));
    h.reject = YES;
    XCTAssertFalse([h flush]);
    XCTAssertNotNil(h.stagedImage);
    h.reject = NO;
    XCTAssertTrue([h flush]);
    XCTAssertNotNil(h.preview);
    XCTAssertNil(h.stagedImage);
    XCTAssertNil(h.shownImage);
    XCTAssertNil(h.illustration);
    [self close:h];
}

- (void)testArticleSourceRecovery {
    for (int refuse = 0; refuse <= 1; ++refuse) @autoreleasepool {
        ManualPictureFrames *h = [self manualArticle];
        XCTAssertTrue(basis_editor_fixture(h.instance, 9));
        XCTAssertTrue([h flush]);
        BasisEditorField *owner = h.editors.subviews[1];
        XCTAssertEqual(owner.key, 1);
        h.ready = [self expectationWithDescription:@"valid image and refused source"];
        NSString *encoded = [NSString stringWithUTF8String:picture_png[1]];
        NSData *data = [[NSData alloc] initWithBase64EncodedString:encoded options:0];
        XCTAssertTrue([h loadPicture:data request:5]);
        XCTAssertTrue([h flush]);
        h.editors.scrollView.contentOffset = CGPointMake(0, 146);
        XCTAssertTrue([h flush]);
        [self waitForExpectations:@[h.ready] timeout:5];
        h.delivery(h);
        h.delivery = nil;
        __weak UIImage *decoded = h.stagedImage;
        XCTAssertNotNil(decoded);
        // A second prepend duplicates key 68. Refuse it before submission.
        h.calls = 0;
        XCTAssertTrue(basis_editor_fixture(h.instance, 9));
        XCTAssertFalse([h flush]);
        XCTAssertEqual(h.calls, 0);
        XCTAssertEqual(h.stagedImage, decoded);
        XCTAssertEqual(h.imageToken, 0);
        XCTAssertEqual(h.illustration.bounds.size.height, 40);
        XCTAssertEqual(h.editors.scrollView.contentOffset.y, 146);
        h.reject = refuse;
        XCTAssertEqual([h flush], !refuse);
        XCTAssertEqual(h.calls, 1);
        if (refuse) {
            XCTAssertEqual(h.stagedImage, decoded);
            XCTAssertEqual(h.imageToken, 0);
            XCTAssertEqual(h.editors.scrollView.contentOffset.y, 146);
            h.reject = NO;
            h.calls = 0;
            XCTAssertTrue([h flush]);
            XCTAssertEqual(h.calls, 1);
        }
        for (int repaired = 0; repaired <= 1; ++repaired) {
            if (repaired) {
                h.calls = 0;
                XCTAssertTrue(basis_editor_fixture(h.instance, 19));
                XCTAssertTrue([h flush]);
                XCTAssertLessThanOrEqual(h.calls, 1);
            }
            XCTAssertNotNil(decoded);
            XCTAssertNil(h.stagedImage);
            XCTAssertEqual(h.shownImage, decoded);
            XCTAssertEqual(h.illustration.image, decoded);
            XCTAssertEqual(h.imageToken, 5);
            XCTAssertEqual(h.illustration.bounds.size.height, 64);
            XCTAssertEqual(h.editors.subviews.firstObject, owner);
            XCTAssertEqual(h.editors.scrollView.contentOffset.y, 170);
            XCTAssertEqual(h.editors.subviews[1].frame.origin.y, 160);
            h.calls = 0;
            XCTAssertTrue([h flush]);
            XCTAssertEqual(h.calls, 0);
        }
        XCTAssertEqual(h.backgroundDecodes, 1);
        XCTAssertEqual(h.uiDeliveries, 1);
        [self close:h];
        XCTAssertNil(h.stagedImage);
        XCTAssertNil(h.shownImage);
        XCTAssertNil(h.illustration);
    }
}

- (void)testArticlePictures {
    XCTAssertTrue(basis_editor_fixture(0, 7));
    FaultEditors *h = [FaultEditors new];
    __weak UIImage *last = nil;
    __weak UIImageView *removed = nil;
    for (int step = 0; step < ROWS(a5); ++step) @autoreleasepool {
        int op = a5[step][0], arg = a5[step][1];
        h.calls = 0;
        h.reject = op == 4;
        switch (op) {
        case 0:
            h.controlledFont = 1000;
            h.view.traitOverrides.displayScale = 2;
            h.view.traitOverrides.userInterfaceStyle = UIUserInterfaceStyleLight;
            h.editorSafeArea = UIEdgeInsetsMake(47, 0, 34, 0);
            h.view.frame = CGRectMake(0, 0, 390, 844);
            [h beginAppearanceTransition:YES animated:NO];
            [self.window addSubview:h.view];
            [h endAppearanceTransition];
            break;
        case 1: {
            h.ready = [self expectationWithDescription:@"decoded article image"];
            NSString *encoded = [NSString stringWithUTF8String:picture_png[MIN(arg-5, 2)]];
            NSData *data = [[NSData alloc] initWithBase64EncodedString:encoded options:0];
            XCTAssertTrue([h loadPicture:data request:arg]);
            break;
        }
        case 2: case 4:
            XCTAssertNotNil(h.delivery);
            h.delivery(h);
            h.delivery = nil;
            XCTAssertEqual(h.stagedImage.size.height, arg);
            break;
        case 3:
            h.editors.scrollView.contentOffset = CGPointMake(0, arg);
            break;
        case 5: break;
        case 6: XCTAssertTrue(basis_editor_fixture(h.instance, 129)); break;
        default: XCTFail(@"unknown picture action");
        }
        if (step) XCTAssertEqual([h flush], !h.reject);
        if (op == 1) {
            [self waitForExpectations:@[h.ready] timeout:5];
            h.ready = nil;
        }
        [h.view layoutIfNeeded];
        EditorColumn *column = h.editors;
        UIScrollView *scroll = column.scrollView;
        UIImageView *image = h.illustration;
        CGFloat offset = scroll.contentOffset.y;
        CGFloat height = image ? image.bounds.size.height : h.shownImage.size.height;
        XCTAssertGreaterThanOrEqual(offset, 0);
        XCTAssertLessThanOrEqual(offset, MAX(0, scroll.contentSize.height-scroll.bounds.size.height));
        XCTAssertEqual(h.stagedImage != nil, h.reject);
        XCTAssertEqual(h.shownImage != nil, h.imageToken != 0);
        if (image) {
            XCTAssertEqual(image.class, UIImageView.class);
            XCTAssertEqual(image.superview, scroll);
            XCTAssertEqual(image.image, h.shownImage);
            XCTAssertTrue(CGRectEqualToRect(image.frame, CGRectMake(0, 0, 80, height)));
            XCTAssertEqualObjects(image.accessibilityLabel, @"插图");
            XCTAssertTrue(image.accessibilityTraits & UIAccessibilityTraitImage);
            if (image.image) {
                XCTAssertEqual(CGImageGetWidth(image.image.CGImage), 80);
                XCTAssertEqual(CGImageGetHeight(image.image.CGImage), height);
                uint8_t rgba[4] = {0};
                CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
                CGContextRef ctx = CGBitmapContextCreate(rgba, 1, 1, 8, 4, rgb,
                    kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
                CGContextTranslateCTM(ctx, -20, -20);
                [image.layer renderInContext:ctx];
                CGContextRelease(ctx);
                CGColorSpaceRelease(rgb);
                XCTAssertEqual(rgba[3], 255);
                XCTAssertGreaterThan(rgba[height == 64 ? 0 : 2], 240);
                XCTAssertLessThan(rgba[height == 64 ? 2 : 0], 15);
            } else {
                XCTAssertEqual(height, 40);
                XCTAssertEqualObjects(image.backgroundColor, UIColor.systemGrayColor);
            }
        }
        if (step == 11) { last = h.shownImage; removed = image; }
        if (step == 12 || step == 13) {
            XCTAssertNotNil(last);
            XCTAssertEqual(last, h.shownImage);
            XCTAssertNil(removed.superview);
            XCTAssertNil(removed.image);
            if (step == 13) {
                XCTAssertNil(removed);
                XCTAssertNotEqual(((BasisEditorField *)column.subviews.firstObject).tag, 1);
                XCTAssertGreaterThan(column.reuses, 0u);
            }
        }
        int first = 0, top = 0;
        NSMutableArray *order = [NSMutableArray array];
        if (op != 6) {
            XCTAssertEqualObjects(h.headline.accessibilityLabel, @"A中文🙂");
            [order addObjectsFromArray:@[h.headline, h.preview]];
            XCTAssertEqual(scroll.contentSize.height, 32*48+height);
        }
        for (BasisEditorField *field in column.subviews) {
            XCTAssertEqualObjects(field.text, ([NSString stringWithFormat:@"行%d·5", field.key]));
            XCTAssertTrue(CGRectEqualToRect(field.frame, CGRectMake(0, (field.key-1)*48+height, 390, 48)));
            if (field.key == 1 && image && CGRectIntersectsRect(scroll.bounds, image.frame)) [order addObject:image];
            if (CGRectIntersectsRect(scroll.bounds, field.frame)) {
                if (!first) {
                    first = field.key;
                    top = (int)((first == 1 ? 0 : field.frame.origin.y)-offset);
                }
                [order addObject:field];
            }
        }
        if (op != 6) XCTAssertEqualObjects(h.view.accessibilityElements, order);
        else XCTAssertFalse(h.view.accessibilityElements.count);
        XCTAssertEqual(image.isAccessibilityElement, image && [order containsObject:image]);
        int fields[] = {1,2,3,44,45,4,5,6,7,8,9,27,11,12,13,14,15,16};
        NSMutableArray *work = [NSMutableArray array];
        for (int j = 0; j < ROWS(fields); ++j) [work addObject:@([h stat:fields[j]])];
        NSLog(@"Adaptive A5 step=%d image=%d,%d,%d,%.0f,%d,%d anchor=%.0f,%d,%d rows=%lu base=%lu calls=%d work=%@ native=%lu,%lu,%lu",
            step, [h stat:EDITOR_PENDING_IMAGE], [h stat:EDITOR_WANTED_IMAGE], h.imageToken, height,
            image != nil, image.isAccessibilityElement, offset, first, top, (unsigned long)column.subviews.count,
            (unsigned long)h.commits, h.calls, [work componentsJoinedByString:@","],
            (unsigned long)column.nativeMeasures, (unsigned long)column.layouts, (unsigned long)column.decisions);
    }
    XCTAssertNil(last);
    XCTAssertNil(h.illustration);
    XCTAssertNil(h.shownImage);
    XCTAssertNil(h.stagedImage);
    XCTAssertEqual(h.editors.mounts, h.editors.removals);
    XCTAssertEqual([h stat:EDITOR_PARENT_EMPTY], 1);
    [self close:h];
    NSLog(@"Adaptive A5 clean=1 worker=%lu ui=%lu", (unsigned long)h.backgroundDecodes, (unsigned long)h.uiDeliveries);
}

- (ManualPictureFrames *)raceArticle:(ManualPictureFrames *)old {
    ManualPictureFrames *h = [ManualPictureFrames new];
    if (!old) {
        XCTAssertTrue(basis_editor_fixture(0, 7));
    } else {
        EditorColumn *column = old.editors;
        NSArray *fields = column.subviews;
        XCTAssertTrue([h inheritSession:old]);
        [self checkReleased:column fields:fields];
        XCTAssertFalse(old.scheduled || old.generation);
        XCTAssertNil(old.illustration);
        XCTAssertNil(old.stagedImage);
        XCTAssertNil(old.shownImage);
        XCTAssertEqual(old.measured, old.freed);
        [old.view removeFromSuperview];
    }
    h.controlledFont = 1000;
    h.view.traitOverrides.displayScale = 2;
    h.view.traitOverrides.userInterfaceStyle = UIUserInterfaceStyleLight;
    h.editorSafeArea = UIEdgeInsetsMake(47, 0, 34, 0);
    h.view.frame = CGRectMake(0, 0, 390, 844);
    [h beginAppearanceTransition:YES animated:NO];
    [self.window addSubview:h.view];
    [h endAppearanceTransition];
    return h;
}

- (void)startDecode:(ManualPictureFrames *)h request:(int)request file:(int)index {
    h.ready = [self expectationWithDescription:@"article decode on main queue"];
    NSString *encoded = [NSString stringWithUTF8String:picture_png[index]];
    NSMutableData *data = [[NSMutableData alloc] initWithBase64EncodedString:encoded options:0];
    XCTAssertTrue([h loadPicture:data request:request]);
    [data resetBytesInRange:NSMakeRange(0, data.length)];
    [self waitForExpectations:@[h.ready] timeout:5];
    h.ready = nil;
    XCTAssertNotNil(h.delivery);
    XCTAssertTrue(h.deliveredOnMain);
    XCTAssertEqual(h.decodedHeight, index == 0 ? 0 : index == 1 ? 64 : 88);
}

- (void)testArticleFocus {
    for (int rank = 0; rank < 2; ++rank) @autoreleasepool {
        ManualPictureFrames *h = [self raceArticle:nil];
        BasisEditorField *field = h.editors.subviews[rank];
        // A system selection helper can be present even while the column is
        // reordering. A coincident UIView tag does not confer field ownership.
        UIView *helper = [UIView new];
        helper.tag = h.editors.orderedFields.firstObject.tag;
        if (rank) [h.editors insertSubview:helper atIndex:0];
        [self startDecode:h request:5 file:2];
        XCTAssertTrue([h flush]);
        XCTAssertTrue([field becomeFirstResponder]);
        field.selectedTextRange = [field textRangeFromPosition:field.endOfDocument toPosition:field.endOfDocument];
        [field insertText:@"好"];
        h.editorSafeArea = UIEdgeInsetsMake(0, 47, 21, 47);
        h.editorKeyboardOverlap = rank ? 180 : 224;
        h.view.frame = CGRectMake(0, 0, 844, 390);
        XCTAssertTrue([h flush]);
        UIScrollView *scroll = h.editors.scrollView;
        XCTAssertEqual(CGRectGetMaxY(scroll.frame), 390 - h.editorKeyboardOverlap);
        XCTAssertTrue(CGRectContainsRect(scroll.bounds, field.frame));
        CGRect prior = field.frame;
        h.delivery(h);
        h.delivery = nil;
        h.reject = YES;
        XCTAssertFalse([h flush]);
        XCTAssertTrue(CGRectEqualToRect(field.frame, prior));
        XCTAssertEqual(h.illustration.bounds.size.height, 40);
        h.reject = NO;
        h.calls = 0;
        XCTAssertTrue([h flush] && [h flush]);
        XCTAssertEqual(h.calls, 1);
        XCTAssertEqual(h.illustration.bounds.size.height, 88);
        if (rank) {
            XCTAssertEqual(h.editors.subviews.firstObject, helper);
            XCTAssertEqual([h.editors fieldForTag:(int32_t)helper.tag], h.editors.orderedFields.firstObject);
            XCTAssertFalse([h.view.accessibilityElements containsObject:helper]);
            [helper removeFromSuperview];
        }
        XCTAssertEqual(h.editors.subviews[rank], field);
        XCTAssertTrue(field.isFirstResponder);
        XCTAssertEqualObjects(field.text, rank ? @"行2·5好" : @"行1·5好");
        XCTAssertTrue(field.selectedTextRange.isEmpty);
        XCTAssertEqual([field offsetFromPosition:field.beginningOfDocument toPosition:field.selectedTextRange.start], 5);
        XCTAssertTrue(CGRectContainsRect(scroll.frame, [field convertRect:field.bounds toView:h.view]));
        [self close:h];
    }
}

- (void)testArticleRejectedRemoval {
    for (int mode = 0; mode < 3; ++mode) @autoreleasepool {
        ManualPictureFrames *h = [self raceArticle:nil];
        NSInteger old = h.editors.subviews.firstObject.tag;
        UIView *second = h.editors.subviews[1];
        [self startDecode:h request:5 file:1];
        if (mode) {
            h.delivery(h);
            h.delivery = nil;
            XCTAssertTrue([h flush]);
            XCTAssertEqual(h.shownImage.size.height, 64);
            [self startDecode:h request:6 file:2];
            h.delivery(h);
            h.delivery = nil;
            h.reject = YES;
            XCTAssertFalse([h flush]);
            XCTAssertEqual(h.stagedImage.size.height, 88);
        }
        h.reject = YES;
        NSData *bytes = [[NSData alloc] initWithBase64EncodedString:
            [NSString stringWithUTF8String:picture_png[2]] options:0];
        for (int i = 0; i < 2; ++i) {
            h.calls = 0;
            XCTAssertTrue(basis_editor_fixture(h.instance, i ? 130 : 19));
            XCTAssertFalse([h flush]);
            XCTAssertEqual(h.calls, 1);
            XCTAssertEqual(h.editors.subviews.firstObject.tag, old);
            XCTAssertEqual(h.editors.subviews[1], second);
            XCTAssertEqual(second.frame.origin.y, mode ? 112 : 48);
            XCTAssertEqual(h.editors.scrollView.contentOffset.y, 0);
            XCTAssertFalse([h loadPicture:bytes request:7]);
            XCTAssertEqual([h stat:EDITOR_PENDING_IMAGE], 0);
            XCTAssertEqual([h stat:EDITOR_WANTED_IMAGE], 0);
        }
        if (mode != 2) {
            h.reject = NO;
            h.calls = 0;
            XCTAssertTrue([h flush]);
            NSInteger next = h.editors.subviews.firstObject.tag;
            XCTAssertNotEqual(old, next);
            if (!mode) {
                h.delivery(h);
                h.delivery = nil;
                XCTAssertEqual(h.uiDeliveries, 0);
            }
            XCTAssertTrue([h flush]);
            XCTAssertEqual(h.calls, 1);
            XCTAssertNil(h.stagedImage);
            XCTAssertNil(h.shownImage);
            XCTAssertNil(h.illustration);
            XCTAssertEqual(h.editors.subviews[1], second);
            XCTAssertEqual(second.frame.origin.y, 48);
            XCTAssertEqual(h.editors.scrollView.contentOffset.y, 48);
            [self startDecode:h request:8 file:1];
            h.delivery(h);
            h.delivery = nil;
            h.calls = 0;
            XCTAssertTrue([h flush] && [h flush]);
            XCTAssertEqual(h.calls, 1);
            XCTAssertEqual(h.imageToken, 8);
            XCTAssertEqual(h.illustration.image.size.height, 64);
            XCTAssertEqual(h.editors.subviews.firstObject.tag, next);
            XCTAssertEqual(h.editors.subviews[1], second);
            XCTAssertEqual(second.frame.origin.y, 112);
            XCTAssertEqual(h.editors.scrollView.contentOffset.y, 112);
        }
        [self close:h];
        XCTAssertNil(h.stagedImage);
        XCTAssertNil(h.shownImage);
        XCTAssertNil(h.illustration);
    }
}

- (void)testArticleRaces {
    ManualPictureFrames *h = nil, *old = nil;
    void (^a)(CounterController *) = nil, (^b)(CounterController *) = nil;
    __weak UIImage *candidate = nil;
    __weak UIImage *shown = nil;
    __weak id finished = nil;
    __weak BasisEditorField *owner = nil;
    NSInteger tag = 0;
    for (int step = 0; step < ROWS(a6); ++step) @autoreleasepool {
        int branch = a6[step][0], op = a6[step][1];
        XCTAssertNil(finished);
        h.calls = 0;
        h.reject = op == 12;
        NSUInteger before = h.uiDeliveries;
        switch (op) {
        case 0: h = [self raceArticle:nil]; break;
        case 1:
            owner = h.editors.subviews.firstObject;
            tag = owner.tag;
            [self startDecode:h request:5 file:branch == 2 || branch == 10 ? 0 : 1];
            a = h.delivery;
            h.delivery = nil;
            break;
        case 2:
            if (branch == 4) XCTAssertNotEqual(h.editors.subviews.firstObject.tag, tag);
            [self startDecode:h request:6 file:2];
            b = h.delivery;
            h.delivery = nil;
            XCTAssertNil(h.stagedImage);
            if (branch == 8) XCTAssertNil(candidate);
            break;
        case 3: case 12:
            XCTAssertNotNil(a);
            if (old) {
                a(old);
                XCTAssertFalse(old.uiDeliveries || old.scheduled);
                XCTAssertNil(old.stagedImage);
            }
            a(h);
            finished = a;
            a = nil;
            break;
        case 4:
            XCTAssertNotNil(b);
            b(h);
            finished = b;
            b = nil;
            break;
        case 5: h.editors.scrollView.contentOffset = CGPointMake(0, 861); break;
        case 6: case 7: XCTAssertTrue(basis_editor_fixture(h.instance, op == 6 ? 19 : 130)); break;
        case 8: {
            ManualPictureFrames *other = [self raceArticle:nil];
            XCTAssertNotEqual(other.instance, h.instance);
            XCTAssertEqual(other.editors.subviews.firstObject.tag, tag);
            [self startDecode:other request:5 file:1];
            XCTAssertTrue([other flush]);
            other.delivery(h);
            finished = other.delivery;
            other.delivery = nil;
            XCTAssertEqual([other stat:EDITOR_PENDING_IMAGE], 5);
            [self close:other];
            break;
        }
        case 9:
            old = h;
            h = [self raceArticle:old];
            break;
        case 10: case 11:
            [NSNotificationCenter.defaultCenter postNotificationName:
                op == 10 ? UISceneWillDeactivateNotification : UISceneDidActivateNotification
                object:self.window.windowScene];
            break;
        case 13: break;
        case 14: XCTAssertTrue(basis_editor_fixture(h.instance, 129)); break;
        case 15: case 16:
            if (op == 15) {
                XCTAssertEqual([h stat:EDITOR_PARENT_EMPTY], 1);
                XCTAssertEqual(h.editors.mounts, h.editors.removals);
                XCTAssertNil(shown);
            }
            [self close:h];
            if (op == 16) {
                XCTAssertNotNil(a);
                a(h);
                finished = a;
                a = nil;
            }
            XCTAssertFalse(a || b || h.delivery || h.calls || h.scheduled);
            XCTAssertEqual(h.uiDeliveries, before);
            XCTAssertNil(h.stagedImage);
            XCTAssertNil(h.shownImage);
            XCTAssertNil(h.illustration);
            XCTAssertEqual(h.measured, h.freed);
            old = h = nil;
            NSLog(@"Adaptive A6 step=%d case=%d clean=1", step, branch);
            continue;
        default: XCTFail(@"unknown image race action");
        }
        NSUInteger accepted = h.uiDeliveries - before;
        XCTAssertEqual(h.backgroundDecodes, h.uiDeliveries);
        if (accepted) {
            XCTAssertEqual(accepted, 1);
            candidate = h.stagedImage;
            XCTAssertEqual(candidate.size.height, op == 4 ? 88 : 64);
        }
        if (op != 0 && op != 9) XCTAssertEqual([h flush], !h.reject);
        [h.view layoutIfNeeded];
        EditorColumn *column = h.editors;
        if (op == 5) {
            XCTAssertGreaterThan(column.reuses, 0u);
            XCTAssertGreaterThan(owner.key, 1);
            XCTAssertNotEqual(owner.tag, tag);
        }
        if (op == 10 || op == 11) {
            XCTAssertEqual(column.subviews.firstObject, owner);
            XCTAssertEqual(owner.tag, tag);
        }
        XCTAssertEqual(h.reject, h.stagedImage != nil);
        if (h.reject) XCTAssertEqual(h.stagedImage, candidate);
        UIImageView *image = h.illustration;
        CGFloat height = image.bounds.size.height;
        XCTAssertEqual(image.image, h.shownImage);
        XCTAssertEqual(h.imageToken != 0, h.shownImage != nil);
        if (h.imageToken) {
            XCTAssertEqual(h.shownImage, candidate);
            XCTAssertEqual(height, h.imageToken == 5 ? 64 : 88);
            XCTAssertEqual(CGImageGetHeight(h.shownImage.CGImage), height);
            shown = h.shownImage;
        } else if (image) {
            XCTAssertEqual(height, 40);
        }
        if (image) {
            XCTAssertEqual(image.superview, column.scrollView);
            XCTAssertTrue(CGRectEqualToRect(image.frame, CGRectMake(0, 0, 80, height)));
            XCTAssertEqual(image.isAccessibilityElement, CGRectIntersectsRect(image.frame, column.scrollView.bounds));
        }
        int first = ((BasisEditorField *)column.subviews.firstObject).key;
        int key = first;
        for (BasisEditorField *field in column.subviews) {
            XCTAssertEqual(field.key, key++);
            XCTAssertEqualObjects(field.text, ([NSString stringWithFormat:@"行%d·5", field.key]));
            CGFloat y = (field.key-1-(op == 6))*48 + (first == 17 ? 40 : height);
            XCTAssertTrue(CGRectEqualToRect(field.frame, CGRectMake(0, y, 390, 48)));
        }
        int fields[] = {1,2,3,44,45,4,5,6,7,8,9,18,19,24,25,26,27,11,12,13,14,15,16};
        NSMutableArray *work = [NSMutableArray array];
        for (int j = 0; j < ROWS(fields); ++j) [work addObject:@([h stat:fields[j]])];
        NSLog(@"Adaptive A6 step=%d case=%d image=%d,%d,%d,%.0f,%d delivery=%lu,%d rows=%d,%lu,%.0f base=%lu calls=%d work=%@ native=%lu,%lu,%lu",
              step, branch, [h stat:EDITOR_PENDING_IMAGE], [h stat:EDITOR_WANTED_IMAGE], h.imageToken,
              height, image != nil, (unsigned long)accepted, !!a + !!b, first, (unsigned long)column.subviews.count,
              column.scrollView.contentOffset.y, (unsigned long)h.commits, h.calls, [work componentsJoinedByString:@","],
              (unsigned long)column.nativeMeasures, (unsigned long)column.layouts, (unsigned long)column.decisions);
    }
    XCTAssertNil(finished);
}

- (void)testArticleDraws {
    XCTAssertTrue(basis_editor_fixture(0, 7));
    FaultEditors *h = nil, *old = nil;
    __weak Paragraph *p = nil;
    __weak Paragraph *q = nil;
    __weak Paragraph *r = nil;
    NSData *lastPixels = nil;
    NSUInteger draws = 0, toolbarMeasures = 0, toolbarLayouts = 0;
    for (int step = 0; step < ROWS(a4); ++step) @autoreleasepool {
        int op = a4[step][0], arg = a4[step][1];
        h.calls = h.candidate = 0;
        h.reject = op == 3;
        switch (op) {
        case 0: case 5: {
            old = h;
            h = [FaultEditors new];
            if (old) {
                EditorColumn *column = old.editors;
                NSArray *fields = column.subviews;
                XCTAssertTrue([h inheritSession:old]);
                [self checkReleased:column fields:fields];
                XCTAssertFalse(old.scheduled || old.generation);
                XCTAssertNil(old.sharedTitle);
                XCTAssertEqual(old.paragraphs.count, 0);
                XCTAssertEqual(old.measured, old.retired);
                XCTAssertEqual(old.paragraphCount, 1);
                XCTAssertFalse([old beginDraw:p]);
                [old.view removeFromSuperview];
            }
            h.controlledFont = old ? old.controlledFont : arg;
            h.view.traitOverrides.displayScale = 2;
            h.view.traitOverrides.userInterfaceStyle = UIUserInterfaceStyleLight;
            h.editorSafeArea = UIEdgeInsetsMake(47, 0, 34, 0);
            h.view.frame = CGRectMake(0, 0, 390, 844);
            [h beginAppearanceTransition:YES animated:NO];
            [self.window addSubview:h.view];
            [h endAppearanceTransition];
            break;
        }
        case 1: case 4: case 7: case 8: break;
        case 2: XCTAssertTrue([h sendDocument:EDITOR_ACCENT]); break;
        case 3:
            h.controlledFont = arg;
            XCTAssertTrue([h sendFontScale:arg]);
            break;
        case 6:
            XCTAssertNil(q);
            XCTAssertNotNil(p);
            XCTAssertEqual(p.token, r.token);
            XCTAssertFalse([h beginDraw:p] || [h endDraw:p]);
            XCTAssertEqual(p.size, 16);
            XCTAssertGreaterThan(CTLineGetGlyphCount(p.line), 0);
            XCTAssertTrue([old endDraw:p]);
            XCTAssertFalse([old endDraw:p]);
            XCTAssertEqual(old.freed, old.measured);
            break;
        case 9: XCTAssertTrue(basis_editor_fixture(h.instance, 129)); break;
        case 10:
            XCTAssertEqual([h stat:EDITOR_PARENT_EMPTY], 1);
            [self close:h];
            XCTAssertEqual(h.paragraphCount, 1);
            XCTAssertNotNil(r);
            XCTAssertGreaterThan(CTLineGetGlyphCount(r.line), 0);
            XCTAssertTrue([h endDraw:r]);
            XCTAssertFalse([h endDraw:r]);
            XCTAssertEqual(h.paragraphCount, 0);
            XCTAssertEqual(h.measured, h.freed);
            continue;
        default: XCTFail(@"unknown drawing action");
        }
        if (op != 0 && op != 5) XCTAssertEqual([h flush], !h.reject);
        [h.view layoutIfNeeded];
        EditorColumn *column = h.editors;
        Paragraph *shown = h.sharedTitle;
        if (op != 9) {
            XCTAssertNotNil(shown);
            if (op == 0) p = shown;
            if (op == 3) {
                q = h.paragraphs[@(h.candidate)];
                XCTAssertNotNil(q);
                XCTAssertNotEqual(p, q);
                XCTAssertNil(h.paragraphs[@(p.token)]);
                XCTAssertFalse([h beginDraw:q]);
            } else {
                XCTAssertEqual(shown, h.paragraphs[@(shown.token)]);
            }
            if (op == 5) {
                r = shown;
                XCTAssertNotEqual(p, r);
                XCTAssertNotEqual(p.line, r.line);
            }
            XCTAssertEqual(shown, step < 4 ? p : step == 4 ? q : r);
            if (step >= 7) XCTAssertNil(p);
            XCTAssertEqual(shown.size, step < 4 ? 16 : 20);
            XCTAssertEqualObjects(shown.text, @"A中文🙂");
            XCTAssertEqualObjects(h.headline.accessibilityLabel, shown.text);
            XCTAssertEqualObjects(h.headline.textColor, step < 2 ? UIColor.blackColor : UIColor.blueColor);
            XCTAssertEqual(h.headline.frame.size.width, 326);
            XCTAssertEqual(CGRectGetMaxY(h.headline.frame), column.scrollView.frame.origin.y);
            int key = 0;
            for (BasisEditorField *row in column.subviews) {
                key++;
                XCTAssertEqual(row.key, key);
                XCTAssertEqual(row.font.pointSize, shown.size);
                XCTAssertEqualObjects(row.text, ([NSString stringWithFormat:@"行%d·5", key]));
                XCTAssertEqual(row.frame.origin.y, (key-1)*48);
                XCTAssertEqual(row.frame.size.height, 48);
            }
            if (op == 0 || op == 7) XCTAssertTrue([h beginDraw:shown]);
            if (op == 1 || op == 7) [h.headline setNeedsDisplay];
            NSUInteger prior = shown.draws;
            [h.headline.layer displayIfNeeded];
            BOOL painted = op == 0 || op == 1 || op == 2 || op == 4 || op == 5 || op == 7;
            XCTAssertEqual(shown.draws, prior + painted);
            draws += shown.draws - prior;
            UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:h.headline.bounds.size];
            NSData *pixels = [renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *ctx) {
                [h.headline.layer renderInContext:ctx.CGContext];
            }];
            if (lastPixels) XCTAssertEqual([pixels isEqual:lastPixels], op != 2 && op != 4);
            lastPixels = pixels;
            toolbarMeasures = h.toolbarMeasures;
            toolbarLayouts = h.toolbarLayouts;
        } else {
            XCTAssertNil(shown);
            XCTAssertNil(h.headline);
            XCTAssertFalse([h beginDraw:r]);
            XCTAssertEqual(column.mounts, column.removals);
        }
        int fields[] = {1,2,3,44,45,4,5,6,7,8,9,27,11,12,13,14,15,16};
        NSMutableArray *work = [NSMutableArray array];
        for (int j = 0; j < ROWS(fields); ++j) [work addObject:@([h stat:fields[j]])];
        NSLog(@"Adaptive A4 step=%d epoch=%d candidate=%d shown=%ld y=%.0f rows=%lu base=%lu calls=%d work=%@ pool=%ld,%ld,%lu,%lu,%ld,%lu paint=%lu,%lu native=%lu,%lu,%lu,%lu",
            step, old ? 2 : 1, h.candidate, (long)shown.token, column.scrollView.frame.origin.y,
            (unsigned long)column.subviews.count, (unsigned long)h.commits, h.calls, [work componentsJoinedByString:@","],
            (long)h.measured, (long)h.retired, (unsigned long)h.paragraphCount, (unsigned long)h.freed,
            (long)(old ? r : p).drawings, (unsigned long)old.paragraphCount,
            (unsigned long)(h.titleAdoptions + old.titleAdoptions), (unsigned long)draws,
            (unsigned long)(column.nativeMeasures + toolbarMeasures), (unsigned long)(column.layouts + toolbarLayouts),
            (unsigned long)column.decisions, (unsigned long)column.layouts);
    }
    XCTAssertNil(r);
    NSLog(@"Adaptive A4 clean=1");
}

- (void)testSystemFontScale {
    XCTAssertTrue(basis_editor_fixture(0, 7));
    FaultEditors *h = [FaultEditors new];
    h.view.frame = CGRectMake(0, 0, 390, 844);
    h.editorSafeArea = UIEdgeInsetsMake(47, 0, 34, 0);
    h.view.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryLarge;
    [h beginAppearanceTransition:YES animated:NO];
    [self.window addSubview:h.view];
    [h endAppearanceTransition];
    XCTAssertEqual(h.sharedTitle.size, 16);
    for (NSString *category in @[UIContentSizeCategoryExtraExtraExtraLarge, UIContentSizeCategoryLarge]) {
        h.view.traitOverrides.preferredContentSizeCategory = category;
        [h.view layoutIfNeeded];
        XCTAssertTrue(h.scheduled);
        XCTAssertTrue([h flush]);
        [h.view layoutIfNeeded];
        CGFloat expected = [UIFontMetrics.defaultMetrics scaledValueForValue:16 compatibleWithTraitCollection:h.view.traitCollection];
        XCTAssertEqualWithAccuracy(h.sharedTitle.size, expected, .009);
        if ([category isEqual:UIContentSizeCategoryLarge]) XCTAssertEqual(h.sharedTitle.size, 16);
        else XCTAssertGreaterThan(h.sharedTitle.size, 16);
        [self checkArticle:h size:h.sharedTitle.size];
        NSLog(@"A3 system category=%@ size=%.3f", category, h.sharedTitle.size);
    }
    h.view.traitOverrides.preferredContentSizeCategory = UIContentSizeCategoryAccessibilityExtraExtraExtraLarge;
    [h.view layoutIfNeeded];
    XCTAssertTrue(h.scheduled);
    XCTAssertTrue([h flush]);
    [h.view layoutIfNeeded];
    CGFloat ascent = 0, descent = 0;
    double width = CTLineGetTypographicBounds(h.sharedTitle.line, &ascent, &descent, NULL);
    XCTAssertLessThanOrEqual(width, h.headline.bounds.size.width);
    XCTAssertGreaterThan(h.headline.bounds.size.height, 48);
    XCTAssertLessThanOrEqual(ascent+descent, h.headline.bounds.size.height);
    for (BasisEditorField *row in h.editors.subviews) {
        XCTAssertEqual(row.font.pointSize, h.sharedTitle.size);
        XCTAssertLessThanOrEqual(row.font.lineHeight, [row textRectForBounds:row.bounds].size.height);
    }
    [self close:h];
    XCTAssertEqual(h.paragraphCount, 0);
}

- (void)testDocumentAppearanceAndActivation {
    XCTAssertTrue(basis_editor_fixture(0, 6));
    FaultEditors *h = [FaultEditors new];
    h.view.frame = self.window.bounds;
    h.view.traitOverrides.userInterfaceStyle = UIUserInterfaceStyleLight;
    [h beginAppearanceTransition:YES animated:NO];
    [self.window addSubview:h.view];
    [h endAppearanceTransition];
    UIButton *preview = h.preview;
    XCTAssertTrue([preview accessibilityActivate]);
    XCTAssertTrue([h flush]);
    XCTAssertEqual([h stat:EDITOR_ACTIONS], 1);
    for (NSNumber *style in @[@(UIUserInterfaceStyleDark), @(UIUserInterfaceStyleLight)]) {
        h.view.traitOverrides.userInterfaceStyle = style.integerValue;
        [h.view layoutIfNeeded];
        XCTAssertTrue(h.scheduled);
        XCTAssertTrue([h flush]);
        XCTAssertEqualObjects(h.editors.backgroundColor, style.integerValue == UIUserInterfaceStyleDark ?
                              UIColor.blackColor : UIColor.whiteColor);
    }
    [preview sendActionsForControlEvents:UIControlEventTouchDown];
    [self close:h];
    XCTAssertFalse([preview accessibilityActivate]);
    XCTAssertFalse(preview.allControlEvents);
    XCTAssertNil(preview.superview);
}

- (void)testWindowSafeArea {
    XCTAssertTrue(basis_editor_fixture(0, 32));
    CounterController *page = [CounterController new];
    UIViewController *root = self.window.rootViewController;
    [root addChildViewController:page];
    page.view.frame = root.view.bounds;
    [page beginAppearanceTransition:YES animated:NO];
    [root.view addSubview:page.view];
    [page didMoveToParentViewController:root];
    [page endAppearanceTransition];
    [page.view layoutIfNeeded];
    UIScrollView *scroll = page.editors.scrollView;
    XCTAssertNotNil(scroll);
    for (int extra = 0; extra <= 12; extra += 12) {
        page.additionalSafeAreaInsets = UIEdgeInsetsMake(extra, 0, 0, 0);
        [page.view layoutIfNeeded];
        XCTAssertTrue([page flush]);
        CGFloat top = page.view.safeAreaInsets.top;
        XCTAssertGreaterThan(top, 0);
        XCTAssertEqualWithAccuracy(scroll.frame.origin.y, top, 0.01);
        XCTAssertEqualWithAccuracy(CGRectGetMinY([page.editors.subviews.firstObject
            convertRect:page.editors.subviews.firstObject.bounds toView:page.view]), top, 0.01);
    }
    // A custom input view asks UIKit to present a docked keyboard even
    // when a hardware keyboard is connected to the simulator. No injected
    // overlap or manual tick here: the system guide must drive both frames.
    CGFloat before = CGRectGetMaxY(scroll.frame);
    XCTAssertGreaterThan(scroll.bounds.size.height, 49);
    NSUInteger index = MIN((NSUInteger)(scroll.bounds.size.height / 49), page.editors.subviews.count) - 1;
    BasisEditorField *field = page.editors.subviews[index];
    field.inputView = [[UIInputView alloc] initWithFrame:CGRectMake(0, 0, page.view.bounds.size.width, 224)
                                          inputViewStyle:UIInputViewStyleKeyboard];
    XCTAssertTrue([field becomeFirstResponder]);
    NSPredicate *avoid = [NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
        CGFloat keyboardY = CGRectGetMinY(page.view.keyboardLayoutGuide.layoutFrame);
        CGRect position = [field convertRect:field.bounds toView:page.view];
        return keyboardY > 0 && keyboardY < before - 80 &&
            fabs(CGRectGetMaxY(scroll.frame) - keyboardY) < 0.5 &&
            CGRectGetMaxY(position) <= keyboardY + 0.5 && CGRectGetMinY(position) >= scroll.frame.origin.y;
    }];
    [self expectationForPredicate:avoid evaluatedWithObject:page handler:nil];
    [self waitForExpectationsWithTimeout:15 handler:nil];
    XCTAssertTrue(field.isFirstResponder);
    CGFloat shown = CGRectGetMaxY(scroll.frame);
    CGFloat guide = CGRectGetMinY(page.view.keyboardLayoutGuide.layoutFrame);
    XCTAssertTrue([field resignFirstResponder]);
    NSPredicate *restore = [NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
        return fabs(CGRectGetMaxY(scroll.frame) - before) < 0.5;
    }];
    [self expectationForPredicate:restore evaluatedWithObject:page handler:nil];
    [self waitForExpectationsWithTimeout:15 handler:nil];
    NSLog(@"Docked keyboard bottom=%.2f shown=%.2f guide=%.2f restored=%.2f focus=%d",
          before, shown, guide, CGRectGetMaxY(scroll.frame), field.key);
    XCTAssertTrue([page close]);
    XCTAssertFalse(page.scheduled);
    [page willMoveToParentViewController:nil];
    [page.view removeFromSuperview];
    [page removeFromParentViewController];
}

- (FaultEditors *)mount:(FaultEditors *)old scale:(CGFloat)scale {
    FaultEditors *h = [FaultEditors new];
    if (old) {
        XCTAssertTrue([h inheritSession:old]);
        XCTAssertNil(old.column);
        XCTAssertFalse(old.scheduled);
        [old.view removeFromSuperview];
    } else {
        self.identities = [NSMutableDictionary dictionary];
    }
    h.view.frame = CGRectMake(0, 0, 320, 120);
    if (scale) h.view.traitOverrides.displayScale = scale;
    [h beginAppearanceTransition:YES animated:NO];
    [self.window addSubview:h.view];
    [h endAppearanceTransition];
    return h;
}

- (FaultEditors *)mount:(FaultEditors *)old {
    return [self mount:old scale:0];
}

// Use actual UIView conversion for the screen position. The coordinator's
// frame remains in the parent's unscrolled coordinate system.
- (NSInteger)pixels:(CGFloat)value scale:(CGFloat)scale {
    NSInteger pixels = lround(value*scale);
    XCTAssertEqualWithAccuracy(value*scale, pixels, 1e-6);
    return pixels;
}

- (void)windowReplay:(int)n scale:(CGFloat)override weak:(NSHashTable *)weak
                name:(NSString *)name actions:(const int *)actions count:(int)count {
    XCTAssertTrue(basis_editor_fixture(0, actions == w2_width ? -n : n));
    FaultEditors *h = [self mount:nil scale:override];
    EditorColumn *column = h.editors;
    UIScrollView *scroll = column.scrollView;
    XCTAssertNotNil(scroll);
    XCTAssertEqual(h.column, scroll);
    XCTAssertEqual(scroll.delegate, column);
    XCTAssertTrue(scroll.scrollEnabled && scroll.panGestureRecognizer.enabled);
    XCTAssertEqual(scroll.decelerationRate, UIScrollViewDecelerationRateNormal);
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 260000
    if (@available(iOS 26.0, *)) {
        XCTAssertTrue(scroll.topEdgeEffect.hidden && scroll.bottomEdgeEffect.hidden,
                      @"The scroll edge must not blur visible editor text");
    }
#endif
    CGFloat scale = scroll.traitCollection.displayScale;
    XCTAssertEqual(scale, override ?: self.window.traitCollection.displayScale);
    [weak addObject:h];
    [weak addObject:scroll];
    [weak addObject:column];
    NSDictionary *prior = @{};
    NSUInteger reuse = 0;
    NSUInteger priorMounts = 0, priorRemovals = 0;
    BOOL codes = actions == w1 && n == 32 && override == 2;
    if (codes) h.oneTimeCodeKey = 1;
    BOOL editing = actions == w4_head || actions == w3_commit || actions == w3_cancel || actions == w3_refusal;
    int tag = 0;
    uint32_t generation = 0;
    for (int step = 0; step < count; ++step) {
        int action = actions[step];
        if (action == -15) {
            BasisEditorField *old = column.subviews[1];
            XCTAssertEqual(old.key, 2);
            tag = (int)old.tag;
            generation = old.generation;
            NSArray *fields = column.subviews;
            h = [self mount:h scale:override];
            [self checkReleased:column fields:fields];
            XCTAssertNil(scroll.delegate);
            XCTAssertNil(scroll.superview);
            XCTAssertNil(column.scrollView);
            column = h.editors;
            scroll = column.scrollView;
            [weak addObject:h];
            [weak addObject:column];
            [weak addObject:scroll];
            XCTAssertEqual(scroll.delegate, column);
            XCTAssertNotEqual(h.generation, generation);
            XCTAssertEqual(h.commits, 1);
            XCTAssertNotEqual(column.subviews[1], old);
            XCTAssertEqual(column.subviews[1].tag, tag);
            prior = @{};
            reuse = 0;
            priorMounts = [h stat:EDITOR_MOUNTS] - column.subviews.count;
            priorRemovals = [h stat:EDITOR_DISPOSALS];
        }
        h.reject = actions == w4_head && action == -101;
        WindowInput input = window_input(action);
        if (input.duplicate) XCTAssertTrue(basis_editor_fixture(h.instance, 109));
        if (input.duplicate && input.scroll >= 0 && !input.edit) {
            BasisEditorField *field = column.subviews[1];
            XCTAssertEqual(field.key, 2);
            tag = (int)field.tag;
        }
        if (input.edit) {
            BasisEditorField *target = nil;
            for (BasisEditorField *field in column.subviews)
                if (field.key == (action == -13 ? 3 : 2)) target = field;
            XCTAssertNotNil(target);
            if (input.edit == -4) {
                tag = (int)target.tag;
                generation = target.generation;
                XCTAssertTrue([target becomeFirstResponder]);
            } else if (input.edit == -8) {
                XCTAssertTrue([target resignFirstResponder]);
            } else {
                int edit = input.edit == -5 ? 2 : (input.edit == -6 ? 4 : 62);
                XCTAssertTrue([self action:edit host:h original:target]);
            }
            XCTAssertTrue(h.scheduled);
        }
        if (input.scroll >= 0 || input.scroll == -3) {
            scroll.contentOffset = CGPointMake(0, input.scroll == -3 ? scroll.contentSize.height - 120 : input.scroll/2.0);
            XCTAssertTrue(h.scheduled);
            if (action == -14) {
                BasisEditorField *field = column.subviews[1];
                XCTAssertEqual(field.key, 3);
                XCTAssertEqual(field.tag, tag);
                XCTAssertTrue(field.isFirstResponder);
                [field insertText:@"新"];
            }
        } else if (action == -2 || action == -16) {
            EditorValue late = e3_samples[4];
            late.text[0] = 0x65e7;
            if (editing || action == -16) late.version = 99;
            XCTAssertFalse([h sendSnapshot:&late generation:generation tag:tag]);
            if (action == -16) generation = h.generation;
        } else if (action <= -101) {
            XCTAssertTrue(basis_editor_fixture(h.instance, -action));
        } else {
            XCTAssertTrue(input.scroll == -1 || action == -15);
        }
        if (step && action != -15) XCTAssertEqual([h flush], action != -109 && !input.duplicate && !h.reject);
        if (input.duplicate || h.reject) XCTAssertTrue(h.scheduled);
        if (h.reject) XCTAssertTrue(h.rejectedHead);
        XCTAssertEqual(h.commits, [h stat:BASIS_COMMITS]);
        [h.view layoutIfNeeded];
        [column layoutIfNeeded];
        if (actions == w2_width && action == -103)
            XCTAssertEqual(scroll.contentSize.width, 299, @"Off-screen shrink n=%d scale=%g", n, scale);
        XCTAssertTrue(basis_editor_fixture(h.instance, h.reject ? 91 : 90));
        XCTAssertLessThanOrEqual(h.calls, 1);
        XCTAssertEqual(column.subviews.count, [h stat:EDITOR_COUNT]);
        XCTAssertEqual(priorMounts + column.mounts, [h stat:EDITOR_MOUNTS]);
        XCTAssertEqual(priorRemovals + column.removals, [h stat:EDITOR_DISPOSALS]);
        XCTAssertEqual(column.superview, scroll);
        XCTAssertTrue(CGRectEqualToRect(scroll.frame, h.view.bounds));
        XCTAssertTrue(CGPointEqualToPoint(scroll.bounds.origin, scroll.contentOffset));
        XCTAssertEqual(scroll.bounds.origin.x, 0);
        XCTAssertTrue(CGSizeEqualToSize(scroll.contentSize, column.contentSize));
        XCTAssertTrue(CGRectEqualToRect(column.frame, ((CGRect){CGPointZero, scroll.contentSize})));
        if (actions == w1) XCTAssertEqual(column.corrections, 0);
        XCTAssertEqual(column.drags + column.coastSamples + column.coastBatches + column.coastEnds, 0);
        NSMutableArray *rows = [NSMutableArray array];
        NSMutableDictionary *next = [NSMutableDictionary dictionary];
        NSUInteger rebound = 0;
        int first = 0;
        for (int i = 0; i < column.subviews.count; ++i) {
            BasisEditorField *field = column.subviews[i];
            [weak addObject:field];
            [self checkField:field host:h offset:EDITOR_ROW + i * EDITOR_STRIDE];
            XCTAssertTrue([field.allTargets containsObject:field]);
            if (!editing) {
                XCTAssertLessThanOrEqual(field.text.length, actions == w1 ? 0 : 1);
                XCTAssertFalse(field.isFirstResponder || field.markedTextRange);
            }
            if (!step && !i) {
                tag = (int)field.tag;
                generation = field.generation;
            }
            if (prior[@(field.tag)]) XCTAssertEqual(prior[@(field.tag)], field);
            else if ([prior.allValues containsObject:field]) ++rebound;
            next[@(field.tag)] = field;
            CGRect box = field.frame;
            CGRect onScreen = [field convertRect:field.bounds toView:h.view];
            XCTAssertEqual(box.origin.x, 0);
            XCTAssertEqual(onScreen.origin.x, 0);
            XCTAssertEqual([self pixels:box.size.width scale:scale], [self pixels:onScreen.size.width scale:scale]);
            XCTAssertEqual([self pixels:box.size.height scale:scale], [self pixels:onScreen.size.height scale:scale]);
            if (!first && CGRectIntersectsRect(onScreen, h.view.bounds)) first = field.key;
            NSString *text = actions == w1 ? @"" : [NSString stringWithFormat:@":%d",
                field.text.length ? [field.text characterAtIndex:0] : 0];
            if (editing) {
                EditorValue v = field.snapshot;
                text = [NSString stringWithFormat:@":%d:%d:%d:%d:%d:%d:%@", v.version, v.start, v.end,
                    v.marked_start, v.marked_end, v.focused, [self units:v]];
            }
            [rows addObject:[NSString stringWithFormat:@"%d:%ld:%ld:%ld:%ld:%ld%@", field.key,
                (long)field.tag, (long)[self pixels:box.origin.y scale:scale],
                (long)[self pixels:box.size.height scale:scale], (long)[self pixels:box.size.width scale:scale],
                (long)[self pixels:onScreen.origin.y scale:scale], text]];
        }
        if (input.duplicate && input.scroll >= 0) {
            // The scroll moved but the rejected tick published no controls.
            XCTAssertEqual(first, 0);
        } else {
            XCTAssertEqual(first, [h stat:EDITOR_FIRST]);
        }
        for (BasisEditorField *field in prior.allValues)
            if (![column.subviews containsObject:field]) [self checkDetached:field];
        if (codes) {
            int selected = [self codeTag:h key:1];
            if (step == 4 || step == 6) {
                XCTAssertEqual(rebound, 5);
                XCTAssertEqualObjects([NSSet setWithArray:prior.allValues], [NSSet setWithArray:next.allValues]);
            }
            if (step < 4) XCTAssertEqual(selected, tag);
            else if (step < 6) XCTAssertEqual(selected, 0);
            else XCTAssertTrue(selected > 0 && selected != tag);
            NSLog(@"Code W step=%d action=%d tag=%d", step, action, selected);
        }
        prior = next;
        XCTAssertEqual(column.reuses - reuse, rebound);
        reuse = column.reuses;
        NSMutableArray *stats = [NSMutableArray array];
        for (int i = 0; i < EDITOR_WINDOW_STATS; ++i) [stats addObject:@([h stat:i])];
        NSArray *work = @[@(h.calls), @(h.measured), @(column.frameWrites), @(column.updates),
                          @(column.allocations), @(column.reuses), @(rebound), @(column.peak)];
        NSArray *native = @[@(column.layouts), @(column.nativeMeasures), @(column.snapshots),
                            @(column.decisions), @(column.scrolls), @(column.corrections)];
        NSLog(@"BasisWindow mode=%d scale=%.0f %@ n=%d step=%d action=%d offset=%ld content=%ld,%ld rows=%@ work=%@ stats=%@ native=%@",
              override ? 2 : 0, scale, name, n, step, action, (long)[self pixels:scroll.bounds.origin.y scale:scale],
              (long)[self pixels:scroll.contentSize.width scale:scale],
              (long)[self pixels:scroll.contentSize.height scale:scale], [rows componentsJoinedByString:@"/"],
              [work componentsJoinedByString:@","], [stats componentsJoinedByString:@","],
              [native componentsJoinedByString:@","]);
        h.calls = 0;
    }
    // Teardown with both a queued scroll and a pending display link.
    if (actions == w1) {
        scroll.contentOffset = CGPointMake(0, 48);
        XCTAssertTrue(h.scheduled);
    }
    if (actions == w4_batch) {
        XCTAssertTrue(basis_editor_fixture(h.instance, 127));
        XCTAssertEqual([h stat:BASIS_PENDING], 1);
    }
    [self close:h];
    XCTAssertNil(scroll.delegate);
    XCTAssertNil(scroll.superview);
    XCTAssertNil(column.scrollView);
    NSLog(@"BasisWindow mode=%d scale=%.0f %@Close n=%d clean=1", override ? 2 : 0, scale, name, n);
}

- (void)testWindow {
    NSHashTable *weak = [NSHashTable weakObjectsHashTable];
    for (int i = 0; i < ROWS(window_sizes); ++i) {
        for (int scale = 2; scale >= 0; scale -= 2) @autoreleasepool {
            int n = window_sizes[i];
            [self windowReplay:n scale:scale weak:weak name:@"W1" actions:w1 count:ROWS(w1)];
            [self windowReplay:n scale:scale weak:weak name:@"W2" actions:w2 count:ROWS(w2)];
            [self windowReplay:n scale:scale weak:weak name:@"W2Width" actions:w2_width count:ROWS(w2_width)];
            [self windowReplay:n scale:scale weak:weak name:@"W2Pixel" actions:w2_pixel count:ROWS(w2_pixel)];
            [self windowReplay:n scale:scale weak:weak name:@"W3Commit" actions:w3_commit count:ROWS(w3_commit)];
            [self windowReplay:n scale:scale weak:weak name:@"W3Cancel" actions:w3_cancel count:ROWS(w3_cancel)];
            [self windowReplay:n scale:scale weak:weak name:@"W3Refusal" actions:w3_refusal count:ROWS(w3_refusal)];
            [self windowReplay:n scale:scale weak:weak name:@"W4Head" actions:w4_head count:ROWS(w4_head)];
            [self windowReplay:n scale:scale weak:weak name:@"W4Batch" actions:w4_batch count:ROWS(w4_batch)];
        }
    }
    NSPredicate *released = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
        @autoreleasepool { return !weak.allObjects.count; }
    }];
    [self expectationForPredicate:released evaluatedWithObject:self.window handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    XCTAssertEqualObjects(weak.allObjects, @[]);
}

// A genuinely removed control can cause synchronous callbacks on resign.
// At that point its replacement must already carry its final geometry and text.
- (void)testReplacementBeforeResign {
    FaultEditors *h = [self mount:nil];
    BasisEditorField *old = h.editors.subviews[2];
    XCTAssertTrue([old becomeFirstResponder] && [h flush]);
    __block NSString *replacement;
    __block CGRect box = CGRectZero;
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    id observer = [center addObserverForName:UITextFieldTextDidEndEditingNotification object:old
                                       queue:nil usingBlock:^(NSNotification *note) {
        BasisEditorField *live = h.editors.subviews[2];
        replacement = live.text;
        box = live.frame;
    }];
    XCTAssertTrue(basis_editor_fixture(h.instance, 10) && [h flush]);
    [center removeObserver:observer];
    XCTAssertEqualObjects(replacement, @"E");
    XCTAssertTrue(CGRectEqualToRect(box, CGRectMake(0, 96, 320, 48)));
    [self checkDetached:old];
    [self close:h];
}

- (void)testEditWhileMoveIsUnconfirmed {
    for (int i = 0; i < ROWS(window_sizes); ++i) {
        int n = window_sizes[i];
        XCTAssertTrue(basis_editor_fixture(0, n));
        FaultEditors *h = [self mount:nil scale:2];
        EditorColumn *column = h.editors;
        BasisEditorField *field = column.subviews[1];
        NSInteger tag = field.tag;
        XCTAssertTrue(basis_editor_fixture(h.instance, 128));
        h.reject = YES;
        XCTAssertFalse([h flush]);
        XCTAssertEqual(h.commits, 1);
        XCTAssertEqual([h stat:BASIS_NODES], 6);
        XCTAssertEqual([h stat:EDITOR_COUNT], 4);
        XCTAssertEqual(column.subviews.count, 4);
        for (int j = 0; j < 4; ++j) {
            BasisEditorField *shown = column.subviews[j];
            XCTAssertEqual(shown.key, j + 1);
            XCTAssertEqual([h stat:EDITOR_ROW + j*EDITOR_STRIDE], j ? j + 2 : 1);
        }
        h.reject = NO;
        XCTAssertTrue([field becomeFirstResponder]);
        [field insertText:@"新"];
        XCTAssertTrue([h flush]);
        XCTAssertTrue(basis_editor_fixture(h.instance, 90));
        XCTAssertEqual(h.commits, 2);
        XCTAssertEqual([h stat:BASIS_NODES], 7);
        XCTAssertEqual(column.peak, 5);
        XCTAssertEqual(column.allocations, 5);
        XCTAssertEqual(column.subviews.count, 5);
        XCTAssertEqual(column.subviews[4], field);
        XCTAssertEqual(field.tag, tag);
        XCTAssertEqual(field.frame.origin.y, n * 48.25 - 48.5);
        XCTAssertTrue(field.isFirstResponder);
        XCTAssertEqualObjects(field.text, @"新");
        [self checkField:field host:h offset:EDITOR_ROW + 4*EDITOR_STRIDE];
        [self close:h];
    }
}

- (void)publication:(const int *)pair stage:(int)stage scale:(CGFloat)scale closeQueued:(BOOL)closeQueued {
    PublicationInput p = publication_input(pair);
    XCTAssertTrue(basis_editor_fixture(0, 32));
    FaultEditors *h = [self mount:nil scale:scale];
    EditorColumn *column = h.editors;
    UIScrollView *scroll = column.scrollView;
    if (!p.moving) {
        scroll.contentOffset = CGPointMake(0, 120);
        XCTAssertTrue([column.subviews[2] becomeFirstResponder] && [h flush]);
    }
    BasisEditorField *field = column.subviews[1];
    XCTAssertEqual(field.key, p.moving ? 2 : 3);
    int tag = (int)field.tag;
    void (^input)(void) = ^{
        if (p.scroll_before) scroll.contentOffset = CGPointMake(0, 61);
        if (p.edit) {
            if (p.moving) XCTAssertTrue([field becomeFirstResponder] && [column synchronize]);
            [field insertText:@"新"];
            XCTAssertTrue([column synchronize]);
            if (p.moving) {
                XCTAssertTrue([field resignFirstResponder]);
                // On successful apply the column itself must synchronize this
                // final blur before detaching and reusing the departing field.
                if (stage != DURING_RETRY && stage != DIRECT_APPLY)
                    XCTAssertTrue([column synchronize]);
            }
        }
        if (p.to_front) XCTAssertTrue([h move:field to:0]);
        if (p.scroll_after) scroll.contentOffset = CGPointMake(0, 61);
    };
    XCTAssertTrue(basis_editor_fixture(h.instance, pair[0]));
    if (stage != DIRECT_APPLY) {
        if (stage == DURING_REFUSAL) h.duringApply = input;
        h.reject = YES;
        XCTAssertFalse([h flush]);
        h.duringApply = nil;
        h.reject = NO;
    }
    if (stage == BEFORE_RETRY) input();
    if (stage == DURING_RETRY || stage == DIRECT_APPLY) h.duringApply = input;
    XCTAssertTrue([h flush]);
    h.duringApply = nil;
    BOOL stale = p.moving && stage == AFTER_RETRY;
    if (stage == AFTER_RETRY && !stale) input();
    int count = stale ? 0 : p.edit*(p.moving ? 3 : 1) + p.to_front + p.scroll_before + p.scroll_after;
    int queued = [h stat:BASIS_QUEUED];
    XCTAssertEqual(queued, stage < DURING_RETRY ? 0 : count);
    if (closeQueued) {
        XCTAssertEqual(queued, 3);
        [self close:h];
        return;
    }
    XCTAssertTrue([h flush]);
    XCTAssertTrue(basis_editor_fixture(h.instance, 90));
    BOOL newer = p.scroll_before || p.scroll_after;
    BOOL front = p.to_front && !stale;
    BOOL retained = front && stage < DURING_RETRY;
    if (p.moving) {
        if (!retained) {
            EditorValue late = e3_samples[4];
            late.version = 99;
            XCTAssertFalse([h sendSnapshot:&late generation:h.generation tag:tag]);
        }
        scroll.contentOffset = CGPointMake(0, front ? 0 : 1424);
        XCTAssertTrue([h flush]);
        XCTAssertEqual([h stat:EDITOR_REORDERS], front ? 2 : 1);
    } else {
        XCTAssertEqual(scroll.bounds.origin.y, newer ? 61 : 170);
        XCTAssertEqual(column.corrections, !newer || stage == AFTER_RETRY);
        XCTAssertEqual([h stat:EDITOR_FIRST], newer ? 1 : 3);
        XCTAssertEqual(column.subviews.count, 5);
        for (int i = 0; i < 5; ++i) {
            BasisEditorField *row = column.subviews[i];
            XCTAssertEqual(row.key, newer ? (i ? i : 33) : i + 2);
        }
    }
    BasisEditorField *actual = column.subviews[p.moving ? (front ? 0 : 3) : (newer ? 3 : 1)];
    XCTAssertEqual(actual.key, p.moving ? 2 : 3);
    XCTAssertEqual(actual.tag == tag, !p.moving || retained);
    if (!p.moving || retained) XCTAssertEqual(actual, field);
    CGFloat y = p.moving ? (front ? 0 : 1495.5) : 146.5;
    CGRect screen = [actual convertRect:actual.bounds toView:h.view];
    XCTAssertEqual([self pixels:actual.frame.origin.y scale:scale], lround(y * scale));
    XCTAssertEqual([self pixels:screen.origin.y scale:scale], lround(y * scale) - lround(scroll.contentOffset.y * scale));
    XCTAssertEqualObjects(actual.text, p.edit && !stale ? @"新" : @"");
    XCTAssertEqual(actual.isFirstResponder, !p.moving);
    if (p.edit && !stale) {
        XCTAssertEqual(actual.snapshot.version, p.moving ? 3 : 2);
        XCTAssertEqual(actual.snapshot.start, 1);
        XCTAssertEqual(actual.snapshot.end, 1);
    }
    XCTAssertTrue(basis_editor_fixture(h.instance, 90));
    for (int i = 0; i < column.subviews.count; ++i)
        [self checkField:(BasisEditorField *)column.subviews[i] host:h offset:EDITOR_ROW + i*EDITOR_STRIDE];
    XCTAssertEqual([h stat:BASIS_QUEUED], 0);
    XCTAssertEqual(column.texts + column.selections + column.nativeMeasures, 0);
    XCTAssertLessThanOrEqual(column.peak, 5);
    XCTAssertLessThanOrEqual([h stat:EDITOR_PEAK_NODES], 8);
    NSUInteger corrections = column.corrections;
    int calls = h.calls;
    XCTAssertTrue([h flush]);
    XCTAssertEqual(h.calls, calls);
    XCTAssertEqual(column.corrections, corrections);
    NSLog(@"Publication scale=%.0f stage=%d source=%d input=%d queued=%d offset=%.0f key=%d y=%ld version=%d",
          scale, stage, pair[0], pair[1], queued, scroll.bounds.origin.y, actual.key,
          lround(actual.frame.origin.y * scale), actual.snapshot.version);
    [self close:h];
}

- (void)testPublication {
    int cases = 0;
    for (int scale = 2; scale <= 3; ++scale)
        for (int stage = DURING_REFUSAL; stage <= DIRECT_APPLY; ++stage)
            for (int i = 0; i < ROWS(publication); ++i) @autoreleasepool {
                [self publication:publication[i] stage:stage scale:scale closeQueued:NO];
                ++cases;
            }
    XCTAssertEqual(cases, 70);
    [self publication:publication[0] stage:DURING_RETRY scale:2 closeQueued:YES];
}

- (void)testPixelEdges {
    NSUInteger mismatches = 0;
    for (int i = 0; i < ROWS(window_sizes); ++i) {
        int n = window_sizes[i];
        XCTAssertTrue(basis_editor_fixture(0, n));
        FaultEditors *h = [self mount:nil scale:3];
        UIScrollView *scroll = h.editors.scrollView;
        XCTAssertEqual(scroll.traitCollection.displayScale, 3);
        for (int j = 0; j < ROWS(window_edges); ++j) {
            int px = window_edges[j];
            scroll.contentOffset = CGPointMake(0, px / 3.);
            XCTAssertTrue([h flush]);
            [h.view layoutIfNeeded];
            XCTAssertTrue(basis_editor_fixture(h.instance, 90));
            XCTAssertEqual([self pixels:scroll.bounds.origin.y scale:3], px);
            NSArray *fields = h.editors.subviews;
            NSMutableArray *keys = [NSMutableArray array];
            for (BasisEditorField *field in fields) {
                [keys addObject:@(field.key)];
                XCTAssertEqual(field.key, keys.count);
            }
            BasisEditorField *fourth = fields[3];
            CGRect screen = [fourth convertRect:fourth.bounds toView:h.view];
            NSInteger y = [self pixels:screen.origin.y scale:3];
            XCTAssertEqual(y, 434 - px);
            NSLog(@"PixelEdge n=%d px=%d y4=%ld keys=%@", n, px, (long)y, [keys componentsJoinedByString:@","]);
            if (fields.count != 4 + (y < 360)) ++mismatches;
        }
        [self close:h];
    }
    XCTAssertEqual(mismatches, 0);
}

- (void)testWindowBounds {
    XCTAssertTrue(basis_editor_fixture(0, 32));
    FaultEditors *h = [self mount:nil];
    UIScrollView *scroll = h.editors.scrollView;
    CGFloat scale = scroll.traitCollection.displayScale;
    // Exercise both sides of fractional row edges on the actual device.
    for (int key = 1; key <= 28; ++key) {
        CGFloat bottom = round((key*48 + (key/2)*0.5)*scale)/scale;
        for (int prior = 1; prior >= 0; --prior) {
            scroll.contentOffset = CGPointMake(0, bottom - prior/scale);
            XCTAssertTrue([h flush]);
            XCTAssertEqual([h stat:EDITOR_FIRST], key + 1 - prior);
            XCTAssertTrue(basis_editor_fixture(h.instance, 90));
        }
    }
    scroll.contentOffset = CGPointMake(0, 1424);
    XCTAssertTrue([h flush]);
    XCTAssertEqual([h stat:EDITOR_FIRST], 30);
    NSUInteger scrolls = h.editors.scrolls;
    for (NSNumber *height in @[@200, @120]) {
        h.view.frame = CGRectMake(0, 0, 320, height.doubleValue);
        [h.view setNeedsLayout];
        [h.view layoutIfNeeded];
        XCTAssertTrue([h flush]);
        XCTAssertEqual(scroll.bounds.origin.y, 1344);
        XCTAssertEqual([h stat:EDITOR_FIRST], 28);
        XCTAssertEqual(h.editors.scrolls, scrolls);
        XCTAssertFalse(h.scheduled);
    }
    [self close:h];
}

- (void)checkDetached:(BasisEditorField *)field {
    XCTAssertNil(field.textContentType);
    XCTAssertNil(field.column);
    XCTAssertNil(field.superview);
    XCTAssertNil(field.delegate);
    XCTAssertFalse(field.isFirstResponder);
    XCTAssertFalse(field.allControlEvents & UIControlEventAllEditingEvents);
}

- (void)checkReleased:(EditorColumn *)column fields:(NSArray *)fields {
    for (BasisEditorField *field in fields) [self checkDetached:field];
    XCTAssertEqual(column.subviews.count, 0);
    XCTAssertEqual(column.mounts, column.removals);
    XCTAssertNil(column.schedule);
    XCTAssertNil(column.superview);
}

- (void)close:(FaultEditors *)h {
    EditorColumn *column = h.editors;
    NSArray *fields = column.subviews;
    int instance = h.instance;
    XCTAssertTrue([h close]);
    XCTAssertEqual(basis_stat(instance, BASIS_SCOPES), -1);
    XCTAssertFalse(h.scheduled);
    XCTAssertFalse(h.generation);
    XCTAssertNil(h.column);
    XCTAssertNil(h.editors);
    XCTAssertEqual(h.paragraphs.count, 0);
    [self checkReleased:column fields:fields];
    [h beginAppearanceTransition:NO animated:NO];
    [h.view removeFromSuperview];
    [h endAppearanceTransition];
}

// Native actions go through UITextInput. Only already captured (stale)
// callbacks are replayed as snapshots, with their original host and tag.
- (BOOL)action:(int)action host:(FaultEditors *)h original:(BasisEditorField *)b {
    const EditorValue *v = action < ROWS(e3_samples) ? &e3_samples[action] : NULL;
    switch (action) {
        case 0: return YES;
        case 1: return [b becomeFirstResponder];
        case 2:
            [b setMarkedText:[NSString stringWithCharacters:v->text length:v->units]
               selectedRange:NSMakeRange(v->start, v->end - v->start)];
            return YES;
        case 3: return [h move:b to:0];
        case 4: case 60:
            [b insertText:[NSString stringWithCharacters:v->text length:v->units]];
            return YES;
        case 61: {
            UITextPosition *a = [b positionFromPosition:b.beginningOfDocument offset:v->start];
            UITextPosition *z = [b positionFromPosition:b.beginningOfDocument offset:v->end];
            b.selectedTextRange = [b textRangeFromPosition:a toPosition:z];
            return YES;
        }
        case 62: [b setMarkedText:@"" selectedRange:NSMakeRange(0, 0)]; [b unmarkText]; return YES;
        case 63: [b unmarkText]; return YES;
        case 18: case 64: case 65: case 66:
            return [h sendSnapshot:action == 18 ? &e3_samples[66] : v
                        generation:b.generation tag:(int32_t)b.tag];
        default: return basis_editor_fixture(h.instance, action);
    }
}

- (void)checkField:(BasisEditorField *)field host:(FaultEditors *)h offset:(int)offset {
    XCTAssertEqual(field.class, BasisEditorField.class);
    XCTAssertEqual(field.column, h.editors);
    XCTAssertEqual(field.window, self.window);
    XCTAssertEqual(field.delegate, field);
    XCTAssertFalse(field.hidden);
    XCTAssertEqual(field.generation, h.generation);
    XCTAssertEqual(field.key, [h stat:offset+EDITOR_KEY]);
    XCTAssertEqual(field.tag, [h stat:offset+EDITOR_TAG]);
    NSMutableArray *identity = [NSMutableArray array];
    for (int j = EDITOR_KEY; j <= EDITOR_NODE_GEN; ++j) {
        int item = [h stat:offset+j];
        XCTAssertGreaterThanOrEqual(item, 0);
        [identity addObject:@(item)];
    }
    if (!self.identities[@(field.tag)]) self.identities[@(field.tag)] = identity;
    XCTAssertEqualObjects(self.identities[@(field.tag)], identity);
    EditorValue v = field.snapshot;
    XCTAssertEqual(v.focused, field.isFirstResponder);
    XCTAssertEqual(v.units, field.text.length);
    XCTAssertEqual(v.marked_start >= 0, field.markedTextRange != nil);
    if (v.focused) {
        XCTAssertNotNil(field.selectedTextRange);
        XCTAssertEqual(v.start, [field offsetFromPosition:field.beginningOfDocument toPosition:field.selectedTextRange.start]);
        XCTAssertEqual(v.end, [field offsetFromPosition:field.beginningOfDocument toPosition:field.selectedTextRange.end]);
    }
    int values[] = {v.version,v.start,v.end,v.marked_start,v.marked_end,v.focused,v.units};
    for (int j = 0; j < ROWS(values); ++j)
        XCTAssertEqual([h stat:offset+EDITOR_VERSION+j], values[j], @"key=%d field=%d", field.key, j);
    for (int j = 0; j < v.units; ++j)
        XCTAssertEqual([h stat:offset+EDITOR_TEXT+j], [field.text characterAtIndex:j]);
}

- (NSString *)units:(EditorValue)v {
    NSMutableArray *text = [NSMutableArray array];
    for (int i = 0; i < v.units; ++i) [text addObject:@(v.text[i])];
    return [text componentsJoinedByString:@","];
}

- (void)replay:(int)track path:(int)path {
    FaultEditors *h = [self mount:nil];
    BasisEditorField *original = h.editors.subviews[1];
    NSArray *previous = @[];
    int count = track == 3 ? ROWS(e3) : track == 2 ? ROWS(e2) : ROWS(e1);
    int step = 0;
    for (int k = 0; k < count; ++k) {
        if (track == 3 && e3[k][0] != path) continue;
        int action = track == 3 ? e3[k][1] : track == 2 ? e2[k] : e1[k][path == 1];
        BOOL accepted = YES;
        if (action == 80) {
            EditorColumn *retired = h.editors;
            h = [self mount:h];
            [self checkReleased:retired fields:previous];
            previous = @[];
        } else if (step) {
            h.calls = h.boxes = h.values = 0;
            h.reject = action == 3;
            accepted = [self action:action host:h original:original];
            if (track != 3) XCTAssertEqual(accepted, action != 18);
            if (action == 1 || action == 2 || action == 4 || (60 <= action && action <= 63))
                XCTAssertTrue(h.scheduled, @"missing notification for %d", action);
            XCTAssertEqual([h flush], action != 3 && action != 14);
        }
        EditorColumn *column = h.editors;
        [column layoutIfNeeded];
        int n = [h stat:EDITOR_COUNT];
        XCTAssertLessThanOrEqual(h.calls, 1);
        XCTAssertEqual(column.subviews.count, n);
        XCTAssertEqual(column.mounts, [h stat:EDITOR_MOUNTS]);
        XCTAssertEqual(column.removals, [h stat:EDITOR_DISPOSALS]);
        XCTAssertTrue(CGRectEqualToRect(column.frame, h.view.bounds));
        XCTAssertTrue(CGSizeEqualToSize(column.contentSize, CGSizeMake(n ? 320 : 0, n*48)));
        XCTAssertGreaterThanOrEqual(column.layouts, column.mounts);
        NSMutableArray *keys = [NSMutableArray array], *shown = [NSMutableArray array];
        for (BasisEditorField *old in previous) {
            if (![column.subviews containsObject:old]) [self checkDetached:old];
        }
        for (int i = 0; i < n; ++i) {
            int offset = EDITOR_ROW + i*EDITOR_STRIDE;
            int key = [h stat:offset+EDITOR_KEY];
            [keys addObject:@(key)];
            BasisEditorField *logical = nil;
            for (BasisEditorField *f in column.subviews) if (f.key == key) logical = f;
            XCTAssertNotNil(logical);
            [self checkField:logical host:h offset:offset];
            BasisEditorField *field = column.subviews[i];
            for (BasisEditorField *old in previous) if (old.key == field.key) XCTAssertEqual(old, field);
            XCTAssertTrue(CGRectEqualToRect(field.frame, CGRectMake(0, i*48, 320, 48)));
            EditorValue v = field.snapshot;
            if (track == 2) {
                [shown addObject:[NSString stringWithFormat:@"%d:%ld:%@:%d,%d,%d,%d,%d,%d",
                    field.key,(long)field.tag,[self units:v],v.version,v.start,v.end,v.marked_start,v.marked_end,v.focused]];
            } else {
                [shown addObject:@(field.key)];
                XCTAssertEqual(field.tag, field.key-'A'+1);
                if (field.key != 'B') XCTAssertEqualObjects(field.text, ([NSString stringWithFormat:@"%c",field.key]));
                if (track == 3) XCTAssertEqual(field.key, 'A'+i);
            }
        }
        previous = column.subviews;
        NSMutableString *line = [NSMutableString stringWithFormat:@"E%d path=%d step=%d action=%d",track,path,step,action];
        if (track == 3) [line appendFormat:@" accepted=%d",accepted];
        else [line appendFormat:@" keys=%@ shown=%@",[keys componentsJoinedByString:@","],
                  [shown componentsJoinedByString:track == 1 ? @"," : @"/"]];
        if (track == 1) [line appendFormat:@" base=%lu",(unsigned long)h.commits];
        if (track == 2) [line appendFormat:@" content=%.0f,%.0f",column.contentSize.width,column.contentSize.height];
        else {
            BasisEditorField *b = track == 1 ? original : column.subviews[1];
            EditorValue v = b.snapshot;
            [line appendFormat:@" edit=%d,%d,%d,%d,%d,%d,%@",v.version,v.start,v.end,v.marked_start,v.marked_end,v.focused,[self units:v]];
        }
        [line appendFormat:@" work=%d,",h.calls];
        if (track == 1) [line appendFormat:@"%d,%d,",h.boxes,h.values];
        [line appendFormat:@"%ld,%lu,%lu",(long)h.measured,(unsigned long)column.frameWrites,(unsigned long)column.updates];
        if (track == 3) [line appendFormat:@",%lu,%lu",(unsigned long)column.texts,(unsigned long)column.selections];
        [line appendString:@" stats="];
        int limit = track == 1 ? EDITOR_RETRY+1 : track == 2 ? EDITOR_PENDING_WRITES : EDITOR_STATS;
        for (int j = 0; j < limit; ++j) [line appendFormat:@"%@%d",j ? @"," : @"",[h stat:j]];
        NSLog(@"BasisEditor %@ layouts=%lu snapshots=%lu setters=%lu measures=%lu decisions=%lu",line,(unsigned long)column.layouts,
              (unsigned long)column.snapshots,(unsigned long)column.selectionWrites,
              (unsigned long)column.nativeMeasures,(unsigned long)column.decisions);
        ++step;
        if (track == 1 && path == 2 && h.reject) break;
    }
    [self close:h];
    NSLog(@"BasisEditor E%dClose path=%d clean=1", track,path);
}

- (void)testRegistration {
    // Compare image registrations with controls from each real editor root.
    unsigned int count = 0;
    const char **names = objc_copyClassNamesForImage(class_getImageName(CounterController.class), &count);
    NSMutableSet *types = [NSMutableSet set];
    for (unsigned int i = 0; i < count; ++i) {
        Class cls = objc_getClass(names[i]);
        if ([cls conformsToProtocol:@protocol(UITextInput)] || [cls isSubclassOfClass:UILabel.class] ||
            [cls isSubclassOfClass:UIButton.class]) [types addObject:NSStringFromClass(cls)];
    }
    free(names);
    CounterController *live = (CounterController *)self.window.rootViewController;
    XCTAssertEqual(live.editors.subviews.count, 3);
    NSMutableSet *seen = [NSMutableSet set];
    for (BasisEditorField *field in live.editors.subviews) {
        XCTAssertEqual(field.class, BasisEditorField.class);
        XCTAssertTrue([field isKindOfClass:UITextField.class]);
        XCTAssertEqual(field.delegate, field);
        XCTAssertTrue([field.allTargets containsObject:field]);
        [seen addObject:NSStringFromClass(field.class)];
    }
    XCTAssertTrue(basis_editor_fixture(0, 6));
    FaultEditors *article = [FaultEditors new];
    article.view.frame = self.window.bounds;
    [article beginAppearanceTransition:YES animated:NO];
    [self.window addSubview:article.view];
    [article endAppearanceTransition];
    [seen addObject:NSStringFromClass(article.headline.class)];
    [seen addObject:NSStringFromClass(article.preview.class)];
    [self close:article];

    XCTAssertTrue(basis_editor_fixture(0, 7));
    FaultEditors *interactive = [self mount:nil];
    XCTAssertTrue([interactive.preview accessibilityActivate] && [interactive flush]);
    ArticleDetail *detail = interactive.detail;
    XCTAssertTrue([detail.openDrawer accessibilityActivate] && [interactive flush]);
    ArticleDetail *drawer = interactive.drawer;
    XCTAssertNotNil(drawer);
    for (UIButton *control in @[detail.back, detail.openDrawer, drawer.back]) {
        XCTAssertEqual(control.allControlEvents, UIControlEventTouchUpInside);
        [seen addObject:NSStringFromClass(control.class)];
    }
    XCTAssertEqualObjects(seen, types);
    [self close:interactive];
    XCTAssertNil(drawer.owner);
    XCTAssertNil(drawer.drag.view);
    XCTAssertNil(drawer.superview);
    XCTAssertFalse(drawer.back.allControlEvents || detail.back.allControlEvents || detail.openDrawer.allControlEvents);
}

- (void)testPendingAndInFlight {
    FaultEditors *h = [self mount:nil];
    BasisEditorField *b = h.editors.subviews[1];
    XCTAssertTrue([b becomeFirstResponder]);
    XCTAssertTrue([h move:b to:0]);
    XCTAssertTrue([h flush]);
    NSUInteger writes = h.editors.updates;
    XCTAssertTrue(basis_editor_fixture(h.instance, 6));
    h.duringApply = ^{ [b insertText:@"你"]; };
    XCTAssertTrue([h flush]);
    h.duringApply = nil;
    XCTAssertEqual([h stat:BASIS_QUEUED], 1);
    XCTAssertTrue(h.scheduled);
    XCTAssertTrue([h flush]);
    XCTAssertEqual([h stat:BASIS_QUEUED], 0);
    XCTAssertEqual(h.editors.updates, writes);
    XCTAssertEqualObjects(b.text, @"你");
    [self checkField:b host:h offset:EDITOR_ROW];
    XCTAssertTrue(basis_editor_fixture(h.instance, 17));
    XCTAssertEqual([h stat:BASIS_PENDING], 1);
    [self close:h];
}

- (void)testInputLimit {
    FaultEditors *h = [self mount:nil];
    BasisEditorField *field = h.editors.subviews[1];
    XCTAssertTrue([field becomeFirstResponder]);
    XCTAssertTrue([h flush]);
    NSString *limit = [@"" stringByPaddingToLength:EDITOR_UNITS withString:@"a" startingAtIndex:0];
    [field insertText:limit];
    XCTAssertTrue([h flush]);
    XCTAssertEqualObjects(field.text, limit);
    NSUInteger decisions = h.editors.decisions;
    [field insertText:@"😀"];
    XCTAssertTrue([h flush]);
    XCTAssertEqualObjects(field.text, limit);
    [field replaceRange:field.selectedTextRange withText:@"a"];
    [field setMarkedText:@"ni" selectedRange:NSMakeRange(2, 0)];
    XCTAssertTrue([h flush]);
    XCTAssertEqualObjects(field.text, limit);
    XCTAssertNil(field.markedTextRange);
    XCTAssertGreaterThanOrEqual(h.editors.decisions, decisions+3);
    XCTAssertEqual(h.editors.snapshots, 2);
    UITextPosition *a = [field positionFromPosition:field.endOfDocument offset:-2];
    field.selectedTextRange = [field textRangeFromPosition:a toPosition:field.endOfDocument];
    [field setMarkedText:@"ni" selectedRange:NSMakeRange(2, 0)];
    XCTAssertNotNil(field.markedTextRange);
    [field setMarkedText:@"nin" selectedRange:NSMakeRange(3, 0)];
    [field insertText:@"你们好"];
    XCTAssertTrue([h flush]);
    XCTAssertNotNil(field.markedTextRange);
    XCTAssertTrue([field.text hasSuffix:@"ni"]);
    [field insertText:@"😀"];
    XCTAssertTrue([h flush]);
    XCTAssertNil(field.markedTextRange);
    XCTAssertTrue([field.text hasSuffix:@"😀"]);
    XCTAssertEqual(field.text.length, EDITOR_UNITS);
    XCTAssertEqual(h.editors.snapshots, 4);
    [self checkField:field host:h offset:EDITOR_ROW+EDITOR_STRIDE];
    [self close:h];
}

- (void)checkHandover:(BasisEditorField *)field host:(FaultEditors *)h
                index:(int)index expected:(int)action {
    [self checkField:field host:h offset:EDITOR_ROW+index*EDITOR_STRIDE];
    const EditorValue *expected = &e3_samples[action];
    EditorValue live = field.snapshot;
    XCTAssertEqual(live.version, expected->version);
    XCTAssertEqual(live.focused, expected->focused);
    XCTAssertEqual(live.marked_start, expected->marked_start);
    XCTAssertEqual(live.marked_end, expected->marked_end);
    XCTAssertFalse(editor_text_differs(&live, expected));
    XCTAssertFalse(editor_selection_differs(&live, expected));
}

- (void)testHandover {
    for (int path = 0; path < ROWS(handover); ++path) @autoreleasepool {
        int before = handover[path][0], after = handover[path][1];
        FaultEditors *h = [self mount:nil];
        EditorColumn *retired = h.editors;
        NSArray *previous = retired.subviews;
        BasisEditorField *old = previous[1];
        [self checkField:old host:h offset:EDITOR_ROW+EDITOR_STRIDE];
        XCTAssertTrue([self action:1 host:h original:old] && [h flush]);
        XCTAssertTrue([self action:2 host:h original:old]);
        if (before != 2) {
            XCTAssertTrue([h flush]);
            if (before != 0) {
                XCTAssertTrue(basis_editor_fixture(h.instance, 74) && [h flush]);
                XCTAssertEqual([h stat:EDITOR_PENDING_WRITES], 1);
            }
        }
        if (before == 3) {
            h.reject = YES;
            XCTAssertTrue([h move:old to:0]);
            XCTAssertFalse([h flush]);
        } else if (!after) {
            XCTAssertTrue([self action:before host:h original:old]);
        }
        h = [self mount:h];
        [self checkReleased:retired fields:previous];
        int index = before == 3 ? 0 : 1;
        BasisEditorField *b = h.editors.subviews[index];
        XCTAssertNotEqual(old, b);
        XCTAssertEqual(b.key, 'B');
        XCTAssertEqual(b.tag, old.tag);
        XCTAssertNotEqual(b.generation, old.generation);
        XCTAssertFalse([self action:66 host:h original:old]);
        EditorValue initial = b.snapshot;
        for (int i = 0; i < 4; ++i) {
            if (i) XCTAssertTrue([h flush]);
            [self checkHandover:b host:h index:index expected:after ? 2 : before];
            XCTAssertEqual([h stat:EDITOR_PENDING_WRITES], 0);
            XCTAssertEqual(h.editors.snapshots, 0);
            XCTAssertEqual(h.calls, 1);
        }
        if (after) {
            XCTAssertTrue(basis_editor_fixture(h.instance, 74) && [h flush]);
            XCTAssertEqual([h stat:EDITOR_PENDING_WRITES], 1);
            [self checkHandover:b host:h index:index expected:2];
            XCTAssertTrue([self action:after host:h original:b] && [h flush]);
            XCTAssertEqual([h stat:EDITOR_PENDING_WRITES], 0);
            [self checkHandover:b host:h index:index expected:after];
        }
        NSString *ended = b.text;
        XCTAssertEqual(b.snapshot.version, 3);
        XCTAssertNil(b.markedTextRange);
        XCTAssertFalse(basis_editor_fixture(h.instance, 75));
        XCTAssertTrue(basis_editor_fixture(h.instance, 76) && [h flush]);
        [self checkField:b host:h offset:EDITOR_ROW+index*EDITOR_STRIDE];
        XCTAssertEqualObjects(b.text, @"好");
        XCTAssertEqual(b.snapshot.version, 3);
        XCTAssertEqual(b.snapshot.start, 1);
        XCTAssertEqual(b.snapshot.end, 1);
        XCTAssertTrue(b.isFirstResponder);
        XCTAssertEqual(h.editors.snapshots, after ? 1 : 0);
        XCTAssertEqual(h.editors.updates, 4);
        XCTAssertEqual(h.calls, 2);
        XCTAssertEqual([h stat:EDITOR_PENDING_WRITES], 0);
        [self close:h];
        NSLog(@"Handover path=%d before=%d after=%d version=%d mark=%d,%d ended=%@ write=好 clean=1",
              path, before, after, initial.version, initial.marked_start, initial.marked_end, ended);
    }
}

- (void)testHandoverBeforeWindow {
    FaultEditors *old = [self mount:nil];
    BasisEditorField *field = old.editors.subviews[1];
    XCTAssertTrue([field becomeFirstResponder] && [old flush]);
    [field setMarkedText:@"ni" selectedRange:NSMakeRange(2, 0)];
    FaultEditors *h = [FaultEditors new];
    XCTAssertTrue([h inheritSession:old]);
    [old.view removeFromSuperview];
    h.view.frame = CGRectMake(0, 0, 320, 120);
    XCTAssertFalse([h flush]);
    XCTAssertNil(h.column);
    XCTAssertEqual(h.commits, 0);
    XCTAssertTrue(h.scheduled);
    [self.window addSubview:h.view];
    XCTAssertTrue([h flush]);
    XCTAssertEqual(h.commits, 1);
    [self checkHandover:h.editors.subviews[1] host:h index:1 expected:2];
    [self close:h];
}

- (void)testHandoverInteriorSelection {
    FaultEditors *h = [self mount:nil];
    BasisEditorField *old = h.editors.subviews[1];
    XCTAssertTrue([old becomeFirstResponder]);
    XCTAssertTrue([h flush]);
    [old insertText:@"😀字中"];
    UITextPosition *a = [old positionFromPosition:old.beginningOfDocument offset:2];
    UITextPosition *z = [old positionFromPosition:a offset:1];
    old.selectedTextRange = [old textRangeFromPosition:a toPosition:z];
    [old setMarkedText:@"nin" selectedRange:NSMakeRange(1, 1)];
    XCTAssertTrue([h flush]);
    XCTAssertEqualObjects(old.text, @"😀nin中");
    XCTAssertEqual(old.snapshot.marked_start, 2);
    XCTAssertEqual(old.snapshot.marked_end, 5);
    XCTAssertEqual(old.snapshot.start, 3);
    XCTAssertEqual(old.snapshot.end, 4);
    h = [self mount:h];
    BasisEditorField *b = h.editors.subviews[1];
    [self checkField:b host:h offset:EDITOR_ROW+EDITOR_STRIDE];
    XCTAssertEqualObjects(b.text, @"😀nin中");
    XCTAssertEqual(b.snapshot.marked_start, 2);
    XCTAssertEqual(b.snapshot.marked_end, 5);
    XCTAssertEqual(b.snapshot.start, 3);
    XCTAssertEqual(b.snapshot.end, 4);
    XCTAssertEqual(h.editors.snapshots, 0);
    [b insertText:@"您"];
    XCTAssertTrue([h flush]);
    XCTAssertEqualObjects(b.text, @"😀您中");
    XCTAssertNil(b.markedTextRange);
    [self checkField:b host:h offset:EDITOR_ROW+EDITOR_STRIDE];
    [self close:h];
}

- (void)testRelease {
    NSHashTable *weak = [NSHashTable weakObjectsHashTable];
    for (int i = 0; i < 3; ++i) @autoreleasepool {
        FaultEditors *h = [self mount:nil];
        [weak addObject:h];
        [weak addObject:h.editors];
        for (BasisEditorField *field in h.editors.subviews) [weak addObject:field];
        BasisEditorField *b = h.editors.subviews[1];
        XCTAssertTrue([b becomeFirstResponder]);
        if (i) XCTAssertTrue([h flush]); // fixture 74 targets native revision 2
        [b setMarkedText:@"ni" selectedRange:NSMakeRange(2, 0)];
        XCTAssertTrue(h.scheduled);
        if (i) {
            h = [self mount:h];
            [weak addObject:h];
            [weak addObject:h.editors];
            for (BasisEditorField *field in h.editors.subviews) [weak addObject:field];
            BasisEditorField *fresh = h.editors.subviews[1];
            XCTAssertNotNil(fresh.markedTextRange);
            if (i == 2) {
                XCTAssertTrue(basis_editor_fixture(h.instance, 74) && [h flush]);
                XCTAssertEqual([h stat:EDITOR_PENDING_WRITES], 1);
            }
        }
        [self close:h];
    }
    NSPredicate *released = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
        @autoreleasepool { return !weak.allObjects.count; }
    }];
    // Passing the weak table itself to XCTest keeps its members alive
    // while the expectation is describing its object.
    [self expectationForPredicate:released evaluatedWithObject:self.window handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    XCTAssertEqualObjects(weak.allObjects, @[]);
}

- (int)codeTag:(FaultEditors *)h key:(int)key {
    XCTAssertFalse(h.passkeyActive);
    int tag = 0;
    for (BasisEditorField *field in h.editors.orderedFields) {
        if (field.key == key) {
            XCTAssertEqualObjects(field.textContentType, UITextContentTypeOneTimeCode);
            tag = (int)field.tag;
        } else {
            XCTAssertNil(field.textContentType);
        }
    }
    return tag;
}

- (void)testOneTimeCode {
    FaultEditors *h = [self mount:nil scale:2];
    EditorColumn *c = h.editors;
    NSArray<BasisEditorField *> *initial = c.orderedFields;
    BasisEditorField *b = initial[1];
    int tag = (int)b.tag;
    uint32_t generation = h.generation;
    XCTAssertEqual([self codeTag:h key:0], 0);
    h.oneTimeCodeKey = 'B';
    EditorValue late = {0};
    NSString *code = @"888888";
    for (int step = 0; step < ROWS(otp_fill); step++) {
        int action = otp_fill[step];
        switch (action) {
        case 0: break;
        case 1: XCTAssertTrue([b becomeFirstResponder]); break;
        case 81:
            [b replaceRange:b.selectedTextRange withText:code];
            b.selectedTextRange = [b textRangeFromPosition:b.endOfDocument toPosition:b.endOfDocument];
            XCTAssertTrue(h.scheduled);
            break;
        case 82: [b sendActionsForControlEvents:UIControlEventEditingChanged]; break;
        case 3: XCTAssertTrue([h move:b to:0]); break;
        case 83: XCTAssertFalse(basis_editor_fixture(h.instance, action)); break;
        case 19: XCTAssertTrue(basis_editor_fixture(h.instance, action)); break;
        case 18: XCTAssertFalse([h sendSnapshot:&late generation:generation tag:tag]); break;
        default: XCTFail(@"Unknown fill action");
        }
        if (step) XCTAssertTrue([h flush]);
        [h.view layoutIfNeeded];
        XCTAssertLessThanOrEqual(h.calls, 1);
        XCTAssertEqual(h.commits, [h stat:BASIS_COMMITS]);
        XCTAssertEqual(c.texts + c.selections + c.selectionWrites, 0);
        XCTAssertEqual(c.snapshots, MIN(step, 2));
        XCTAssertEqual(c.removals, step >= 7);
        NSString *order = step < 5 ? @"ABC" : step < 7 ? @"BAC" : @"AC";
        XCTAssertEqual(c.orderedFields.count, order.length);
        XCTAssertTrue(CGSizeEqualToSize(c.contentSize, CGSizeMake(320, 48 * order.length)));
        for (int i = 0; i < order.length; i++) {
            BasisEditorField *field = c.orderedFields[i];
            XCTAssertEqual(field, initial[[order characterAtIndex:i] - 'A']);
            XCTAssertEqual(field, c.subviews[i]);
            XCTAssertTrue(CGRectEqualToRect(field.frame, CGRectMake(0, 48*i, 320, 48)));
            [self checkField:field host:h offset:EDITOR_ROW + i * EDITOR_STRIDE];
            if (field != b) {
                XCTAssertFalse(field.isFirstResponder);
                XCTAssertEqual(field.snapshot.version, 0);
                XCTAssertEqualObjects(field.text, field.key == 'A' ? @"A" : @"C");
            }
        }
        int selected = [self codeTag:h key:'B'];
        if (step < 7) {
            XCTAssertEqual(selected, tag);
            XCTAssertEqual(b.snapshot.version, MIN(step, 2));
            XCTAssertTrue([b.text isEqualToString:step >= 2 ? code : @""]);
            XCTAssertEqual(b.snapshot.start, step >= 2 ? 6 : 0);
            XCTAssertEqual(b.snapshot.end, b.snapshot.start);
            XCTAssertEqual(b.snapshot.marked_start, -1);
            XCTAssertEqual(b.snapshot.marked_end, -1);
            XCTAssertEqual(b.isFirstResponder, step > 0);
            if (step == 2) { late = b.snapshot; late.version++; }
        } else {
            [self checkDetached:b];
            XCTAssertEqual(selected, 0);
        }
        NSMutableArray *stats = [NSMutableArray array];
        for (int i = 0; i < EDITOR_STATS; ++i) [stats addObject:@([h stat:i])];
        NSLog(@"Code F step=%d action=%d tag=%d work=%d,%ld,%lu,%lu stats=%@ native=%lu,%lu,%lu,%lu",
              step, action, selected, h.calls, (long)h.measured, (unsigned long)c.frameWrites,
              (unsigned long)c.updates, [stats componentsJoinedByString:@","], (unsigned long)c.layouts,
              (unsigned long)c.nativeMeasures, (unsigned long)c.snapshots, (unsigned long)c.decisions);
        h.calls = 0;
    }
    [self close:h];
    NSLog(@"Code F clean=1");

    // Switching keys is independent of the current visual order. A handover
    // keeps the choice, and clears it on the old physical controls.
    FaultEditors *old = [self mount:nil];
    old.oneTimeCodeKey = 'A';
    XCTAssertEqual([self codeTag:old key:'A'], 1);
    old.oneTimeCodeKey = 'C';
    XCTAssertEqual([self codeTag:old key:'C'], 3);
    NSArray *released = old.editors.orderedFields;
    FaultEditors *next = [self mount:old];
    for (BasisEditorField *field in released) [self checkDetached:field];
    XCTAssertEqual([self codeTag:next key:'C'], 3);
    next.oneTimeCodeKey = 0;
    XCTAssertEqual([self codeTag:next key:0], 0);
    [self close:next];
}

- (void)testReplay {
    for (int path = 0; path < 3; path++) [self replay:1 path:path];
    [self replay:2 path:0];
    XCTAssertTrue(basis_editor_fixture(0, 2));
    FaultEditors *duplicate = [self mount:nil];
    XCTAssertNil(duplicate.column);
    XCTAssertEqual(duplicate.commits, 0);
    XCTAssertFalse(duplicate.generation);
    XCTAssertFalse([duplicate flush]);
    [duplicate.view removeFromSuperview];
    NSLog(@"BasisEditor E2Duplicate refused=1");
    for (int path = 0; path < 6; path++) [self replay:3 path:path];
}
@end
#endif
