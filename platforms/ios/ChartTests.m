#if BASIS_ROOT == 5
#import "TestWindow.h"
#include "canvas_journey.h"

// UIKit creates UITouch objects exclusively. For exact tick boundaries feed
// the four real responder methods a location token. testChartGestures also
// exercises delivery of system touches on the unmodified launcher.
@interface LocationToken : NSObject
@property(nonatomic, weak) UIView *root;
@property(nonatomic) CGPoint point;
@end
@implementation LocationToken
- (CGPoint)locationInView:(UIView *)view { return [view convertPoint:self.point fromView:self.root]; }
@end

@interface ChartReplay : CounterController
@property(nonatomic) BOOL refuse;
@property(nonatomic) int calls, response, identity;
@property(nonatomic) CanvasInput kind;
@property(nonatomic) CanvasRect damage;
@end

@implementation ChartReplay
- (int)chartInput:(CanvasInput)kind generation:(uint32_t)generation pointer:(int)pointer x:(double)x y:(double)y {
    self.kind = kind;
    self.identity = pointer;
    self.response = [super chartInput:kind generation:generation pointer:pointer x:x y:y];
    return self.response;
}
- (BOOL)applyCanvas:(const CanvasBatch *)batch {
    self.calls++;
    self.damage = batch->damage_count == 1 ? batch->damage[0] : (CanvasRect){0};
    return !self.refuse && [super applyCanvas:batch];
}
@end

@interface ChartTests : XCTestCase
@end
@implementation ChartTests

// Reconstruct the whole scene from the frozen business state, independently
// of display-list selection, damage, channel conversion and backing storage.
- (void)checkImage:(Chart *)chart value:(int)y scale:(int)s {
    CGImageRef image = (__bridge CGImageRef)chart.layer.contents;
    XCTAssertNotEqual(image, NULL);
    XCTAssertEqual(CGImageGetWidth(image), 256*s);
    XCTAssertEqual(CGImageGetHeight(image), 160*s);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    size_t n = 256 * 160 * s * s * 4;
    NSMutableData *reference = [NSMutableData dataWithLength:n];
    CGContextRef cold = CGBitmapContextCreate(reference.mutableBytes, 256*s, 160*s, 8, 256*s*4,
                                             space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    CGContextScaleCTM(cold, s, s);
    CGContextSetRGBFillColor(cold, 234/255., 241/255., 250/255., 1);
    CGContextFillRect(cold, CGRectMake(0, 0, 256, 160));
    CGContextSetRGBFillColor(cold, 147/255., 171/255., 201/255., 1);
    CGContextFillRect(cold, CGRectMake(62, 8, 4, 144));
    CGContextSetRGBFillColor(cold, 23/255., 104/255., 234/255., 1);
    CGContextFillRect(cold, CGRectMake(52, 160-y-12, 24, 24));
    CGContextRelease(cold);
    NSData *actual = CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(image)));
    XCTAssertTrue([reference isEqualToData:actual], @"full pixel comparison at %d", y);
    const uint8_t *point = (const uint8_t *)actual.bytes + 4*(y*s*256*s + 64*s);
    XCTAssertEqual(memcmp(point, (uint8_t[]){23,104,234,255}, 4), 0);
}

