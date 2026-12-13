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
@property(nonatomic) BOOL refuse, shareCaption;
@property(nonatomic, weak) Paragraph *seenCandidate;
@property(nonatomic) int calls, response, identity;
@property(nonatomic) CanvasInput kind;
@property(nonatomic) CanvasRect damage;
@property(nonatomic) BOOL doubled;
@property(nonatomic, copy) NSString *boardDamage;
@property(nonatomic, strong) Chart *overlap;
@property(nonatomic, weak) UIAccessibilityElement *focus;
@end

@implementation ChartReplay
- (BOOL)wantsChartCaption { return self.shareCaption; }
- (void)announceCanvasElement:(UIAccessibilityElement *)element {
    self.focus = element;
    [super announceCanvasElement:element];
}
- (int)chartInput:(CanvasInput)kind generation:(uint32_t)generation pointer:(int)pointer x:(double)x y:(double)y {
    self.kind = kind;
    self.identity = pointer;
    self.response = [super chartInput:kind generation:generation pointer:pointer x:x y:y];
    return self.response;
}
- (CGFloat)displayScale { return super.displayScale * (self.doubled ? 2 : 1); }
- (int)boardInput:(CanvasInput)kind generation:(uint32_t)generation pointer:(int)pointer x:(double)x y:(double)y {
    self.kind = kind;
    self.identity = pointer;
    self.response = [super boardInput:kind generation:generation pointer:pointer x:x y:y];
    return self.response;
}
- (BOOL)applyCanvas:(const CanvasBatch *)batch {
    self.calls++;
    self.seenCandidate = self.canvasCandidate;
    for (int i = 0; i < batch->count; ++i) {
        const CanvasSurface *item = &batch->items[i];
        if (item->tag == CANVAS_CHART) {
            self.damage = item->damage_count == 1 ? item->damage[0] : (CanvasRect){0};
        } else {
            NSMutableString *d = [NSMutableString stringWithFormat:@"%d",item->fill_count];
            for (int j = 0; j < item->damage_count; ++j) {
                CanvasRect r = item->damage[j];
                [d appendFormat:@",%.0f,%.0f,%.0f,%.0f", r.x, r.y, r.width, r.height];
            }
            self.boardDamage = d;
            if (!self.overlap) self.overlap = [[Chart alloc] initWithController:self tag:CANVAS_BOARD];
            CanvasSurface split = *item;
            if (item->damage_count == 1 && item->damage[0].width == 56) {
                split.damage_count = 2;
                split.damage[0] = (CanvasRect){40,48,48,48};
                split.damage[1] = (CanvasRect){48,48,48,48};
            }
            if (![self.overlap stage:&split]) return NO;
            [self.overlap publish:&split];
        }
    }
    return !self.refuse && [super applyCanvas:batch];
}
@end

@interface ChartTests : XCTestCase
@end
@implementation ChartTests

// Reconstruct the whole scene from the frozen business state, independently
// of display-list selection, damage, channel conversion and backing storage.
- (void)checkImage:(Chart *)chart value:(int)y scale:(int)s {
    [self checkImage:chart value:y other:80 scale:s];
}

- (void)checkImage:(Chart *)chart value:(int)y other:(int)q scale:(int)s {
    [self checkImage:chart value:y other:q scale:s paragraph:nil];
}

- (void)checkImage:(Chart *)chart value:(int)y other:(int)q scale:(int)s paragraph:(Paragraph *)line {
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
    CGContextFillRect(cold, CGRectMake(190, 8, 4, 144));
    CGContextSetRGBFillColor(cold, 23/255., 104/255., 234/255., 1);
    CGContextFillRect(cold, CGRectMake(52, 160-y-12, 24, 24));
    CGContextFillRect(cold, CGRectMake(180, 160-q-12, 24, 24));
    if (line) {
        CGContextSetRGBFillColor(cold, 0, 0, 0, 1);
        CGContextSetTextPosition(cold, 112, 160-16-line.baseline);
        CTLineDraw(line.line, cold);
    }
    CGContextRelease(cold);
    NSData *actual = CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(image)));
    if (line) {
        int dark = 0;
        const uint8_t *rgba = actual.bytes;
        for (int row=16*s; row<48*s; ++row)
            for (int x=112*s; x<144*s; ++x) dark += rgba[4*(row*256*s+x)]<64;
        XCTAssertGreaterThan(dark,0);
    }
    XCTAssertTrue([reference isEqualToData:actual], @"full pixel comparison at %d", y);
    const uint8_t *point = (const uint8_t *)actual.bytes + 4*(y*s*256*s + 64*s);
    XCTAssertEqual(memcmp(point, (uint8_t[]){23,104,234,255}, 4), 0);
}

- (void)show:(ChartReplay *)h window:(UIWindow *)window {
    h.shareCaption = YES;
    h.view.frame = window.bounds;
    [h beginAppearanceTransition:YES animated:NO];
    [window addSubview:h.view];
    [h endAppearanceTransition];
    [h.view layoutIfNeeded];
    XCTAssertEqual(h.commits,1u);
}

