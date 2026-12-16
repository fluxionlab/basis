#import <QuartzCore/QuartzCore.h>
#import <XCTest/XCTest.h>

#import "BasisUIHost.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void putU16LE(uint8_t *p, uint16_t v) {
    p[0] = (uint8_t)(v & 0xffU);
    p[1] = (uint8_t)((v >> 8) & 0xffU);
}

static void putU32LE(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)(v & 0xffU);
    p[1] = (uint8_t)((v >> 8) & 0xffU);
    p[2] = (uint8_t)((v >> 16) & 0xffU);
    p[3] = (uint8_t)((v >> 24) & 0xffU);
}

static void putI32LE(uint8_t *p, int32_t v) {
    uint32_t u = 0;
    memcpy(&u, &v, sizeof(u));
    putU32LE(p, u);
}

static void putF64LE(uint8_t *p, double v) {
    uint64_t bits = 0;
    memcpy(&bits, &v, sizeof(bits));
    putU32LE(p, (uint32_t)(bits & 0xffffffffULL));
    putU32LE(p + 4, (uint32_t)(bits >> 32));
}

static void initDownlinkHeader(
    uint8_t *buf,
    uint32_t totalBytes,
    int32_t hostGen,
    int32_t frameSeq,
    int32_t baseSeq,
    int32_t opCount,
    int32_t flags) {
    putU32LE(buf + 0, BASIS_UI_DOWNLINK_MAGIC);
    putI32LE(buf + 4, BASIS_UI_PROTOCOL_VERSION);
    putU32LE(buf + 8, totalBytes);
    putI32LE(buf + 12, hostGen);
    putI32LE(buf + 16, frameSeq);
    putI32LE(buf + 20, baseSeq);
    putI32LE(buf + 24, opCount);
    putI32LE(buf + 28, flags);
}

static size_t appendCreateView(uint8_t *p, int32_t viewId, basis_ui_view_kind_t kind) {
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_CREATE_VIEW);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, 16U);
    putI32LE(p + 8, viewId);
    putI32LE(p + 12, (int32_t)kind);
    return 16U;
}

static size_t appendInsertChild(uint8_t *p, int32_t parentId, int32_t childId, int32_t index) {
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_INSERT_CHILD);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, 24U);
    putI32LE(p + 8, parentId);
    putI32LE(p + 12, childId);
    putI32LE(p + 16, index);
    putI32LE(p + 20, 0);
    return 24U;
}

static size_t appendRemoveChild(uint8_t *p, int32_t parentId, int32_t childId) {
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_REMOVE_CHILD);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, 16U);
    putI32LE(p + 8, parentId);
    putI32LE(p + 12, childId);
    return 16U;
}

static size_t appendReorderChildren(
    uint8_t *p,
    int32_t parentId,
    const int32_t *children,
    int32_t count) {
    size_t raw = 16U + (size_t)count * 4U;
    size_t recLen = (raw + 7U) & ~7U;
    memset(p, 0, recLen);
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_REORDER_CHILDREN);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, (uint32_t)recLen);
    putI32LE(p + 8, parentId);
    putI32LE(p + 12, count);
    for (int32_t i = 0; i < count; i++) {
        putI32LE(p + 16U + (size_t)i * 4U, children[i]);
    }
    return recLen;
}

static size_t appendSetBoxStyle(
    uint8_t *p,
    int32_t viewId,
    uint32_t bgRGBA,
    basis_ui_a11y_role_t role,
    const char *asciiLabel) {
    int32_t units = (int32_t)strlen(asciiLabel);
    size_t raw = 56U + (size_t)units * 2U;
    size_t recLen = (raw + 7U) & ~7U;
    memset(p, 0, recLen);
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_SET_BOX_STYLE);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, (uint32_t)recLen);
    putI32LE(p + 8, viewId);
    putU32LE(p + 12, bgRGBA);
    putU32LE(p + 16, 0U);
    putI32LE(p + 20, (int32_t)role);
    putF64LE(p + 24, 0.0);
    putF64LE(p + 32, 0.0);
    putF64LE(p + 40, 1.0);
    putI32LE(p + 48, units);
    putI32LE(p + 52, 0);
    for (int32_t i = 0; i < units; i++) {
        putU16LE(p + 56U + (size_t)i * 2U, (uint16_t)(unsigned char)asciiLabel[i]);
    }
    return recLen;
}

static size_t appendSetLayoutFrame(
    uint8_t *p,
    int32_t viewId,
    double x,
    double y,
    double w,
    double h) {
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_SET_LAYOUT_FRAME);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, 48U);
    putI32LE(p + 8, viewId);
    putI32LE(p + 12, 0);
    putF64LE(p + 16, x);
    putF64LE(p + 24, y);
    putF64LE(p + 32, w);
    putF64LE(p + 40, h);
    return 48U;
}

static size_t appendSetShapedText(
    uint8_t *p,
    int32_t viewId,
    int32_t shapedId,
    uint32_t textRGBA,
    double fontSize,
    const char *asciiText) {
    int32_t units = (int32_t)strlen(asciiText);
    size_t raw = 32U + (size_t)units * 2U;
    size_t recLen = (raw + 7U) & ~7U;
    memset(p, 0, recLen);
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_SET_SHAPED_TEXT);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, (uint32_t)recLen);
    putI32LE(p + 8, viewId);
    putI32LE(p + 12, shapedId);
    putU32LE(p + 16, textRGBA);
    putI32LE(p + 20, units);
    putF64LE(p + 24, fontSize);
    for (int32_t i = 0; i < units; i++) {
        putU16LE(p + 32U + (size_t)i * 2U, (uint16_t)(unsigned char)asciiText[i]);
    }
    return recLen;
}

static size_t appendDestroyView(uint8_t *p, int32_t viewId) {
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_DESTROY_VIEW);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, 16U);
    putI32LE(p + 8, viewId);
    putI32LE(p + 12, 0);
    return 16U;
}

