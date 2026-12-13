#import <XCTest/XCTest.h>

@interface WindowGestureTests : XCTestCase
@end

@implementation WindowGestureTests
#if BASIS_ARTICLE
- (void)testArticleEdge {
    self.continueAfterFailure = NO;
    XCUIApplication *app = [XCUIApplication new];
    [app launch];
    XCUIElement *preview = app.buttons[@"预览"], *back = app.buttons[@"返回列表"];
    XCTAssertTrue([preview waitForExistenceWithTimeout:10]);
    [preview tap];
    XCTAssertTrue([back waitForExistenceWithTimeout:5]);
    XCTAssertFalse(preview.exists);
    XCUIElement *info = app.buttons[@"文章信息"], *close = app.buttons[@"关闭抽屉"];
    [info tap];
    XCTAssertTrue([close waitForExistenceWithTimeout:5]);
    XCTAssertFalse(back.exists || info.exists || preview.exists);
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
    [start pressForDuration:0.1 thenDragToCoordinate:[app coordinateWithNormalizedOffset:CGVectorMake(0.33, 0.45)]];
    XCTAssertTrue(back.isHittable);
    [start pressForDuration:0.1 thenDragToCoordinate:[app coordinateWithNormalizedOffset:CGVectorMake(0.85, 0.45)]];
    XCTAssertTrue([preview waitForExistenceWithTimeout:5]);
    XCTAssertFalse(back.exists);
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