- (void)testSharedParagraph {
    self.continueAfterFailure = NO;
    UIWindow *window = awaitWindow(self);
    ChartReplay *h = [ChartReplay new];
    __weak Paragraph *a;
    __weak CounterLabel *label;
    int step = 0;
    for (size_t i=0; i<sizeof canvas_e4a/sizeof *canvas_e4a; ++i) @autoreleasepool {
        const int *row = canvas_e4a[i];
        if (row[2]==1) XCTAssertTrue([h beginDraw:a]);
        if (row[2]==-1) {
            XCTAssertNotNil(a);
            XCTAssertTrue([h endDraw:a]);
            XCTAssertFalse([h endDraw:a]);
        }
        if (row[0]==CANVAS_CAPTION) {
            [self show:h window:window];
            a = h.label.paragraph;
            label = h.label;
            XCTAssertEqual(h.kind,CANVAS_CAPTION);
            XCTAssertEqual(h.response,row[3]);
        } else if (row[0]) {
            int flags = [h captionInput:(CanvasInput)row[0] generation:h.generation tag:row[1]];
            XCTAssertEqual(flags,row[3]);
        }
        if (!row[4]) continue;
        if (step) XCTAssertTrue([h flush]);
        [h.chartPage layoutIfNeeded];
        int s = (int)h.displayScale;
        XCTAssertNil(h.canvasCandidate);
        XCTAssertEqual(h.calls,step<4);
        XCTAssertEqual(h.paragraphCount,step<4 ? 1u : 0u);
        if (step<2) {
            XCTAssertEqual(h.seenCandidate,a);
            XCTAssertEqual(h.paragraphs[@1],a);
            XCTAssertEqual(h.label,label);
            XCTAssertEqual(h.label.paragraph,a);
            XCTAssertEqualObjects(a.text,@"甲");
            XCTAssertEqual(h.label.tag,step ? 131076 : 65540);
            XCTAssertTrue(CGRectEqualToRect(h.label.frame,CGRectMake(16,488,32,32)));
            XCTAssertEqual(h.label.superview,h.chartPage);
            NSInteger before = label.draws;
            UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:label.bounds.size];
            [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
                [label drawRect:label.bounds];
            }];
            XCTAssertEqual(label.draws,before+1);
        } else {
            XCTAssertNil(h.label);
            XCTAssertNil(label.paragraph);
            XCTAssertNil(label.superview);
            XCTAssertEqual(h.paragraphs.count,0u);
        }
        if (step<3) {
            XCTAssertEqual(h.chart.textDraws,step ? 2u : 1u);
            XCTAssertTrue(CGRectEqualToRect(h.chart.frame,CGRectMake((window.bounds.size.width-256)/2,48,256,160)));
            [self checkImage:h.chart value:80 other:80 scale:s paragraph:a];
        } else XCTAssertNil(h.chart);
        [self checkBoard:h.board step:0 scale:s];
        XCTAssertEqual(a.drawings,step==2 || step==3);
        NSMutableArray *stats = [NSMutableArray array];
        for (int field=0; field<CANVAS_STAT_COUNT; ++field) [stats addObject:@([h stat:field])];
        NSLog(@"ChartE4 frame %d %ld %lu %lu %ld %ld %lu %@ %d %lu %lu",step,
            (long)h.label.paragraph.token,(unsigned long)h.graphReads,(unsigned long)h.graphDrops,
            (long)h.measured,(long)h.retired,(unsigned long)h.freed,[stats componentsJoinedByString:@","],
            (h.chart ? 2 : 1)*256*160*s*s,(unsigned long)(h.chart.measures+h.board.measures),
            (unsigned long)(h.chart.layouts+h.board.layouts+h.label.layouts));
        h.calls = 0;
        step++;
    }
    XCTAssertNil(a);
    XCTAssertTrue([h close]);
    XCTAssertFalse(h.scheduled || h.generation || h.paragraphCount || h.chartPage || h.label);
    [h.view removeFromSuperview];
    NSLog(@"ChartE4 exit %d clean=1",step);

    for (int recover=0; recover<=1; ++recover) @autoreleasepool {
        ChartReplay *old = [ChartReplay new];
        [self show:old window:window];
        uint32_t gen = old.generation;
        Paragraph *prior = old.label.paragraph;
        XCTAssertTrue([old beginDraw:prior]);
        XCTAssertEqual([old captionInput:CANVAS_SWITCH generation:gen tag:65540],1);
        old.refuse = YES;
        XCTAssertFalse([old flush]);
        XCTAssertEqual(old.commits,1u);
        XCTAssertEqual(old.label.paragraph,prior);
        XCTAssertNil(old.canvasCandidate);
        XCTAssertEqual(old.paragraphCount,2u);
        XCTAssertEqual(old.seenCandidate,old.paragraphs[@2]);
        XCTAssertEqualObjects(old.seenCandidate.text,@"乙");
        XCTAssertNil(old.paragraphs[@1]);
        [self checkImage:old.chart value:80 other:80 scale:(int)old.displayScale paragraph:prior];
        if (recover) {
            old.refuse = NO;
            XCTAssertTrue([old flush]);
            XCTAssertEqual(old.label.paragraph,old.paragraphs[@2]);
            XCTAssertEqual(old.paragraphCount,2u);
            [self checkImage:old.chart value:80 other:80 scale:(int)old.displayScale paragraph:old.label.paragraph];
            ChartReplay *next = [ChartReplay new];
            XCTAssertTrue([next inheritSession:old]);
            [self show:next window:window];
            XCTAssertEqual(next.label.paragraph.token,1);
            XCTAssertNotEqual(next.label.paragraph,prior);
            XCTAssertEqualObjects(next.label.paragraph.text,@"乙");
            XCTAssertEqual([next captionInput:CANVAS_SWITCH generation:gen tag:65540],-1);
            [self checkImage:next.chart value:80 other:80 scale:(int)next.displayScale paragraph:next.label.paragraph];
            XCTAssertTrue([next close]);
            XCTAssertEqual(next.freed,1u);
            [next.view removeFromSuperview];
        } else XCTAssertTrue([old close]);
        [old.view removeFromSuperview];
        XCTAssertFalse(old.scheduled || old.chartPage || old.label || old.generation);
        XCTAssertEqual(old.paragraphCount,1u);
        XCTAssertEqual(old.freed,1u);
        XCTAssertTrue([old endDraw:prior]);
        XCTAssertFalse([old endDraw:prior]);
        XCTAssertEqual(old.paragraphCount,0u);
        XCTAssertEqual(old.freed,2u);
        NSLog(@"ChartPool %d rejected=1 old=2 new=%d clean=1",recover,recover);
    }
    [self recovery:window run:0 rows:canvas_e4b count:sizeof canvas_e4b/sizeof *canvas_e4b];
    for (int run=1; run<=3; ++run) @autoreleasepool {
        [self recovery:window run:run rows:canvas_e4c count:sizeof canvas_e4c/sizeof *canvas_e4c];
    }
}

