#import <XCTest/XCTest.h>
#import "Counter.h"
#include "basis.h"
#include "journey.h"

@interface CounterTests : XCTestCase
@end

@implementation CounterTests
- (void)checkLabel:(CounterLabel *)label value:(NSString *)value tinted:(BOOL)tinted {
    XCTAssertNotNil(label.window);
    XCTAssertTrue(CGRectContainsRect(label.superview.bounds, label.frame));
    XCTAssertFalse(label.hidden);
    XCTAssertEqualObjects(label.paragraph.text, value);
    XCTAssertGreaterThan(label.draws, 0);
    // Snapshot the real backing layer, independently rasterize the expected
    // digit, and require both exact equality and a different stale rendering.
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:label.bounds.size];
    NSData *actual = [renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *context) {
        [label.layer renderInContext:context.CGContext];
    }];
    NSData *(^expected)(NSString *, BOOL) = ^NSData *(NSString *digit, BOOL blue) {
        return [renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *image) {
            CGContextRef c = image.CGContext;
            CGContextSetFillColorWithColor(c, UIColor.whiteColor.CGColor);
            CGContextFillRect(c, label.bounds);
            NSDictionary *attrs = @{NSFontAttributeName:[UIFont systemFontOfSize:36],
                                    NSForegroundColorAttributeName:blue ? UIColor.blueColor : UIColor.blackColor};
            NSAttributedString *text = [[NSAttributedString alloc] initWithString:digit attributes:attrs];
            CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)text);
            CGFloat ascent = 0;
            CTLineGetTypographicBounds(line, &ascent, NULL, NULL);
            CGContextSetTextMatrix(c, CGAffineTransformIdentity);
            CGContextTranslateCTM(c, 0, ceil(ascent));
            CGContextScaleCTM(c, 1, -1);
            CGContextSetTextPosition(c, 0, 0);
            CTLineDraw(line, c);
            CFRelease(line);
        }];
    };
    XCTAssertTrue([actual isEqual:expected(value, tinted)]);
    XCTAssertFalse([actual isEqual:expected(value, !tinted)]);
    XCTAssertFalse([actual isEqual:expected([value isEqual:@"0"] ? @"1" : @"0", tinted)]);
}

// Derive expected physical edges independently from native font metrics.
- (void)checkGeometry:(CounterController *)owner value:(NSString *)value {
    NSAttributedString *run = [[NSAttributedString alloc] initWithString:value
        attributes:@{NSFontAttributeName:[UIFont systemFontOfSize:36]}];
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)run);
    CGFloat ascent = 0, descent = 0, leading = 0;
    CGFloat width = ceil(CTLineGetTypographicBounds(line, &ascent, &descent, &leading));
    CGFloat height = ceil(ascent) + ceil(descent + leading);
    CFRelease(line);
    CGSize size = owner.view.bounds.size;
    CGFloat scale = owner.view.traitCollection.displayScale;
    CGFloat top = (size.height - height - 56) / 2;
    CGRect label = owner.label.frame, button = owner.button.frame;
    XCTAssertTrue(CGRectEqualToRect(owner.column.frame, owner.view.bounds));
    XCTAssertEqualWithAccuracy(CGRectGetMinX(label)*scale, round((size.width-width)*scale/2), .0001);
    XCTAssertEqualWithAccuracy(CGRectGetMaxX(label)*scale, round((size.width+width)*scale/2), .0001);
    XCTAssertEqualWithAccuracy(CGRectGetMinY(label)*scale, round(top*scale), .0001);
    XCTAssertEqualWithAccuracy(CGRectGetMaxY(label)*scale, round((top+height)*scale), .0001);
    XCTAssertEqualWithAccuracy(CGRectGetMaxY(label), CGRectGetMinY(button), .0001);
    XCTAssertEqualWithAccuracy(CGRectGetMinX(button)*scale, round((size.width-160)*scale/2), .0001);
    XCTAssertEqualWithAccuracy(button.size.width, 160, .0001);
    XCTAssertEqualWithAccuracy(button.size.height, 56, .0001);
}

