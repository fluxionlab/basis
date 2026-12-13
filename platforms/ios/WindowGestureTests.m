#import <XCTest/XCTest.h>

@interface WindowGestureTests : XCTestCase
@end

@implementation WindowGestureTests
#if BASIS_ROOT == 5
- (void)testChartGestures {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [XCUIApplication new];
    [app launch];
    XCUIElement *chart = app.otherElements[@"chart"];
    XCTAssertTrue([chart waitForExistenceWithTimeout:10]);
    XCTAssertEqualObjects(chart.value, @"80");
    CGFloat top = chart.frame.origin.y;
    XCUICoordinate *p = [chart coordinateWithNormalizedOffset:CGVectorMake(.25, .5)];
    [p pressForDuration:.05 thenDragToCoordinate:[p coordinateWithOffset:CGVectorMake(0, 52)]];
    XCTAssertGreaterThan([chart.value intValue], 96);
    XCTAssertEqualWithAccuracy(chart.frame.origin.y, top, .5);
    // Drag upward from the new marker, where the page itself could scroll.
    CGFloat marker = [chart.value doubleValue];
    p = [chart coordinateWithNormalizedOffset:CGVectorMake(.25, marker / 160.)];
    [p pressForDuration:.05 thenDragToCoordinate:[p coordinateWithOffset:CGVectorMake(0, -60)]];
    XCTAssertLessThan([chart.value doubleValue], marker - 32);
    XCTAssertEqualWithAccuracy(chart.frame.origin.y, top, .5);
    XCUIElement *page = app.scrollViews[@"chartPage"];
    [page swipeUp];
    XCTAssertLessThan(chart.frame.origin.y, top - 16);
    [page swipeDown];
    XCTAssertEqualWithAccuracy(chart.frame.origin.y, top, .5);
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
    XCUICoordinate *bottom = [app coordinateWithNormalizedOffset:CGVectorMake(0.03, 0.78)];
    [bottom pressForDuration:0.01 thenDragToCoordinate:
        [app coordinateWithNormalizedOffset:CGVectorMake(0.03, 0.32)]];
    [self expectationForPredicate:[NSPredicate predicateWithFormat:@"exists == NO"] evaluatedWithObject:picture handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    XCTAssertFalse(back.exists);
    XCTAssertTrue(preview.isHittable);
    NSString *anchor = app.textFields.firstMatch.value;
    XCTAssertNotNil(anchor);
    [preview tap];
    XCTAssertTrue([back waitForExistenceWithTimeout:5]);
    XCTAssertFalse(preview.exists);
    // Cross half the width, but predominantly vertically.
    XCUICoordinate *diagonal = [app coordinateWithNormalizedOffset:CGVectorMake(0.005, 0.24)];
    [diagonal pressForDuration:0.1 thenDragToCoordinate:
        [app coordinateWithNormalizedOffset:CGVectorMake(0.62, 0.78)]];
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
    XCUICoordinate *sheet = [[close coordinateWithNormalizedOffset:CGVectorMake(0.5, 0.5)]
        coordinateWithOffset:CGVectorMake(120, 0)];
    [sheet pressForDuration:0.1 thenDragToCoordinate:[sheet coordinateWithOffset:CGVectorMake(0, 80)]];
    XCTAssertTrue(close.isHittable);
    [sheet pressForDuration:0.1 thenDragToCoordinate:[sheet coordinateWithOffset:CGVectorMake(0, 230)]];
    XCTAssertTrue([info waitForExistenceWithTimeout:5]);
    XCTAssertFalse(close.exists);
    [info tap];
    [close tap];
    XCTAssertTrue([back waitForExistenceWithTimeout:5]);
    XCUICoordinate *start = [app coordinateWithNormalizedOffset:CGVectorMake(0.005, 0.45)];
    [info tap];
    XCTAssertTrue([close waitForExistenceWithTimeout:5]);
    [start pressForDuration:0.1 thenDragToCoordinate:[app coordinateWithNormalizedOffset:CGVectorMake(0.85, 0.45)]];
    XCTAssertTrue([back waitForExistenceWithTimeout:5]);
    XCTAssertFalse(close.exists || preview.exists);
    [start pressForDuration:0.1 thenDragToCoordinate:[app coordinateWithNormalizedOffset:CGVectorMake(0.33, 0.45)]];
    XCTAssertTrue(back.isHittable);
    [start pressForDuration:0.1 thenDragToCoordinate:[app coordinateWithNormalizedOffset:CGVectorMake(0.85, 0.45)]];
    XCTAssertTrue([preview waitForExistenceWithTimeout:5]);
    XCTAssertFalse(back.exists);
    XCTAssertEqualObjects(app.textFields.firstMatch.value, anchor);
    [app terminate];
}
#else
- (void)testInertialScroll {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [XCUIApplication new];
    app.launchArguments = @[@"-BasisWindowGesture"];
    [app launch];
    XCUIElement *scroll = app.scrollViews[@"window"];
    XCTAssertTrue([scroll waitForExistenceWithTimeout:10]);
    [scroll swipeUpWithVelocity:XCUIGestureVelocityFast];
    NSPredicate *settled = [NSPredicate predicateWithFormat:@"label BEGINSWITH 'coast '"];
    [self expectationForPredicate:settled evaluatedWithObject:scroll handler:nil];
    [self waitForExpectationsWithTimeout:10 handler:nil];
    NSString *report = scroll.label;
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
    [app terminate];
}
#endif
@end