static UIWindow *awaitLiveAppWindow(XCTestCase *test) {
    __block UIWindow *window = nil;
    NSPredicate *ready = [NSPredicate predicateWithBlock:^BOOL(id obj, NSDictionary *bindings) {
        (void)obj;
        (void)bindings;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) {
                continue;
            }
            UIWindow *candidate = ((UIWindowScene *)scene).keyWindow;
            UIViewController *root = candidate.rootViewController;
            if (candidate != nil && candidate.isKeyWindow && !candidate.hidden &&
                [root isKindOfClass:[BasisUIHostViewController class]]) {
                BasisUIHostViewController *vc = (BasisUIHostViewController *)root;
                if (vc.mounted && vc.uiHost != nil && vc.uiHost.acceptedFrames > 0) {
                    window = candidate;
                    return YES;
                }
            }
        }
        return NO;
    }];
    if ([ready evaluateWithObject:UIApplication.sharedApplication]) {
        return window;
    }
    [test expectationForPredicate:ready
              evaluatedWithObject:UIApplication.sharedApplication
                          handler:nil];
    [test waitForExpectationsWithTimeout:10.0 handler:nil];
    return window;
}

static void emitGoldenJSONBase64(NSString *json) {
    NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
    NSString *b64 = [data base64EncodedStringWithOptions:0];
    fputs("BASIS_UI_GOLDEN_BEGIN\n", stdout);
    NSUInteger len = b64.length;
    NSUInteger pos = 0;
    while (pos < len) {
        NSUInteger chunkLen = (len - pos > 512) ? 512 : (len - pos);
        NSString *chunk = [b64 substringWithRange:NSMakeRange(pos, chunkLen)];
        fprintf(stdout, "BASIS_UI_GOLDEN_B64 %s\n", chunk.UTF8String);
        pos += chunkLen;
    }
    fputs("BASIS_UI_GOLDEN_END\n", stdout);
    fflush(stdout);
}

@interface BasisUIHostTests : XCTestCase
@end

@implementation BasisUIHostTests

- (void)testLiveAppWindowMountAndInteractiveUIKit {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    BasisUIHostViewController *vc = (BasisUIHostViewController *)window.rootViewController;
    XCTAssertTrue([vc isKindOfClass:[BasisUIHostViewController class]]);
    XCTAssertTrue(vc.mounted);
    BasisUIHost *host = vc.uiHost;
    XCTAssertNotNil(host);
    int32_t inst = vc.instanceId;
    XCTAssertGreaterThan(inst, 0);

    // Verify 5-level nested real UIView hierarchy is mounted inside key window.
    BasisUINodeView *rootView = [host viewWithAccessibilityLabel:@"Showcase Root"];
    BasisUINodeView *cardView = [host viewWithAccessibilityLabel:@"Profile Card"];
    BasisUINodeView *headerRow = [host viewWithAccessibilityLabel:@"Header Row"];
    BasisUINodeView *badgeStack = [host viewWithAccessibilityLabel:@"Badge Stack"];
    BasisUINodeView *onlineDot = [host viewWithAccessibilityLabel:@"Online Dot"];
    BasisUITextView *counterTitle =
        (BasisUITextView *)[host viewWithAccessibilityLabel:@"Counter Title"];
    BasisUIButtonView *btnColor =
        (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Toggle Color"];
    BasisUIButtonView *btnInc =
        (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Increment"];
    BasisUIImageView *avatar =
        (BasisUIImageView *)[host viewWithAccessibilityLabel:@"User Avatar"];

    XCTAssertNotNil(rootView);
    XCTAssertEqual(rootView.superview, vc.view);
    XCTAssertEqual(cardView.superview, rootView);
    XCTAssertEqual(headerRow.superview, cardView);
    XCTAssertEqual(badgeStack.superview, headerRow);
    XCTAssertEqual(onlineDot.superview, badgeStack);
    XCTAssertEqualObjects(counterTitle.renderedText, @"Count: 0");
    XCTAssertEqual(counterTitle.accessibilityTraits, UIAccessibilityTraitStaticText);
    XCTAssertEqual(btnColor.accessibilityTraits, UIAccessibilityTraitButton);
    XCTAssertEqual(avatar.accessibilityTraits, UIAccessibilityTraitImage);
    XCTAssertEqualWithAccuracy(cardView.layer.cornerRadius, 12.0, 0.01);
    XCTAssertEqualWithAccuracy(cardView.layer.borderWidth, 1.0, 0.01);

    // Force CoreText drawing pass on real live UIView hierarchy.
    [host renderTreeForCoreTextVerification];
    XCTAssertGreaterThan(host.coreTextDrawCount, 0);
    XCTAssertGreaterThan(counterTitle.drawCount, 0U);
    XCTAssertEqual(host.reShapeDuringDrawCount, 0);

    // Tap Toggle Color via accessibilityActivate -> 0 layout solves, 0 CoreText measures.
    int32_t allocsBeforeColor = host.cfAllocCount;
    XCTAssertTrue([btnColor accessibilityActivate]);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS), 1);
    XCTAssertEqual(host.cfAllocCount, allocsBeforeColor);
    XCTAssertEqual(BasisUIRGBAFromUIColor(cardView.backgroundColor), 0xdbeafeffU);

    // Tap Increment via accessibilityActivate -> text updates and draws with CoreText.
    int32_t drawsBefore = host.coreTextDrawCount;
    XCTAssertTrue([btnInc accessibilityActivate]);
    XCTAssertEqualObjects(counterTitle.renderedText, @"Count: 1");
    [host renderTreeForCoreTextVerification];
    XCTAssertGreaterThan(host.coreTextDrawCount, drawsBefore);
    XCTAssertEqual(host.reShapeDuringDrawCount, 0);

    // Exercise real UIResponder touch path (touchesBegan / touchesEnded / touchesCancelled).
    [btnInc touchesBegan:[NSSet set] withEvent:nil];
    [btnInc touchesEnded:[NSSet set] withEvent:nil];
    XCTAssertEqualObjects(counterTitle.renderedText, @"Count: 2");
    [btnInc touchesBegan:[NSSet set] withEvent:nil];
    [btnInc touchesCancelled:[NSSet set] withEvent:nil];
    XCTAssertEqualObjects(counterTitle.renderedText, @"Count: 2");
}