- (void)recovery:(UIWindow *)window run:(int)run rows:(const int (*)[5])rows count:(size_t)n {
    ChartReplay *h = [ChartReplay new];
    h.shareCaption = YES;
    LocationToken *token = [LocationToken new];
    uint32_t gen = 0;
    __weak Paragraph *first = nil;
    int step = 0, pointer = 0;
    for (size_t i=0; i<n; ++i) @autoreleasepool {
        int kind=rows[i][0], key=rows[i][1], x=rows[i][2], y=rows[i][3], tick=rows[i][4];
        int flags = -1;
        if (kind == CANVAS_CAPTION || kind == -5) {
            if (kind == -5) {
                ChartReplay *old = h;
                h = [ChartReplay new];
                h.doubled = YES;
                XCTAssertTrue([h inheritSession:old]);
                XCTAssertFalse(old.generation || old.scheduled || old.paragraphCount || old.chartPage);
                XCTAssertEqual(old.freed,3u);
                XCTAssertNotEqual(h.generation,gen);
                [old.view removeFromSuperview];
            }
            h.view.frame = CGRectMake(0,0,step ? 352 : 320,480);
            [h beginAppearanceTransition:YES animated:NO];
            [window addSubview:h.view];
            [h endAppearanceTransition];
            [h.view layoutIfNeeded];
            if (!step) {
                gen = h.generation;
                first = h.label.paragraph;
                XCTAssertEqual(h.kind,CANVAS_CAPTION);
                flags = h.response;
            }
        } else if (kind == -1) {
            XCTAssertTrue([h beginDraw:first]);
        } else if (kind == -2) {
            XCTAssertNotNil(first);
            XCTAssertTrue([h endDraw:first]);
            XCTAssertEqual(h.freed,1u);
        } else if (kind == -3 || kind == -4) {
            if (kind == -3) h.view.frame = CGRectMake(0,0,x,480);
            else h.doubled = YES;
            [h updateViewport];
        } else if (kind == CANVAS_LOST) {
            XCTAssertTrue([h loseBoard]);
            XCTAssertTrue(!h.board.hasBacking && h.chart.hasBacking);
            flags = h.response;
        } else if (kind == CANVAS_SWITCH) {
            flags = [h captionInput:CANVAS_SWITCH generation:gen tag:65540];
        } else if (kind == -6) {
            flags = [h chartInput:CANVAS_DOWN generation:gen pointer:key x:x y:y];
        } else if (kind) {
            token.root = h.view;
            token.point = [h.chart convertPoint:CGPointMake(x,y) toView:h.view];
            XCTAssertEqual([h.view hitTest:token.point withEvent:nil],h.chart);
            NSSet *touch = [NSSet setWithObject:token];
            if (kind == CANVAS_DOWN) {
                [h.chart touchesBegan:touch withEvent:nil];
                pointer = h.identity;
            } else if (kind == CANVAS_MOVE) [h.chart touchesMoved:touch withEvent:nil];
            else [h.chart touchesEnded:touch withEvent:nil];
            XCTAssertEqual(h.kind,kind);
            XCTAssertEqual(h.identity,pointer);
            flags = h.response;
        }
        if (kind > 0 || kind == -6) {
            XCTAssertEqual(flags,kind == -6 ? -1 : kind <= 2 ? 7 : 1);
            XCTAssertEqual(h.chart.contacts,flags==7);
            XCTAssertEqual(h.chartPage.scrollEnabled,flags!=7);
            NSLog(@"ChartE4 input %d %d %d %d %d %d %d",run,step,kind,key,flags,
                  [h stat:CANVAS_POINTERS],[h stat:CANVAS_CAPTURES]);
        }
        if (!tick) continue;
        h.refuse = tick==2;
        if (step && kind != -5) XCTAssertEqual([h flush],!h.refuse);
        [h.view layoutIfNeeded];
        [h.chartPage layoutIfNeeded];
        XCTAssertEqual(h.commits,(NSUInteger)[h stat:10]);
        XCTAssertNil(h.canvasCandidate);
        XCTAssertEqual(h.scheduled,h.refuse);
        XCTAssertEqual(h.paragraphCount,(step==1 && !run) || step==2 ? 2u : 1u);
        Paragraph *line = h.label.paragraph;
        XCTAssertEqualObjects(line.text,step<2 ? @"甲" : @"乙");
        XCTAssertEqual(h.paragraphs.count,1u);
        if (h.refuse) {
            XCTAssertEqual(first,line);
            XCTAssertEqual(h.seenCandidate,h.paragraphs[@2]);
            XCTAssertEqualObjects(h.seenCandidate.text,@"乙");
        } else XCTAssertEqual(line,h.paragraphs[@(line.token)]);
        if (step==1 || step==2) XCTAssertEqual(first.drawings,1);
        if (step>=4) XCTAssertNil(first);
        XCTAssertTrue(CGRectEqualToRect(h.label.frame,CGRectMake(16,488,32,32)));
        XCTAssertTrue(CGRectEqualToRect(h.chart.frame,CGRectMake(step<4 ? 32 : 48,48,256,160)));
        XCTAssertTrue(CGRectEqualToRect(h.board.frame,CGRectMake(step<4 ? 32 : 48,304,256,160)));
        int s = (int)h.displayScale;
        BOOL full = step==0 || step==2 || step==4 || step==5 || step==7;
        CanvasRect expected = full ? (CanvasRect){0,0,256,160} : h.refuse ? (CanvasRect){112,16,32,32} :
                              step==9 ? (CanvasRect){52,52,24,40} : (CanvasRect){0};
        CanvasRect actual = h.damage;
        XCTAssertEqual(memcmp(&actual,&expected,sizeof expected),0);
        XCTAssertEqualObjects(h.boardDamage,(full || step==6) ? @"0,0,0,256,160" : nil);
        h.damage = (CanvasRect){0};
        h.boardDamage = nil;
        [self checkImage:h.chart value:step<9 ? 80 : 64 other:80 scale:s paragraph:line];
        [self checkBoard:h.board step:0 scale:s];
        NSMutableArray *stats = [NSMutableArray array];
        for (int field=0; field<CANVAS_STAT_COUNT; ++field) [stats addObject:@([h stat:field])];
        NSLog(@"ChartE4 state %d %d %d %ld %lu %lu %ld %ld %lu %@ %d %lu %lu",run,step,h.calls,
              (long)line.token,(unsigned long)h.graphReads,(unsigned long)h.graphDrops,
              (long)h.measured,(long)h.retired,(unsigned long)h.freed,[stats componentsJoinedByString:@","],
              2*256*160*s*s,(unsigned long)(h.chart.measures+h.board.measures),
              (unsigned long)(h.chart.layouts+h.board.layouts+h.label.layouts));
        h.calls = 0;
        step++;
    }
    Chart *chart = h.chart, *board = h.board;
    UIScrollView *page = h.chartPage;
    XCTAssertEqual(chart.contacts,run!=0);
    XCTAssertEqual(page.scrollEnabled,run==0);
    XCTAssertTrue([h close]);
    XCTAssertFalse(h.generation || h.scheduled || h.chartPage || h.label || h.canvasCandidate);
    XCTAssertTrue(page.scrollEnabled && !page.superview && !chart.contacts && !chart.hasBacking && !board.hasBacking);
    XCTAssertEqual([chart route:CANVAS_UP pointer:pointer local:CGPointMake(64,80)],-1);
    if (run) {
        XCTAssertEqual(first.drawings,1);
        XCTAssertEqual(h.paragraphCount,1u);
        XCTAssertEqual(h.freed,0u);
        XCTAssertTrue([h endDraw:first]);
    }
    XCTAssertEqual(h.paragraphCount,0u);
    XCTAssertEqual(h.freed,1u);
    [h.view removeFromSuperview];
    NSLog(@"ChartE4 closed %d %d freed=%lu clean=1",run,step,(unsigned long)h.freed);
}

