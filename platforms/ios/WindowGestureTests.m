#import <XCTest/XCTest.h>

@interface WindowGestureTests : XCTestCase
@end

@implementation WindowGestureTests
#if BASIS_ROOT == 5
- (void)testChartGestures {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [XCUIApplication new];
    [app launch];
    XCUIElement *chart = [app descendantsMatchingType:XCUIElementTypeAny][@"P"];
    XCTAssertTrue([chart waitForExistenceWithTimeout:10]);
    XCTAssertEqualObjects(chart.value, @"80");
    XCTAssertEqualObjects([app descendantsMatchingType:XCUIElementTypeAny][@"chartCaption"].label, @"甲");
    XCUIElement *q = [app descendantsMatchingType:XCUIElementTypeAny][@"Q"];
    XCTAssertTrue(q.exists);
    XCTAssertEqualObjects(chart.label, @"标记 P");
    XCTAssertEqualObjects(q.label, @"标记 Q");
    CGFloat top = q.frame.origin.y;
    XCUICoordinate *p = [chart coordinateWithNormalizedOffset:CGVectorMake(.5, .5)];
    [p pressForDuration:.05 thenDragToCoordinate:[p coordinateWithOffset:CGVectorMake(0, 52)]];
    XCTAssertGreaterThan([chart.value intValue], 96);
    XCTAssertEqualWithAccuracy(q.frame.origin.y, top, .5);
    // Drag upward from the new marker, where the page itself could scroll.
    CGFloat marker = [chart.value doubleValue];
    p = [chart coordinateWithNormalizedOffset:CGVectorMake(.5, .5)];
    [p pressForDuration:.05 thenDragToCoordinate:[p coordinateWithOffset:CGVectorMake(0, -60)]];
    XCTAssertLessThan([chart.value doubleValue], marker - 32);
    XCTAssertEqualWithAccuracy(q.frame.origin.y, top, .5);
    XCUIElement *page = app.scrollViews[@"chartPage"];
    // Start the scroll on the blank region of the chart itself.
    XCUICoordinate *blank = [[q coordinateWithNormalizedOffset:CGVectorMake(.5,.5)]
                            coordinateWithOffset:CGVectorMake(-64,64)];
    [blank pressForDuration:.05 thenDragToCoordinate:[blank coordinateWithOffset:CGVectorMake(0,-120)]];

    XCTAssertLessThan(q.frame.origin.y, top - 16);
    [page swipeDown];
    XCTAssertEqualWithAccuracy(q.frame.origin.y, top, .5);
    [app.buttons[@"红块"] tap];
    XCUIElementQuery *all = [app descendantsMatchingType:XCUIElementTypeAny];
    XCTAssertTrue([all[@"R"] waitForExistenceWithTimeout:3]);
    NSMutableArray *order = [NSMutableArray array];
    for (XCUIElement *item in all.allElementsBoundByAccessibilityElement)
        if ([@[@"P",@"Q",@"B",@"R"] containsObject:item.identifier]) [order addObject:item.identifier];
    XCTAssertEqualObjects(order,(@[@"P",@"Q",@"B",@"R"]));
    [app.buttons[@"撤销"] tap];
    XCTAssertTrue([all[@"R"] waitForNonExistenceWithTimeout:3]);
    XCTAssertTrue(all[@"B"].exists);
    [app terminate];
}
#elif BASIS_ARTICLE
- (void)testArticleEdge {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [XCUIApplication new];
    [app launch];
    XCUIElement *preview = app.buttons[@"预览"], *back = app.buttons[@"返回列表"];
    XCTAssertTrue([preview waitForExistenceWithTimeout:10]);
    XCUIElement *picture = app.images[@"插图"];
    XCTAssertTrue([picture waitForExistenceWithTimeout:5]);
    // A vertical swipe over the editors belongs to the native list.
    // Drag near the horizontal center (x = 0.5) to avoid the iOS left-edge
    // gesture suppression zone, with bounded retries for async layout settling.
    NSPredicate *pictureGone = [NSPredicate predicateWithFormat:@"exists == NO"];
    BOOL scrolledOff = NO;
    for (int attempt = 0; attempt < 3; ++attempt) {
        XCUICoordinate *bottom = [app coordinateWithNormalizedOffset:CGVectorMake(0.5, 0.78)];
        [bottom pressForDuration:0.05 thenDragToCoordinate:
            [app coordinateWithNormalizedOffset:CGVectorMake(0.5, 0.32)]];
        XCTNSPredicateExpectation *gone =
            [[XCTNSPredicateExpectation alloc] initWithPredicate:pictureGone object:picture];
        if ([XCTWaiter waitForExpectations:@[gone] timeout:3] == XCTWaiterResultCompleted) {
            scrolledOff = YES;
            break;
        }
    }
    XCTAssertTrue(scrolledOff);
    XCTAssertFalse(back.exists);
    XCTAssertTrue(preview.isHittable);
    NSString *anchor = app.textFields.firstMatch.value;
    XCTAssertNotNil(anchor);
    [preview tap];
    XCTAssertTrue([back waitForExistenceWithTimeout:5]);
    XCTAssertFalse(preview.exists);
    // Cross half the width, but predominantly vertically (both normal and fast).
    XCUICoordinate *diagonal = [app coordinateWithNormalizedOffset:CGVectorMake(0.005, 0.24)];
    [diagonal pressForDuration:0.1 thenDragToCoordinate:
        [app coordinateWithNormalizedOffset:CGVectorMake(0.62, 0.78)]];
    XCTAssertTrue(back.isHittable);
    [diagonal pressForDuration:0.05 thenDragToCoordinate:
        [app coordinateWithNormalizedOffset:CGVectorMake(0.62, 0.78)]
        withVelocity:1500 thenHoldForDuration:0.05];
    XCTAssertTrue(back.isHittable);
    XCUIElement *info = app.buttons[@"文章信息"], *close = app.buttons[@"关闭抽屉"];
    [info tap];
    XCTAssertTrue([close waitForExistenceWithTimeout:5]);
    XCTAssertFalse(back.exists || info.exists || preview.exists);
    [[app coordinateWithNormalizedOffset:CGVectorMake(0.86, 0.1)] tap];
    XCTAssertTrue(close.isHittable);
    XCUICoordinate *lateral = [[close coordinateWithNormalizedOffset:CGVectorMake(0, 0.5)]
        coordinateWithOffset:CGVectorMake(280, 0)];
    [lateral pressForDuration:0.1 thenDragToCoordinate:
        [lateral coordinateWithOffset:CGVectorMake(-260, 200)]];
    XCTAssertTrue(close.isHittable);
    [lateral pressForDuration:0.05 thenDragToCoordinate:
        [lateral coordinateWithOffset:CGVectorMake(-260, 200)]
        withVelocity:1500 thenHoldForDuration:0.05];
    XCTAssertTrue(close.isHittable);
    XCUICoordinate *sheet = [[close coordinateWithNormalizedOffset:CGVectorMake(0.5, 0.5)]
        coordinateWithOffset:CGVectorMake(120, 0)];
    [sheet pressForDuration:0.1 thenDragToCoordinate:[sheet coordinateWithOffset:CGVectorMake(0, 80)]];
    XCTAssertTrue(close.isHittable);
    [sheet pressForDuration:0.05 thenDragToCoordinate:[sheet coordinateWithOffset:CGVectorMake(0, 230)]
        withVelocity:1500 thenHoldForDuration:0.05];
    XCTAssertTrue([info waitForExistenceWithTimeout:5]);
    XCTAssertFalse(close.exists);
    [info tap];
    [close tap];
    XCTAssertTrue([back waitForExistenceWithTimeout:5]);
    XCUICoordinate *start = [app coordinateWithNormalizedOffset:CGVectorMake(0.005, 0.45)];
    [info tap];
    XCTAssertTrue([close waitForExistenceWithTimeout:5]);
    // Fast left-edge drags cross hysteresis on the first touch move before UIPan velocity updates.
    [start pressForDuration:0.05 thenDragToCoordinate:[app coordinateWithNormalizedOffset:CGVectorMake(0.85, 0.45)]
        withVelocity:1500 thenHoldForDuration:0.05];
    XCTAssertTrue([back waitForExistenceWithTimeout:5]);
    XCTAssertFalse(close.exists || preview.exists);
    [start pressForDuration:0.1 thenDragToCoordinate:[app coordinateWithNormalizedOffset:CGVectorMake(0.33, 0.45)]];
    XCTAssertTrue(back.isHittable);
    [start pressForDuration:0.05 thenDragToCoordinate:[app coordinateWithNormalizedOffset:CGVectorMake(0.33, 0.45)]
        withVelocity:1500 thenHoldForDuration:0.05];
    XCTAssertTrue(back.isHittable);
    [start pressForDuration:0.05 thenDragToCoordinate:[app coordinateWithNormalizedOffset:CGVectorMake(0.85, 0.45)]
        withVelocity:1500 thenHoldForDuration:0.05];
    XCTAssertTrue([preview waitForExistenceWithTimeout:5]);
    XCTAssertFalse(back.exists);
    XCTAssertEqualObjects(app.textFields.firstMatch.value, anchor);
    [app terminate];
}
#else
- (void)testInertialScroll {
    self.continueAfterFailure = NO;
    NSString *report = nil;
    for (int attempt = 0; attempt < 3; ++attempt) {
        XCUIApplication *app = [XCUIApplication new];
        app.launchArguments = @[@"-BasisWindowGesture"];
        [app launch];
        XCUIElement *scroll = app.scrollViews[@"window"];
        if (![scroll waitForExistenceWithTimeout:10] ||
            ![app.textFields.firstMatch waitForExistenceWithTimeout:10]) {
            [app terminate];
            continue;
        }
        [NSThread sleepForTimeInterval:0.5];
        XCUICoordinate *from = [scroll coordinateWithNormalizedOffset:CGVectorMake(0.5, 0.8)];
        XCUICoordinate *to = [scroll coordinateWithNormalizedOffset:CGVectorMake(0.5, 0.2)];
        [from pressForDuration:0.05 thenDragToCoordinate:to withVelocity:2500 thenHoldForDuration:0.0];
        NSPredicate *settled = [NSPredicate predicateWithFormat:@"label BEGINSWITH 'coast '"];
        XCTNSPredicateExpectation *done =
            [[XCTNSPredicateExpectation alloc] initWithPredicate:settled object:scroll];
        XCTWaiterResult waited = [XCTWaiter waitForExpectations:@[done] timeout:8];
        if (waited == XCTWaiterResultCompleted) {
            report = scroll.label;
            [app terminate];
            break;
        }
        [app terminate];
    }
    XCTAssertNotNil(report);
    int drags, samples, batches, ends, reuses, corrections, first;
    double y;
    XCTAssertEqual(sscanf(report.UTF8String, "coast %d %d %d %d %d %d %d %lf",
                          &drags, &samples, &batches, &ends, &reuses, &corrections, &first, &y), 8);
    XCTAssertEqual(drags, 1);
    XCTAssertGreaterThan(samples, 1);
    XCTAssertGreaterThan(batches, 1);
    XCTAssertEqual(ends, 1);
    XCTAssertGreaterThan(reuses, 0);
    XCTAssertEqual(corrections, 0);
    XCTAssertGreaterThan(first, 1);
    XCTAssertGreaterThan(y, 48);
    NSLog(@"BasisWindow %@", report);
}
#endif
@end