- (void)testShowcase15StepGoldenReconciliationFromUIViewHierarchy {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    [window addSubview:stage];

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:1
                                                 poolStartId:1
                                           rootContainerView:stage];
    host.deterministicMeasure = YES;

    int32_t inst = basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);

    NSMutableArray<NSString *> *stepJSONs = [NSMutableArray arrayWithCapacity:15];
    void (^recordStep)(NSString *, BasisUIHost *, int32_t) =
        ^(NSString *name, BasisUIHost *h, int32_t accepted) {
            NSString *s = [h goldenStepJSONForStepName:name
                                              accepted:(accepted == 1)
                                     layoutSolvesDelta:basis_ui_stat(
                                                           inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES)
                                     textMeasuresDelta:basis_ui_stat(
                                                           inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES)
                                              frameOps:basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS)
                               staleImageEventsIgnored:basis_ui_stat(
                                                           inst,
                                                           BASIS_UI_STAT_STALE_IMAGE_EVENTS_IGNORED)];
            [stepJSONs addObject:s];
        };

    // Step 1: initial_mount
    int32_t ok1 = [host tickInstance:inst];
    XCTAssertEqual(ok1, 1);
    [host renderTreeForCoreTextVerification];
    XCTAssertGreaterThan(host.coreTextDrawCount, 0);
    XCTAssertEqual(host.reShapeDuringDrawCount, 0);
    recordStep(@"initial_mount", host, ok1);

    // Step 2: idle_frame
    int32_t ok2 = [host tickInstance:inst];
    XCTAssertEqual(ok2, 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS), 0);
    recordStep(@"idle_frame", host, ok2);

    // Step 3: toggle_color
    BasisUINodeView *btnColor = [host viewWithAccessibilityLabel:@"Toggle Color"];
    XCTAssertNotNil(btnColor);
    XCTAssertEqual([host enqueuePressForViewId:btnColor.viewId instance:inst], 1);
    int32_t ok3 = [host tickInstance:inst];
    XCTAssertEqual(ok3, 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS), 1);
    recordStep(@"toggle_color", host, ok3);

    // Step 4: increment_count
    BasisUINodeView *btnInc = [host viewWithAccessibilityLabel:@"Increment"];
    XCTAssertNotNil(btnInc);
    int32_t btnIncId = btnInc.viewId;
    XCTAssertEqual([host enqueuePressForViewId:btnIncId instance:inst], 1);
    int32_t ok4 = [host tickInstance:inst];
    XCTAssertEqual(ok4, 1);
    recordStep(@"increment_count", host, ok4);

    // Step 5: stale_image_ignored
    BasisUIImageView *avatar =
        (BasisUIImageView *)[host viewWithAccessibilityLabel:@"User Avatar"];
    XCTAssertTrue([avatar isKindOfClass:[BasisUIImageView class]]);
    int32_t avatarId = avatar.viewId;
    int32_t avatarReq = avatar.imageRequestId;
    XCTAssertEqual([host enqueueImageLoadedForViewId:avatarId
                                           requestId:(avatarReq + 99)
                                               width:500.0
                                              height:500.0
                                            instance:inst],
                   1);
    int32_t ok5 = [host tickInstance:inst];
    XCTAssertEqual(ok5, 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_STALE_IMAGE_EVENTS_IGNORED), 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS), 0);
    recordStep(@"stale_image_ignored", host, ok5);

    // Step 6: avatar_image_loaded
    XCTAssertEqual([host enqueueImageLoadedForViewId:avatarId
                                           requestId:avatarReq
                                               width:48.0
                                              height:48.0
                                            instance:inst],
                   1);
    int32_t ok6 = [host tickInstance:inst];
    XCTAssertEqual(ok6, 1);
    recordStep(@"avatar_image_loaded", host, ok6);

    // Step 7: show_details
    BasisUINodeView *btnDetails = [host viewWithAccessibilityLabel:@"Toggle Details"];
    XCTAssertNotNil(btnDetails);
    int32_t btnDetailsId = btnDetails.viewId;
    XCTAssertEqual([host enqueuePressForViewId:btnDetailsId instance:inst], 1);
    int32_t ok7 = [host tickInstance:inst];
    XCTAssertEqual(ok7, 1);
    recordStep(@"show_details", host, ok7);

    // Step 8: ping_details
    BasisUINodeView *btnPing = [host viewWithAccessibilityLabel:@"Ping Details"];
    XCTAssertNotNil(btnPing);
    XCTAssertEqual([host enqueuePressForViewId:btnPing.viewId instance:inst], 1);
    int32_t ok8 = [host tickInstance:inst];
    XCTAssertEqual(ok8, 1);
    recordStep(@"ping_details", host, ok8);

    // Step 9: hide_details
    XCTAssertEqual([host enqueuePressForViewId:btnDetailsId instance:inst], 1);
    int32_t ok9 = [host tickInstance:inst];
    XCTAssertEqual(ok9, 1);
    recordStep(@"hide_details", host, ok9);

    // Step 10: reshow_details
    XCTAssertEqual([host enqueuePressForViewId:btnDetailsId instance:inst], 1);
    int32_t ok10 = [host tickInstance:inst];
    XCTAssertEqual(ok10, 1);
    recordStep(@"reshow_details", host, ok10);

    // Step 11: env_dark_safe_area
    XCTAssertEqual([host enqueueEnvironmentDarkMode:YES
                                               size:CGSizeMake(390.0, 844.0)
                                              scale:2.0
                                           safeArea:UIEdgeInsetsMake(47.0, 0.0, 34.0, 0.0)
                                           instance:inst],
                   1);
    int32_t ok11 = [host tickInstance:inst];
    XCTAssertEqual(ok11, 1);
    recordStep(@"env_dark_safe_area", host, ok11);

    // Step 12: reject_increment
    host.rejectNextFrame = YES;
    XCTAssertEqual([host enqueuePressForViewId:btnIncId instance:inst], 1);
    int32_t ok12 = [host tickInstance:inst];
    XCTAssertEqual(ok12, 0);
    recordStep(@"reject_increment", host, ok12);

    // Step 13: resync_after_reject
    int32_t ok13 = [host tickInstance:inst];
    XCTAssertEqual(ok13, 1);
    recordStep(@"resync_after_reject", host, ok13);

    // Step 14: reconnect_host2 (drain old pool strictly before creating host2)
    int32_t reconnected = [host reconnectInstance:inst
                                       newHostGen:2
                                             size:CGSizeMake(430.0, 932.0)
                                            scale:3.0
                                         darkMode:YES
                                         safeArea:UIEdgeInsetsMake(59.0, 0.0, 34.0, 0.0)];
    XCTAssertEqual(reconnected, 1);
    BOOL oldPoolClean = [host isPoolClean] && host.activeViewCount == 0U;
    XCTAssertTrue(oldPoolClean);
    XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount);
    XCTAssertEqual(host.textPool->premature_release_count, 0);

    UIView *stage2 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 430.0, 932.0)];
    [window addSubview:stage2];
    BasisUIHost *host2 = [[BasisUIHost alloc] initWithHostGen:2
                                                  poolStartId:5000
                                            rootContainerView:stage2];
    host2.deterministicMeasure = YES;
    int32_t ok14 = [host2 tickInstance:inst];
    XCTAssertEqual(ok14, 1);
    [host2 renderTreeForCoreTextVerification];
    XCTAssertGreaterThan(host2.coreTextDrawCount, 0);
    XCTAssertEqual(host2.reShapeDuringDrawCount, 0);
    // Verify 0 old pool handles on host2.
    BasisUITextView *title2 =
        (BasisUITextView *)[host2 viewWithAccessibilityLabel:@"Counter Title"];
    XCTAssertNotNil(title2);
    XCTAssertGreaterThanOrEqual(title2.shapedTextId, 5000);
    XCTAssertEqual(basis_text_pool_is_live(host2.textPool, title2.shapedTextId), 1);
    recordStep(@"reconnect_host2", host2, ok14);

    // Step 15: dispose_clean
    int32_t staleFinal = basis_ui_stat(inst, BASIS_UI_STAT_STALE_IMAGE_EVENTS_IGNORED);
    int32_t appClean = [host2 disposeInstance:inst];
    XCTAssertEqual(appClean, 1);
    BOOL newPoolClean = [host2 isPoolClean] && host2.activeViewCount == 0U;
    XCTAssertTrue(newPoolClean);
    XCTAssertEqual(host2.cfReleaseCount, host2.cfAllocCount);
    XCTAssertEqual(host2.textPool->premature_release_count, 0);

    NSString *step15 = [host2 goldenStepJSONForStepName:@"dispose_clean"
                                               accepted:(appClean == 1)
                                      layoutSolvesDelta:0
                                      textMeasuresDelta:0
                                               frameOps:0
                                staleImageEventsIgnored:staleFinal];
    [stepJSONs addObject:step15];

    NSMutableString *fullJSON = [NSMutableString stringWithCapacity:72000];
    [fullJSON appendFormat:@"{\"final_app_clean\":%s,\"final_old_pool_clean\":%s,"
                           @"\"final_new_pool_clean\":%s,\"steps\":[\n",
                           (appClean == 1) ? "true" : "false",
                           oldPoolClean ? "true" : "false",
                           newPoolClean ? "true" : "false"];
    [fullJSON appendString:[stepJSONs componentsJoinedByString:@",\n"]];
    [fullJSON appendString:@"\n]}"];
    emitGoldenJSONBase64(fullJSON);

    XCTAssertEqual([host deinitPool], 0U);
    XCTAssertEqual([host2 deinitPool], 0U);
    [stage removeFromSuperview];
    [stage2 removeFromSuperview];
}

