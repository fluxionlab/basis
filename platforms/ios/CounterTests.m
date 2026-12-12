#import <XCTest/XCTest.h>
#import "Counter.h"
#include "basis.h"
#include "journey.h"

@interface FaultController : CounterController
@property(nonatomic) BOOL reject;
@property(nonatomic) int calls;
@property(nonatomic, copy) void (^interrupt)(FaultController *);
@property(nonatomic, copy) void (^attached)(FaultController *);
@end

@implementation FaultController
- (BOOL)stageParagraph:(Paragraph *)paragraph {
    if (![super stageParagraph:paragraph]) return NO;
    if (!self.interrupt) return YES;
    self.interrupt(self);
    self.interrupt = nil;
    return NO;
}
- (BOOL)applyBatch:(const BasisBatch *)batch {
    self.calls++;
    if (self.reject && batch->structure) return NO;
    BasisBatch candidate = *batch;
    if (self.reject) candidate.views[BASIS_LABEL].paragraph = INT32_MAX;
    if (![super applyBatch:&candidate]) return NO;
    if (self.attached) {
        self.attached(self);
        self.attached = nil;
    }
    return YES;
}
@end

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

- (FaultController *)mount {
    FaultController *host = [FaultController new];
    UIWindowScene *scene = (UIWindowScene *)UIApplication.sharedApplication.connectedScenes.anyObject;
    host.view.frame = CGRectMake(0, 0, 320, 480);
    [host beginAppearanceTransition:YES animated:NO];
    [scene.keyWindow addSubview:host.view];
    [host endAppearanceTransition];
    XCTAssertEqual(host.commits, 1u);
    return host;
}

