#import <XCTest/XCTest.h>
#import "Counter.h"

@interface CounterTests : XCTestCase
@end

@implementation CounterTests
- (void)checkLabel:(CounterLabel *)label value:(NSString *)value {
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
    NSData *(^expected)(NSString *) = ^NSData *(NSString *digit) {
        return [renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *image) {
            CGContextRef c = image.CGContext;
            CGContextSetFillColorWithColor(c, UIColor.whiteColor.CGColor);
            CGContextFillRect(c, label.bounds);
            NSDictionary *attrs = @{NSFontAttributeName:[UIFont systemFontOfSize:36],
                                    NSForegroundColorAttributeName:UIColor.blackColor};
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
    XCTAssertTrue([actual isEqual:expected(value)]);
    XCTAssertFalse([actual isEqual:expected([value isEqual:@"0"] ? @"1" : @"0")]);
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
    XCTAssertEqual(owner.commits, 1u);
    __weak Paragraph *initial;
    @autoreleasepool {
        initial = label.paragraph;
        XCTAssertTrue([owner.paragraphs.allValues containsObject:initial]);
        [self checkLabel:label value:@"0"];
    }
    NSInteger initialDraws = label.draws;
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertTrue(owner.scheduled);
    NSPredicate *painted = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
        return owner.commits == 2 && label.draws > initialDraws;
    }];
    [self expectationForPredicate:painted evaluatedWithObject:owner handler:nil];
    [self waitForExpectationsWithTimeout:5 handler:nil];
    XCTAssertEqual(owner.label, label);
    XCTAssertEqual(owner.button, button);
    XCTAssertNil(initial);
    __weak Paragraph *last;
    @autoreleasepool {
        last = label.paragraph;
        XCTAssertTrue([owner.paragraphs.allValues containsObject:last]);
        [self checkLabel:label value:@"1"];
    }
    XCTAssertTrue([owner flush]);
    XCTAssertEqual(owner.commits, 2u);
    XCTAssertTrue([owner close]);
    XCTAssertEqual(owner.paragraphs.count, 0u);
    XCTAssertEqual(owner.measured, owner.retired);
    XCTAssertFalse(owner.scheduled);
    XCTAssertNil(last);
    XCTAssertNil(label.paragraph);
    XCTAssertNil(label.superview);
    XCTAssertNil(button.superview);
    XCTAssertNil(owner.column);
}
@end