- (void)testShowcaseTrajectoryWithRealCoreTextAndDraw {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    [window addSubview:stage];

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:1
                                                 poolStartId:1
                                           rootContainerView:stage];
    host.deterministicMeasure = NO; // Real CoreText measurement + adopted CTLineDraw.

    int32_t inst = basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);

    // Step 1: initial_mount
    XCTAssertEqual([host tickInstance:inst], 1);
    XCTAssertGreaterThan(host.cfAllocCount, 0);
    XCTAssertGreaterThan(host.coreTextMeasureCount, 0);
    BasisUINodeView *rootView = [host viewWithAccessibilityLabel:@"Showcase Root"];
    BasisUINodeView *cardView = [host viewWithAccessibilityLabel:@"Profile Card"];
    BasisUITextView *titleView =
        (BasisUITextView *)[host viewWithAccessibilityLabel:@"Counter Title"];
    BasisUITextView *subtitleView =
        (BasisUITextView *)[host viewWithAccessibilityLabel:@"Status Subtitle"];
    BasisUIImageView *avatarView =
        (BasisUIImageView *)[host viewWithAccessibilityLabel:@"User Avatar"];
    BasisUINodeView *btnColor = [host viewWithAccessibilityLabel:@"Toggle Color"];
    BasisUINodeView *btnInc = [host viewWithAccessibilityLabel:@"Increment"];
    BasisUINodeView *btnDetails = [host viewWithAccessibilityLabel:@"Toggle Details"];
    XCTAssertNotNil(rootView);
    XCTAssertNotNil(cardView);
    XCTAssertEqualObjects(titleView.renderedText, @"Count: 0");
    XCTAssertGreaterThan(titleView.frame.size.width, 0.0);
    XCTAssertGreaterThan(titleView.frame.size.height, 0.0);
    XCTAssertEqualWithAccuracy(cardView.frame.origin.y, 16.0, 0.01);

    [host renderTreeForCoreTextVerification];
    XCTAssertGreaterThan(host.coreTextDrawCount, 0);
    XCTAssertGreaterThan(titleView.drawCount, 0U);
    XCTAssertEqual(host.reShapeDuringDrawCount, 0);

    // Step 2: idle_frame -> 0 layout solves, 0 CoreText measures, 0 ops.
    int32_t measuresAfterInit = host.coreTextMeasureCount;
    XCTAssertEqual([host tickInstance:inst], 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS), 0);
    XCTAssertEqual(host.coreTextMeasureCount, measuresAfterInit);

    // Step 3: toggle_color -> 0 layout solves, 0 CoreText measures, 1 op, background updates.
    int32_t allocsBeforeColor = host.cfAllocCount;
    XCTAssertEqual([host enqueuePressForViewId:btnColor.viewId instance:inst], 1);
    XCTAssertEqual([host tickInstance:inst], 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS), 1);
    XCTAssertEqual(host.cfAllocCount, allocsBeforeColor);
    XCTAssertEqual(BasisUIRGBAFromUIColor(cardView.backgroundColor), 0xdbeafeffU);

    // Step 4: increment_count -> text updates & old CoreText paragraph physically CFReleased.
    int32_t oldTitleShapedId = titleView.shapedTextId;
    int32_t releasesBeforeInc = host.cfReleaseCount;
    XCTAssertEqual([host enqueuePressForViewId:btnInc.viewId instance:inst], 1);
    XCTAssertEqual([host tickInstance:inst], 1);
    XCTAssertEqualObjects(titleView.renderedText, @"Count: 1");
    XCTAssertNotEqual(titleView.shapedTextId, oldTitleShapedId);
    XCTAssertEqual(basis_text_pool_is_live(host.textPool, oldTitleShapedId), 0);
    XCTAssertGreaterThan(host.cfReleaseCount, releasesBeforeInc);

    // Step 5 & 6: stale image ignored, then valid 48x48 backfill updates avatar frame.
    CGRect avatarBefore = avatarView.frame;
    int32_t avatarReq = avatarView.imageRequestId;
    XCTAssertEqual([host enqueueImageLoadedForViewId:avatarView.viewId
                                           requestId:(avatarReq + 99)
                                               width:500.0
                                              height:500.0
                                            instance:inst],
                   1);
    XCTAssertEqual([host tickInstance:inst], 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_STALE_IMAGE_EVENTS_IGNORED), 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS), 0);
    XCTAssertTrue(CGRectEqualToRect(avatarView.frame, avatarBefore));

    XCTAssertEqual([host enqueueImageLoadedForViewId:avatarView.viewId
                                           requestId:avatarReq
                                               width:48.0
                                              height:48.0
                                            instance:inst],
                   1);
    XCTAssertEqual([host tickInstance:inst], 1);
    XCTAssertEqualWithAccuracy(avatarView.frame.size.width, 48.0, 0.01);
    XCTAssertEqualWithAccuracy(avatarView.frame.size.height, 48.0, 0.01);
    XCTAssertEqualObjects(subtitleView.renderedText, @"Theme: Light | Avatar: 48x48");

    // Step 7-10: mount_dynamic show -> ping -> hide -> reshow preserves sibling order before Footer.
    BasisUINodeView *footerView = [host viewWithAccessibilityLabel:@"Footer"];
    XCTAssertNotNil(footerView);
    XCTAssertEqual(cardView.subviews.count, 3U);
    XCTAssertEqual(cardView.subviews[2], footerView);
    XCTAssertEqual([host enqueuePressForViewId:btnDetails.viewId instance:inst], 1);
    XCTAssertEqual([host tickInstance:inst], 1);
    XCTAssertEqual(cardView.subviews.count, 4U);
    BasisUINodeView *detailsPanel = [host viewWithAccessibilityLabel:@"Details Panel"];
    XCTAssertNotNil(detailsPanel);
    XCTAssertEqual(cardView.subviews[2], detailsPanel);
    XCTAssertEqual(cardView.subviews[3], footerView);

    BasisUINodeView *btnPing = [host viewWithAccessibilityLabel:@"Ping Details"];
    XCTAssertNotNil(btnPing);
    XCTAssertEqual([host enqueuePressForViewId:btnPing.viewId instance:inst], 1);
    XCTAssertEqual([host tickInstance:inst], 1);
    BasisUITextView *detailsText =
        (BasisUITextView *)[host viewWithAccessibilityLabel:@"Details Text"];
    XCTAssertEqualObjects(detailsText.renderedText, @"Details #1 (pings: 1)");

    int32_t releasesBeforeHide = host.cfReleaseCount;
    XCTAssertEqual([host enqueuePressForViewId:btnDetails.viewId instance:inst], 1);
    XCTAssertEqual([host tickInstance:inst], 1);
    XCTAssertEqual(cardView.subviews.count, 3U);
    XCTAssertEqual(cardView.subviews[2], footerView);
    XCTAssertNil([host viewWithAccessibilityLabel:@"Details Panel"]);
    XCTAssertGreaterThan(host.cfReleaseCount, releasesBeforeHide);

    XCTAssertEqual([host enqueuePressForViewId:btnDetails.viewId instance:inst], 1);
    XCTAssertEqual([host tickInstance:inst], 1);
    XCTAssertEqual(cardView.subviews.count, 4U);
    BasisUINodeView *detailsPanel2 = [host viewWithAccessibilityLabel:@"Details Panel"];
    XCTAssertNotNil(detailsPanel2);
    XCTAssertEqual(cardView.subviews[2], detailsPanel2);
    XCTAssertEqual(cardView.subviews[3], footerView);

    // Step 11: Dark mode + safe area shifts card Y by +47 and updates dark screen color.
    XCTAssertEqual([host enqueueEnvironmentDarkMode:YES
                                               size:CGSizeMake(390.0, 844.0)
                                              scale:2.0
                                           safeArea:UIEdgeInsetsMake(47.0, 0.0, 34.0, 0.0)
                                           instance:inst],
                   1);
    XCTAssertEqual([host tickInstance:inst], 1);
    XCTAssertEqual(BasisUIRGBAFromUIColor(rootView.backgroundColor), 0x0f172affU);
    XCTAssertEqualWithAccuracy(cardView.frame.origin.y, 63.0, 0.01);
    XCTAssertEqualObjects(subtitleView.renderedText, @"Theme: Dark | Avatar: 48x48");

    // Step 12 & 13: Host reject preserves UIViews & view_or_scene_held, next tick resyncs.
    host.rejectNextFrame = YES;
    XCTAssertEqual([host enqueuePressForViewId:btnInc.viewId instance:inst], 1);
    XCTAssertEqual([host tickInstance:inst], 0);
    XCTAssertEqualObjects(titleView.renderedText, @"Count: 1");
    XCTAssertEqual(host.textPool->violation_count, 0);
    basis_text_holder_counts_t titleHolders = {0};
    XCTAssertEqual(basis_text_pool_get_holders(host.textPool, titleView.shapedTextId, &titleHolders), 1);
    XCTAssertEqual(titleHolders.candidate_held, 0);
    XCTAssertEqual(titleHolders.view_or_scene_held, 1);

    XCTAssertEqual([host tickInstance:inst], 1);
    titleView = (BasisUITextView *)[host viewWithAccessibilityLabel:@"Counter Title"];
    XCTAssertEqualObjects(titleView.renderedText, @"Count: 2");

    // Step 14: Reconnect drains host1 strictly before creating host2.
    XCTAssertEqual([host reconnectInstance:inst
                                newHostGen:2
                                      size:CGSizeMake(430.0, 932.0)
                                     scale:3.0
                                  darkMode:YES
                                  safeArea:UIEdgeInsetsMake(59.0, 0.0, 34.0, 0.0)],
                   1);
    XCTAssertTrue([host isPoolClean]);
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount);
    XCTAssertEqual(host.textPool->premature_release_count, 0);

    UIView *stage2 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 430.0, 932.0)];
    [window addSubview:stage2];
    BasisUIHost *host2 = [[BasisUIHost alloc] initWithHostGen:2
                                                  poolStartId:5000
                                            rootContainerView:stage2];
    host2.deterministicMeasure = NO;
    XCTAssertEqual([host2 tickInstance:inst], 1);
    BasisUITextView *title2 =
        (BasisUITextView *)[host2 viewWithAccessibilityLabel:@"Counter Title"];
    XCTAssertEqualObjects(title2.renderedText, @"Count: 2");
    XCTAssertGreaterThanOrEqual(title2.shapedTextId, 5000);
    XCTAssertNotNil([host2 viewWithAccessibilityLabel:@"Details Panel"]);
    [host2 renderTreeForCoreTextVerification];
    XCTAssertGreaterThan(host2.coreTextDrawCount, 0);
    XCTAssertEqual(host2.reShapeDuringDrawCount, 0);

    // Step 15: Direct dispose without next frame -> strict zero residue.
    XCTAssertEqual([host2 disposeInstance:inst], 1);
    XCTAssertTrue([host2 isPoolClean]);
    XCTAssertEqual(host2.activeViewCount, 0U);
    XCTAssertEqual(host2.cfReleaseCount, host2.cfAllocCount);
    XCTAssertEqual(host2.textPool->premature_release_count, 0);

    XCTAssertEqual([host deinitPool], 0U);
    XCTAssertEqual([host2 deinitPool], 0U);
    [stage removeFromSuperview];
    [stage2 removeFromSuperview];
}