- (void)testNativeButton {
    XCTAssertTrue(NSThread.isMainThread);
    UIWindowScene *scene = (UIWindowScene *)UIApplication.sharedApplication.connectedScenes.anyObject;
    CounterController *owner = (CounterController *)scene.keyWindow.rootViewController;
    XCTAssertTrue([owner isKindOfClass:NSClassFromString(@"CounterController")]);
    NSPredicate *ready = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
        return owner.label.draws > 0;
    }];
    [self expectationForPredicate:ready evaluatedWithObject:owner handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    if (!owner.label) { XCTFail(@"Missing mounted label"); return; }
    UIButton *button = owner.button;
    CounterLabel *label = owner.label;
    XCTAssertEqual(button.window, scene.keyWindow);
    XCTAssertEqual(button.buttonType, UIButtonTypeSystem);
    XCTAssertEqual([owner.view hitTest:button.center withEvent:nil], button);
    XCTAssertEqual(label.superview, owner.column);
    XCTAssertEqual(button.superview, owner.column);
    XCTAssertTrue(CGRectEqualToRect(owner.column.frame, owner.view.bounds));
    UIView *column = owner.column;
    XCTAssertEqual(column.subviews.count, 2u);
    XCTAssertEqualObjects(column.subviews, (@[label, button]));
    XCTAssertEqualObjects(button.allTargets, [NSSet setWithObject:owner]);
    XCTAssertEqual(button.allControlEvents, UIControlEventTouchUpInside | UIControlEventTouchCancel);
    XCTAssertEqualObjects([button actionsForTarget:owner forControlEvent:UIControlEventTouchUpInside], (@[@"press"]));
    XCTAssertEqualObjects([button actionsForTarget:owner forControlEvent:UIControlEventTouchCancel], (@[@"cancel"]));
    __weak Paragraph *previous = nil;
    for (size_t i = 0; i < ROWS(journey); ++i) {
        @autoreleasepool {
            const int *step = journey[i];
            NSInteger draws = label.draws, layouts = label.layouts;
            int hits = [owner stat:BASIS_HITS], misses = [owner stat:BASIS_MISSES];
            switch (step[0]) {
            case 0: if (i) XCTAssertTrue([owner flush]); break;
            case 1: [button sendActionsForControlEvents:UIControlEventTouchUpInside]; break;
            case 2: [owner tint]; break;
            case 3:
                [button sendActionsForControlEvents:UIControlEventTouchUpInside];
                [button sendActionsForControlEvents:UIControlEventTouchUpInside];
                break;
            default: XCTFail(@"Unknown action"); return;
            }
            if (step[0]) {
                XCTAssertTrue(owner.scheduled);
                XCTAssertEqual(owner.commits + 1, (NSUInteger)step[4]);
                NSPredicate *painted = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
                    return owner.commits == step[4] && label.draws > draws;
                }];
                [self expectationForPredicate:painted evaluatedWithObject:owner handler:nil];
                [self waitForExpectationsWithTimeout:5 handler:nil];
            } else {
                XCTAssertEqual(draws, label.draws);
            }
            XCTAssertFalse(owner.scheduled);
            XCTAssertEqual(owner.column, column);
            XCTAssertEqual(owner.label, label);
            XCTAssertEqual(owner.button, button);
            XCTAssertEqualObjects(column.subviews, (@[label, button]));
            if (i && (step[0] == 0 || step[0] == 2)) {
                XCTAssertEqual(label.paragraph, previous);
                XCTAssertEqual(label.layouts, layouts);
                XCTAssertEqual([owner stat:BASIS_HITS], hits);
                XCTAssertEqual([owner stat:BASIS_MISSES], misses);
            } else {
                XCTAssertNil(previous);
            }
            previous = label.paragraph;
            XCTAssertEqual(owner.paragraphs.count, 1u);
            XCTAssertTrue([owner.paragraphs.allValues containsObject:previous]);
            NSString *value = [NSString stringWithFormat:@"%d", step[BASIS_ROOT]];
            [self checkGeometry:owner value:value];
            [self checkLabel:label value:value tinted:step[6] == 2];
            XCTAssertEqual(owner.commits, (NSUInteger)step[4]);
            XCTAssertEqual(owner.measured, step[5]);
            XCTAssertEqual(owner.retired, step[5]-1);
            XCTAssertEqual(owner.frameWrites, (NSUInteger)step[5]+2);
            XCTAssertEqual(owner.inkWrites, (NSUInteger)step[6]-1);
            XCTAssertEqual([owner stat:BASIS_BUILDS], 1);
            XCTAssertEqual([owner stat:BASIS_INPUTS], step[3]);
            XCTAssertEqual([owner stat:BASIS_TEXT_READS], step[5]);
            XCTAssertEqual([owner stat:BASIS_COLOR_READS], step[6]);
            XCTAssertEqual([owner stat:BASIS_SOLVES], step[5]);
            XCTAssertEqual([owner stat:BASIS_COMMANDS], step[4]+2);
            XCTAssertEqual([owner stat:BASIS_BYTES], step[4]*32+(step[4]+2)*48);
            XCTAssertEqual([owner stat:BASIS_COMMITS], step[4]);
            XCTAssertEqual([owner stat:BASIS_NODES], 3);
            XCTAssertEqual([owner stat:BASIS_PENDING], 0);
            XCTAssertEqual([owner stat:BASIS_QUEUED], 0);
            NSMutableArray *stats = [NSMutableArray array];
            for (int field = 0; field < BASIS_STAT_COUNT; ++field)
                [stats addObject:@([owner stat:field])];
            NSLog(@"Basis trace root=%d step=%zu text=%@ measures=%ld layouts=%ld draws=%ld stats=%@",
                  BASIS_ROOT, i, value, (long)owner.measured, (long)label.layouts,
                  (long)label.draws, [stats componentsJoinedByString:@","]);
        }
    }
    [button sendActionsForControlEvents:UIControlEventTouchCancel];
    XCTAssertTrue(owner.scheduled);
    XCTAssertTrue([owner flush]);
    XCTAssertEqual([owner stat:BASIS_INPUTS], 5);
    XCTAssertEqual(owner.commits, 4u);
    XCTAssertEqual(label.paragraph, previous);
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertTrue(owner.scheduled);
    XCTAssertEqual([owner stat:BASIS_QUEUED], 1);
    XCTAssertTrue([owner close]);
    XCTAssertEqual(owner.paragraphs.count, 0u);
    XCTAssertEqual(owner.measured, owner.retired);
    XCTAssertFalse(owner.scheduled);
    XCTAssertNil(previous);
    XCTAssertNil(label.paragraph);
    XCTAssertNil(label.superview);
    XCTAssertNil(button.superview);
    XCTAssertEqual(button.allTargets.count, 0u);
    XCTAssertNil(owner.column);
}
@end