- (void)checkCaption:(FaultController *)h reference:(FaultController *)r value:(NSString *)value {
    XCTAssertTrue(CGRectEqualToRect(h.column.frame, r.column.frame));
    XCTAssertTrue(CGRectEqualToRect(h.label.frame, r.label.frame));
    XCTAssertTrue(CGRectEqualToRect(h.button.frame, r.button.frame));
    XCTAssertEqualObjects(h.column.subviews, (@[h.label, h.button]));
    XCTAssertEqualObjects(h.label.paragraph.text, value);
    XCTAssertEqualObjects(h.label.accessibilityLabel, value);
    XCTAssertTrue(h.label.tinted);
    [h.view layoutIfNeeded];
    [h.label.layer displayIfNeeded];
    XCTAssertGreaterThan(h.label.draws, 0);
    CGFloat width = CTLineGetTypographicBounds(h.label.paragraph.line, NULL, NULL, NULL);
    if ([value isEqual:@"A"]) {
        XCTAssertGreaterThan(width, 0);
        [self checkLabel:h.label value:value tinted:YES];
        return;
    }
    // The visible background must be clear of the previous digits. A blank
    // run has no glyph with which to distinguish ink, so check the property.
    XCTAssertEqual(width, 0);
    XCTAssertEqualWithAccuracy(h.label.bounds.size.width * h.view.traitCollection.displayScale, 1, .0001);
    // Read exactly the single physical column. PNGs can differ in their
    // color profile, or round the fractional point extent up to two pixels.
    CGFloat scale = h.view.traitCollection.displayScale;
    size_t height = (size_t)llround(h.label.bounds.size.height * scale);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef pixels = CGBitmapContextCreate(NULL, 1, height, 8, 4, space,
                                                kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    XCTAssertNotEqual(pixels, NULL);
    if (!pixels) return;
    CGContextScaleCTM(pixels, scale, scale);
    [h.label.layer renderInContext:pixels];
    const uint8_t *bytes = CGBitmapContextGetData(pixels);
    for (size_t j = 0; j < height * 4; j++) XCTAssertEqual(bytes[j], 255);
    CGContextRelease(pixels);
}

- (void)testCaptionRecovery {
    for (int i = 0; i < ROWS(captions); ++i) {
        unichar unit = captions[i][0];
        NSString *value = [NSString stringWithCharacters:&unit length:1];
        FaultController *h = [self mount], *r = [self mount];
        CounterLabel *label = h.label;
        Paragraph *shown = label.paragraph;
        [label.layer displayIfNeeded];
        h.reject = YES;
        for (FaultController *host in @[h, r]) {
            [self event:BASIS_PRESS host:host];
            [host tint];
        }
        XCTAssertFalse([h flush]);
        XCTAssertTrue([r flush]);
        XCTAssertTrue(h.scheduled);
        XCTAssertEqual(label.paragraph, shown);
        XCTAssertEqual(h.commits, 1u);
        h.reject = NO;
        for (FaultController *host in @[h, r]) {
            XCTAssertTrue([host send:BASIS_CAPTION caption:value]);
            XCTAssertTrue([host flush]);
        }
        XCTAssertEqual(h.label, label);
        XCTAssertEqual(h.commits, 2u);
        XCTAssertEqual([h stat:BASIS_INPUTS], 3);
        XCTAssertEqual(h.freed, 2u);
        XCTAssertFalse(h.scheduled);
        [self checkCaption:h reference:r value:value];
        XCTAssertTrue([h flush]);
        XCTAssertEqual(h.calls, 3);
        XCTAssertFalse(h.scheduled);
        [self event:BASIS_SHARE host:h];
        XCTAssertTrue([h flush]);
        Paragraph *late = h.sharedTitle;
        XCTAssertEqual(late, label.paragraph);
        XCTAssertTrue([h beginDraw:late]);
        FaultController *next = [FaultController new];
        XCTAssertTrue([next inheritSession:h]);
        next.view.frame = h.view.frame;
        [next beginAppearanceTransition:YES animated:NO];
        [h.view.window addSubview:next.view];
        [h.view removeFromSuperview];
        [next endAppearanceTransition];
        XCTAssertEqual(h.measured, h.retired);
        XCTAssertEqual(h.freed, 2u);
        XCTAssertNil(label.paragraph);
        XCTAssertEqual(next.measured, 1);
        XCTAssertNotEqual(late, next.label.paragraph);
        XCTAssertEqual(next.sharedTitle, next.label.paragraph);
        XCTAssertEqualObjects(next.button.currentTitle, value);
        [self checkCaption:next reference:r value:value];
        XCTAssertTrue([h endDraw:late]);
        XCTAssertEqual(h.freed, 3u);
        int solves = [next stat:BASIS_SOLVES];
        NSUInteger writes = next.frameWrites;
        [next tint];
        XCTAssertTrue([next flush]);
        XCTAssertFalse(next.label.tinted);
        XCTAssertEqual([next stat:BASIS_SOLVES], solves);
        XCTAssertEqual(next.frameWrites, writes);
        [self event:BASIS_PRESS host:next];
        XCTAssertTrue([next flush]);
        XCTAssertEqual([next stat:BASIS_INPUTS], 6);
        XCTAssertEqual([next stat:BASIS_BUILDS], 1);
        [next.label.layer displayIfNeeded];
        [self checkLabel:next.label value:@(recovery[1][BASIS_ROOT]).stringValue tinted:NO];
        [self finish:r];
        [self finish:next];
        XCTAssertEqual(next.freed, next.measured);
        NSLog(@"FR03 root=%d row=%d unit=%d", BASIS_ROOT, i, unit);
    }
}

- (void)testScheduledRecovery {
    FaultController *host = [self mount];
    host.reject = YES;
    Paragraph *shown = host.label.paragraph;
    [host.button sendActionsForControlEvents:UIControlEventTouchUpInside];
    XCTAssertFalse([host flush]);
    XCTAssertEqual(host.commits, 1u);
    XCTAssertEqual(host.label.paragraph, shown);
    XCTAssertTrue(host.scheduled, @"rejection must schedule recovery without input");
    host.reject = NO;
    NSPredicate *ready = [NSPredicate predicateWithBlock:^BOOL(id object, NSDictionary *bindings) {
        return host.commits == 2 && !host.scheduled;
    }];
    [self expectationForPredicate:ready evaluatedWithObject:host handler:nil];
    [self waitForExpectationsWithTimeout:3 handler:nil];
    [host.label.layer displayIfNeeded];
    [self checkLabel:host.label value:@(journey[2][BASIS_ROOT]).stringValue tinted:NO];
    XCTAssertTrue([host close]);
    [host.view removeFromSuperview];
}

- (void)finish:(FaultController *)host {
    UIButton *button = host.button;
    CounterLabel *label = host.label;
    XCTAssertTrue([host close]);
    XCTAssertEqual(host.generation, 0u);
    XCTAssertEqual(host.paragraphs.count, 0u);
    XCTAssertEqual(host.measured, host.retired);
    XCTAssertFalse(host.scheduled);
    XCTAssertNil(host.column);
    XCTAssertNil(host.sharedTitle);
    XCTAssertNil(label.paragraph);
    XCTAssertNil(label.superview);
    XCTAssertNil(button.superview);
    XCTAssertEqual(button.allTargets.count, 0u);
    [host.view removeFromSuperview];
}

- (void)event:(int)action host:(FaultController *)h {
    switch (action) {
        case 0: break;
        case BASIS_PRESS: [h.button sendActionsForControlEvents:UIControlEventTouchUpInside]; break;
        case BASIS_CANCEL: [h.button sendActionsForControlEvents:UIControlEventTouchCancel]; break;
        case 12: XCTAssertTrue([h send:BASIS_CAPTION caption:@(journey[0][BASIS_ROOT]).stringValue]); break;
        case -4: XCTAssertTrue([h send:BASIS_CAPTION caption:@"B"]); break;
        default: XCTAssertTrue([h send:(BasisEvent)abs(action) caption:nil]); break;
    }
}

- (void)trace:(FaultController *)h path:(int)path row:(int)i {
    [h.view layoutIfNeeded];
    [h.label.layer displayIfNeeded];
    XCTAssertEqual([h stat:BASIS_BUILDS], 1);
    XCTAssertEqual([h stat:BASIS_PENDING], 0);
    XCTAssertEqual([h stat:BASIS_COMMITS], (int)h.commits);
    XCTAssertEqual(h.measured - h.retired, (NSInteger)h.paragraphs.count);
    NSMutableArray *stats = [NSMutableArray array];
    for (int field = 0; field < BASIS_STAT_COUNT; ++field)
        [stats addObject:@([h stat:field])];
    NSLog(@"Basis trace root=%d path=%d row=%d measures=%ld retired=%ld freed=%lu layouts=%ld draws=%ld stats=%@",
          BASIS_ROOT, path, i, (long)h.measured, (long)h.retired, (unsigned long)h.freed,
          (long)h.label.layouts, (long)h.label.draws, [stats componentsJoinedByString:@","]);
}

- (void)compare:(FaultController *)h to:(FaultController *)r {
    XCTAssertTrue(CGRectEqualToRect(h.column.frame, r.column.frame));
    XCTAssertEqual(h.column.subviews.count, r.column.subviews.count);
    XCTAssertEqual(h.button.tag, r.button.tag);
    XCTAssertEqual(h.button.hidden, r.button.hidden);
    XCTAssertEqualObjects(h.button.currentTitle, r.button.currentTitle);
    XCTAssertEqualObjects(h.label.accessibilityLabel, r.label.accessibilityLabel);
    XCTAssertTrue(CGRectEqualToRect(h.button.frame, r.button.frame));
    XCTAssertTrue(CGRectEqualToRect(h.label.frame, r.label.frame));
    if (r.label) [self checkLabel:h.label value:r.label.paragraph.text tinted:r.label.tinted];
}

- (void)check:(FaultController *)h number:(int)value tint:(BOOL)blue {
    NSString *text = @(value).stringValue;
    XCTAssertEqualObjects(h.column.subviews, (@[h.label, h.button]));
    XCTAssertEqual(h.button.tag, 3);
    XCTAssertEqual(h.label.tinted, blue);
    [self checkGeometry:h value:text];
    [self checkLabel:h.label value:text tinted:blue];
}

- (void)testRecovery {
    for (int retry = 0; retry <= 1; retry++) {
        FaultController *h = [self mount], *r = [self mount];
        UIButton *button = h.button;
        CounterLabel *label = h.label;
        UIView *column = h.column;
        for (int i = 0; i < ROWS(recovery); i++) {
            const int *s = retry ? recovery[i] : idle_recovery[i];
            int action = s[0], solves = [h stat:BASIS_SOLVES], calls = h.calls;
            NSUInteger writes = h.frameWrites;
            Paragraph *old = label.paragraph;
            h.reject = action == 4;
            for (FaultController *host in @[h, r]) {
                if (action == 4) {
                    [self event:BASIS_PRESS host:host];
                    [self event:BASIS_TINT host:host];
                } else [self event:action == 2 ? BASIS_TINT : action host:host];
            }
            XCTAssertEqual([h flush], !h.reject);
            XCTAssertTrue([r flush]);
            XCTAssertEqual(h.calls - calls, i != 2);
            XCTAssertEqual(h.button, button);
            XCTAssertEqual(h.column, column);
            XCTAssertEqual(h.label, label);
            XCTAssertEqual([h stat:BASIS_INPUTS], s[3]);
            XCTAssertEqual((int)h.commits, s[4]);
            XCTAssertEqual([h stat:BASIS_TEXT_READS], s[5]);
            XCTAssertEqual([h stat:BASIS_COLOR_READS], s[6]);
            XCTAssertEqual([h stat:BASIS_SOLVES], s[5]);
            XCTAssertEqual(h.measured, s[5]);
            XCTAssertEqual(h.freed, h.retired - h.reject);
            if (h.reject || i == 2 || i == 3) {
                XCTAssertEqual(h.frameWrites, writes);
                XCTAssertEqual(label.paragraph, old);
                if (!h.reject) XCTAssertEqual([h stat:BASIS_SOLVES], solves);
            }
            [self trace:h path:retry ? 11 : 10 row:i];
            [self check:h number:s[BASIS_ROOT] tint:i == 1 || i == 2];
            if (!h.reject) [self compare:h to:r];
        }
        [self finish:h];
        [self finish:r];
    }
}

- (void)testInterrupted {
    NSArray<FaultController *> *hosts = @[[self mount], [self mount]];
    NSArray<FaultController *> *refs = @[[self mount], [self mount]];
    for (int i = 0; i < ROWS(interleaved); i++) {
        const int *s = interleaved[i];
        int k = s[0], action = s[1];
        FaultController *h = hosts[k], *r = refs[k], *other = hosts[1-k];
        int calls = h.calls, peerCalls = other.calls;
        if (action == 6) {
            [self finish:other];
            [self finish:refs[0]];
        }
        if (action == 4 || action == 1 || action == 6) {
            [self event:BASIS_PRESS host:h];
            [self event:BASIS_PRESS host:r];
            if (action == 4) { [h tint]; [r tint]; }
        } else XCTAssertTrue(action == 0 || action == 5);
        BOOL abort = action == 4 || action == 5;
        Paragraph *old = h.label.paragraph;
        if (abort) h.interrupt = ^(FaultController *active) {
            XCTAssertNotEqual(active.label.paragraph, old);
            XCTAssertEqual(active.label.paragraph, active.paragraphs.allValues.firstObject);
            XCTAssertFalse(active.label.tinted);
            XCTAssertEqual(active.commits, 1u);
            XCTAssertFalse([active flush]);
            XCTAssertFalse([other flush]);
            if (action == 4) {
                [self event:BASIS_PRESS host:active];
                XCTAssertFalse([active sendButton:BASIS_PRESS generation:active.generation tag:3 sequence:3]);
                [self event:BASIS_CANCEL host:active];
                XCTAssertFalse([active sendButton:BASIS_PRESS generation:other.generation tag:3 sequence:5]);
            }
        };
        XCTAssertEqual([h flush], !abort);
        XCTAssertNil(h.interrupt);
        XCTAssertTrue([r flush]);
        if (action == 4) {
            [self event:BASIS_PRESS host:r];
            [self event:BASIS_CANCEL host:r];
        }
        XCTAssertEqual(h.calls - calls, i != 4);
        XCTAssertEqual(other.calls, peerCalls);
        XCTAssertEqual([h stat:BASIS_INPUTS], s[4]);
        XCTAssertEqual((int)h.commits, s[5]);
        XCTAssertEqual([h stat:BASIS_QUEUED], s[6]);
        XCTAssertEqual(h.freed, h.retired - abort);
        [self trace:h path:2 row:i];
        [self check:h number:s[1 + BASIS_ROOT] tint:k == 0 && !abort];
        if (abort) XCTAssertEqual(h.label.paragraph, old);
        else [self compare:h to:r];
    }
    [self finish:hosts[1]];
    [self finish:refs[1]];
}

- (void)testRotation {
    FaultController *h = [self mount];
    for (int i = 0; i < ROWS(rotated); i++) {
        const int *s = rotated[i];
        int action = s[0], calls = h.calls;
        CGRect frame = CGRectMake(0, 0, s[5], s[6]);
        if (action == 8) {
            FaultController *old = h;
            UIButton *button = old.button;
            uint32_t gen = old.generation;
            Paragraph *late = old.label.paragraph;
            XCTAssertTrue([old beginDraw:late]);
            h = [FaultController new];
            XCTAssertTrue([h inheritSession:old]);
            XCTAssertGreaterThan(h.generation, gen);
            XCTAssertEqual(old.measured, old.retired);
            XCTAssertNil(old.column);
            XCTAssertNil(button.superview);
            XCTAssertEqual(button.allTargets.count, 0u);
            XCTAssertFalse([old send:BASIS_PRESS caption:nil]);
            XCTAssertFalse([old flush]);
            XCTAssertFalse([old close]);
            h.view.frame = frame;
            [old.view.window addSubview:h.view];
            [old.view removeFromSuperview];
            [h beginAppearanceTransition:YES animated:NO];
            [h endAppearanceTransition];
            XCTAssertEqual(h.calls, 1);
            XCTAssertEqual(h.measured, 1);
            XCTAssertEqual(h.label.paragraph, h.paragraphs[@1]);
            XCTAssertNotEqual(late, h.label.paragraph);
            XCTAssertFalse([h sendButton:BASIS_PRESS generation:gen tag:3 sequence:3]);
            XCTAssertFalse([h endDraw:late]);
            XCTAssertTrue([old endDraw:late]);
            XCTAssertEqual(old.freed, old.measured);
        } else {
            if (action == 7) {
                h.view.frame = frame;
                [h.view setNeedsLayout];
                [h.view layoutIfNeeded];
                XCTAssertTrue(h.scheduled);
            } else if (action == 4) {
                [self event:BASIS_PRESS host:h];
                [h tint];
            } else {
                XCTAssertTrue(action == 1 || action == 0);
                [self event:action host:h];
            }
            XCTAssertTrue([h flush]);
            XCTAssertEqual(h.calls - calls, action != 0);
        }
        XCTAssertEqual([h stat:BASIS_INPUTS], s[3]);
        XCTAssertEqual((int)h.commits, s[4]);
        [self trace:h path:3 row:i];
        [self check:h number:s[BASIS_ROOT] tint:YES];
        FaultController *r = [self mount];
        r.view.frame = frame;
        [r.view setNeedsLayout];
        [r.view layoutIfNeeded];
        [r tint];
        [self event:BASIS_PRESS host:r];
        if (action == 1) [self event:BASIS_PRESS host:r];
        XCTAssertTrue([r flush]);
        [self compare:h to:r];
        [self finish:r];
    }
    [self finish:h];
}

- (void)testReattach {
    FaultController *h = [self mount];
    [self event:BASIS_REBIND host:h];
    [self event:BASIS_SHARE host:h];
    [self event:BASIS_HIDE host:h];
    XCTAssertTrue([h flush]);
    for (int i = 0; i < 2; i++) {
        FaultController *old = h;
        h = [FaultController new];
        XCTAssertTrue([h inheritSession:old]);
        XCTAssertFalse([h send:BASIS_PRESS caption:nil]);
        h.attached = ^(FaultController *current) {
            XCTAssertEqual(current.commits, 0u);
            XCTAssertEqual(current.button.tag, 7);
            XCTAssertEqual(current.button.hidden, i == 0);
            XCTAssertEqual(current.sharedTitle, current.label.paragraph);
            XCTAssertFalse([current sendButton:BASIS_PRESS generation:current.generation tag:3 sequence:0]);
            [self event:BASIS_PRESS host:current];
        };
        h.view.frame = old.view.frame;
        [h beginAppearanceTransition:YES animated:NO];
        [old.view.window addSubview:h.view];
        [old.view removeFromSuperview];
        [h endAppearanceTransition];
        XCTAssertNil(h.attached);
        XCTAssertEqual([h stat:BASIS_QUEUED], i);
        if (!i) [self event:BASIS_SHOW host:h];
        XCTAssertTrue([h flush]);
        XCTAssertEqual([h stat:BASIS_INPUTS], 4 + i);
        XCTAssertEqualObjects(h.button.currentTitle, @(journey[i ? 2 : 0][BASIS_ROOT]).stringValue);
        XCTAssertEqual(h.sharedTitle, h.label.paragraph);
    }
    [self finish:h];
}

- (void)testTopology {
    FaultController *h = [self mount], *r = [self mount];
    UIButton *button = h.button;
    id stale = button.allTargets.anyObject;
    CounterLabel *label = h.label;
    for (int i = 0; i < ROWS(topology); i++) {
        const int *s = topology[i];
        int calls = h.calls, before = [h stat:BASIS_COMMANDS];
        NSUInteger writes = h.frameWrites;
        [self event:s[0] host:h];
        [self event:s[0] host:r];
        h.reject = s[0] < 0;
        XCTAssertEqual([h flush], !h.reject);
        XCTAssertTrue([r flush]);
        if (!i || h.reject) XCTAssertEqual(h.frameWrites, writes);
        XCTAssertEqual(h.calls - calls, !!s[6]);
        XCTAssertEqual([h stat:BASIS_COMMANDS] - before, s[6]);
        [button sendAction:@selector(press) to:stale forEvent:nil];
        XCTAssertFalse([h sendButton:BASIS_PRESS generation:h.generation tag:11 sequence:0]);
        XCTAssertEqual([h stat:BASIS_INPUTS], s[3]);
        XCTAssertEqual((int)h.commits, s[4]);
        XCTAssertEqual([h stat:BASIS_NODES], s[5]);
        XCTAssertEqual(h.label, label);
        XCTAssertEqual(h.button, s[1] ? button : nil);
        XCTAssertEqual(h.button.tag, s[1]);
        if (!s[1]) {
            XCTAssertNil(button.superview);
            XCTAssertEqual(button.allTargets.count, 0u);
        }
        int order = 0;
        for (UIView *v in h.column.subviews) {
            XCTAssertTrue(v == label || v == button);
            if (!v.hidden) order = order * 10 + (v == label ? 2 : 3);
        }
        XCTAssertEqual(order, s[2]);
        if (order == 2) XCTAssertFalse([h send:BASIS_PRESS caption:nil]);
        [self trace:h path:4 row:i];
        [self checkLabel:h.label value:@(journey[i ? 2 : 0][BASIS_ROOT]).stringValue tinted:i >= 7];
        if (!h.reject) [self compare:h to:r];
    }
    [self finish:h];
    [self finish:r];
}

- (void)testOwnership {
    FaultController *h = [self mount], *r = [self mount];
    __weak Paragraph *late = h.label.paragraph;
    for (int i = 0; i < ROWS(ownership); i++) {
        @autoreleasepool {
            const int *s = ownership[i];
            int calls = h.calls;
            [self event:s[0] host:h];
            [self event:s[0] host:r];
            h.reject = s[0] < 0;
            XCTAssertEqual([h flush], !h.reject);
            XCTAssertTrue([r flush]);
            if (!i) {
                XCTAssertTrue([h beginDraw:h.label.paragraph]);
                XCTAssertTrue([h beginDraw:h.sharedTitle]);
            }
            XCTAssertEqual(h.calls - calls, i != 2);
            XCTAssertEqual((int)h.commits, s[1]);
            XCTAssertEqual(h.measured, s[2]);
            XCTAssertEqual(h.retired, s[3]);
            XCTAssertEqual(h.freed, s[4]);
            XCTAssertEqual([h stat:BASIS_INPUTS], i + 1);
            XCTAssertEqual(!!h.label.paragraph + !!h.sharedTitle, s[5]);
            XCTAssertEqual(h.label.paragraph, s[6] == 1 ? late : h.paragraphs[@(s[6])]);
            if (s[5] == 2) {
                XCTAssertEqual(h.sharedTitle, h.label.paragraph);
                XCTAssertEqualObjects(h.button.currentTitle, h.sharedTitle.text);
            }
            [self trace:h path:5 row:i];
            if (!h.reject) [self compare:h to:r];
            else [self checkLabel:h.label value:late.text tinted:NO];
        }
    }
    [self finish:r];
    [self finish:h];
    @autoreleasepool {
        XCTAssertTrue([h endDraw:late]);
        XCTAssertEqual(h.freed, 2u);
        XCTAssertNotNil(late);
        XCTAssertTrue([h endDraw:late]);
    }
    XCTAssertEqual(h.freed, 3u);
    XCTAssertNil(late);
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
    XCTAssertEqual(button.allTargets.count, 1u);
    id target = button.allTargets.anyObject;
    XCTAssertEqual(button.allControlEvents, UIControlEventTouchUpInside | UIControlEventTouchCancel);
    XCTAssertEqualObjects([button actionsForTarget:target forControlEvent:UIControlEventTouchUpInside], (@[@"press"]));
    XCTAssertEqualObjects([button actionsForTarget:target forControlEvent:UIControlEventTouchCancel], (@[@"cancel"]));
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