- (void)testCoreTextFourPartyStaggeredDeleteSameFrameABAAndDrawFlight {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 320.0, 240.0)];
    [window addSubview:stage];

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:7
                                                 poolStartId:100
                                           rootContainerView:stage];
    BasisUiCallbacks cb = [host callbacks];

    // Allocate two real CoreText paragraphs A and B via measure callback.
    const uint16_t textA[] = {'A', 'l', 'p', 'h', 'a'};
    const uint16_t textB[] = {'B', 'e', 't', 'a'};
    BasisUiMeasureResult mA = cb.measure(cb.context, textA, 5, 16.0, 0, 0.0);
    BasisUiMeasureResult mB = cb.measure(cb.context, textB, 4, 16.0, 0, 0.0);
    XCTAssertEqual(mA.id, 100);
    XCTAssertEqual(mB.id, 101);
    XCTAssertEqual(host.cfAllocCount, 2);
    XCTAssertEqual(host.cfReleaseCount, 0);

    // Frame 1: Create container (id=1) + 3 children (10=Text, 11=Text, 12=Box), both 10 & 11 share A.
    uint8_t frame[1024];
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_COLUMN);
    off += appendCreateView(frame + off, 10, BASIS_UI_VIEW_TEXT);
    off += appendCreateView(frame + off, 11, BASIS_UI_VIEW_TEXT);
    off += appendCreateView(frame + off, 12, BASIS_UI_VIEW_BOX);
    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 10, 0);
    off += appendInsertChild(frame + off, 1, 11, 1);
    off += appendInsertChild(frame + off, 1, 12, 2);
    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 320.0, 240.0);
    off += appendSetLayoutFrame(frame + off, 10, 0.0, 0.0, 100.0, 24.0);
    off += appendSetLayoutFrame(frame + off, 11, 0.0, 28.0, 100.0, 24.0);
    off += appendSetLayoutFrame(frame + off, 12, 0.0, 56.0, 100.0, 24.0);
    off += appendSetBoxStyle(frame + off, 12, 0x336699ffU, BASIS_UI_A11Y_HEADER, "Header Box");
    off += appendSetShapedText(frame + off, 10, mA.id, 0x112233ffU, 16.0, "Alpha");
    off += appendSetShapedText(frame + off, 11, mA.id, 0x112233ffU, 16.0, "Alpha");
    initDownlinkHeader(frame, (uint32_t)off, 7, 1, 0, 15, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    // Check A11yRole::Header mapping on real UIView.
    BasisUINodeView *hdrBox = [host viewForId:12];
    XCTAssertEqual(hdrBox.accessibilityTraits, UIAccessibilityTraitHeader);
    XCTAssertTrue(hdrBox.isAccessibilityElement);
    XCTAssertEqualObjects(hdrBox.accessibilityLabel, @"Header Box");

    // Layout retires A -> still held by 2 views (view_or_scene_held == 2), 0 CFReleases.
    cb.release(cb.context, mA.id);
    XCTAssertEqual(host.cfReleaseCount, 0);
    basis_text_holder_counts_t hA = {0};
    XCTAssertEqual(basis_text_pool_get_holders(host.textPool, mA.id, &hA), 1);
    XCTAssertEqual(hA.layout_held, 0);
    XCTAssertEqual(hA.view_or_scene_held, 2);

    // Frame 2: ReorderChildren [12, 10, 11] + Same-frame A -> B -> A on view 10!
    off = BASIS_UI_HEADER_BYTES;
    const int32_t reordered[3] = {12, 10, 11};
    off += appendReorderChildren(frame + off, 1, reordered, 3);
    off += appendSetShapedText(frame + off, 10, mB.id, 0x112233ffU, 16.0, "Beta");
    off += appendSetShapedText(frame + off, 10, mA.id, 0x112233ffU, 16.0, "Alpha");
    initDownlinkHeader(frame, (uint32_t)off, 7, 2, 1, 3, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertEqual(host.textPool->premature_release_count, 0);
    XCTAssertEqual(host.textPool->violation_count, 0);
    XCTAssertEqual(basis_text_pool_is_live(host.textPool, mA.id), 1);

    // Verify real UIView.subviews matches reordered [12, 10, 11].
    BasisUINodeView *col = [host viewForId:1];
    XCTAssertEqual(col.subviews.count, 3U);
    XCTAssertEqual(((BasisUINodeView *)col.subviews[0]).viewId, 12);
    XCTAssertEqual(((BasisUINodeView *)col.subviews[1]).viewId, 10);
    XCTAssertEqual(((BasisUINodeView *)col.subviews[2]).viewId, 11);

    // Release layout hold on B -> B has 0 view holds -> immediately CFReleased (count == 1).
    cb.release(cb.context, mB.id);
    XCTAssertEqual(host.cfReleaseCount, 1);
    XCTAssertEqual(basis_text_pool_is_live(host.textPool, mB.id), 0);

    // Render view 10 & 11 with CoreText to prove A survived A -> B -> A and draws cleanly.
    [host renderTreeForCoreTextVerification];
    XCTAssertGreaterThanOrEqual(host.coreTextDrawCount, 2);
    XCTAssertEqual(host.reShapeDuringDrawCount, 0);

    // Frame 3 (FULL_SYNC): rebuild tree reusing A while layout_held == 0 -> zero premature release!
    off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_COLUMN);
    off += appendCreateView(frame + off, 10, BASIS_UI_VIEW_TEXT);
    off += appendCreateView(frame + off, 11, BASIS_UI_VIEW_TEXT);
    off += appendCreateView(frame + off, 12, BASIS_UI_VIEW_BOX);
    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 12, 0);
    off += appendInsertChild(frame + off, 1, 10, 1);
    off += appendInsertChild(frame + off, 1, 11, 2);
    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 320.0, 240.0);
    off += appendSetLayoutFrame(frame + off, 10, 0.0, 0.0, 100.0, 24.0);
    off += appendSetLayoutFrame(frame + off, 11, 0.0, 28.0, 100.0, 24.0);
    off += appendSetLayoutFrame(frame + off, 12, 0.0, 56.0, 100.0, 24.0);
    off += appendSetShapedText(frame + off, 10, mA.id, 0x112233ffU, 16.0, "Alpha");
    off += appendSetShapedText(frame + off, 11, mA.id, 0x112233ffU, 16.0, "Alpha");
    initDownlinkHeader(frame, (uint32_t)off, 7, 3, 0, 14, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertEqual(host.textPool->premature_release_count, 0);
    XCTAssertEqual(host.textPool->violation_count, 0);
    XCTAssertEqual(basis_text_pool_is_live(host.textPool, mA.id), 1);
    col = [host viewForId:1];
    XCTAssertEqual(col.subviews.count, 3U);

    // Reject malformed / wrong-gen / out-of-order frames without mutating live UIViews.
    XCTAssertEqual([host submitFrameBytes:frame length:16], 0);
    initDownlinkHeader(frame, (uint32_t)off, 99, 4, 3, 14, 0); // wrong host_gen
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 0);
    initDownlinkHeader(frame, (uint32_t)off, 7, 3, 2, 14, 0); // stale frame_seq
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 0);
    XCTAssertEqual(col.subviews.count, 3U);

    // Staggered delete Frame 4: destroy view 10 -> A still held by view 11 -> 0 new CFRelease.
    off = BASIS_UI_HEADER_BYTES;
    off += appendRemoveChild(frame + off, 1, 10);
    off += appendDestroyView(frame + off, 10);
    initDownlinkHeader(frame, (uint32_t)off, 7, 4, 3, 2, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertEqual(col.subviews.count, 2U);
    XCTAssertEqual(basis_text_pool_is_live(host.textPool, mA.id), 1);
    XCTAssertEqual(host.cfReleaseCount, 1);

    // Acquire async draw flight ticket on A BEFORE destroying final view 11.
    const int32_t drawn[1] = {mA.id};
    basis_draw_flight_ticket_t ticket = {0};
    XCTAssertEqual(basis_text_pool_acquire_draw_ticket(host.textPool, drawn, 1U, &ticket),
                   BASIS_TEXT_POOL_OK);

    // Staggered delete Frame 5: destroy final view 11 -> draw_in_flight keeps A alive!
    off = BASIS_UI_HEADER_BYTES;
    off += appendRemoveChild(frame + off, 1, 11);
    off += appendDestroyView(frame + off, 11);
    initDownlinkHeader(frame, (uint32_t)off, 7, 5, 4, 2, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertEqual(basis_text_pool_is_live(host.textPool, mA.id), 1);
    XCTAssertEqual(host.cfReleaseCount, 1);

    // Finishing the async draw ticket physically CFReleases A -> pool strictly clean!
    XCTAssertEqual(basis_text_pool_finish_draw_ticket(host.textPool, &ticket), BASIS_TEXT_POOL_OK);
    XCTAssertEqual(basis_text_pool_is_live(host.textPool, mA.id), 0);
    XCTAssertEqual(host.cfReleaseCount, 2);
    XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount);
    XCTAssertTrue([host isPoolClean]);

    [host destroyAllViews];
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

- (void)testBorrowUplinkPointerImageFailedWrapAndDirectDispose {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    [window addSubview:stage];

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:1
                                                 poolStartId:1
                                           rootContainerView:stage];
    host.deterministicMeasure = NO;

    // Verify CoreText multi-line wrapping, empty string, and Unicode/emoji surrogate pairs.
    NSString *longStr = @"The quick brown fox jumps over the lazy dog across multiple wrapped lines";
    uint16_t utf16Buf[128];
    NSUInteger len = longStr.length;
    [longStr getCharacters:utf16Buf range:NSMakeRange(0, len)];
    BasisUICoreTextParagraph *wrapped =
        BasisUICoreTextParagraphCreate(utf16Buf, (int32_t)len, 16.0, YES, 90.0);
    XCTAssertTrue(wrapped != NULL);
    XCTAssertGreaterThanOrEqual(wrapped->lineCount, 2);
    XCTAssertGreaterThan(wrapped->height, 24.0);
    BasisUICoreTextParagraphDestroy(wrapped);

    BasisUICoreTextParagraph *emptyPara = BasisUICoreTextParagraphCreate(NULL, 0, 14.0, NO, 0.0);
    XCTAssertTrue(emptyPara != NULL);
    XCTAssertEqual(emptyPara->lineCount, 1);
    XCTAssertEqualWithAccuracy(emptyPara->width, 0.0, 0.001);
    XCTAssertGreaterThan(emptyPara->height, 0.0);
    BasisUICoreTextParagraphDestroy(emptyPara);

    NSString *unicodeStr = @"中文测试 🚀";
    uint16_t uniBuf[32];
    NSUInteger uniLen = unicodeStr.length;
    [unicodeStr getCharacters:uniBuf range:NSMakeRange(0, uniLen)];
    BasisUICoreTextParagraph *uniPara =
        BasisUICoreTextParagraphCreate(uniBuf, (int32_t)uniLen, 16.0, NO, 0.0);
    XCTAssertTrue(uniPara != NULL);
    XCTAssertGreaterThan(uniPara->width, 0.0);
    XCTAssertGreaterThan(uniPara->height, 0.0);
    BasisUICoreTextParagraphDestroy(uniPara);

    int32_t inst = basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);
    XCTAssertEqual([host tickInstance:inst], 1);

    // Verify #borrow(event) RC stays 1 and zeroing/decref before flush succeeds.
    BasisUINodeView *btnInc = [host viewWithAccessibilityLabel:@"Increment"];
    BasisUIImageView *avatar =
        (BasisUIImageView *)[host viewWithAccessibilityLabel:@"User Avatar"];
    XCTAssertNotNil(btnInc);
    XCTAssertNotNil(avatar);

    basis_ui_uplink_event_t ev;
    memset(&ev, 0, sizeof(ev));
    ev.host_gen = 1;
    ev.event_seq = 1;
    ev.view_id = btnInc.viewId;
    ev.kind = BASIS_UI_UPLINK_PRESS;
    uint8_t wire[96];
    size_t wireLen = 0U;
    XCTAssertEqual(basis_ui_wire_encode_event(&ev, wire, sizeof(wire), &wireLen), BASIS_UI_WIRE_OK);
    moonbit_bytes_t mb = moonbit_make_bytes_raw((int32_t)wireLen);
    memcpy(mb, wire, wireLen);
    XCTAssertEqual(basis_ui_enqueue_event(inst, mb, (int32_t)wireLen), 1);
    XCTAssertEqual(Moonbit_rc_count(Moonbit_object_header(mb)), 1);
    memset(mb, 0, wireLen);
    moonbit_decref(mb);

    // Also enqueue PointerDown/Up/Cancel and ImageFailed uplink events.
    XCTAssertEqual([host enqueuePointerKind:BASIS_UI_UPLINK_POINTER_DOWN
                                     viewId:btnInc.viewId
                                      point:CGPointMake(4.0, 4.0)
                                   instance:inst],
                   1);
    XCTAssertEqual([host enqueuePointerKind:BASIS_UI_UPLINK_POINTER_UP
                                     viewId:btnInc.viewId
                                      point:CGPointMake(4.0, 4.0)
                                   instance:inst],
                   1);
    XCTAssertEqual([host enqueuePointerKind:BASIS_UI_UPLINK_POINTER_CANCEL
                                     viewId:btnInc.viewId
                                      point:CGPointMake(0.0, 0.0)
                                   instance:inst],
                   1);
    XCTAssertEqual([host enqueueImageFailedForViewId:avatar.viewId
                                           requestId:avatar.imageRequestId
                                            instance:inst],
                   1);

    XCTAssertEqual([host tickInstance:inst], 1);
    BasisUITextView *title =
        (BasisUITextView *)[host viewWithAccessibilityLabel:@"Counter Title"];
    XCTAssertEqualObjects(title.renderedText, @"Count: 1");

    // Direct teardown without a next frame must drain strictly cleanly and dealloc UIViews (no ARC retain cycle).
    btnInc = nil;
    avatar = nil;
    title = nil;
    __weak BasisUINodeView *weakCard = nil;
    @autoreleasepool {
        weakCard = [host viewWithAccessibilityLabel:@"Profile Card"];
        XCTAssertNotNil(weakCard);
        XCTAssertEqual([host disposeInstance:inst], 1);
        [CATransaction flush];
    }
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    XCTAssertNil(weakCard);
    XCTAssertTrue([host isPoolClean]);
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount);
    XCTAssertEqual(host.textPool->premature_release_count, 0);
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

@end