#if BASIS_BENCHMARK
@interface BenchmarkTests : XCTestCase
@end
@implementation BenchmarkTests
- (void)testButton {
    self.continueAfterFailure = NO;
    for (int index = -1; index <= 11; index++) {
        for (int second = 0; second < 2; second++) {
            XCUIApplication *app = [XCUIApplication new];
            NSString *variant = (index + second) % 2 ? @"basis" : @"native";
            app.launchEnvironment = @{@"BENCH_VARIANT":variant,
                @"BENCH_START":@(NSProcessInfo.processInfo.systemUptime).stringValue};
            [app launch];
            for (int round = 1; round <= (index == 11 ? 10 : 1); round++) {
#if BASIS_ROOT == 5
                XCTAssertTrue([app.scrollViews[@"benchReady"] waitForExistenceWithTimeout:10],
                              @"Canvas benchmark did not reach benchReady");
                XCUIElementQuery *all = [app descendantsMatchingType:XCUIElementTypeAny];
                XCUIElement *p = all[@"P"];
                XCTAssertTrue([p waitForExistenceWithTimeout:10]);
                XCTAssertEqualObjects(p.value, @"80");
                XCTAssertEqualObjects(all[@"Q"].value, @"80");
                XCUICoordinate *point = [p coordinateWithNormalizedOffset:CGVectorMake(.5, .5)];
                [point pressForDuration:.08 thenDragToCoordinate:
                    [point coordinateWithOffset:CGVectorMake(0, 48)]
                    withVelocity:160 thenHoldForDuration:.12];
                XCTAssertTrue([app.scrollViews[@"benchReturn"] waitForExistenceWithTimeout:5],
                              @"Outbound chart drag did not complete leg 0 (benchReturn missing)");
                XCTAssertEqualWithAccuracy([p.value intValue], 128, 2);
                XCTAssertEqualObjects(all[@"Q"].value, @"80");
                point = [p coordinateWithNormalizedOffset:CGVectorMake(.5, .5)];
                [point pressForDuration:.08 thenDragToCoordinate:
                    [point coordinateWithOffset:CGVectorMake(0, -48)]
                    withVelocity:160 thenHoldForDuration:.12];
#elif BASIS_ARTICLE
                XCUIElement *field = app.textFields[@"benchReady"];
                XCTAssertTrue([field waitForExistenceWithTimeout:10]);
                XCTAssertEqualObjects(field.value, @"行3·5");
                [field tap];
                [field typeText:@"7"];
                XCUIElement *open = app.buttons[@"benchOpen"];
                XCTAssertTrue([open waitForExistenceWithTimeout:5]);
                [open tap];
                XCUIElement *cancel = app.buttons[@"benchCancel"];
                XCTAssertTrue([cancel waitForExistenceWithTimeout:5],
                              @"Article detail did not reach benchCancel");
                XCTAssertEqualObjects(cancel.label, @"返回列表");
                XCTAssertTrue(app.staticTexts[@"行3·57"].exists);
                XCTAssertTrue(cancel.isHittable);
                XCUICoordinate *edge = [app coordinateWithNormalizedOffset:CGVectorMake(.005, .3)];
                [edge pressForDuration:.05 thenDragToCoordinate:
                    [app coordinateWithNormalizedOffset:CGVectorMake(.50, .3)]
                    withVelocity:450 thenHoldForDuration:.12];
                XCUIElement *commit = app.buttons[@"benchCommit"];
                XCTAssertTrue([commit waitForExistenceWithTimeout:5],
                              @"First left-edge cancel drag did not complete (benchCommit missing)");
                XCTAssertTrue(commit.isHittable);
                [edge pressForDuration:.05 thenDragToCoordinate:
                    [app coordinateWithNormalizedOffset:CGVectorMake(.85, .3)]
                    withVelocity:450 thenHoldForDuration:.12];
#else
                XCUIElement *button = app.buttons[@"benchReady"];
                XCTAssertTrue([button waitForExistenceWithTimeout:10]);
                XCTAssertTrue(button.isHittable);
                XCTAssertEqualObjects(button.label, @"Increment");
                [button tap];
#endif
                XCUIElement *report = app.buttons[@"benchReport"];
                XCTAssertTrue([report waitForExistenceWithTimeout:10]);
                NSString *value = report.value;
                XCTAssertNotNil(value);
                printf("BENCH %d %s\n", index, value.UTF8String);
                fflush(stdout);
                if (index == 11 && round < 10) [report tap];
            }
            [app terminate];
        }
    }
}
@end
#endif
