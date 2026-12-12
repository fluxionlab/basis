#import <XCTest/XCTest.h>

@interface WindowGestureTests : XCTestCase
@end

@implementation WindowGestureTests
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
@end