- (void)testInteraction {
    self.continueAfterFailure = NO;
    UIWindow *window = awaitWindow(self);
    for (int run = 1; run <= 6; ++run) @autoreleasepool {
        ChartReplay *h = [ChartReplay new];
        h.view.frame = window.bounds;
        [h beginAppearanceTransition:YES animated:NO];
        [window addSubview:h.view];
        [h endAppearanceTransition];
        [h.view layoutIfNeeded];
        Chart *chart = h.chart, *board = h.board;
        UIScrollView *page = h.chartPage;
        int s = (int)h.displayScale, step = 0;
        LocationToken *first = [LocationToken new], *second = [LocationToken new];
        first.root = second.root = h.view;
        UIAccessibilityElement *red = nil, *operations = board.accessibilityElements.firstObject;
        UIAccessibilityElement *p = chart.accessibilityElements.firstObject;
        int firstID = 0, secondID = 0;
        BOOL active = NO;
        for (int i = 0; i < sizeof(canvas_e3)/sizeof(*canvas_e3); ++i) {
            const int *row = canvas_e3[i];
            int code = row[0], pid = row[1], x = row[2], y = row[3];
            if (code < 0 && code != -32) active = code == -run;
            if (!active) continue;
            if (code == -32) [page setContentOffset:CGPointMake(0, y) animated:NO];
            if (code > 0) {
                Chart *target = code >= 100 ? board : chart;
                CanvasInput kind = (CanvasInput)(code%100);
                h.response = -1;
                if (kind <= CANVAS_CANCEL) {
                    LocationToken *token = pid == 7 ? first : second;
                    NSSet *contact = [NSSet setWithObject:token];
                    if (target.superview) {
                        token.point = [target convertPoint:CGPointMake(x,y) toView:h.view];
                        if (kind == CANVAS_DOWN) XCTAssertEqual([h.view hitTest:token.point withEvent:nil],target);
                    }
                    if (kind == CANVAS_DOWN) [target touchesBegan:contact withEvent:nil];
                    if (kind == CANVAS_MOVE) [target touchesMoved:contact withEvent:nil];
                    if (kind == CANVAS_UP) [target touchesEnded:contact withEvent:nil];
                    if (kind == CANVAS_CANCEL) [target touchesCancelled:contact withEvent:nil];
                    if (target.superview) {
                        int *identity = pid == 7 ? &firstID : &secondID;
                        if (kind == CANVAS_DOWN) *identity = h.identity;
                        XCTAssertEqual(*identity, h.identity);
                        XCTAssertEqual(h.kind, kind);
                    }
                } else if (kind == CANVAS_REMOVE_CHART) {
                    [h chartInput:kind generation:h.generation pointer:0 x:0 y:0];
                } else if (run == 5) {
                    UIButton *tool = (UIButton *)h.boardTools.arrangedSubviews[kind-CANVAS_GREY];
                    [tool sendActionsForControlEvents:UIControlEventTouchUpInside];
                } else if (target == chart) {
                    [p accessibilityDecrement];
                } else if (kind == CANVAS_RED) {
                    XCTAssertTrue([operations accessibilityActivate]);
                } else {
                    UIAccessibilityCustomAction *action = red.accessibilityCustomActions[kind == CANVAS_ERASE ? 4 : 0];
                    XCTAssertTrue(action.actionHandler(action));
                }
                XCTAssertEqual(chart.contacts + board.contacts, (NSUInteger)[h stat:CANVAS_POINTERS]);
                XCTAssertEqual(page.scrollEnabled, [h stat:CANVAS_CAPTURES] == 0);
                NSLog(@"ChartE3 input %d %d %d %d %d %d %d %d %d %d %d %d %d",
                      run,step,code,pid,h.response,[h stat:CANVAS_POINTERS],[h stat:CANVAS_CAPTURES],
                      [h stat:CANVAS_CALLS],[h stat:CANVAS_STOPS],[h stat:CANVAS_UPS],
                      [h stat:CANVAS_CANCELS],[h stat:CANVAS_LEAVES],!page.panGestureRecognizer.enabled);
            }
            if (!row[4]) continue;
            if (step) XCTAssertTrue([h flush]);
            [h.view layoutIfNeeded];
            XCTAssertTrue(h.calls <= 1 && !h.measured && !h.paragraphCount);
            XCTAssertEqual(board, h.board);
            XCTAssertEqual(page, h.chartPage);
            XCTAssertEqual(page.scrollEnabled, [h stat:CANVAS_CAPTURES] == 0);
            BOOL removed = run == 4 && step >= 4;
            XCTAssertEqualObjects(page.accessibilityElements, removed ? (@[board,h.boardTools]) :
                                  (@[chart,board,h.boardTools]));
            if (removed) {
                XCTAssertEqual(h.focus,operations);
                XCTAssertNil(h.chart);
                XCTAssertNil(chart.superview);
                XCTAssertFalse(chart.contacts || chart.hasBacking || chart.accessibilityElements.count);
                XCTAssertFalse(p.isAccessibilityElement);
            } else {
                XCTAssertEqual(h.chart,chart);
                XCTAssertEqual(p,chart.accessibilityElements.firstObject);
                XCTAssertEqualObjects([chart.accessibilityElements valueForKey:@"accessibilityLabel"],
                                      (@[@"标记 P",@"标记 Q"]));
                XCTAssertFalse(chart.isAccessibilityElement);
                [self checkImage:chart value:[h stat:CANVAS_VALUE] other:[h stat:CANVAS_Q] scale:s];
                for (int k=0; k<2; k++) {
                    UIAccessibilityElement *item = chart.accessibilityElements[k];
                    XCTAssertTrue(item.isAccessibilityElement);
                    XCTAssertTrue(item.accessibilityTraits & UIAccessibilityTraitAdjustable);
                    int value = [h stat:k ? CANVAS_Q : CANVAS_VALUE];
                    XCTAssertEqualObjects(item.accessibilityValue,[@(value) stringValue]);
                    XCTAssertTrue(CGRectEqualToRect(item.accessibilityFrameInContainerSpace,
                                                   CGRectMake(k ? 180 : 52,value-12,24,24)));
                }
            }
            BOOL hasRed = run >= 5 && (step == 2 || step == 3);
            [self checkBoard:board step:hasRed ? step+10 : 0 scale:s];
            XCTAssertFalse(board.isAccessibilityElement);
            XCTAssertEqual(board.accessibilityElements.count,hasRed ? 2u : 1u);
            XCTAssertEqual(board.accessibilityElements.firstObject,operations);
            XCTAssertTrue(operations.isAccessibilityElement && (operations.accessibilityTraits & UIAccessibilityTraitButton));
            XCTAssertEqualObjects(operations.accessibilityLabel,@"白板操作区");
            if (hasRed) {
                if (!red) red = board.accessibilityElements.lastObject;
                XCTAssertEqual(red,board.accessibilityElements.lastObject);
                XCTAssertTrue(red.isAccessibilityElement);
                XCTAssertEqualObjects(red.accessibilityLabel,@"红色方块");
                XCTAssertEqualObjects([red.accessibilityCustomActions valueForKey:@"name"],
                    (@[@"向右移动",@"向左移动",@"向上移动",@"向下移动",@"删除"]));
                XCTAssertTrue(CGRectEqualToRect(red.accessibilityFrameInContainerSpace,
                                               CGRectMake(step == 2 ? 40 : 48,48,48,48)));
            } else if (red) {
                XCTAssertEqual(h.focus,operations);
                XCTAssertFalse(red.isAccessibilityElement);
                UIAccessibilityCustomAction *action = red.accessibilityCustomActions.firstObject;
                XCTAssertFalse(action.actionHandler(action));
                XCTAssertFalse(h.scheduled);
            }
            NSMutableArray *stats = [NSMutableArray array], *order = [NSMutableArray array];
            for (int f = 0; f < CANVAS_STAT_COUNT; ++f) [stats addObject:@([h stat:f])];
            for (UIView *view in page.accessibilityElements)
                if ([view isKindOfClass:Chart.class])
                    [order addObjectsFromArray:[view.accessibilityElements valueForKey:@"accessibilityIdentifier"]];
            NSLog(@"ChartE3 frame %d %d %d %lu %.0f %@ %d %lu %lu %d %@",run,step,h.calls,
                  (unsigned long)h.commits,page.contentOffset.y,[stats componentsJoinedByString:@","],
                  256*160*s*s*(removed ? 1 : 2),(unsigned long)(chart.measures+board.measures),
                  (unsigned long)(chart.layouts+board.layouts),!page.panGestureRecognizer.enabled,
                  [order componentsJoinedByString:@""]);
            step++;
            h.calls = 0;
        }
        if (run >= 4) {
            XCTAssertTrue([operations accessibilityActivate]);
            XCTAssertTrue([h flush]);
            [self checkBoard:board step:12 scale:s];
            XCTAssertNotEqual(red,board.accessibilityElements.lastObject);
            if (red) {
                UIAccessibilityCustomAction *stale = red.accessibilityCustomActions.firstObject;
                XCTAssertFalse(stale.actionHandler(stale));
            }
        }
        if (run == 6) {
            UIAccessibilityElement *q = chart.accessibilityElements.lastObject;
            [p accessibilityIncrement];
            [q accessibilityIncrement];
            UIButton *blue = (UIButton *)h.boardTools.arrangedSubviews[2];
            [blue sendActionsForControlEvents:UIControlEventTouchUpInside];
            h.refuse = YES;
            XCTAssertFalse([h flush]);
            XCTAssertEqualObjects(q.accessibilityValue,@"80");
            XCTAssertEqual(board.accessibilityElements.count,2u);
            h.refuse = NO;
            XCTAssertTrue([h flush]);
            [self checkImage:chart value:80 other:96 scale:s];
            XCTAssertEqualObjects(q.accessibilityValue,@"96");
            [q accessibilityDecrement];
            UIAccessibilityElement *blueItem = board.accessibilityElements.lastObject;
            XCTAssertEqualObjects(blueItem.accessibilityLabel,@"蓝色方块");
            for (UIAccessibilityElement *item in @[blueItem,board.accessibilityElements[1]]) {
                XCTAssertEqual(item.accessibilityCustomActions.count,5u);
                for (UIAccessibilityCustomAction *action in item.accessibilityCustomActions) {
                    CGRect start = item.accessibilityFrameInContainerSpace;
                    h.focus = nil;
                    XCTAssertTrue(action.actionHandler(action));
                    XCTAssertTrue([h flush]);
                    if ([action.name isEqual:@"删除"]) {
                        XCTAssertFalse(item.isAccessibilityElement);
                        XCTAssertEqual(h.focus,operations);
                    } else {
                        int dx = [action.name isEqual:@"向右移动"] ? 8 : [action.name isEqual:@"向左移动"] ? -8 : 0;
                        int dy = [action.name isEqual:@"向下移动"] ? 8 : [action.name isEqual:@"向上移动"] ? -8 : 0;
                        XCTAssertEqual(abs(dx)+abs(dy),8);
                        XCTAssertTrue(CGRectEqualToRect(item.accessibilityFrameInContainerSpace,
                                                       CGRectOffset(start,dx,dy)));
                    }
                }
            }
            [self checkImage:chart value:80 scale:s];
            [self checkBoard:board step:0 scale:s];
        }
        [h.overlap detach];
        XCTAssertTrue([h close], @"clean E3 exit");
        XCTAssertFalse(h.scheduled || chart.hasBacking || board.hasBacking || h.generation || h.paragraphCount);
        XCTAssertFalse(chart.contacts || board.contacts || chart.accessibilityElements.count || board.accessibilityElements.count);
        XCTAssertFalse([operations accessibilityActivate]);
        XCTAssertNil(page.superview);
        [h.view removeFromSuperview];
        NSLog(@"ChartE3 exit %d %d clean=1",run,step);
    }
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
        for (int f = 0; f < CANVAS_Q; f++) [stats addObject:@([h stat:f])];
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
    [h.overlap detach];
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

- (void)checkBoard:(Chart *)board step:(int)step scale:(int)s {
    CGImageRef image = (__bridge CGImageRef)board.layer.contents;
    XCTAssertNotEqual(image, NULL);
    XCTAssertEqual(CGImageGetWidth(image), 256*s);
    XCTAssertEqual(CGImageGetHeight(image), 160*s);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    NSMutableData *expected = [NSMutableData dataWithLength:256*160*s*s*4];
    CGContextRef cold = CGBitmapContextCreate(expected.mutableBytes, 256*s, 160*s, 8, 256*s*4,
                                             space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    CGContextScaleCTM(cold, s, s);
    if (step >= 1 && step < 10) {
        CGContextSetRGBFillColor(cold, 128/255., 128/255., 128/255., 1);
        CGContextFillRect(cold, CGRectMake(8, 16, 240, 128));
    }
    if ((step >= 2 && step < 9) || step == 12 || step == 13) {
        CGContextSetRGBFillColor(cold, 1, 0, 0, 128/255.);
        CGContextFillRect(cold, CGRectMake(step < 4 || step == 12 ? 40 : 48, 64, 48, 48));
    }
    if (step >= 3 && step < 8) {
        CGContextSetRGBFillColor(cold, 0, 0, 1, 128/255.);
        CGContextFillRect(cold, CGRectMake(step < 5 ? 64 : 176, 48, 48, 48));
    }
    CGContextRelease(cold);
    NSData *actual = CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(image)));
    XCTAssertTrue([expected isEqualToData:actual], @"board full pixel comparison at %d", step);
    const uint8_t *sample = (const uint8_t *)actual.bytes + 4*(80*s*256*s + 72*s);
    if (step == 3 || step == 4) {
        XCTAssertTrue(sample[2] > sample[0] && sample[0] > sample[1] && sample[3] == 255);
    } else if (step == 10 || step == 11) {
        XCTAssertEqual(sample[3], 0);
    } else if (step == 12) {
        XCTAssertEqual(sample[0], 128);
        XCTAssertEqual(sample[3], 128);
    }
}

