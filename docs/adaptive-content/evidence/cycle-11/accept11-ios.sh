#!/usr/bin/env bash
# After G, serial access to the same simulator. Only the copied XCTest file changes.
set -euo pipefail
sed -e '/^for trial in /,$d' -e 's|hosts/editor/button_native.c|hosts/article/button_native.c|' docs/adaptive-content/evidence/cycle-7/ios-faults.sh >_build/c11-prelude.sh
source _build/c11-prelude.sh
python3 - <<'PY'
from pathlib import Path
p = Path("platforms/ios/EditorTests.m")
s=p.read_text()
t='''
@interface CounterController (Delivery)
- (void)deliverPicture:(id)pixels completion:(void (^)(CounterController *, id))completion;
@end
@interface FocusPage : CounterController
@property(nonatomic,copy) void (^finish)(CounterController *);
@property(nonatomic) XCTestExpectation *ready;
@property(nonatomic) UIEdgeInsets editorSafeArea;
@property(nonatomic) CGFloat editorKeyboardOverlap;
@end
@implementation FocusPage
@synthesize editorSafeArea = _editorSafeArea, editorKeyboardOverlap = _editorKeyboardOverlap;
- (int32_t)editorFontScale { return 1000; }
- (void)deliverPicture:(id)pixels completion:(void (^)(CounterController *, id))completion {
    _finish = ^(CounterController *host) { completion(host, pixels); };
    [_ready fulfill];
}
@end
@interface DelayPage : CounterController
@property(nonatomic,copy) void (^finish)(CounterController *);
@end
@implementation DelayPage
- (void)deliverPicture:(id)pixels completion:(void (^)(CounterController *, id))completion {
    _finish = ^(CounterController *host) { completion(host, pixels); };
}
@end
@interface FocusTests : XCTestCase
@end
@implementation FocusTests
- (void)testDelivery {
    self.continueAfterFailure = NO;
    UIWindow *window = awaitWindow(self);
    int clipped = 0;
    for (int late=0; late<=1; late++) {
        FocusPage *h = [FocusPage new];
        h.view.traitOverrides.displayScale = 2;
        h.editorSafeArea = UIEdgeInsetsMake(47,0,34,0);
        h.view.frame = CGRectMake(0,0,390,844);
        h.ready = [self expectationWithDescription:@"picture"];
        [h beginAppearanceTransition:YES animated:NO];
        [window addSubview:h.view];
        [h endAppearanceTransition];
        [self waitForExpectationsWithTimeout:10 handler:nil];
        XCTAssertTrue([h flush]);
        XCTAssertEqual(h.illustration.bounds.size.height, 40);
        if (!late) { h.finish(h); XCTAssertTrue([h flush]); }
        BasisEditorField *second = h.editors.subviews[1];
        XCTAssertEqual(second.key, 2);
        XCTAssertTrue([second becomeFirstResponder]);
        [second insertText:@"好"];
        XCTAssertTrue([h flush]);
        h.editorSafeArea = UIEdgeInsetsMake(0,47,21,47);
        h.editorKeyboardOverlap = 180;
        h.view.frame = CGRectMake(0,0,844,390);
        XCTAssertTrue([h flush]);
        UIScrollView *scroll = h.editors.scrollView;
        XCTAssertTrue(CGRectContainsRect(scroll.bounds, second.frame));
        if (late) { h.finish(h); XCTAssertTrue([h flush]); }
        XCTAssertTrue([h flush]);
        XCTAssertEqualObjects(h.shownImage,h.illustration.image);
        XCTAssertEqual(h.shownImage.size.height,96);
        XCTAssertTrue(second.isFirstResponder);
        XCTAssertEqualObjects(h.editors.subviews[1],second);
        CGRect field = [second convertRect:second.bounds toView:h.view];
        NSLog(@"AC11 late=%d focus=%d edit=%@ picture=%.1f view=%.1f..%.1f offset=%.1f field=%.1f..%.1f",late,second.isFirstResponder,second.text,h.shownImage.size.height,CGRectGetMinY(scroll.frame),CGRectGetMaxY(scroll.frame),scroll.contentOffset.y,CGRectGetMinY(field),CGRectGetMaxY(field));
        if (!CGRectContainsRect(scroll.frame,field)) clipped++;
        XCTAssertTrue([h close]);
        [h.view removeFromSuperview];
    }
    XCTAssertEqual(clipped,0,@"focused editor must remain fully visible");
}
- (void)testDocked {
    self.continueAfterFailure = NO;
    UIWindow *window = awaitWindow(self);
    UIViewController *root = window.rootViewController;
    CounterController *page = [CounterController new];
    [root addChildViewController:page];
    page.view.frame = CGRectMake(0,window.bounds.size.height-390,window.bounds.size.width,390);
    [page beginAppearanceTransition:YES animated:NO];
    [root.view addSubview:page.view];
    [page didMoveToParentViewController:root];
    [page endAppearanceTransition];
    NSPredicate *loaded = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
        return page.illustration.image != nil;
    }];
    [self expectationForPredicate:loaded evaluatedWithObject:page handler:nil];
    [self waitForExpectationsWithTimeout:10 handler:nil];
    UIScrollView *scroll = page.editors.scrollView;
    BasisEditorField *first = page.editors.subviews.firstObject;
    XCTAssertTrue(CGRectContainsRect(scroll.bounds,first.frame));
    first.inputView = [[UIInputView alloc] initWithFrame:CGRectMake(0,0,page.view.bounds.size.width,224) inputViewStyle:UIInputViewStyleKeyboard];
    XCTAssertTrue([first becomeFirstResponder]);
    NSPredicate *docked = [NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
        CGFloat y = CGRectGetMinY(page.view.keyboardLayoutGuide.layoutFrame);
        return y>0 && y<200 && fabs(CGRectGetMaxY(scroll.frame)-y)<0.5;
    }];
    [self expectationForPredicate:docked evaluatedWithObject:page handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    XCTAssertTrue(first.isFirstResponder);
    CGRect field = [first convertRect:first.bounds toView:page.view];
    NSLog(@"AC11 system focus=%d guide=%.1f view=%.1f..%.1f offset=%.1f field=%.1f..%.1f exposed=%d",first.isFirstResponder,CGRectGetMinY(page.view.keyboardLayoutGuide.layoutFrame),CGRectGetMinY(scroll.frame),CGRectGetMaxY(scroll.frame),scroll.contentOffset.y,CGRectGetMinY(field),CGRectGetMaxY(field),first.isAccessibilityElement);
    XCTAssertGreaterThan(scroll.frame.size.height,field.size.height);
    BOOL visible = CGRectContainsRect(scroll.frame,field);
    XCTAssertTrue([first resignFirstResponder]);
    XCTAssertTrue([page close]);
    [page willMoveToParentViewController:nil];
    [page.view removeFromSuperview];
    [page removeFromParentViewController];
    XCTAssertTrue(visible,@"focused editor must remain fully visible with a docked keyboard");
}
- (void)testSystemDelivery {
    self.continueAfterFailure = NO;
    UIWindow *window = awaitWindow(self);
    UIViewController *root = window.rootViewController;
    DelayPage *page = [DelayPage new];
    [root addChildViewController:page];
    page.view.frame = CGRectMake(0,window.bounds.size.height-390,window.bounds.size.width,390);
    [page beginAppearanceTransition:YES animated:NO];
    [root.view addSubview:page.view];
    [page didMoveToParentViewController:root];
    [page endAppearanceTransition];
    NSPredicate *loaded = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
        return page.finish != nil && page.illustration.frame.size.height == 40;
    }];
    [self expectationForPredicate:loaded evaluatedWithObject:page handler:nil];
    [self waitForExpectationsWithTimeout:10 handler:nil];
    UIScrollView *scroll = page.editors.scrollView;
    BasisEditorField *first = page.editors.subviews.firstObject;
    XCTAssertTrue(CGRectContainsRect(scroll.bounds,first.frame));
    first.inputView = [[UIInputView alloc] initWithFrame:CGRectMake(0,0,page.view.bounds.size.width,224) inputViewStyle:UIInputViewStyleKeyboard];
    XCTAssertTrue([first becomeFirstResponder]);
    NSPredicate *docked = [NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
        CGFloat y = CGRectGetMinY(page.view.keyboardLayoutGuide.layoutFrame);
        return y>0 && y<200 && fabs(CGRectGetMaxY(scroll.frame)-y)<0.5;
    }];
    [self expectationForPredicate:docked evaluatedWithObject:page handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    XCTAssertTrue(first.isFirstResponder);
    NSLog(@"AC11 before delivery guide=%.1f offset=%.1f image=%.1f field=%.1f..%.1f",CGRectGetMinY(page.view.keyboardLayoutGuide.layoutFrame),scroll.contentOffset.y,page.illustration.frame.size.height,CGRectGetMinY(first.frame),CGRectGetMaxY(first.frame));
    XCTAssertTrue(CGRectContainsRect(scroll.bounds,first.frame));
    page.finish(page);
    [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.0]];
    XCTAssertEqual(page.illustration.image.size.height,96);
    CGRect field = [first convertRect:first.bounds toView:page.view];
    NSLog(@"AC11 after delivery focus=%d guide=%.1f view=%.1f..%.1f offset=%.1f field=%.1f..%.1f exposed=%d",first.isFirstResponder,CGRectGetMinY(page.view.keyboardLayoutGuide.layoutFrame),CGRectGetMinY(scroll.frame),CGRectGetMaxY(scroll.frame),scroll.contentOffset.y,CGRectGetMinY(field),CGRectGetMaxY(field),first.isAccessibilityElement);
    XCTAssertGreaterThan(scroll.frame.size.height,field.size.height);
    BOOL visible = CGRectContainsRect(scroll.frame,field);
    XCTAssertTrue([first resignFirstResponder]);
    XCTAssertTrue([page close]);
    [page willMoveToParentViewController:nil];
    [page.view removeFromSuperview];
    [page removeFromParentViewController];
    XCTAssertTrue(visible,@"focused editor must remain fully visible with a docked keyboard");
}
@end
'''
p.write_text(s.replace('@interface ArticleTests',t+'\n@interface ArticleTests',1))
PY
rc=0
xcodebuild -project platforms/ios/Basis.xcodeproj -scheme Basis -configuration Release \
    -derivedDataPath "$out/DerivedData" "GCC_PREPROCESSOR_DEFINITIONS=BASIS_ROOT=3 BASIS_ARTICLE=1" \
    -destination "platform=iOS Simulator,id=$device" ONLY_ACTIVE_ARCH=YES -parallel-testing-enabled NO \
    -only-testing:BasisTests/FocusTests -only-testing:BasisTests/ArticleTests test > test.log 2>&1 || rc=$?
echo "xcodebuild exit $rc"
grep -E 'Test Case .*Tests test|AC11 |: error:|: warning:' test.log
exit "$rc"