- (void)testChartJourney {
    self.continueAfterFailure = NO;
    UIWindow *window = awaitWindow(self);
    ChartReplay *h = [ChartReplay new];
    h.view.frame = window.bounds;
    [h beginAppearanceTransition:YES animated:NO];
    [window addSubview:h.view];
    [h endAppearanceTransition];
    [h.view layoutIfNeeded];
    Chart *chart = h.chart;
    UIScrollView *page = h.chartPage;
    int s = (int)h.view.traitCollection.displayScale;
    XCTAssertEqual(chart.superview, page);
    XCTAssertEqualObjects(h.view.subviews, (@[page]));
    XCTAssertEqual(page.superview, h.view);
    XCTAssertEqual(chart.window, window);
    XCTAssertEqual(page.contentInsetAdjustmentBehavior, UIScrollViewContentInsetAdjustmentNever);
    XCTAssertFalse(page.delaysContentTouches);
    XCTAssertTrue(chart.multipleTouchEnabled && chart.hasBacking);
    XCTAssertGreaterThanOrEqual(page.contentSize.height - page.bounds.size.height, 32);
    NSLog(@"ChartE1 geometry %.0f %.0f %d %.0f %.0f %.0f %.0f %.0f %.0f",
          page.bounds.size.width*s, page.bounds.size.height*s, s, page.contentSize.width*s,
          page.contentSize.height*s, chart.frame.origin.x*s, chart.frame.origin.y*s,
          CGRectGetMaxX(chart.frame)*s, CGRectGetMaxY(chart.frame)*s);
    LocationToken *token = [LocationToken new];
    token.root = h.view;
    int identity = 0;
    int step = 0;
    for (int i = 0; i < sizeof(canvas_e1)/sizeof(canvas_e1[0]); i++) {
        const int *row = canvas_e1[i];
        int kind = row[0], pointer = row[1], x = row[2], y = row[3], tick = row[4];
        if (kind > 0) {
            CGPoint screen = [chart convertPoint:CGPointMake(x, y) toView:h.view];
            XCTAssertEqual([h.view hitTest:screen withEvent:nil], chart);
            token.point = screen;
            NSSet *press = [NSSet setWithObject:token];
            h.response = -1;
            switch (kind) {
                case CANVAS_DOWN: [chart touchesBegan:press withEvent:nil]; identity = h.identity; break;
                case CANVAS_MOVE: [chart touchesMoved:press withEvent:nil]; break;
                case CANVAS_UP: [chart touchesEnded:press withEvent:nil]; break;
                case CANVAS_CANCEL: [chart touchesCancelled:press withEvent:nil]; break;
                default: XCTFail(@"unknown input");
            }
            int flags = h.response;
            XCTAssertEqual(h.kind, kind);
            XCTAssertEqual(h.identity, identity);
            XCTAssertEqual(chart.contacts, kind <= CANVAS_MOVE ? 1u : 0u);
            NSLog(@"ChartE1 input %d %d %d %d %d %d %d %d %d %d", step, pointer, kind, x, y, flags,
                  [h stat:CANVAS_POINTERS], [h stat:CANVAS_CAPTURES],
                  [h stat:CANVAS_VALUE+kind], !page.panGestureRecognizer.enabled);
            XCTAssertEqual(flags, kind <= CANVAS_MOVE ? 7 : 1);
            XCTAssertEqual(page.scrollEnabled, kind > CANVAS_MOVE);
        } else if (kind == -1) {
            [page setContentOffset:CGPointMake(0, y) animated:NO];
        }
        if (!tick) continue;
        h.refuse = tick == 2;
        if (step) XCTAssertEqual([h flush], !h.refuse);
        [h.view layoutIfNeeded];
        XCTAssertEqual(h.chart, chart);
        int shown = step < 3 ? 80 : step < 5 ? 64 : 48;
        [self checkImage:chart value:shown scale:s];
        CGPoint screen = [chart convertPoint:CGPointMake(64, shown) toView:h.view];
        XCTAssertEqual([h.view hitTest:screen withEvent:nil], chart);
        // Sample the displayed layer tree as well as the persistent image.
        uint8_t center[4] = {0};
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef sample = CGBitmapContextCreate(center, 1, 1, 8, 4, space,
                                                   kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(space);
        CGContextTranslateCTM(sample, -screen.x, -screen.y);
        [h.view.layer renderInContext:sample];
        CGContextRelease(sample);
        XCTAssertEqual(memcmp(center, (uint8_t[]){23,104,234,255}, 4), 0);
        NSMutableArray *stats = [NSMutableArray array];
        for (int f = 0; f < CANVAS_STAT_COUNT; f++) [stats addObject:@([h stat:f])];
        CanvasRect d = h.damage;
        NSLog(@"ChartE1 frame %d %d %lu %d %.0f %.0f %ld %@ %lu %lu %lu %.0f,%.0f,%.0f,%.0f %zu",
              step, h.calls, (unsigned long)h.commits, shown, page.contentOffset.y*s, screen.y*s,
              (long)h.measured, [stats componentsJoinedByString:@","], (unsigned long)chart.presentations,
              (unsigned long)chart.measures, (unsigned long)chart.layouts, d.x, d.y, d.width, d.height,
              CGImageGetWidth((__bridge CGImageRef)chart.layer.contents)*CGImageGetHeight((__bridge CGImageRef)chart.layer.contents));
        h.calls = 0;
        h.damage = (CanvasRect){0};
        step++;
    }
    XCTAssertTrue([h close]);
    XCTAssertFalse(h.scheduled || chart.hasBacking || chart.contacts || h.generation || h.paragraphCount);
    XCTAssertNil(h.chartPage);
    XCTAssertNil(h.chart);
    XCTAssertNil(chart.layer.contents);
    XCTAssertNil(chart.superview);
    XCTAssertNil(page.superview);
    XCTAssertEqual([chart route:CANVAS_DOWN pointer:7 local:CGPointMake(64,48)], -1);
    [h.view removeFromSuperview];
    NSLog(@"ChartE1 exit %d clean=1", step);
}
@end
#endif