- (void)testBoardJourney {
    self.continueAfterFailure = NO;
    UIWindow *window = awaitWindow(self);
    ChartReplay *h = [ChartReplay new];
    h.view.frame = window.bounds;
    [h beginAppearanceTransition:YES animated:NO];
    [window addSubview:h.view];
    [h endAppearanceTransition];
    [h.view layoutIfNeeded];
    Chart *chart = h.chart, *board = h.board;
    UIScrollView *page = h.chartPage;
    UIStackView *tools = h.boardTools;
    XCTAssertNotEqual(chart, board);
    XCTAssertEqual(board.superview, page);
    XCTAssertEqual(tools.superview, page);
    XCTAssertEqual(tools.arrangedSubviews.count, 4u);
    XCTAssertEqual(board.frame.origin.y, 304);
    XCTAssertEqual(chart.frame.origin.x, board.frame.origin.x);
    XCTAssertEqual(board.window, window);
    LocationToken *token = [LocationToken new];
    token.root = h.view;
    int step = 0, identity = 0, s = (int)h.displayScale;
    for (int i = 0; i < sizeof(canvas_e2)/sizeof(canvas_e2[0]); i++) {
        const int *row = canvas_e2[i];
        int kind = row[0], pointer = row[1], x = row[2], y = row[3];
        if (kind == -2) {
            h.doubled = YES;
            [h updateViewport];
            s *= 2;
        } else if (kind > 0) {
            h.response = -1;
            if (kind == CANVAS_LOST) {
                XCTAssertTrue([h loseBoard]);
                XCTAssertFalse(board.hasBacking);
                XCTAssertTrue(chart.hasBacking);
            } else if (kind >= CANVAS_GREY) {
                UIButton *tool = (UIButton *)tools.arrangedSubviews[kind-CANVAS_GREY];
                XCTAssertEqual([h.view hitTest:[tools convertPoint:tool.center toView:h.view] withEvent:nil], tool);
                [tool sendActionsForControlEvents:UIControlEventTouchUpInside];
            } else {
                token.point = [board convertPoint:CGPointMake(x,y) toView:h.view];
                XCTAssertEqual([h.view hitTest:token.point withEvent:nil], board);
                NSSet *press = [NSSet setWithObject:token];
                if (kind == CANVAS_DOWN) { [board touchesBegan:press withEvent:nil]; identity = h.identity; }
                else if (kind == CANVAS_MOVE) [board touchesMoved:press withEvent:nil];
                else if (kind == CANVAS_UP) [board touchesEnded:press withEvent:nil];
                else XCTFail(@"unknown board input");
                XCTAssertEqual(identity, h.identity);
            }
            XCTAssertEqual(h.kind, kind);
            XCTAssertEqual(h.response, kind <= 2 ? 7 : 1);
            XCTAssertEqual(page.scrollEnabled, kind > 2);
            NSLog(@"ChartE2 input %d %d %d %d %d %d %d %d",step,pointer,kind,x,y,h.response,
                  [h stat:CANVAS_POINTERS],[h stat:CANVAS_CAPTURES]);
        }
        if (!row[4]) continue;
        if (step) XCTAssertTrue([h flush]);
        [h.view layoutIfNeeded];
        XCTAssertEqual(chart, h.chart);
        XCTAssertEqual(board, h.board);
        XCTAssertTrue(board.hasBacking && chart.hasBacking);
        XCTAssertEqual(board.contacts, 0u);
        XCTAssertEqual(chart.contacts, 0u);
        XCTAssertEqual(h.paragraphCount, 0u);
        [self checkImage:chart value:80 scale:s];
        [self checkBoard:board step:step scale:s];
        [self checkBoard:h.overlap step:step scale:s];
        NSMutableArray *stats = [NSMutableArray array];
        for (int f = 0; f < CANVAS_Q; f++) [stats addObject:@([h stat:f])];
        NSLog(@"ChartE2 frame %d %d %lu %ld %@ %d %lu %lu %lu %lu %@",
              step,h.calls,(unsigned long)h.commits,(long)h.measured,[stats componentsJoinedByString:@","],
              256*160*s*s,(unsigned long)chart.presentations,(unsigned long)board.presentations,
              (unsigned long)(chart.measures+board.measures),(unsigned long)(chart.layouts+board.layouts),
              h.boardDamage ?: @"-");
        h.calls = 0;
        h.boardDamage = nil;
        step++;
    }
    // A duplicate begin must not orphan an accepted pointer, even while
    // its bitmap is absent. Duplicate ends must not reach the router.
    for (Chart *surface in @[chart, board]) {
        BOOL paper = surface == board;
        token.point = [surface convertPoint:paper ? CGPointMake(56,64) : CGPointMake(64,80) toView:h.view];
        NSSet *contact = [NSSet setWithObject:token];
        int calls = [h stat:CANVAS_CALLS];
        [surface touchesBegan:contact withEvent:nil];
        XCTAssertEqual(h.response, 7);
        XCTAssertTrue([h loseBoard]);
        XCTAssertFalse(board.hasBacking);
        [surface touchesBegan:contact withEvent:nil];
        XCTAssertEqual(surface.contacts, 1u, @"duplicate Down retains the original contact");
        XCTAssertEqual([h stat:CANVAS_CALLS], calls+1);
        XCTAssertEqual([h stat:CANVAS_CAPTURES], 1);
        XCTAssertFalse(page.scrollEnabled);
        [surface touchesCancelled:contact withEvent:nil];
        [surface touchesEnded:contact withEvent:nil];
        XCTAssertEqual(surface.contacts, 0u);
        XCTAssertEqual([h stat:CANVAS_CALLS], calls+2);
        XCTAssertEqual([h stat:CANVAS_POINTERS], 0);
        XCTAssertEqual([h stat:CANVAS_CAPTURES], 0);
        XCTAssertTrue(page.scrollEnabled);
        XCTAssertTrue([h flush]);
        [self checkBoard:board step:12 scale:s];
    }
    [h.overlap detach];
    XCTAssertTrue([h close]);
    XCTAssertFalse(h.scheduled || board.hasBacking || chart.hasBacking || h.generation || h.paragraphCount);
    XCTAssertNil(h.board);
    XCTAssertNil(h.boardTools);
    XCTAssertNil(h.chart);
    XCTAssertNil(h.chartPage);
    XCTAssertNil(chart.layer.contents);
    XCTAssertNil(board.layer.contents);
    XCTAssertNil(board.superview);
    XCTAssertNil(tools.superview);
    XCTAssertEqual([board route:CANVAS_DOWN pointer:7 local:CGPointMake(56,64)], -1);
    [h.view removeFromSuperview];
    NSLog(@"ChartE2 exit %d clean=1",step);
}
@end
#endif
