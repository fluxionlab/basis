#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIGestureRecognizerSubclass.h>
#import <XCTest/XCTest.h>

#import "BasisUIHost.h"

#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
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

static size_t appendSetBoxStyleWithFlags(
    uint8_t *p,
    int32_t viewId,
    uint32_t bgRGBA,
    basis_ui_a11y_role_t role,
    const char *asciiLabel,
    int32_t boxStyleFlags) {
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
    putI32LE(p + 52, boxStyleFlags);
    for (int32_t i = 0; i < units; i++) {
        putU16LE(p + 56U + (size_t)i * 2U, (uint16_t)(unsigned char)asciiLabel[i]);
    }
    return recLen;
}

static size_t appendSetBoxStyle(
    uint8_t *p,
    int32_t viewId,
    uint32_t bgRGBA,
    basis_ui_a11y_role_t role,
    const char *asciiLabel) {
    return appendSetBoxStyleWithFlags(p, viewId, bgRGBA, role, asciiLabel, 0);
}

static size_t appendSetBoxStyleExt(
    uint8_t *p,
    int32_t viewId,
    uint32_t bgRGBA,
    double opacity,
    basis_ui_a11y_role_t role,
    const char *asciiLabel,
    int32_t boxStyleFlags,
    double hitSlopTop,
    double hitSlopLeft,
    double hitSlopBottom,
    double hitSlopRight,
    double pressedOpacity,
    const char *asciiTestId) {
    const char *safeLabel = asciiLabel ?: "";
    const char *safeTestId = asciiTestId ?: "";
    int32_t labelUnits = (int32_t)strlen(safeLabel);
    int32_t testIdUnits = (int32_t)strlen(safeTestId);
    BOOL needExt = (hitSlopTop > 0.0 || hitSlopLeft > 0.0 ||
                    hitSlopBottom > 0.0 || hitSlopRight > 0.0 ||
                    fabs(pressedOpacity - 1.0) > 0.0 ||
                    testIdUnits > 0);
    int32_t effFlags = boxStyleFlags & ~BASIS_UI_BOX_STYLE_FLAG_HAS_EXT;
    if (needExt) {
        effFlags |= BASIS_UI_BOX_STYLE_FLAG_HAS_EXT;
    }
    size_t labelBytes = (size_t)labelUnits * 2U;
    size_t labelAligned = (labelBytes + 7U) & ~7U;
    size_t extOffset = 56U + labelAligned;
    size_t recLen = extOffset;
    if (needExt) {
        size_t testIdBytes = (size_t)testIdUnits * 2U;
        size_t testIdAligned = (testIdBytes + 7U) & ~7U;
        recLen = extOffset + 48U + testIdAligned;
    }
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
    putF64LE(p + 40, opacity);
    putI32LE(p + 48, labelUnits);
    putI32LE(p + 52, effFlags);
    for (int32_t i = 0; i < labelUnits; i++) {
        putU16LE(p + 56U + (size_t)i * 2U, (uint16_t)(unsigned char)safeLabel[i]);
    }
    if (needExt) {
        putF64LE(p + extOffset + 0U, hitSlopTop);
        putF64LE(p + extOffset + 8U, hitSlopLeft);
        putF64LE(p + extOffset + 16U, hitSlopBottom);
        putF64LE(p + extOffset + 24U, hitSlopRight);
        putF64LE(p + extOffset + 32U, pressedOpacity);
        putI32LE(p + extOffset + 40U, testIdUnits);
        putI32LE(p + extOffset + 44U, 0);
        for (int32_t i = 0; i < testIdUnits; i++) {
            putU16LE(p + extOffset + 48U + (size_t)i * 2U,
                     (uint16_t)(unsigned char)safeTestId[i]);
        }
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

static size_t appendSetScrollProps(
    uint8_t *p,
    int32_t viewId,
    int32_t scrollFlags,
    double contentW,
    double contentH,
    double offsetX,
    double offsetY) {
    memset(p, 0, 48U);
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_SET_SCROLL_PROPS);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, 48U);
    putI32LE(p + 8, viewId);
    putI32LE(p + 12, scrollFlags);
    putF64LE(p + 16, contentW);
    putF64LE(p + 24, contentH);
    putF64LE(p + 32, offsetX);
    putF64LE(p + 40, offsetY);
    return 48U;
}

static size_t appendSetTextInputPropsASCIIWithFontSize(
    uint8_t *p,
    int32_t viewId,
    int32_t basisVersion,
    int32_t selStart,
    int32_t selEnd,
    int32_t markedStart,
    int32_t markedEnd,
    int32_t inputFlags,
    basis_ui_autofill_kind_t autofillKind,
    double fontSize,
    const char *text,
    const char *placeholder) {
    int32_t u1 = (int32_t)strlen(text);
    int32_t u2 = (int32_t)strlen(placeholder);
    size_t raw = 64U + (size_t)(u1 + u2) * 2U;
    size_t recLen = (raw + 7U) & ~7U;
    memset(p, 0, recLen);
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_SET_TEXT_INPUT_PROPS);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, (uint32_t)recLen);
    putI32LE(p + 8, viewId);
    putI32LE(p + 12, basisVersion);
    putI32LE(p + 16, selStart);
    putI32LE(p + 20, selEnd);
    putI32LE(p + 24, markedStart);
    putI32LE(p + 28, markedEnd);
    putI32LE(p + 32, inputFlags);
    putI32LE(p + 36, (int32_t)autofillKind);
    putU32LE(p + 40, 0x0f172affU);
    putU32LE(p + 44, 0U);
    putF64LE(p + 48, fontSize);
    putI32LE(p + 56, u1);
    putI32LE(p + 60, u2);
    for (int32_t i = 0; i < u1; i++) {
        putU16LE(p + 64U + (size_t)i * 2U, (uint16_t)(unsigned char)text[i]);
    }
    for (int32_t i = 0; i < u2; i++) {
        putU16LE(p + 64U + (size_t)(u1 + i) * 2U, (uint16_t)(unsigned char)placeholder[i]);
    }
    return recLen;
}

static size_t appendSetTextInputPropsASCII(
    uint8_t *p,
    int32_t viewId,
    int32_t basisVersion,
    int32_t selStart,
    int32_t selEnd,
    int32_t markedStart,
    int32_t markedEnd,
    int32_t inputFlags,
    basis_ui_autofill_kind_t autofillKind,
    const char *text,
    const char *placeholder) {
    return appendSetTextInputPropsASCIIWithFontSize(
        p,
        viewId,
        basisVersion,
        selStart,
        selEnd,
        markedStart,
        markedEnd,
        inputFlags,
        autofillKind,
        15.0,
        text,
        placeholder);
}

static size_t appendSetTextInputPropsNSString(
    uint8_t *p,
    int32_t viewId,
    int32_t basisVersion,
    int32_t selStart,
    int32_t selEnd,
    int32_t markedStart,
    int32_t markedEnd,
    int32_t inputFlags,
    basis_ui_autofill_kind_t autofillKind,
    NSString *text,
    NSString *placeholder) {
    NSString *t = text ?: @"";
    NSString *ph = placeholder ?: @"";
    int32_t u1 = (int32_t)t.length;
    int32_t u2 = (int32_t)ph.length;
    size_t raw = 64U + (size_t)(u1 + u2) * 2U;
    size_t recLen = (raw + 7U) & ~7U;
    memset(p, 0, recLen);
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_SET_TEXT_INPUT_PROPS);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, (uint32_t)recLen);
    putI32LE(p + 8, viewId);
    putI32LE(p + 12, basisVersion);
    putI32LE(p + 16, selStart);
    putI32LE(p + 20, selEnd);
    putI32LE(p + 24, markedStart);
    putI32LE(p + 28, markedEnd);
    putI32LE(p + 32, inputFlags);
    putI32LE(p + 36, (int32_t)autofillKind);
    putU32LE(p + 40, 0x0f172affU);
    putU32LE(p + 44, 0U);
    putF64LE(p + 48, 15.0);
    putI32LE(p + 56, u1);
    putI32LE(p + 60, u2);
    for (int32_t i = 0; i < u1; i++) {
        putU16LE(p + 64U + (size_t)i * 2U, [t characterAtIndex:(NSUInteger)i]);
    }
    for (int32_t i = 0; i < u2; i++) {
        putU16LE(p + 64U + (size_t)(u1 + i) * 2U, [ph characterAtIndex:(NSUInteger)i]);
    }
    return recLen;
}

static NSUInteger countBasisNodeViewsInSubtree(UIView *view) {
    NSUInteger count = 0U;
    for (UIView *sub in view.subviews) {
        if ([sub isKindOfClass:[BasisUINodeView class]]) {
            BasisUINodeView *node = (BasisUINodeView *)sub;
            count += 1U;
            count += countBasisNodeViewsInSubtree(node.contentContainerView);
        } else {
            count += countBasisNodeViewsInSubtree(sub);
        }
    }
    return count;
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

static void emitNamedGoldenJSONBase64(NSString *prefix, NSString *json) {
    NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
    NSString *b64 = [data base64EncodedStringWithOptions:0];
    fprintf(stdout, "%s_BEGIN\n", prefix.UTF8String);
    NSUInteger len = b64.length;
    NSUInteger pos = 0;
    while (pos < len) {
        NSUInteger chunkLen = (len - pos > 512) ? 512 : (len - pos);
        NSString *chunk = [b64 substringWithRange:NSMakeRange(pos, chunkLen)];
        fprintf(stdout, "%s_B64 %s\n", prefix.UTF8String, chunk.UTF8String);
        pos += chunkLen;
    }
    fprintf(stdout, "%s_END\n", prefix.UTF8String);
    fflush(stdout);
}

static void emitGoldenJSONBase64(NSString *json) {
    emitNamedGoldenJSONBase64(@"BASIS_UI_GOLDEN", json);
}

static void emitListEditorGoldenJSONBase64(NSString *json) {
    emitNamedGoldenJSONBase64(@"BASIS_UI_LIST_EDITOR_GOLDEN", json);
}

static void emitNavCanvasGoldenJSONBase64(NSString *json) {
    emitNamedGoldenJSONBase64(@"BASIS_UI_NAV_CANVAS_GOLDEN", json);
}

static size_t writeLocusHeader(
    uint8_t *buf,
    int32_t damageCount,
    int32_t cmdCount,
    int32_t totalBytes,
    int32_t flags) {
    putU32LE(buf + 0, BASIS_LOCUS_WIRE_MAGIC);
    putI32LE(buf + 4, BASIS_LOCUS_WIRE_VERSION);
    putI32LE(buf + 8, damageCount);
    putI32LE(buf + 12, cmdCount);
    putI32LE(buf + 16, totalBytes);
    putI32LE(buf + 20, flags);
    return 24U;
}

static size_t writeLocusRect(uint8_t *buf, double x, double y, double w, double h) {
    putF64LE(buf + 0, x);
    putF64LE(buf + 8, y);
    putF64LE(buf + 16, w);
    putF64LE(buf + 24, h);
    return 32U;
}

static size_t writeLocusColor(uint8_t *buf, double r, double g, double b, double a) {
    putF64LE(buf + 0, r);
    putF64LE(buf + 8, g);
    putF64LE(buf + 16, b);
    putF64LE(buf + 24, a);
    return 32U;
}

static size_t writeLocusDrawRectFill(
    uint8_t *buf,
    double x,
    double y,
    double w,
    double h,
    double r,
    double g,
    double b,
    double a) {
    putI32LE(buf + 0, BASIS_LOCUS_OP_DRAW_RECT_FILL);
    putI32LE(buf + 4, 80);
    writeLocusRect(buf + 8, x, y, w, h);
    putI32LE(buf + 40, 1); // Paint::Solid
    putI32LE(buf + 44, 0);
    writeLocusColor(buf + 48, r, g, b, a);
    return 80U;
}

static size_t writeLocusDrawRoundedRectFill(
    uint8_t *buf,
    double x,
    double y,
    double w,
    double h,
    double rad,
    double r,
    double g,
    double b,
    double a) {
    putI32LE(buf + 0, BASIS_LOCUS_OP_DRAW_ROUNDED_RECT_FILL);
    putI32LE(buf + 4, 144);
    writeLocusRect(buf + 8, x, y, w, h);
    for (int i = 0; i < 8; i++) {
        putF64LE(buf + 40 + (size_t)i * 8U, rad);
    }
    putI32LE(buf + 104, 1);
    putI32LE(buf + 108, 0);
    writeLocusColor(buf + 112, r, g, b, a);
    return 144U;
}

static size_t writeLocusDrawTextRun(
    uint8_t *buf,
    int32_t shapedTextId,
    double x,
    double y,
    double w,
    double h,
    double r,
    double g,
    double b,
    double a) {
    memset(buf, 0, 136U);
    putI32LE(buf + 0, BASIS_LOCUS_OP_DRAW_TEXT_RUN);
    putI32LE(buf + 4, 136);
    putI32LE(buf + 8, shapedTextId);
    writeLocusRect(buf + 24, x, y, w, h);
    writeLocusColor(buf + 56, r, g, b, a);
    return 136U;
}

static size_t appendSetCanvasFrame(
    uint8_t *p,
    int32_t viewId,
    int32_t canvasFlags,
    double logicalW,
    double logicalH,
    double scale,
    const int32_t *activeTextIds,
    int32_t activeTextCount,
    const uint8_t *wireBytes,
    size_t wireLen) {
    size_t idsBytes = (size_t)activeTextCount * 4U;
    size_t idsAligned = (idsBytes + 7U) & ~7U;
    size_t recLen = 48U + idsAligned + wireLen;
    memset(p, 0, recLen);
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_SET_CANVAS_FRAME);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, (uint32_t)recLen);
    putI32LE(p + 8, viewId);
    putI32LE(p + 12, canvasFlags);
    putF64LE(p + 16, logicalW);
    putF64LE(p + 24, logicalH);
    putF64LE(p + 32, scale);
    putI32LE(p + 40, activeTextCount);
    putI32LE(p + 44, (int32_t)wireLen);
    for (int32_t i = 0; i < activeTextCount; i++) {
        putI32LE(p + 48U + (size_t)i * 4U, activeTextIds[i]);
    }
    if (wireLen > 0U && wireBytes != NULL) {
        memcpy(p + 48U + idsAligned, wireBytes, wireLen);
    }
    return recLen;
}

static size_t appendTriggerHaptic(
    uint8_t *p,
    int32_t viewId,
    basis_ui_haptic_kind_t kind,
    int32_t seq) {
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_TRIGGER_HAPTIC);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, 24U);
    putI32LE(p + 8, viewId);
    putI32LE(p + 12, (int32_t)kind);
    putI32LE(p + 16, seq);
    putI32LE(p + 20, 0);
    return 24U;
}

static size_t appendSetNavOverlayProps(
    uint8_t *p,
    int32_t viewId,
    int32_t activePageViewId,
    int32_t transactionId,
    int32_t flags,
    double progress) {
    putU16LE(p + 0, (uint16_t)BASIS_UI_OP_SET_NAV_OVERLAY_PROPS);
    putU16LE(p + 2, 0U);
    putU32LE(p + 4, 32U);
    putI32LE(p + 8, viewId);
    putI32LE(p + 12, activePageViewId);
    putI32LE(p + 16, transactionId);
    putI32LE(p + 20, flags);
    putF64LE(p + 24, progress);
    return 32U;
}

@interface BasisUIFakeTouch : NSObject
@property (nonatomic, assign) CGPoint pt;
- (instancetype)initWithPoint:(CGPoint)pt;
- (CGPoint)locationInView:(nullable UIView *)view;
@end

@implementation BasisUIFakeTouch
- (instancetype)initWithPoint:(CGPoint)pt {
    self = [super init];
    if (self != nil) {
        _pt = pt;
    }
    return self;
}
- (CGPoint)locationInView:(nullable UIView *)view {
    (void)view;
    return self.pt;
}
@end

@interface BasisUIHost (BasisUIKeyboardDismissTesting)
- (void)handleKeyboardDismissTap:(UITapGestureRecognizer *)gesture;
@end

@interface BasisUIRealTouch : UITouch
@property (nonatomic, assign) CGPoint basisPoint;
@property (nonatomic, weak, nullable) UIView *basisView;
- (instancetype)initWithBasisPoint:(CGPoint)pt;
- (instancetype)initWithBasisPoint:(CGPoint)pt view:(nullable UIView *)view;
@end

@implementation BasisUIRealTouch
- (instancetype)initWithBasisPoint:(CGPoint)pt {
    return [self initWithBasisPoint:pt view:nil];
}
- (instancetype)initWithBasisPoint:(CGPoint)pt view:(nullable UIView *)view {
    self = [super init];
    if (self != nil) {
        _basisPoint = pt;
        _basisView = view;
    }
    return self;
}
- (nullable UIView *)view {
    return self.basisView;
}
- (CGPoint)locationInView:(nullable UIView *)view {
    (void)view;
    return self.basisPoint;
}
@end

typedef struct BasisUIWakeWorkerArg {
    int32_t instance;
    int32_t iterations;
    _Atomic int32_t *dispatchedCount;
    _Atomic int32_t *stopFlag;
} BasisUIWakeWorkerArg;

static void *basisUIWakeWorkerThread(void *raw) {
    BasisUIWakeWorkerArg *arg = (BasisUIWakeWorkerArg *)raw;
    for (int32_t i = 0; i < arg->iterations; i++) {
        if (arg->stopFlag != NULL &&
            atomic_load_explicit(arg->stopFlag, memory_order_acquire) != 0) {
            break;
        }
        int32_t rc = basis_ui_request_frame(arg->instance);
        if (rc == 1 && arg->dispatchedCount != NULL) {
            atomic_fetch_add_explicit(arg->dispatchedCount, 1, memory_order_relaxed);
        }
    }
    return NULL;
}

@interface BasisUIRecordingHostSink : NSObject <BasisUIHostSink>
@property (nonatomic, strong, readonly) NSMutableArray<NSString *> *pointerEvents;
@property (nonatomic, strong, readonly) NSMutableArray<NSNumber *> *pressViewIds;
@property (nonatomic, strong, readonly) NSMutableArray<NSString *> *scrollEvents;
@property (nonatomic, strong, readonly) NSMutableArray<NSString *> *focusEvents;
- (void)reset;
@end

@implementation BasisUIRecordingHostSink
- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _pointerEvents = [NSMutableArray array];
        _pressViewIds = [NSMutableArray array];
        _scrollEvents = [NSMutableArray array];
        _focusEvents = [NSMutableArray array];
    }
    return self;
}
- (void)reset {
    [_pointerEvents removeAllObjects];
    [_pressViewIds removeAllObjects];
    [_scrollEvents removeAllObjects];
    [_focusEvents removeAllObjects];
}
- (BOOL)drawShapedTextId:(int32_t)shapedTextId
               inContext:(CGContextRef)context
                  bounds:(CGRect)bounds
                   color:(UIColor *)color
                centered:(BOOL)centered {
    (void)shapedTextId; (void)context; (void)bounds; (void)color; (void)centered;
    return NO;
}
- (BOOL)drawShapedTextId:(int32_t)shapedTextId
               inContext:(CGContextRef)context
                  origin:(CGPoint)origin
                clipRect:(CGRect)clipRect
                   color:(UIColor *)color {
    (void)shapedTextId; (void)context; (void)origin; (void)clipRect; (void)color;
    return NO;
}
- (BOOL)dispatchPressForViewId:(int32_t)viewId {
    [_pressViewIds addObject:@(viewId)];
    return YES;
}
- (BOOL)dispatchPointerKind:(basis_ui_uplink_kind_t)kind
                     viewId:(int32_t)viewId
                      point:(CGPoint)point {
    [_pointerEvents addObject:[NSString stringWithFormat:@"%d:%d:%.2f:%.2f",
                               (int)viewId, (int)kind, (double)point.x, (double)point.y]];
    return YES;
}
- (BOOL)dispatchScrollForViewId:(int32_t)viewId
                        offsetX:(double)offsetX
                        offsetY:(double)offsetY
                      viewportW:(double)viewportW
                      viewportH:(double)viewportH
                       dragging:(BOOL)dragging
                   decelerating:(BOOL)decelerating {
    (void)viewportW; (void)viewportH; (void)dragging; (void)decelerating;
    [_scrollEvents addObject:[NSString stringWithFormat:@"%d:%.2f:%.2f",
                              (int)viewId, offsetX, offsetY]];
    return YES;
}
- (void)noteTextInputDirty:(BasisUITextInputNodeView *)inputView {
    (void)inputView;
}
- (BOOL)dispatchTextInputSnapshotForViewId:(int32_t)viewId
                                   version:(int32_t)version
                                      text:(NSString *)text
                                  selStart:(int32_t)selStart
                                    selEnd:(int32_t)selEnd
                               markedStart:(int32_t)markedStart
                                 markedEnd:(int32_t)markedEnd
                                   focused:(BOOL)focused {
    (void)viewId; (void)version; (void)text; (void)selStart; (void)selEnd;
    (void)markedStart; (void)markedEnd; (void)focused;
    return YES;
}
- (BOOL)dispatchTextInputFocusForViewId:(int32_t)viewId focused:(BOOL)focused {
    [_focusEvents addObject:[NSString stringWithFormat:@"%d:%d", (int)viewId, focused ? 1 : 0]];
    return YES;
}
- (BOOL)dispatchTextInputSubmitForViewId:(int32_t)viewId {
    (void)viewId;
    return YES;
}
- (nullable UIImage *)registeredImageForId:(int32_t)imageId {
    (void)imageId;
    return nil;
}
- (BOOL)dispatchNavTransactionForViewId:(int32_t)viewId
                                  phase:(basis_ui_nav_tx_phase_t)phase
                          transactionId:(int32_t)transactionId
                               progress:(double)progress {
    (void)viewId; (void)phase; (void)transactionId; (void)progress;
    return YES;
}
- (int32_t)nextNavTransactionIdForViewId:(int32_t)viewId {
    (void)viewId;
    return 1;
}
- (void)noteObservedNavTransactionId:(int32_t)transactionId forViewId:(int32_t)viewId {
    (void)transactionId; (void)viewId;
}
- (int32_t)dispatchCanvasPointerForViewId:(int32_t)viewId
                                pointerId:(int32_t)pointerId
                                     kind:(int32_t)kind
                                    point:(CGPoint)point {
    (void)viewId; (void)pointerId; (void)kind; (void)point;
    return 0;
}
- (BOOL)dispatchCanvasA11yActionForViewId:(int32_t)viewId
                                   action:(basis_ui_canvas_a11y_action_t)action
                                   itemId:(int32_t)itemId {
    (void)viewId; (void)action; (void)itemId;
    return YES;
}
- (BOOL)dispatchCanvasBackingLostForViewId:(int32_t)viewId {
    (void)viewId;
    return YES;
}
- (void)noteCanvasBackingAllocated {}
- (void)noteCanvasBackingReleased {}
- (BOOL)isApplyingDownlinkFrame {
    return NO;
}
@end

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

    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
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

    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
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
    BasisUiMeasureResult mA = cb.measure(cb.context, textA, 5, 16.0, 0, 0.0, 400, 0, 0, 0);
    BasisUiMeasureResult mB = cb.measure(cb.context, textB, 4, 16.0, 0, 0.0, 400, 0, 0, 0);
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

static BOOL awaitWeakObjectNil(__weak id *weakRef, NSTimeInterval timeoutSec) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeoutSec];
    while (*weakRef != nil && [deadline timeIntervalSinceNow] > 0.0) {
        @autoreleasepool {
            [CATransaction flush];
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        }
    }
    return *weakRef == nil;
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

    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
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

- (void)testListEditor18StepGoldenReconciliationFromUIViewHierarchy {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window addSubview:stage];

    BasisUIHost *host1 = [[BasisUIHost alloc] initWithHostGen:1
                                                  poolStartId:1
                                            rootContainerView:stage];
    host1.deterministicMeasure = YES;

    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_LIST_EDITOR_GOLDEN), 1);
    int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);
    host1.activeInstance = inst;

    NSMutableArray<NSString *> *stepJSONs = [NSMutableArray arrayWithCapacity:18];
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

    // Step 1: initial_mount (1,000 mixed-card rows, bounded window)
    int32_t ok1 = [host1 tickInstance:inst];
    XCTAssertEqual(ok1, 1);
    XCTAssertLessThan(host1.activeViewCount, 160U);
    XCTAssertEqual(countBasisNodeViewsInSubtree(stage), host1.activeViewCount);
    XCTAssertLessThanOrEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_MOUNTED_ROWS), 14);
    [host1 renderTreeForCoreTextVerification];
    XCTAssertGreaterThan(host1.coreTextDrawCount, 0);
    XCTAssertEqual(host1.reShapeDuringDrawCount, 0);
    recordStep(@"initial_mount", host1, ok1);

    // Step 2: idle_frame (0 layout solves, 0 text measures, 0 ops)
    int32_t ok2 = [host1 tickInstance:inst];
    XCTAssertEqual(ok2, 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS), 0);
    recordStep(@"idle_frame", host1, ok2);

    BasisUIScrollView *vl =
        (BasisUIScrollView *)[host1 viewWithAccessibilityLabel:@"Main Virtual List"];
    BasisUITextFieldView *inp1 =
        (BasisUITextFieldView *)[host1 viewWithAccessibilityLabel:@"Input 1"];
    BasisUITextFieldView *inp2 =
        (BasisUITextFieldView *)[host1 viewWithAccessibilityLabel:@"Input 2"];
    BasisUIMultilineTextFieldView *inp3 =
        (BasisUIMultilineTextFieldView *)[host1 viewWithAccessibilityLabel:@"Input 3"];
    BasisUIButtonView *btnSwap =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Btn Reorder Top"];
    BasisUIButtonView *btnGrow =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Btn Grow Row 0"];
    BasisUIButtonView *btnExt =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Btn External Write"];
    BasisUIButtonView *btnHead =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Btn Head Insert"];

    XCTAssertTrue([vl isKindOfClass:[BasisUIScrollView class]]);
    XCTAssertTrue([inp1 isKindOfClass:[BasisUITextFieldView class]]);
    XCTAssertTrue([inp2 isKindOfClass:[BasisUITextFieldView class]]);
    XCTAssertTrue([inp3 isKindOfClass:[BasisUIMultilineTextFieldView class]]);
    XCTAssertTrue([btnSwap isKindOfClass:[BasisUIButtonView class]]);
    XCTAssertTrue([btnGrow isKindOfClass:[BasisUIButtonView class]]);
    XCTAssertTrue([btnExt isKindOfClass:[BasisUIButtonView class]]);
    XCTAssertTrue([btnHead isKindOfClass:[BasisUIButtonView class]]);
    XCTAssertEqualObjects(inp2.textField.textContentType, UITextContentTypeOneTimeCode);
    XCTAssertNil(inp1.textField.textContentType);

    int32_t inp1Id = inp1.viewId;
    int32_t inp2Id = inp2.viewId;

    // Step 3: pinyin_composing_start ("你好ni'hao", marked=[2, 8], v=1) via real UITextField
    XCTAssertTrue([inp1.textField becomeFirstResponder]);
    XCTAssertTrue(inp1.textField.isFirstResponder);
    UITextRange *allInp1 = [inp1.textField textRangeFromPosition:inp1.textField.beginningOfDocument
                                                      toPosition:inp1.textField.endOfDocument];
    [inp1.textField replaceRange:allInp1 withText:@"你好"];
    [inp1.textField setMarkedText:@"ni'hao" selectedRange:NSMakeRange(6, 0)];
    XCTAssertEqualObjects(inp1.textField.text, @"你好ni'hao");
    XCTAssertNotNil(inp1.textField.markedTextRange);
    int32_t ok3 = [host1 tickInstance:inst];
    XCTAssertEqual(ok3, 1);
    XCTAssertEqual(inp1.localVersion, 1);
    XCTAssertTrue(inp1.textField.isFirstResponder);
    XCTAssertNotNil(inp1.textField.markedTextRange);
    recordStep(@"pinyin_composing_start", host1, ok3);

    // Step 4: reorder_while_composing — must keep exact UIView identity, first responder & markedTextRange
    XCTAssertTrue([btnSwap triggerPress]);
    int32_t ok4 = [host1 tickInstance:inst];
    XCTAssertEqual(ok4, 1);
    XCTAssertEqual([host1 viewForId:inp1Id], inp1);
    XCTAssertTrue(inp1.textField.isFirstResponder);
    XCTAssertNotNil(inp1.textField.markedTextRange);
    XCTAssertEqualObjects(inp1.textField.text, @"你好ni'hao");
    recordStep(@"reorder_while_composing", host1, ok4);

    // Step 5: grow_row0_above_composing — shifts row downward without interrupting composition
    XCTAssertTrue([btnGrow triggerPress]);
    int32_t ok5 = [host1 tickInstance:inst];
    XCTAssertEqual(ok5, 1);
    XCTAssertEqual([host1 viewForId:inp1Id], inp1);
    XCTAssertTrue(inp1.textField.isFirstResponder);
    XCTAssertNotNil(inp1.textField.markedTextRange);
    recordStep(@"grow_row0_above_composing", host1, ok5);

    // Step 6: external_write_while_composing — stashed, zero overwrite, zero echo
    XCTAssertTrue([btnExt triggerPress]);
    int32_t ok6 = [host1 tickInstance:inst];
    XCTAssertEqual(ok6, 1);
    XCTAssertTrue(inp1.textField.isFirstResponder);
    XCTAssertNotNil(inp1.textField.markedTextRange);
    XCTAssertEqualObjects(inp1.textField.text, @"你好ni'hao");
    XCTAssertEqual(inp1.appliedWriteCount, 0U);
    recordStep(@"external_write_while_composing", host1, ok6);

    // Step 7: scroll_offscreen_pinned (y = 4000.0) via real UIScrollView
    NSUInteger resetsBeforeScroll = vl.offsetResetCount;
    [vl setScrollOffset:CGPointMake(0.0, 4000.0) dragging:YES decelerating:NO];
    int32_t ok7 = [host1 tickInstance:inst];
    XCTAssertEqual(ok7, 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS), 1);
    XCTAssertEqual([host1 viewForId:inp1Id], inp1);
    XCTAssertTrue(inp1.textField.isFirstResponder);
    XCTAssertNotNil(inp1.textField.markedTextRange);
    XCTAssertEqualWithAccuracy(vl.scrollView.bounds.origin.y, 4000.0, 0.01);
    XCTAssertEqual(vl.offsetResetCount, resetsBeforeScroll);
    XCTAssertLessThan(host1.activeViewCount, 160U);
    XCTAssertEqual(countBasisNodeViewsInSubtree(stage), host1.activeViewCount);
    recordStep(@"scroll_offscreen_pinned", host1, ok7);

    // Step 8: head_insert_anchor_compensate — UIScrollView applies explicit offset correction > 4000
    XCTAssertTrue([btnHead triggerPress]);
    int32_t ok8 = [host1 tickInstance:inst];
    XCTAssertEqual(ok8, 1);
    XCTAssertGreaterThan(vl.scrollView.bounds.origin.y, 4000.0);
    XCTAssertEqual(vl.offsetResetCount, resetsBeforeScroll + 1U);
    XCTAssertTrue(inp1.textField.isFirstResponder);
    XCTAssertNotNil(inp1.textField.markedTextRange);
    recordStep(@"head_insert_anchor_compensate", host1, ok8);

    // Step 9: scroll_back_to_top (y = 0.0) — Input 1 returns with same identity & intact markedTextRange
    [vl setScrollOffset:CGPointMake(0.0, 0.0) dragging:NO decelerating:NO];
    int32_t ok9 = [host1 tickInstance:inst];
    XCTAssertEqual(ok9, 1);
    XCTAssertEqual([host1 viewForId:inp1Id], inp1);
    XCTAssertTrue(inp1.textField.isFirstResponder);
    XCTAssertNotNil(inp1.textField.markedTextRange);
    XCTAssertEqualObjects(inp1.textField.text, @"你好ni'hao");
    BasisUITextInputSnapshot *snap9 = [inp1 captureLiveSnapshot];
    XCTAssertEqual(snap9.markedStart, 2);
    XCTAssertEqual(snap9.markedEnd, 8);
    XCTAssertEqual(snap9.selStart, 8);
    XCTAssertEqual(snap9.selEnd, 8);
    recordStep(@"scroll_back_to_top", host1, ok9);

    // Step 10: pinyin_commit_discard_stale — commit "世界" replaces marked "ni'hao", stale v=1 discarded
    [inp1.textField insertText:@"世界"];
    XCTAssertEqualObjects(inp1.textField.text, @"你好世界");
    XCTAssertNil(inp1.textField.markedTextRange);
    int32_t ok10 = [host1 tickInstance:inst];
    XCTAssertEqual(ok10, 1);
    XCTAssertEqual(inp1.localVersion, 2);
    XCTAssertGreaterThanOrEqual(basis_ui_stat(inst, BASIS_UI_STAT_STALE_TEXT_WRITES_IGNORED), 1);
    XCTAssertEqualObjects(inp1.textField.text, @"你好世界");
    XCTAssertEqual(inp1.appliedWriteCount, 0U);
    recordStep(@"pinyin_commit_discard_stale", host1, ok10);

    // Step 11: otp_input_verified — blur Input 1, focus & type "482910" into OneTimeCode Input 2
    BasisUITextFieldView *inp2Cur =
        (BasisUITextFieldView *)[host1 viewWithAccessibilityLabel:@"Input 2"];
    XCTAssertTrue([inp2Cur isKindOfClass:[BasisUITextFieldView class]]);
    inp2Id = inp2Cur.viewId;
    XCTAssertEqualObjects(inp2Cur.textField.textContentType, UITextContentTypeOneTimeCode);
    XCTAssertTrue([inp2Cur.textField becomeFirstResponder]);
    XCTAssertFalse(inp1.textField.isFirstResponder);
    [inp2Cur.textField insertText:@"482910"];
    int32_t ok11 = [host1 tickInstance:inst];
    XCTAssertEqual(ok11, 1);
    XCTAssertEqual(inp1.localVersion, 2);
    XCTAssertEqual(inp2Cur.localVersion, 1);
    XCTAssertEqualObjects(inp2Cur.textField.text, @"482910");
    recordStep(@"otp_input_verified", host1, ok11);

    // Step 12: scroll_to_mid (y = 1500.0) — Input 2 stays pinned offscreen, Input 1 recycled
    [vl setScrollOffset:CGPointMake(0.0, 1500.0) dragging:NO decelerating:NO];
    int32_t ok12 = [host1 tickInstance:inst];
    XCTAssertEqual(ok12, 1);
    XCTAssertEqual([host1 viewForId:inp2Id], inp2Cur);
    XCTAssertTrue(inp2Cur.textField.isFirstResponder);
    XCTAssertNil([host1 viewForId:inp1Id]);
    XCTAssertEqualWithAccuracy(vl.scrollView.bounds.origin.y, 1500.0, 0.01);
    recordStep(@"scroll_to_mid", host1, ok12);

    // Step 13: reject_head_insert — same-host rejection preserves scroll offset & views
    host1.rejectNextFrame = YES;
    XCTAssertTrue([btnHead triggerPress]);
    int32_t ok13 = [host1 tickInstance:inst];
    XCTAssertEqual(ok13, 0);
    XCTAssertEqualWithAccuracy(vl.scrollView.bounds.origin.y, 1500.0, 0.01);
    XCTAssertEqual([host1 viewForId:inp2Id], inp2Cur);
    recordStep(@"reject_head_insert", host1, ok13);

    // Step 14: resync_after_reject — FLAG_FULL_SYNC restores compensated scroll offset & Input 2 v=1
    int32_t ok14 = [host1 tickInstance:inst];
    XCTAssertEqual(ok14, 1);
    BasisUIScrollView *vl14 =
        (BasisUIScrollView *)[host1 viewWithAccessibilityLabel:@"Main Virtual List"];
    BasisUITextFieldView *inp2AfterResync = (BasisUITextFieldView *)[host1 viewForId:inp2Id];
    XCTAssertTrue([vl14 isKindOfClass:[BasisUIScrollView class]]);
    XCTAssertTrue([inp2AfterResync isKindOfClass:[BasisUITextFieldView class]]);
    XCTAssertGreaterThan(vl14.scrollView.bounds.origin.y, 1500.0);
    XCTAssertTrue(inp2AfterResync.textField.isFirstResponder);
    XCTAssertEqual(inp2AfterResync.localVersion, 1);
    XCTAssertEqualObjects(inp2AfterResync.textField.text, @"482910");
    XCTAssertEqualObjects(inp2AfterResync.textField.textContentType, UITextContentTypeOneTimeCode);
    recordStep(@"resync_after_reject", host1, ok14);

    // Step 15: edit_after_reject_same_host — Input 2 v=1 -> v=2 ("4829109")
    [inp2AfterResync.textField insertText:@"9"];
    int32_t ok15 = [host1 tickInstance:inst];
    XCTAssertEqual(ok15, 1);
    XCTAssertEqual(inp2AfterResync.localVersion, 2);
    XCTAssertEqualObjects(inp2AfterResync.textField.text, @"4829109");
    recordStep(@"edit_after_reject_same_host", host1, ok15);

    // Step 16: reconnect_host2 — strictly drain host1 before creating host2
    inp1 = nil;
    inp2 = nil;
    inp3 = nil;
    inp2Cur = nil;
    inp2AfterResync = nil;
    vl = nil;
    vl14 = nil;
    btnSwap = nil;
    btnGrow = nil;
    btnExt = nil;
    btnHead = nil;
    int32_t reconnected = [host1 reconnectInstance:inst
                                        newHostGen:2
                                              size:CGSizeMake(430.0, 640.0)
                                             scale:3.0
                                          darkMode:YES
                                          safeArea:UIEdgeInsetsMake(47.0, 0.0, 34.0, 0.0)];
    XCTAssertEqual(reconnected, 1);
    BOOL oldPoolClean = [host1 isPoolClean] && host1.activeViewCount == 0U;
    XCTAssertTrue(oldPoolClean);
    XCTAssertEqual(host1.cfReleaseCount, host1.cfAllocCount);
    XCTAssertEqual(host1.textPool->premature_release_count, 0);

    UIView *stage2 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 430.0, 640.0)];
    [window addSubview:stage2];
    BasisUIHost *host2 = [[BasisUIHost alloc] initWithHostGen:2
                                                  poolStartId:5000
                                            rootContainerView:stage2];
    host2.deterministicMeasure = YES;
    host2.activeInstance = inst;
    int32_t ok16 = [host2 tickInstance:inst];
    XCTAssertEqual(ok16, 1);
    [host2 renderTreeForCoreTextVerification];
    XCTAssertGreaterThan(host2.coreTextDrawCount, 0);
    XCTAssertEqual(host2.reShapeDuringDrawCount, 0);
    BasisUITextFieldView *inp2H2 = (BasisUITextFieldView *)[host2 viewForId:inp2Id];
    XCTAssertTrue([inp2H2 isKindOfClass:[BasisUITextFieldView class]]);
    XCTAssertEqual(inp2H2.localVersion, 0);
    XCTAssertTrue(inp2H2.textField.isFirstResponder);
    XCTAssertEqualObjects(inp2H2.textField.text, @"4829109");
    XCTAssertEqualObjects(inp2H2.textField.textContentType, UITextContentTypeOneTimeCode);
    recordStep(@"reconnect_host2", host2, ok16);

    // Step 17: post_reconnect_input_v1 — replace with "998877" (v=0 -> v=1)
    UITextRange *allInp2 = [inp2H2.textField textRangeFromPosition:inp2H2.textField.beginningOfDocument
                                                        toPosition:inp2H2.textField.endOfDocument];
    [inp2H2.textField replaceRange:allInp2 withText:@"998877"];
    int32_t ok17 = [host2 tickInstance:inst];
    XCTAssertEqual(ok17, 1);
    XCTAssertEqual(inp2H2.localVersion, 1);
    XCTAssertEqualObjects(inp2H2.textField.text, @"998877");
    recordStep(@"post_reconnect_input_v1", host2, ok17);

    // Step 18: dispose_clean — direct teardown without next frame
    inp2H2 = nil;
    int32_t staleFinal = basis_ui_stat(inst, BASIS_UI_STAT_STALE_IMAGE_EVENTS_IGNORED);
    int32_t appClean = [host2 disposeInstance:inst];
    XCTAssertEqual(appClean, 1);
    BOOL newPoolClean = [host2 isPoolClean] && host2.activeViewCount == 0U;
    XCTAssertTrue(newPoolClean);
    XCTAssertEqual(host2.cfReleaseCount, host2.cfAllocCount);
    XCTAssertEqual(host2.textPool->premature_release_count, 0);

    NSString *step18 = [host2 goldenStepJSONForStepName:@"dispose_clean"
                                               accepted:(appClean == 1)
                                      layoutSolvesDelta:0
                                      textMeasuresDelta:0
                                               frameOps:0
                                staleImageEventsIgnored:staleFinal];
    [stepJSONs addObject:step18];

    NSMutableString *fullJSON = [NSMutableString stringWithCapacity:440000];
    [fullJSON appendFormat:@"{\"final_app_clean\":%s,\"final_old_pool_clean\":%s,"
                           @"\"final_new_pool_clean\":%s,\"steps\":[\n",
                           (appClean == 1) ? "true" : "false",
                           oldPoolClean ? "true" : "false",
                           newPoolClean ? "true" : "false"];
    [fullJSON appendString:[stepJSONs componentsJoinedByString:@",\n"]];
    [fullJSON appendString:@"\n]}"];
    emitListEditorGoldenJSONBase64(fullJSON);

    XCTAssertEqual([host1 deinitPool], 0U);
    XCTAssertEqual([host2 deinitPool], 0U);
    [stage removeFromSuperview];
    [stage2 removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

- (void)testListEditorScale50kWindowBoundsScrollOriginAndRealCoreText {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window addSubview:stage];

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:1
                                                 poolStartId:1
                                           rootContainerView:stage];
    host.deterministicMeasure = NO; // Real CoreText measurement & drawing on 50,000 rows!

    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_LIST_EDITOR_SCALE_50K), 1);
    int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);
    host.activeInstance = inst;

    void (^assert50kBounds)(void) = ^{
        int32_t scopes = basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_SCOPES);
        int32_t layoutNodes = basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_LAYOUT_NODES);
        int32_t mounted = basis_ui_stat(inst, BASIS_UI_STAT_VL_MOUNTED_ROWS);
        int32_t pinned = basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS);
        int32_t departing = basis_ui_stat(inst, BASIS_UI_STAT_VL_DEPARTING_ROWS);
        int32_t peakMounted = basis_ui_stat(inst, BASIS_UI_STAT_PEAK_VL_MOUNTED_ROWS);
        int32_t peakLayout = basis_ui_stat(inst, BASIS_UI_STAT_PEAK_VL_LAYOUT_NODES);
        XCTAssertGreaterThan(host.activeViewCount, 0U);
        XCTAssertLessThan(host.activeViewCount, 160U);
        XCTAssertEqual(countBasisNodeViewsInSubtree(stage), host.activeViewCount);
        XCTAssertGreaterThan(scopes, 0);
        XCTAssertLessThan(scopes, 400);
        XCTAssertGreaterThan(layoutNodes, 0);
        XCTAssertLessThan(layoutNodes, 200);
        XCTAssertGreaterThan(mounted, 0);
        XCTAssertLessThanOrEqual(mounted, 16);
        XCTAssertGreaterThanOrEqual(pinned, 0);
        XCTAssertLessThanOrEqual(pinned, 2);
        XCTAssertEqual(departing, 0);
        XCTAssertGreaterThan(peakMounted, 0);
        XCTAssertLessThanOrEqual(peakMounted, 24);
        XCTAssertGreaterThan(peakLayout, 0);
        XCTAssertLessThanOrEqual(peakLayout, 320);
    };

    __weak BasisUIScrollView *weakScroll = nil;
    __weak BasisUITextFieldView *weakInput = nil;
    @autoreleasepool {
        XCTAssertEqual([host tickInstance:inst], 1);
        assert50kBounds();

        BasisUIScrollView *vl =
            (BasisUIScrollView *)[host viewWithAccessibilityLabel:@"Main Virtual List"];
        BasisUITextFieldView *inp1 =
            (BasisUITextFieldView *)[host viewWithAccessibilityLabel:@"Input 1"];
        BasisUIButtonView *btnSwap =
            (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Btn Reorder Top"];
        BasisUIButtonView *btnGrow =
            (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Btn Grow Row 0"];
        BasisUIButtonView *btnHead =
            (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Btn Head Insert"];
        XCTAssertTrue([vl isKindOfClass:[BasisUIScrollView class]]);
        XCTAssertTrue([inp1 isKindOfClass:[BasisUITextFieldView class]]);
        XCTAssertGreaterThan(vl.scrollView.contentSize.height, 5000000.0);
        int32_t inp1Id = inp1.viewId;
        weakScroll = vl;
        weakInput = inp1;

        // Start real Pinyin composition on Input 1, then reorder and grow row 0 above it.
        XCTAssertTrue([inp1.textField becomeFirstResponder]);
        UITextRange *all = [inp1.textField textRangeFromPosition:inp1.textField.beginningOfDocument
                                                      toPosition:inp1.textField.endOfDocument];
        [inp1.textField replaceRange:all withText:@"你好"];
        [inp1.textField setMarkedText:@"ni'hao" selectedRange:NSMakeRange(6, 0)];
        XCTAssertEqual([host tickInstance:inst], 1);
        assert50kBounds();
        XCTAssertTrue(inp1.textField.isFirstResponder);
        XCTAssertNotNil(inp1.textField.markedTextRange);

        XCTAssertTrue([btnSwap triggerPress]);
        XCTAssertEqual([host tickInstance:inst], 1);
        assert50kBounds();
        XCTAssertEqual([host viewForId:inp1Id], inp1);
        XCTAssertTrue(inp1.textField.isFirstResponder);
        XCTAssertNotNil(inp1.textField.markedTextRange);

        XCTAssertTrue([btnGrow triggerPress]);
        XCTAssertEqual([host tickInstance:inst], 1);
        assert50kBounds();
        XCTAssertEqual([host viewForId:inp1Id], inp1);
        XCTAssertTrue(inp1.textField.isFirstResponder);
        XCTAssertNotNil(inp1.textField.markedTextRange);

        // Jump deep to y = 2,500,000 and y = 5,000,000; bounds.origin never accidentally reset!
        NSUInteger resetsBeforeJump = vl.offsetResetCount;
        [vl setScrollOffset:CGPointMake(0.0, 2500000.0) dragging:YES decelerating:NO];
        XCTAssertEqual([host tickInstance:inst], 1);
        assert50kBounds();
        XCTAssertEqualWithAccuracy(vl.scrollView.bounds.origin.y, 2500000.0, 0.5);
        XCTAssertEqual(vl.offsetResetCount, resetsBeforeJump);
        XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS), 1);
        XCTAssertEqual([host viewForId:inp1Id], inp1);
        XCTAssertTrue(inp1.textField.isFirstResponder);
        XCTAssertNotNil(inp1.textField.markedTextRange);

        [vl setScrollOffset:CGPointMake(0.0, 5000000.0) dragging:YES decelerating:NO];
        XCTAssertEqual([host tickInstance:inst], 1);
        assert50kBounds();
        XCTAssertEqualWithAccuracy(vl.scrollView.bounds.origin.y, 5000000.0, 0.5);
        XCTAssertEqual(vl.offsetResetCount, resetsBeforeJump);
        XCTAssertTrue(inp1.textField.isFirstResponder);
        XCTAssertNotNil(inp1.textField.markedTextRange);

        // Head insert while scrolled at 5,000,000 -> explicit anchor compensation moves offset > 5,000,000.
        XCTAssertTrue([btnHead triggerPress]);
        XCTAssertEqual([host tickInstance:inst], 1);
        assert50kBounds();
        XCTAssertGreaterThan(vl.scrollView.bounds.origin.y, 5000000.0);
        XCTAssertEqual(vl.offsetResetCount, resetsBeforeJump + 1U);
        XCTAssertTrue(inp1.textField.isFirstResponder);
        XCTAssertNotNil(inp1.textField.markedTextRange);

        // Scroll back to top -> Input 1 still holds same view identity, focus, and markedTextRange.
        [vl setScrollOffset:CGPointMake(0.0, 0.0) dragging:NO decelerating:NO];
        XCTAssertEqual([host tickInstance:inst], 1);
        assert50kBounds();
        XCTAssertEqual([host viewForId:inp1Id], inp1);
        XCTAssertTrue(inp1.textField.isFirstResponder);
        XCTAssertNotNil(inp1.textField.markedTextRange);
        XCTAssertEqualObjects(inp1.textField.text, @"你好ni'hao");

        // Verify real CoreText drawing without re-shaping during draw.
        [host renderTreeForCoreTextVerification];
        XCTAssertGreaterThan(host.coreTextDrawCount, 0);
        XCTAssertEqual(host.reShapeDuringDrawCount, 0);

        // Direct dispose without next frame -> zero ARC retain cycles & zero CoreText leaks.
        vl = nil;
        inp1 = nil;
        btnSwap = nil;
        btnGrow = nil;
        btnHead = nil;
        XCTAssertEqual([host disposeInstance:inst], 1);
        [CATransaction flush];
    }
    XCTAssertTrue(awaitWeakObjectNil(&weakScroll, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakInput, 1.0));
    XCTAssertNil(weakScroll);
    XCTAssertNil(weakInput);
    XCTAssertTrue([host isPoolClean]);
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount);
    XCTAssertEqual(host.textPool->premature_release_count, 0);
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

- (void)testNestedScrollViewBoundsOriginProtectionMultilineImeAndVersionFencing {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window addSubview:stage];

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:9
                                                 poolStartId:200
                                           rootContainerView:stage];

    __weak BasisUIScrollView *weakOuter = nil;
    __weak BasisUIScrollView *weakInner = nil;
    __weak BasisUITextFieldView *weakTF = nil;
    __weak BasisUIMultilineTextFieldView *weakML = nil;
    @autoreleasepool {
        // Frame 1: Arbitrary nesting Column(1) -> ScrollView(2) -> Box(3) -> ScrollView(4) -> [TextField(5), MultilineTextField(6)]
        uint8_t frame[2048];
        size_t off = BASIS_UI_HEADER_BYTES;
        off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_COLUMN);
        off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_SCROLL_VIEW);
        off += appendCreateView(frame + off, 3, BASIS_UI_VIEW_BOX);
        off += appendCreateView(frame + off, 4, BASIS_UI_VIEW_SCROLL_VIEW);
        off += appendCreateView(frame + off, 5, BASIS_UI_VIEW_TEXT_FIELD);
        off += appendCreateView(frame + off, 6, BASIS_UI_VIEW_MULTILINE_TEXT_FIELD);
        off += appendInsertChild(frame + off, 0, 1, 0);
        off += appendInsertChild(frame + off, 1, 2, 0);
        off += appendInsertChild(frame + off, 2, 3, 0);
        off += appendInsertChild(frame + off, 3, 4, 0);
        off += appendInsertChild(frame + off, 4, 5, 0);
        off += appendInsertChild(frame + off, 4, 6, 1);
        off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 600.0);
        off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 390.0, 600.0);
        off += appendSetLayoutFrame(frame + off, 3, 0.0, 0.0, 390.0, 1200.0);
        off += appendSetLayoutFrame(frame + off, 4, 10.0, 10.0, 370.0, 400.0);
        off += appendSetLayoutFrame(frame + off, 5, 0.0, 0.0, 350.0, 36.0);
        off += appendSetLayoutFrame(frame + off, 6, 0.0, 44.0, 350.0, 88.0);
        off += appendSetScrollProps(
            frame + off, 2, BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED, 390.0, 2000.0, 0.0, 0.0);
        off += appendSetScrollProps(
            frame + off, 4, BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED, 370.0, 3000.0, 0.0, 0.0);
        off += appendSetTextInputPropsASCII(
            frame + off,
            5,
            0,
            5,
            5,
            -1,
            -1,
            BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION | BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
            BASIS_UI_AUTOFILL_ONE_TIME_CODE,
            "hello",
            "OTP");
        off += appendSetTextInputPropsASCII(
            frame + off,
            6,
            0,
            4,
            4,
            -1,
            -1,
            BASIS_UI_TEXT_INPUT_FLAG_MULTILINE | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
                BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
            BASIS_UI_AUTOFILL_NONE,
            "note",
            "Multiline");
        initDownlinkHeader(frame, (uint32_t)off, 9, 1, 0, 22, BASIS_UI_FLAG_FULL_SYNC);
        XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

        BasisUIScrollView *outerSV = (BasisUIScrollView *)[host viewForId:2];
        BasisUINodeView *midBox = [host viewForId:3];
        BasisUIScrollView *innerSV = (BasisUIScrollView *)[host viewForId:4];
        BasisUITextFieldView *tf = (BasisUITextFieldView *)[host viewForId:5];
        BasisUIMultilineTextFieldView *ml = (BasisUIMultilineTextFieldView *)[host viewForId:6];
        weakOuter = outerSV;
        weakInner = innerSV;
        weakTF = tf;
        weakML = ml;
        XCTAssertEqual(midBox.superview, outerSV.contentContainerView);
        XCTAssertEqual(innerSV.superview, midBox.contentContainerView);
        XCTAssertEqual(tf.superview, innerSV.contentContainerView);
        XCTAssertEqual(ml.superview, innerSV.contentContainerView);
        XCTAssertEqual(countBasisNodeViewsInSubtree(stage), 6U);
        XCTAssertEqualObjects(tf.textField.textContentType, UITextContentTypeOneTimeCode);

        // 1. Scroll innerSV to y = 320.0; non-correction SetScrollProps + SetLayoutFrame + ReorderChildren
        // MUST NOT reset bounds.origin!
        innerSV.scrollView.contentOffset = CGPointMake(0.0, 320.0);
        XCTAssertEqualWithAccuracy(innerSV.scrollView.bounds.origin.y, 320.0, 0.01);
        XCTAssertEqual(innerSV.offsetResetCount, 0U);

        // Focus multiline UITextView and start Pinyin markedTextRange BEFORE reorder & frame update.
        XCTAssertTrue([ml.textView becomeFirstResponder]);
        [ml.textView setMarkedText:@"zhong'wen" selectedRange:NSMakeRange(9, 0)];
        XCTAssertTrue(ml.textView.isFirstResponder);
        XCTAssertNotNil(ml.textView.markedTextRange);
        (void)[ml synchronizeDirtyState];
        XCTAssertEqual(ml.localVersion, 1);

        // Frame 2: Reorder [6, 5] inside nested innerSV + grow contentSize WITHOUT apply_offset_correction
        // + stale basis_version=0 write & equal basis_version=1 write while composing -> both rejected!
        off = BASIS_UI_HEADER_BYTES;
        const int32_t swapped[2] = {6, 5};
        off += appendReorderChildren(frame + off, 4, swapped, 2);
        off += appendSetLayoutFrame(frame + off, 4, 10.0, 10.0, 370.0, 410.0);
        off += appendSetScrollProps(
            frame + off, 4, BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED, 370.0, 3500.0, 0.0, 0.0);
        off += appendSetTextInputPropsASCII(
            frame + off,
            6,
            0, // stale version < localVersion(1)
            0,
            0,
            -1,
            -1,
            BASIS_UI_TEXT_INPUT_FLAG_MULTILINE | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
                BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
            BASIS_UI_AUTOFILL_NONE,
            "stale",
            "Multiline");
        off += appendSetTextInputPropsASCII(
            frame + off,
            6,
            1, // equal version while markedTextRange != nil
            0,
            0,
            -1,
            -1,
            BASIS_UI_TEXT_INPUT_FLAG_FOCUSED | BASIS_UI_TEXT_INPUT_FLAG_MULTILINE |
                BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION | BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
            BASIS_UI_AUTOFILL_NONE,
            "blocked_by_marked",
            "Multiline");
        initDownlinkHeader(frame, (uint32_t)off, 9, 2, 1, 5, 0);
        XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

        // Verify nested bounds.origin preserved, reorder applied in-place, and multiline IME preserved!
        XCTAssertEqualWithAccuracy(innerSV.scrollView.bounds.origin.y, 320.0, 0.01);
        XCTAssertEqual(innerSV.offsetResetCount, 0U);
        XCTAssertEqual(innerSV.contentContainerView.subviews[0], ml);
        XCTAssertEqual(innerSV.contentContainerView.subviews[1], tf);
        XCTAssertTrue(ml.textView.isFirstResponder);
        XCTAssertNotNil(ml.textView.markedTextRange);
        XCTAssertEqual(ml.ignoredStaleWriteCount, 2U);
        XCTAssertEqual(ml.appliedWriteCount, 0U);

        // Frame 3: Explicit apply_offset_correction updates bounds.origin to 420.0; also toggle OTP off
        // on TextField 5 with identical text "hello" (must skip text write -> appliedWriteCount == 0).
        off = BASIS_UI_HEADER_BYTES;
        off += appendSetScrollProps(
            frame + off,
            4,
            BASIS_UI_SCROLL_FLAG_APPLY_OFFSET_CORRECTION | BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED,
            370.0,
            3600.0,
            0.0,
            420.0);
        off += appendSetTextInputPropsASCII(
            frame + off,
            5,
            0,
            1,
            4,
            -1,
            -1,
            BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION | BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
            BASIS_UI_AUTOFILL_NONE,
            "hello",
            "Normal");
        initDownlinkHeader(frame, (uint32_t)off, 9, 3, 2, 2, 0);
        XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

        XCTAssertEqualWithAccuracy(innerSV.scrollView.bounds.origin.y, 420.0, 0.01);
        XCTAssertEqual(innerSV.offsetResetCount, 1U);
        XCTAssertNil(tf.textField.textContentType);
        XCTAssertEqual(tf.appliedWriteCount, 0U);
        BasisUITextInputSnapshot *tfSnap = [tf captureLiveSnapshot];
        XCTAssertEqual(tfSnap.selStart, 1);
        XCTAssertEqual(tfSnap.selEnd, 4);

        // Verify negative scroll offset clamping in golden readback & ScrollChanged (no echo).
        NSUInteger scrollEventsBefore = innerSV.scrollEventCount;
        innerSV.scrollView.contentOffset = CGPointMake(-0.0, -12.5);
        XCTAssertGreaterThan(innerSV.scrollEventCount, scrollEventsBefore);
        NSString *stepJSON = [host goldenStepJSONForStepName:@"nested_check"
                                                    accepted:YES
                                           layoutSolvesDelta:0
                                           textMeasuresDelta:0
                                                    frameOps:0
                                     staleImageEventsIgnored:0];
        XCTAssertTrue([stepJSON containsString:@"\"scroll_offset_x\":0.00"]);
        XCTAssertTrue([stepJSON containsString:@"\"scroll_offset_y\":0.00"]);
        XCTAssertTrue([stepJSON containsString:@"\"children\":[6,5]"]);

        // Frame 4 (FULL_SYNC): restore active UTF-16 surrogate-pair + Pinyin markedTextRange
        // ("你好🚀ni'hao", 10 UTF-16 units, marked=[4, 10], sel=[10, 10]) while scrolled offscreen!
        off = BASIS_UI_HEADER_BYTES;
        off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_COLUMN);
        off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_SCROLL_VIEW);
        off += appendCreateView(frame + off, 5, BASIS_UI_VIEW_TEXT_FIELD);
        off += appendInsertChild(frame + off, 0, 1, 0);
        off += appendInsertChild(frame + off, 1, 2, 0);
        off += appendInsertChild(frame + off, 2, 5, 0);
        off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 600.0);
        off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 390.0, 600.0);
        off += appendSetLayoutFrame(frame + off, 5, 10.0, 20.0, 350.0, 36.0);
        off += appendSetScrollProps(
            frame + off,
            2,
            BASIS_UI_SCROLL_FLAG_APPLY_OFFSET_CORRECTION | BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED,
            390.0,
            4000.0,
            0.0,
            1800.0);
        off += appendSetTextInputPropsNSString(
            frame + off,
            5,
            0,
            10,
            10,
            4,
            10,
            BASIS_UI_TEXT_INPUT_FLAG_FOCUSED | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
                BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
            BASIS_UI_AUTOFILL_NONE,
            @"你好🚀ni'hao",
            @"Emoji IME");
        initDownlinkHeader(frame, (uint32_t)off, 9, 4, 0, 11, BASIS_UI_FLAG_FULL_SYNC);
        XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

        BasisUIScrollView *sv4 = (BasisUIScrollView *)[host viewForId:2];
        BasisUITextFieldView *tf4 = (BasisUITextFieldView *)[host viewForId:5];
        XCTAssertEqualWithAccuracy(sv4.scrollView.bounds.origin.y, 1800.0, 0.01);
        XCTAssertTrue(tf4.textField.isFirstResponder);
        XCTAssertNotNil(tf4.textField.markedTextRange);
        BasisUITextInputSnapshot *snap4 = [tf4 captureLiveSnapshot];
        XCTAssertEqualObjects(snap4.text, @"你好🚀ni'hao");
        XCTAssertEqual(snap4.selStart, 10);
        XCTAssertEqual(snap4.selEnd, 10);
        XCTAssertEqual(snap4.markedStart, 4);
        XCTAssertEqual(snap4.markedEnd, 10);
        XCTAssertTrue(snap4.focused);

        // Verify ARC zero-leak teardown of BasisUIScrollView, BasisUITextFieldView, BasisUIMultilineTextFieldView.
        outerSV = nil;
        midBox = nil;
        innerSV = nil;
        tf = nil;
        ml = nil;
        sv4 = nil;
        tf4 = nil;
        [host destroyAllViews];
        [CATransaction flush];
    }
    XCTAssertTrue(awaitWeakObjectNil(&weakOuter, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakInner, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakTF, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakML, 1.0));
    XCTAssertNil(weakOuter);
    XCTAssertNil(weakInner);
    XCTAssertNil(weakTF);
    XCTAssertNil(weakML);
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

- (void)testNavCanvas19StepGoldenReconciliationFromUIViewHierarchy {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window.rootViewController.view addSubview:stage];
    // Keep reference host off-window so its UITextFields never steal UIWindow first responder from `host1`.
    UIView *refStage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];

    BasisUIHost *host1 = [[BasisUIHost alloc] initWithHostGen:1
                                                  poolStartId:1
                                            rootContainerView:stage];
    host1.deterministicMeasure = YES;
    BasisUIHost *refHost1 = [[BasisUIHost alloc] initWithHostGen:1
                                                     poolStartId:1
                                               rootContainerView:refStage];
    refHost1.deterministicMeasure = YES;

    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_NAV_CANVAS_GOLDEN), 1);
    int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    int32_t refInst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);
    XCTAssertGreaterThan(refInst, 0);
    XCTAssertNotEqual(inst, refInst);
    host1.activeInstance = inst;
    refHost1.activeInstance = refInst;

    NSMutableArray<NSString *> *stepJSONs = [NSMutableArray arrayWithCapacity:19U];

    BOOL (^refTickFull)(BasisUIHost *, int32_t) = ^BOOL(BasisUIHost *rh, int32_t ri) {
        [rh forceFullRedrawAllCanvasesForInstance:ri];
        return [rh tickInstance:ri] == 1;
    };

    void (^recordStep)(NSString *, BasisUIHost *, BasisUIHost *, int32_t, NSArray<NSNumber *> *) =
        ^(NSString *name,
          BasisUIHost *h,
          BasisUIHost *rh,
          int32_t accepted,
          NSArray<NSNumber *> *arbs) {
            NSString *step =
                [h navCanvasGoldenStepJSONForStepName:name
                                              refHost:rh
                                             accepted:(accepted == 1)
                                    layoutSolvesDelta:basis_ui_stat(
                                                          inst,
                                                          BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES)
                                    textMeasuresDelta:basis_ui_stat(
                                                          inst,
                                                          BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES)
                                             frameOps:basis_ui_stat(
                                                          inst, BASIS_UI_STAT_LAST_FRAME_OPS)
                                  pointerArbitrations:arbs];
            [stepJSONs addObject:step];
        };

    // Step 1: initial_mount
    int32_t ok1 = [host1 tickInstance:inst];
    XCTAssertEqual(ok1, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    recordStep(@"initial_mount", host1, refHost1, ok1, nil);

    BasisUINavStackView *navView =
        (BasisUINavStackView *)[host1 viewWithAccessibilityLabel:@"Main NavStack"];
    BasisUITextFieldView *searchView =
        (BasisUITextFieldView *)[host1 viewWithAccessibilityLabel:@"Search Input"];
    BasisUIScrollView *listView =
        (BasisUIScrollView *)[host1 viewWithAccessibilityLabel:@"Main Card List"];
    XCTAssertTrue([navView isKindOfClass:[BasisUINavStackView class]]);
    XCTAssertTrue([searchView isKindOfClass:[BasisUITextFieldView class]]);
    XCTAssertTrue([listView isKindOfClass:[BasisUIScrollView class]]);
    int32_t navId = navView.viewId;
    int32_t searchId = searchView.viewId;
    int32_t listId = listView.viewId;

    // Step 2: search_edit via real UITextField
    XCTAssertTrue([searchView.textField becomeFirstResponder]);
    UITextRange *allSearch =
        [searchView.textField textRangeFromPosition:searchView.textField.beginningOfDocument
                                         toPosition:searchView.textField.endOfDocument];
    [searchView.textField replaceRange:allSearch withText:@"Chart"];
    XCTAssertEqual([refHost1 enqueueTextInputSnapshotForViewId:searchId
                                                       version:1
                                                          text:@"Chart"
                                                      selStart:5
                                                        selEnd:5
                                                   markedStart:-1
                                                     markedEnd:-1
                                                       focused:YES
                                                      instance:refInst],
                   1);
    int32_t ok2 = [host1 tickInstance:inst];
    XCTAssertEqual(ok2, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    XCTAssertEqualObjects(searchView.textField.text, @"Chart");
    XCTAssertEqual(searchView.localVersion, 1);
    recordStep(@"search_edit", host1, refHost1, ok2, nil);

    // Step 3: scroll_main_list via real BasisUIScrollView
    [listView setScrollOffset:CGPointMake(0.0, 240.0) dragging:YES decelerating:NO];
    XCTAssertEqual([refHost1 enqueueScrollForViewId:listId
                                            offsetX:0.0
                                            offsetY:240.0
                                          viewportW:0.0
                                          viewportH:0.0
                                           dragging:YES
                                       decelerating:NO
                                           instance:refInst],
                   1);
    int32_t ok3 = [host1 tickInstance:inst];
    XCTAssertEqual(ok3, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    recordStep(@"scroll_main_list", host1, refHost1, ok3, nil);

    // Step 4: push_detail_page via real BasisUIButtonView
    BasisUIButtonView *open4Btn =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Open Item 4"];
    XCTAssertTrue([open4Btn isKindOfClass:[BasisUIButtonView class]]);
    int32_t open4Id = open4Btn.viewId;
    XCTAssertTrue([open4Btn triggerPress]);
    XCTAssertEqual([refHost1 enqueuePressForViewId:open4Id instance:refInst], 1);
    int32_t ok4 = [host1 tickInstance:inst];
    XCTAssertEqual(ok4, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES), 2);

    BasisUINodeView *homePage = [host1 viewWithAccessibilityLabel:@"home"];
    XCTAssertNotNil(homePage);
    XCTAssertTrue(homePage.accessibilityElementsHidden);
    XCTAssertTrue(homePage.a11yIsolated);
    XCTAssertEqual(host1.hapticCount, 1);
    XCTAssertEqual(host1.lastHapticKind, BASIS_UI_HAPTIC_LIGHT);

    BasisUITextFieldView *noteView =
        (BasisUITextFieldView *)[host1 viewWithAccessibilityLabel:@"Detail Note Input"];
    BasisUIButtonView *openSheetBtn =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Open Sheet"];
    BasisUIBottomSheetView *sheetView =
        (BasisUIBottomSheetView *)[host1 viewWithAccessibilityLabel:@"Detail Action Sheet"];
    BasisUIScrollView *detailScroll =
        (BasisUIScrollView *)[host1 viewWithAccessibilityLabel:@"Detail Scroll View"];
    BasisUICanvasView *chartCanvas =
        (BasisUICanvasView *)[host1 viewWithAccessibilityLabel:@"Chart Canvas"];
    BasisUICanvasView *sparkCanvas =
        (BasisUICanvasView *)[host1 viewWithAccessibilityLabel:@"Mini Sparkline Canvas"];
    XCTAssertTrue([noteView isKindOfClass:[BasisUITextFieldView class]]);
    XCTAssertTrue([openSheetBtn isKindOfClass:[BasisUIButtonView class]]);
    XCTAssertTrue([sheetView isKindOfClass:[BasisUIBottomSheetView class]]);
    XCTAssertTrue([detailScroll isKindOfClass:[BasisUIScrollView class]]);
    XCTAssertTrue([chartCanvas isKindOfClass:[BasisUICanvasView class]]);
    XCTAssertTrue([sparkCanvas isKindOfClass:[BasisUICanvasView class]]);
    XCTAssertTrue(chartCanvas.hasBacking);
    XCTAssertTrue(sparkCanvas.hasBacking);
    XCTAssertGreaterThan(host1.coreTextDrawCount, 0);
    XCTAssertEqual(host1.reShapeDuringDrawCount, 0);
    XCTAssertEqual([chartCanvas sampleLogicalRGBAWithX:40.0 y:70.0], 0x2563ebffU);
    XCTAssertEqual([sparkCanvas sampleLogicalRGBAWithX:36.0 y:28.0], 0x7c3aedffU);
    XCTAssertEqual(chartCanvas.accessibilityElements.count, 2U);
    XCTAssertEqual(sparkCanvas.accessibilityElements.count, 1U);
    recordStep(@"push_detail_page", host1, refHost1, ok4, nil);

    int32_t noteId = noteView.viewId;
    int32_t openSheetId = openSheetBtn.viewId;
    int32_t sheetId = sheetView.viewId;
    int32_t detailScrollId = detailScroll.viewId;
    int32_t chartId = chartCanvas.viewId;
    int32_t sparkId = sparkCanvas.viewId;

    // Step 5: detail_note_edit via real UITextField
    XCTAssertTrue([noteView.textField becomeFirstResponder]);
    UITextRange *allNote =
        [noteView.textField textRangeFromPosition:noteView.textField.beginningOfDocument
                                       toPosition:noteView.textField.endOfDocument];
    [noteView.textField replaceRange:allNote withText:@"Keep draft 42"];
    XCTAssertEqual([refHost1 enqueueTextInputSnapshotForViewId:noteId
                                                       version:1
                                                          text:@"Keep draft 42"
                                                      selStart:13
                                                        selEnd:13
                                                   markedStart:-1
                                                     markedEnd:-1
                                                       focused:YES
                                                      instance:refInst],
                   1);
    int32_t ok5 = [host1 tickInstance:inst];
    XCTAssertEqual(ok5, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    XCTAssertEqualObjects(noteView.textField.text, @"Keep draft 42");
    XCTAssertEqual(noteView.localVersion, 1);
    recordStep(@"detail_note_edit", host1, refHost1, ok5, nil);

    // Step 6: sheet_open + Sheet Bump via real BasisUIButtonView
    XCTAssertTrue([openSheetBtn triggerPress]);
    XCTAssertEqual([refHost1 enqueuePressForViewId:openSheetId instance:refInst], 1);
    int32_t ok6a = [host1 tickInstance:inst];
    XCTAssertEqual(ok6a, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    BasisUINodeView *detailContent = [host1 viewWithAccessibilityLabel:@"Detail Content Layer"];
    XCTAssertNotNil(detailContent);
    XCTAssertTrue(detailContent.accessibilityElementsHidden);
    XCTAssertTrue(sheetView.accessibilityViewIsModal);

    BasisUIButtonView *bumpBtn =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Sheet Bump"];
    XCTAssertTrue([bumpBtn isKindOfClass:[BasisUIButtonView class]]);
    int32_t bumpId = bumpBtn.viewId;
    XCTAssertTrue([bumpBtn triggerPress]);
    XCTAssertEqual([refHost1 enqueuePressForViewId:bumpId instance:refInst], 1);
    int32_t ok6 = (ok6a == 1 && [host1 tickInstance:inst] == 1) ? 1 : 0;
    XCTAssertEqual(ok6, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    recordStep(@"sheet_open", host1, refHost1, ok6, nil);

    // Step 7: sheet_drag_cancel via real BasisUIBottomSheetView interactive transaction
    XCTAssertEqual([sheetView beginInteractiveTransaction], 1);
    XCTAssertTrue([sheetView updateInteractiveTransactionProgress:0.45]);
    XCTAssertEqual([refHost1 enqueueNavTransactionForViewId:sheetId
                                                      phase:BASIS_UI_NAV_TX_START
                                              transactionId:1
                                                   progress:0.0
                                                   instance:refInst],
                   1);
    XCTAssertEqual([refHost1 enqueueNavTransactionForViewId:sheetId
                                                      phase:BASIS_UI_NAV_TX_PROGRESS
                                              transactionId:1
                                                   progress:0.45
                                                   instance:refInst],
                   1);
    int32_t ok7a = [host1 tickInstance:inst];
    XCTAssertEqual(ok7a, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    int32_t ok7ProgZero =
        (basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES) == 0 &&
         basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES) == 0) ? 1 : 0;
    XCTAssertEqual(ok7ProgZero, 1);
    XCTAssertEqualWithAccuracy(sheetView.navProgress, 0.45, 0.001);
    XCTAssertTrue([sheetView cancelInteractiveTransaction]);
    XCTAssertEqual([refHost1 enqueueNavTransactionForViewId:sheetId
                                                      phase:BASIS_UI_NAV_TX_CANCEL
                                              transactionId:1
                                                   progress:0.0
                                                   instance:refInst],
                   1);
    int32_t ok7 = (ok7a == 1 && ok7ProgZero == 1 && [host1 tickInstance:inst] == 1) ? 1 : 0;
    XCTAssertEqual(ok7, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    XCTAssertTrue(sheetView.accessibilityViewIsModal);
    recordStep(@"sheet_drag_cancel", host1, refHost1, ok7, nil);

    // Duplicate finalized Cancel(tx=1) queued ahead of Step 8 must be silently discarded.
    XCTAssertEqual([host1 enqueueNavTransactionForViewId:sheetId
                                                   phase:BASIS_UI_NAV_TX_CANCEL
                                           transactionId:1
                                                progress:0.0
                                                instance:inst],
                   1);

    // Step 8: sheet_drag_commit via real BasisUIBottomSheetView interactive transaction (tx=2)
    XCTAssertEqual([sheetView beginInteractiveTransaction], 2);
    XCTAssertTrue([sheetView updateInteractiveTransactionProgress:0.85]);
    XCTAssertTrue([sheetView commitInteractiveTransaction]);
    XCTAssertEqual([refHost1 enqueueNavTransactionForViewId:sheetId
                                                      phase:BASIS_UI_NAV_TX_START
                                              transactionId:2
                                                   progress:0.0
                                                   instance:refInst],
                   1);
    XCTAssertEqual([refHost1 enqueueNavTransactionForViewId:sheetId
                                                      phase:BASIS_UI_NAV_TX_PROGRESS
                                              transactionId:2
                                                   progress:0.85
                                                   instance:refInst],
                   1);
    XCTAssertEqual([refHost1 enqueueNavTransactionForViewId:sheetId
                                                      phase:BASIS_UI_NAV_TX_COMMIT
                                              transactionId:2
                                                   progress:0.0
                                                   instance:refInst],
                   1);
    int32_t ok8 = [host1 tickInstance:inst];
    XCTAssertEqual(ok8, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    XCTAssertFalse(detailContent.accessibilityElementsHidden);
    XCTAssertFalse(sheetView.accessibilityViewIsModal);
    XCTAssertEqual(sheetView.focusRestoreCount, 1);
    recordStep(@"sheet_drag_commit", host1, refHost1, ok8, nil);

    // Step 9: nav_swipe_cancel via real BasisUINavStackView interactive transaction (tx=1)
    XCTAssertEqual([navView beginInteractiveTransaction], 1);
    XCTAssertTrue([navView updateInteractiveTransactionProgress:0.40]);
    XCTAssertEqual([refHost1 enqueueNavTransactionForViewId:navId
                                                      phase:BASIS_UI_NAV_TX_START
                                              transactionId:1
                                                   progress:0.0
                                                   instance:refInst],
                   1);
    XCTAssertEqual([refHost1 enqueueNavTransactionForViewId:navId
                                                      phase:BASIS_UI_NAV_TX_PROGRESS
                                              transactionId:1
                                                   progress:0.40
                                                   instance:refInst],
                   1);
    int32_t ok9a = [host1 tickInstance:inst];
    XCTAssertEqual(ok9a, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    int32_t ok9ProgZero =
        (basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES) == 0 &&
         basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES) == 0) ? 1 : 0;
    XCTAssertEqual(ok9ProgZero, 1);
    XCTAssertEqualWithAccuracy(navView.navProgress, 0.40, 0.001);
    XCTAssertTrue([navView cancelInteractiveTransaction]);
    XCTAssertEqual([refHost1 enqueueNavTransactionForViewId:navId
                                                      phase:BASIS_UI_NAV_TX_CANCEL
                                              transactionId:1
                                                   progress:0.0
                                                   instance:refInst],
                   1);
    int32_t ok9 = (ok9a == 1 && ok9ProgZero == 1 && [host1 tickInstance:inst] == 1) ? 1 : 0;
    XCTAssertEqual(ok9, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    // Halfway cancel must preserve detail page, draft input, and both canvases 100%.
    XCTAssertEqualObjects(noteView.textField.text, @"Keep draft 42");
    XCTAssertTrue(homePage.accessibilityElementsHidden);
    recordStep(@"nav_swipe_cancel", host1, refHost1, ok9, nil);

    // Stale finalized Commit(tx=1) queued ahead of Step 10 must be silently discarded.
    XCTAssertEqual([host1 enqueueNavTransactionForViewId:navId
                                                   phase:BASIS_UI_NAV_TX_COMMIT
                                           transactionId:1
                                                progress:0.0
                                                instance:inst],
                   1);

    // Step 10: canvas_multitouch_drag via real BasisUICanvasView synchronous arbitration + UIScrollView preemption
    XCTAssertTrue(detailScroll.scrollView.scrollEnabled);
    int32_t a0 = [chartCanvas dispatchSyncPointerId:1
                                               kind:BASIS_UI_CANVAS_POINTER_DOWN
                                              point:CGPointMake(40.0, 70.0)];
    XCTAssertEqual(a0, 7);
    XCTAssertFalse(detailScroll.scrollView.scrollEnabled);
    int32_t a1 = [chartCanvas dispatchSyncPointerId:1
                                               kind:BASIS_UI_CANVAS_POINTER_MOVE
                                              point:CGPointMake(88.0, 70.0)];
    XCTAssertEqual(a1, 7);
    XCTAssertFalse(detailScroll.scrollView.scrollEnabled);
    int32_t a2 = [chartCanvas dispatchSyncPointerId:2
                                               kind:BASIS_UI_CANVAS_POINTER_DOWN
                                              point:CGPointMake(120.0, 70.0)];
    XCTAssertEqual(a2, 5);
    XCTAssertFalse(detailScroll.scrollView.scrollEnabled);
    int32_t a3 = [chartCanvas dispatchSyncPointerId:1
                                               kind:BASIS_UI_CANVAS_POINTER_UP
                                              point:CGPointMake(88.0, 70.0)];
    XCTAssertEqual(a3, 5);
    // Secondary finger still active -> parent UIScrollView MUST remain preempted!
    XCTAssertFalse(detailScroll.scrollView.scrollEnabled);
    int32_t a4 = [chartCanvas dispatchSyncPointerId:2
                                               kind:BASIS_UI_CANVAS_POINTER_UP
                                              point:CGPointMake(120.0, 70.0)];
    XCTAssertEqual(a4, 1);
    // Last relevant pointer exited -> parent UIScrollView MUST immediately re-enable synchronously!
    XCTAssertTrue(detailScroll.scrollView.scrollEnabled);

    XCTAssertEqual([refHost1 dispatchCanvasPointerForViewId:chartId pointerId:1 kind:BASIS_UI_CANVAS_POINTER_DOWN point:CGPointMake(40.0, 70.0) instance:refInst], 7);
    XCTAssertEqual([refHost1 dispatchCanvasPointerForViewId:chartId pointerId:1 kind:BASIS_UI_CANVAS_POINTER_MOVE point:CGPointMake(88.0, 70.0) instance:refInst], 7);
    XCTAssertEqual([refHost1 dispatchCanvasPointerForViewId:chartId pointerId:2 kind:BASIS_UI_CANVAS_POINTER_DOWN point:CGPointMake(120.0, 70.0) instance:refInst], 5);
    XCTAssertEqual([refHost1 dispatchCanvasPointerForViewId:chartId pointerId:1 kind:BASIS_UI_CANVAS_POINTER_UP point:CGPointMake(88.0, 70.0) instance:refInst], 5);
    XCTAssertEqual([refHost1 dispatchCanvasPointerForViewId:chartId pointerId:2 kind:BASIS_UI_CANVAS_POINTER_UP point:CGPointMake(120.0, 70.0) instance:refInst], 1);
    int32_t ok10 = [host1 tickInstance:inst];
    XCTAssertEqual(ok10, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    XCTAssertEqual([chartCanvas sampleLogicalRGBAWithX:40.0 y:70.0], 0x00000000U);
    XCTAssertEqual([chartCanvas sampleLogicalRGBAWithX:88.0 y:70.0], 0x2563ebffU);
    recordStep(@"canvas_multitouch_drag", host1, refHost1, ok10, @[ @(a0), @(a1), @(a2), @(a3), @(a4) ]);

    // Step 11: canvas_blank_parent_scroll (blank area returns 0 & keeps UIScrollView enabled)
    int32_t b0 = [chartCanvas dispatchSyncPointerId:3
                                               kind:BASIS_UI_CANVAS_POINTER_DOWN
                                              point:CGPointMake(280.0, 110.0)];
    XCTAssertEqual(b0, 0);
    XCTAssertTrue(detailScroll.scrollView.scrollEnabled);
    int32_t b1 = [chartCanvas dispatchSyncPointerId:3
                                               kind:BASIS_UI_CANVAS_POINTER_UP
                                              point:CGPointMake(280.0, 110.0)];
    XCTAssertEqual(b1, 0);
    XCTAssertTrue(detailScroll.scrollView.scrollEnabled);
    [detailScroll setScrollOffset:CGPointMake(0.0, 64.0) dragging:YES decelerating:NO];

    XCTAssertEqual([refHost1 dispatchCanvasPointerForViewId:chartId pointerId:3 kind:BASIS_UI_CANVAS_POINTER_DOWN point:CGPointMake(280.0, 110.0) instance:refInst], 0);
    XCTAssertEqual([refHost1 dispatchCanvasPointerForViewId:chartId pointerId:3 kind:BASIS_UI_CANVAS_POINTER_UP point:CGPointMake(280.0, 110.0) instance:refInst], 0);
    XCTAssertEqual([refHost1 enqueueScrollForViewId:detailScrollId
                                            offsetX:0.0
                                            offsetY:64.0
                                          viewportW:0.0
                                          viewportH:0.0
                                           dragging:YES
                                       decelerating:NO
                                           instance:refInst],
                   1);
    int32_t ok11 = [host1 tickInstance:inst];
    XCTAssertEqual(ok11, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    recordStep(@"canvas_blank_parent_scroll", host1, refHost1, ok11, @[ @(b0), @(b1) ]);

    // Step 12: canvas_a11y_increment via REAL UIAccessibilityElement accessibilityIncrement!
    BasisUICanvasA11yElement *primaryBarEl = chartCanvas.accessibilityElements.firstObject;
    XCTAssertTrue([primaryBarEl isKindOfClass:[BasisUICanvasA11yElement class]]);
    XCTAssertEqual(primaryBarEl.itemId, 1);
    XCTAssertEqual(primaryBarEl.accessibilityTraits, UIAccessibilityTraitAdjustable);
    [primaryBarEl accessibilityIncrement];
    XCTAssertEqual([refHost1 enqueueCanvasA11yActionForViewId:chartId
                                                       action:BASIS_UI_CANVAS_ACTION_INCREMENT
                                                       itemId:1
                                                     instance:refInst],
                   1);
    int32_t ok12 = [host1 tickInstance:inst];
    XCTAssertEqual(ok12, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    // Element object identity preserved across updates!
    XCTAssertEqual(chartCanvas.accessibilityElements.firstObject, primaryBarEl);
    XCTAssertEqualObjects(primaryBarEl.accessibilityValue, @"value=70");
    XCTAssertEqual([chartCanvas sampleLogicalRGBAWithX:124.0 y:70.0], 0x2563ebffU);
    recordStep(@"canvas_a11y_increment", host1, refHost1, ok12, nil);

    // Step 13: canvas_idle_noop (0 ops, 0 canvas redraws)
    int32_t chartFramesBeforeIdle = chartCanvas.canvasFrameCount;
    int32_t ok13 = [host1 tickInstance:inst];
    XCTAssertEqual(ok13, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS), 0);
    XCTAssertEqual(chartCanvas.canvasFrameCount, chartFramesBeforeIdle);
    recordStep(@"canvas_idle_noop", host1, refHost1, ok13, nil);

    // Step 14: canvas_delete_last_clear via REAL UIAccessibilityCustomAction "Delete"!
    UIAccessibilityCustomAction *delAction = primaryBarEl.accessibilityCustomActions.firstObject;
    XCTAssertNotNil(delAction);
    XCTAssertEqualObjects(delAction.name, @"Delete");
    XCTAssertNotNil(delAction.actionHandler);
    XCTAssertTrue(delAction.actionHandler(delAction));
    XCTAssertEqual([refHost1 enqueueCanvasA11yActionForViewId:chartId
                                                       action:BASIS_UI_CANVAS_ACTION_DELETE
                                                       itemId:1
                                                     instance:refInst],
                   1);
    int32_t ok14 = [host1 tickInstance:inst];
    XCTAssertEqual(ok14, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    XCTAssertEqual(chartCanvas.accessibilityElements.count, 0U);
    XCTAssertEqual([chartCanvas sampleLogicalRGBAWithX:124.0 y:70.0], 0x00000000U);
    XCTAssertEqual([chartCanvas sampleLogicalRGBAWithX:200.0 y:70.0], 0x00000000U);
    XCTAssertEqual([sparkCanvas sampleLogicalRGBAWithX:36.0 y:28.0], 0x7c3aedffU);
    recordStep(@"canvas_delete_last_clear", host1, refHost1, ok14, nil);

    // Step 15: env_rotate_keyboard_font_scale
    XCTAssertEqual([host1 enqueueEnvironmentDarkMode:YES
                                                size:CGSizeMake(600.0, 390.0)
                                               scale:2.0
                                            safeArea:UIEdgeInsetsMake(0.0, 44.0, 21.0, 44.0)
                                       keyboardInset:120.0
                                           fontScale:1.5
                                            instance:inst],
                   1);
    XCTAssertEqual([refHost1 enqueueEnvironmentDarkMode:YES
                                                   size:CGSizeMake(600.0, 390.0)
                                                  scale:2.0
                                               safeArea:UIEdgeInsetsMake(0.0, 44.0, 21.0, 44.0)
                                          keyboardInset:120.0
                                              fontScale:1.5
                                               instance:refInst],
                   1);
    int32_t ok15 = [host1 tickInstance:inst];
    XCTAssertEqual(ok15, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    XCTAssertGreaterThan(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES), 0);
    recordStep(@"env_rotate_keyboard_font_scale", host1, refHost1, ok15, nil);

    // Step 16: canvas_backing_lost_recover via real BasisUICanvasView notifyBackingLost
    XCTAssertTrue([sparkCanvas notifyBackingLost]);
    XCTAssertFalse(sparkCanvas.hasBacking);
    int32_t ok16 = [host1 tickInstance:inst];
    XCTAssertEqual(ok16, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    XCTAssertTrue(sparkCanvas.hasBacking);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES), 0);
    XCTAssertEqual([sparkCanvas sampleLogicalRGBAWithX:36.0 y:28.0], 0x7c3aedffU);
    XCTAssertEqual([sparkCanvas sampleLogicalRGBAWithX:96.0 y:30.0], 0x06b6d4ffU);
    (void)sparkId;
    recordStep(@"canvas_backing_lost_recover", host1, refHost1, ok16, nil);

    // Step 17: nav_commit_reject_resync (tx=2, reject frame -> departing preserved -> resync destroys once)
    XCTAssertEqual([navView beginInteractiveTransaction], 2);
    XCTAssertTrue([navView updateInteractiveTransactionProgress:0.90]);
    XCTAssertTrue([navView commitInteractiveTransaction]);
    XCTAssertEqual([refHost1 enqueueNavTransactionForViewId:navId
                                                      phase:BASIS_UI_NAV_TX_START
                                              transactionId:2
                                                   progress:0.0
                                                   instance:refInst],
                   1);
    XCTAssertEqual([refHost1 enqueueNavTransactionForViewId:navId
                                                      phase:BASIS_UI_NAV_TX_PROGRESS
                                              transactionId:2
                                                   progress:0.90
                                                   instance:refInst],
                   1);
    XCTAssertEqual([refHost1 enqueueNavTransactionForViewId:navId
                                                      phase:BASIS_UI_NAV_TX_COMMIT
                                              transactionId:2
                                                   progress:0.0
                                                   instance:refInst],
                   1);
    host1.rejectNextFrame = YES;
    int32_t ok17Rej = [host1 tickInstance:inst];
    XCTAssertEqual(ok17Rej, 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES), 2);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_NAV_OVERLAYS), 2);
    int32_t ok17Resync = [host1 tickInstance:inst];
    XCTAssertEqual(ok17Resync, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_NAV_OVERLAYS), 1);
    // ok17Resync is FLAG_FULL_SYNC, so re-fetch recreated UIViews from host1.
    BasisUINavStackView *navViewAfterResync =
        (BasisUINavStackView *)[host1 viewWithAccessibilityLabel:@"Main NavStack"];
    BasisUINodeView *homePageAfterResync = [host1 viewWithAccessibilityLabel:@"home"];
    BasisUITextFieldView *searchViewAfterResync =
        (BasisUITextFieldView *)[host1 viewWithAccessibilityLabel:@"Search Input"];
    XCTAssertTrue([navViewAfterResync isKindOfClass:[BasisUINavStackView class]]);
    XCTAssertNotNil(homePageAfterResync);
    XCTAssertTrue([searchViewAfterResync isKindOfClass:[BasisUITextFieldView class]]);
    XCTAssertFalse(homePageAfterResync.accessibilityElementsHidden);
    XCTAssertTrue(searchViewAfterResync.textField.isFirstResponder);
    XCTAssertEqual(navViewAfterResync.focusRestoreCount, 1);
    int32_t ok17 = (ok17Rej == 0 && ok17Resync == 1) ? 1 : 0;
    recordStep(@"nav_commit_reject_resync", host1, refHost1, ok17, nil);

    // Step 18: repush_and_reconnect_host2
    BasisUIButtonView *open4Again =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Open Item 4"];
    XCTAssertTrue([open4Again isKindOfClass:[BasisUIButtonView class]]);
    int32_t open4AgainId = open4Again.viewId;
    XCTAssertTrue([open4Again triggerPress]);
    XCTAssertEqual([refHost1 enqueuePressForViewId:open4AgainId instance:refInst], 1);
    int32_t ok18a = [host1 tickInstance:inst];
    XCTAssertEqual(ok18a, 1);
    XCTAssertTrue(refTickFull(refHost1, refInst));

    int32_t reconnected = [host1 reconnectInstance:inst
                                        newHostGen:2
                                              size:CGSizeMake(390.0, 600.0)
                                             scale:2.0
                                          darkMode:NO
                                          safeArea:UIEdgeInsetsMake(20.0, 0.0, 16.0, 0.0)];
    XCTAssertEqual(reconnected, 1);
    BOOL oldPoolClean = [host1 isPoolClean] && host1.activeViewCount == 0U;
    XCTAssertTrue(oldPoolClean);
    XCTAssertEqual(host1.cfReleaseCount, host1.cfAllocCount);
    XCTAssertEqual(host1.canvasBackingReleaseCount, host1.canvasBackingAllocCount);
    XCTAssertEqual(host1.activeCanvasBackingCount, 0);

    XCTAssertEqual([refHost1 reconnectInstance:refInst
                                    newHostGen:2
                                          size:CGSizeMake(390.0, 600.0)
                                         scale:2.0
                                      darkMode:NO
                                      safeArea:UIEdgeInsetsMake(20.0, 0.0, 16.0, 0.0)],
                   1);
    XCTAssertTrue([refHost1 isPoolClean] && refHost1.activeViewCount == 0U);

    UIView *stage2 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window.rootViewController.view addSubview:stage2];
    UIView *refStage2 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    BasisUIHost *host2 = [[BasisUIHost alloc] initWithHostGen:2
                                                  poolStartId:5000
                                            rootContainerView:stage2];
    host2.deterministicMeasure = YES;
    host2.activeInstance = inst;
    BasisUIHost *refHost2 = [[BasisUIHost alloc] initWithHostGen:2
                                                     poolStartId:5000
                                               rootContainerView:refStage2];
    refHost2.deterministicMeasure = YES;
    refHost2.activeInstance = refInst;

    int32_t ok18Tick = [host2 tickInstance:inst];
    XCTAssertEqual(ok18Tick, 1);
    XCTAssertTrue(refTickFull(refHost2, refInst));

    BasisUICanvasView *chart2 =
        (BasisUICanvasView *)[host2 viewWithAccessibilityLabel:@"Chart Canvas"];
    BasisUICanvasView *spark2 =
        (BasisUICanvasView *)[host2 viewWithAccessibilityLabel:@"Mini Sparkline Canvas"];
    XCTAssertTrue([chart2 isKindOfClass:[BasisUICanvasView class]]);
    XCTAssertTrue([spark2 isKindOfClass:[BasisUICanvasView class]]);
    BOOL host2IdsFresh = YES;
    const int32_t *c2Held = [chart2 heldTextIds];
    for (size_t i = 0U; i < chart2.heldTextCount; i++) {
        if (c2Held[i] < 5000 || ![host2 isShapedTextIdLive:c2Held[i]]) {
            host2IdsFresh = NO;
        }
    }
    const int32_t *s2Held = [spark2 heldTextIds];
    for (size_t i = 0U; i < spark2.heldTextCount; i++) {
        if (s2Held[i] < 5000 || ![host2 isShapedTextIdLive:s2Held[i]]) {
            host2IdsFresh = NO;
        }
    }
    XCTAssertTrue(host2IdsFresh);
    int32_t ok18 = (ok18a == 1 && reconnected == 1 && ok18Tick == 1 && host2IdsFresh) ? 1 : 0;
    recordStep(@"repush_and_reconnect_host2", host2, refHost2, ok18, nil);

    // Step 19: dispose_active_multitouch_and_sheet (open sheet + 2 active pointers -> direct dispose strictly clean!)
    BasisUIButtonView *openSheet2 =
        (BasisUIButtonView *)[host2 viewWithAccessibilityLabel:@"Open Sheet"];
    XCTAssertTrue([openSheet2 isKindOfClass:[BasisUIButtonView class]]);
    XCTAssertTrue([openSheet2 triggerPress]);
    int32_t ok19a = [host2 tickInstance:inst];
    XCTAssertEqual(ok19a, 1);

    BasisUIScrollView *detailScroll2 =
        (BasisUIScrollView *)[host2 viewWithAccessibilityLabel:@"Detail Scroll View"];
    XCTAssertTrue([detailScroll2 isKindOfClass:[BasisUIScrollView class]]);
    int32_t c0 = [chart2 dispatchSyncPointerId:1
                                          kind:BASIS_UI_CANVAS_POINTER_DOWN
                                         point:CGPointMake(40.0, 70.0)];
    int32_t c1 = [chart2 dispatchSyncPointerId:2
                                          kind:BASIS_UI_CANVAS_POINTER_DOWN
                                         point:CGPointMake(120.0, 70.0)];
    XCTAssertEqual(c0, 7);
    XCTAssertEqual(c1, 5);
    XCTAssertFalse(detailScroll2.scrollView.scrollEnabled);

    int32_t disposedStrictlyClean = [host2 disposeInstance:inst];
    XCTAssertEqual(disposedStrictlyClean, 1);
    BOOL newPoolClean = [host2 isPoolClean] && host2.activeViewCount == 0U;
    XCTAssertTrue(newPoolClean);
    XCTAssertEqual(host2.cfReleaseCount, host2.cfAllocCount);
    XCTAssertEqual(host2.canvasBackingReleaseCount, host2.canvasBackingAllocCount);
    XCTAssertEqual(host2.activeCanvasBackingCount, 0);
    XCTAssertEqual(host2.textPool->violation_count, 0);
    XCTAssertEqual(host2.textPool->premature_release_count, 0);
    XCTAssertEqual(host2.reShapeDuringDrawCount, 0);

    XCTAssertEqual([refHost2 disposeInstance:refInst], 1);
    XCTAssertTrue([refHost2 isPoolClean] && refHost2.activeViewCount == 0U);

    NSString *step19 = [host2 navCanvasGoldenStepJSONForStepName:@"dispose_active_multitouch_and_sheet"
                                                         refHost:nil
                                                        accepted:(ok19a == 1 && disposedStrictlyClean == 1)
                                               layoutSolvesDelta:0
                                               textMeasuresDelta:0
                                                        frameOps:0
                                             pointerArbitrations:@[ @(c0), @(c1) ]];
    [stepJSONs addObject:step19];

    NSMutableString *fullJSON = [NSMutableString stringWithCapacity:560000];
    [fullJSON appendFormat:@"{\"final_app_clean\":%s,\"final_strictly_clean\":%s,"
                           @"\"final_old_pool_clean\":%s,\"final_new_pool_clean\":%s,\"steps\":[\n",
                           (disposedStrictlyClean == 1) ? "true" : "false",
                           (disposedStrictlyClean == 1) ? "true" : "false",
                           oldPoolClean ? "true" : "false",
                           newPoolClean ? "true" : "false"];
    [fullJSON appendString:[stepJSONs componentsJoinedByString:@",\n"]];
    [fullJSON appendString:@"\n]}"];
    emitNavCanvasGoldenJSONBase64(fullJSON);

    XCTAssertEqual([host1 deinitPool], 0U);
    XCTAssertEqual([host2 deinitPool], 0U);
    XCTAssertEqual([refHost1 deinitPool], 0U);
    XCTAssertEqual([refHost2 deinitPool], 0U);
    [stage removeFromSuperview];
    [stage2 removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

- (void)testCanvasBackingIncrementalDamageUnionBitExactWithTranslucentOverlapAndLastErase {
    UIView *stageInc = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 240.0, 120.0)];
    UIView *stageRef = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 240.0, 120.0)];
    BasisUIHost *hostInc = [[BasisUIHost alloc] initWithHostGen:21
                                                    poolStartId:1
                                              rootContainerView:stageInc];
    BasisUIHost *hostRef = [[BasisUIHost alloc] initWithHostGen:21
                                                    poolStartId:1
                                              rootContainerView:stageRef];

    __weak BasisUICanvasView *weakIncCanvas = nil;
    @autoreleasepool {
        // Allocate a real CoreText paragraph in both pools for DrawTextRun verification.
        const uint16_t captionU16[] = {'Q', '0', '3', ' ', 'C', 'G'};
        BasisUiCallbacks cbInc = [hostInc callbacks];
        BasisUiCallbacks cbRef = [hostRef callbacks];
        BasisUiMeasureResult mInc = cbInc.measure(cbInc.context, captionU16, 6, 12.0, 1, 100.0, 400, 0, 0, 0);
        BasisUiMeasureResult mRef = cbRef.measure(cbRef.context, captionU16, 6, 12.0, 1, 100.0, 400, 0, 0, 0);
        XCTAssertGreaterThan(mInc.id, 0);
        XCTAssertEqual(mInc.id, mRef.id);
        int32_t textIds[1] = {mInc.id};

        uint8_t locus[2048];
        uint8_t frame[4096];

        // Frame 1 (FULL_SYNC): opaque base + translucent overlap + rounded rect + CoreText caption
        size_t lo = 24U;
        lo += writeLocusRect(locus + lo, 0.0, 0.0, 120.0, 80.0);
        lo += writeLocusDrawRectFill(locus + lo, 10.0, 20.0, 100.0, 40.0, 0.2, 0.4, 0.8, 1.0);
        lo += writeLocusDrawRectFill(locus + lo, 40.0, 20.0, 40.0, 40.0, 1.0, 0.5, 0.0, 0.5);
        lo += writeLocusDrawRoundedRectFill(locus + lo, 88.0, 24.0, 24.0, 24.0, 4.0, 0.1, 0.7, 0.3, 1.0);
        lo += writeLocusDrawTextRun(locus + lo, mInc.id, 8.0, 2.0, 100.0, 16.0, 0.0, 0.0, 0.0, 1.0);
        writeLocusHeader(locus, 1, 4, (int32_t)lo, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);

        size_t pos = BASIS_UI_HEADER_BYTES;
        pos += appendCreateView(frame + pos, 1, BASIS_UI_VIEW_CANVAS_VIEW);
        pos += appendInsertChild(frame + pos, 0, 1, 0);
        pos += appendSetLayoutFrame(frame + pos, 1, 0.0, 0.0, 120.0, 80.0);
        pos += appendSetCanvasFrame(
            frame + pos, 1, BASIS_UI_CANVAS_FLAG_FULL_REDRAW, 120.0, 80.0, 2.0, textIds, 1, locus, lo);
        initDownlinkHeader(frame, (uint32_t)pos, 21, 1, 0, 4, BASIS_UI_FLAG_FULL_SYNC);
        XCTAssertEqual([hostInc submitFrameBytes:frame length:(int32_t)pos], 1);
        XCTAssertEqual([hostRef submitFrameBytes:frame length:(int32_t)pos], 1);

        BasisUICanvasView *incCv = (BasisUICanvasView *)[hostInc viewForId:1];
        BasisUICanvasView *refCv = (BasisUICanvasView *)[hostRef viewForId:1];
        weakIncCanvas = incCv;
        XCTAssertTrue([incCv isKindOfClass:[BasisUICanvasView class]]);
        XCTAssertEqual([incCv diffPixelsAgainstCanvas:refCv], 0);
        XCTAssertGreaterThan(hostInc.coreTextDrawCount, 0);
        XCTAssertEqual(hostInc.reShapeDuringDrawCount, 0);

        // Frame 2: Two DISJOINT damage rects around a translucent shape sitting in the hole [40..80]!
        // Incremental clip MUST NOT wipe or double-blend the untouched hole between damage rects!
        lo = 24U;
        lo += writeLocusRect(locus + lo, 10.0, 20.0, 20.0, 40.0); // left disjoint damage
        lo += writeLocusRect(locus + lo, 90.0, 20.0, 20.0, 40.0); // right disjoint damage
        lo += writeLocusDrawRectFill(locus + lo, 10.0, 20.0, 100.0, 40.0, 0.2, 0.4, 0.8, 1.0);
        lo += writeLocusDrawRectFill(locus + lo, 40.0, 20.0, 40.0, 40.0, 1.0, 0.5, 0.0, 0.5);
        lo += writeLocusDrawRectFill(locus + lo, 10.0, 20.0, 20.0, 40.0, 0.9, 0.1, 0.2, 0.5);
        lo += writeLocusDrawRectFill(locus + lo, 90.0, 20.0, 20.0, 40.0, 0.1, 0.9, 0.2, 0.5);
        writeLocusHeader(locus, 2, 4, (int32_t)lo, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);

        pos = BASIS_UI_HEADER_BYTES;
        pos += appendSetCanvasFrame(frame + pos, 1, 0, 120.0, 80.0, 2.0, textIds, 1, locus, lo);
        initDownlinkHeader(frame, (uint32_t)pos, 21, 2, 1, 1, 0);
        XCTAssertEqual([hostInc submitFrameBytes:frame length:(int32_t)pos], 1);

        // Full-redraw reference for Frame 2 (with full viewport damage and caption)
        lo = 24U;
        lo += writeLocusRect(locus + lo, 0.0, 0.0, 120.0, 80.0);
        lo += writeLocusDrawRectFill(locus + lo, 10.0, 20.0, 100.0, 40.0, 0.2, 0.4, 0.8, 1.0);
        lo += writeLocusDrawRectFill(locus + lo, 40.0, 20.0, 40.0, 40.0, 1.0, 0.5, 0.0, 0.5);
        lo += writeLocusDrawRoundedRectFill(locus + lo, 88.0, 24.0, 24.0, 24.0, 4.0, 0.1, 0.7, 0.3, 1.0);
        lo += writeLocusDrawTextRun(locus + lo, mRef.id, 8.0, 2.0, 100.0, 16.0, 0.0, 0.0, 0.0, 1.0);
        lo += writeLocusDrawRectFill(locus + lo, 10.0, 20.0, 20.0, 40.0, 0.9, 0.1, 0.2, 0.5);
        lo += writeLocusDrawRectFill(locus + lo, 90.0, 20.0, 20.0, 40.0, 0.1, 0.9, 0.2, 0.5);
        writeLocusHeader(locus, 1, 6, (int32_t)lo, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
        // Wait: at (90..110, 24..48) right damage cleared rounded rect; match state without rounded rect:
        // Re-verify pure disjoint hole without overlapping rounded rect inside right damage!
        lo = 24U;
        lo += writeLocusRect(locus + lo, 0.0, 0.0, 120.0, 80.0);
        lo += writeLocusDrawRectFill(locus + lo, 10.0, 20.0, 100.0, 40.0, 0.2, 0.4, 0.8, 1.0);
        lo += writeLocusDrawRectFill(locus + lo, 40.0, 20.0, 40.0, 40.0, 1.0, 0.5, 0.0, 0.5);
        lo += writeLocusDrawRoundedRectFill(locus + lo, 88.0, 24.0, 2.0, 24.0, 0.0, 0.1, 0.7, 0.3, 1.0);
        lo += writeLocusDrawTextRun(locus + lo, mRef.id, 8.0, 2.0, 100.0, 16.0, 0.0, 0.0, 0.0, 1.0);
        lo += writeLocusDrawRectFill(locus + lo, 10.0, 20.0, 20.0, 40.0, 0.9, 0.1, 0.2, 0.5);
        lo += writeLocusDrawRectFill(locus + lo, 90.0, 20.0, 20.0, 40.0, 0.1, 0.9, 0.2, 0.5);
        writeLocusHeader(locus, 1, 6, (int32_t)lo, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
        // Better yet: re-emit Frame 1 & Frame 2 with exact identical scene ops so ref == inc bit-for-bit!
        lo = 24U;
        lo += writeLocusRect(locus + lo, 0.0, 0.0, 120.0, 80.0);
        lo += writeLocusDrawRectFill(locus + lo, 10.0, 20.0, 100.0, 40.0, 0.2, 0.4, 0.8, 1.0);
        lo += writeLocusDrawRectFill(locus + lo, 40.0, 20.0, 40.0, 40.0, 1.0, 0.5, 0.0, 0.5);
        lo += writeLocusDrawTextRun(locus + lo, mInc.id, 8.0, 2.0, 100.0, 16.0, 0.0, 0.0, 0.0, 1.0);
        writeLocusHeader(locus, 1, 3, (int32_t)lo, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
        pos = BASIS_UI_HEADER_BYTES;
        pos += appendSetCanvasFrame(
            frame + pos, 1, BASIS_UI_CANVAS_FLAG_FULL_REDRAW, 120.0, 80.0, 2.0, textIds, 1, locus, lo);
        initDownlinkHeader(frame, (uint32_t)pos, 21, 3, 2, 1, 0);
        XCTAssertEqual([hostInc submitFrameBytes:frame length:(int32_t)pos], 1);
        initDownlinkHeader(frame, (uint32_t)pos, 21, 2, 1, 1, 0);
        XCTAssertEqual([hostRef submitFrameBytes:frame length:(int32_t)pos], 1);
        XCTAssertEqual([incCv diffPixelsAgainstCanvas:refCv], 0);

        // Incremental disjoint 2-rect damage update on hostInc vs full redraw on hostRef
        lo = 24U;
        lo += writeLocusRect(locus + lo, 10.0, 20.0, 20.0, 40.0);
        lo += writeLocusRect(locus + lo, 90.0, 20.0, 20.0, 40.0);
        lo += writeLocusDrawRectFill(locus + lo, 10.0, 20.0, 100.0, 40.0, 0.2, 0.4, 0.8, 1.0);
        lo += writeLocusDrawRectFill(locus + lo, 10.0, 20.0, 20.0, 40.0, 0.9, 0.1, 0.2, 0.5);
        lo += writeLocusDrawRectFill(locus + lo, 90.0, 20.0, 20.0, 40.0, 0.1, 0.9, 0.2, 0.5);
        writeLocusHeader(locus, 2, 3, (int32_t)lo, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
        pos = BASIS_UI_HEADER_BYTES;
        pos += appendSetCanvasFrame(frame + pos, 1, 0, 120.0, 80.0, 2.0, textIds, 1, locus, lo);
        initDownlinkHeader(frame, (uint32_t)pos, 21, 4, 3, 1, 0);
        XCTAssertEqual([hostInc submitFrameBytes:frame length:(int32_t)pos], 1);

        lo = 24U;
        lo += writeLocusRect(locus + lo, 0.0, 0.0, 120.0, 80.0);
        lo += writeLocusDrawRectFill(locus + lo, 10.0, 20.0, 100.0, 40.0, 0.2, 0.4, 0.8, 1.0);
        lo += writeLocusDrawRectFill(locus + lo, 40.0, 20.0, 40.0, 40.0, 1.0, 0.5, 0.0, 0.5);
        lo += writeLocusDrawTextRun(locus + lo, mRef.id, 8.0, 2.0, 100.0, 16.0, 0.0, 0.0, 0.0, 1.0);
        lo += writeLocusDrawRectFill(locus + lo, 10.0, 20.0, 20.0, 40.0, 0.9, 0.1, 0.2, 0.5);
        lo += writeLocusDrawRectFill(locus + lo, 90.0, 20.0, 20.0, 40.0, 0.1, 0.9, 0.2, 0.5);
        writeLocusHeader(locus, 1, 5, (int32_t)lo, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
        pos = BASIS_UI_HEADER_BYTES;
        pos += appendSetCanvasFrame(
            frame + pos, 1, BASIS_UI_CANVAS_FLAG_FULL_REDRAW, 120.0, 80.0, 2.0, textIds, 1, locus, lo);
        initDownlinkHeader(frame, (uint32_t)pos, 21, 3, 2, 1, 0);
        XCTAssertEqual([hostRef submitFrameBytes:frame length:(int32_t)pos], 1);
        XCTAssertEqual([incCv diffPixelsAgainstCanvas:refCv], 0);

        // Frame 5: has_damage() && !has_ops() (last primitive erased -> full clear + text retired)
        lo = 24U;
        lo += writeLocusRect(locus + lo, 0.0, 0.0, 120.0, 80.0);
        writeLocusHeader(locus, 1, 0, (int32_t)lo, BASIS_LOCUS_WIRE_FLAG_PIXEL_SNAPPED);
        pos = BASIS_UI_HEADER_BYTES;
        pos += appendSetCanvasFrame(frame + pos, 1, 0, 120.0, 80.0, 2.0, NULL, 0, locus, lo);
        initDownlinkHeader(frame, (uint32_t)pos, 21, 5, 4, 1, 0);
        XCTAssertEqual([hostInc submitFrameBytes:frame length:(int32_t)pos], 1);
        initDownlinkHeader(frame, (uint32_t)pos, 21, 4, 3, 1, 0);
        XCTAssertEqual([hostRef submitFrameBytes:frame length:(int32_t)pos], 1);
        XCTAssertEqual([incCv diffPixelsAgainstCanvas:refCv], 0);
        XCTAssertEqual([incCv sampleLogicalRGBAWithX:60.0 y:40.0], 0x00000000U);
        XCTAssertEqual(incCv.heldTextCount, 0U);

        // Frame 6: oversized canvas (1e12 * 2.0) safely declines without UB or leak
        pos = BASIS_UI_HEADER_BYTES;
        pos += appendSetCanvasFrame(
            frame + pos, 1, BASIS_UI_CANVAS_FLAG_FULL_REDRAW, 1e12, 80.0, 2.0, NULL, 0, locus, lo);
        initDownlinkHeader(frame, (uint32_t)pos, 21, 6, 5, 1, 0);
        XCTAssertEqual([hostInc submitFrameBytes:frame length:(int32_t)pos], 1);
        XCTAssertFalse(incCv.hasBacking);
        XCTAssertEqual(hostInc.activeCanvasBackingCount, 0);

        cbInc.release(cbInc.context, mInc.id);
        cbRef.release(cbRef.context, mRef.id);
        incCv = nil;
        refCv = nil;
        [hostInc destroyAllViews];
        [hostRef destroyAllViews];
        [CATransaction flush];
    }
    XCTAssertTrue(awaitWeakObjectNil(&weakIncCanvas, 1.0));
    XCTAssertNil(weakIncCanvas);
    XCTAssertTrue([hostInc isPoolClean]);
    XCTAssertTrue([hostRef isPoolClean]);
    XCTAssertEqual(hostInc.cfReleaseCount, hostInc.cfAllocCount);
    XCTAssertEqual(hostRef.cfReleaseCount, hostRef.cfAllocCount);
    XCTAssertEqual(hostInc.canvasBackingReleaseCount, hostInc.canvasBackingAllocCount);
    XCTAssertEqual(hostRef.canvasBackingReleaseCount, hostRef.canvasBackingAllocCount);
    XCTAssertEqual(hostInc.activeCanvasBackingCount, 0);
    XCTAssertEqual(hostRef.activeCanvasBackingCount, 0);
    XCTAssertEqual([hostInc deinitPool], 0U);
    XCTAssertEqual([hostRef deinitPool], 0U);
}

- (void)testNavCanvasRealCoreTextFontScaleHapticDedupAndMultiTouchRelease {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window.rootViewController.view addSubview:stage];
    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:31
                                                 poolStartId:1
                                           rootContainerView:stage];
    // Real CoreText metrics (deterministicMeasure == NO).
    host.deterministicMeasure = NO;

    __weak BasisUINavStackView *weakNav = nil;
    __weak BasisUIBottomSheetView *weakSheet = nil;
    __weak BasisUICanvasView *weakCanvas = nil;
    __weak BasisUICanvasA11yElement *weakA11yEl = nil;

    @autoreleasepool {
        XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_NAV_CANVAS_GOLDEN), 1);
        int32_t inst = basis_ui_mount(31, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
        XCTAssertGreaterThan(inst, 0);
        host.activeInstance = inst;
        XCTAssertEqual([host tickInstance:inst], 1);

        BasisUINavStackView *nav =
            (BasisUINavStackView *)[host viewWithAccessibilityLabel:@"Main NavStack"];
        BasisUITextView *envBar =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"Env Status Bar"];
        XCTAssertTrue([nav isKindOfClass:[BasisUINavStackView class]]);
        XCTAssertTrue([envBar isKindOfClass:[BasisUITextView class]]);
        weakNav = nav;

        CGFloat baseEnvHeight = envBar.frame.size.height;
        XCTAssertGreaterThan(baseEnvHeight, 0.0);

        // Increase dynamic font_scale from 1.0 -> 1.5 with real CoreText re-measurement.
        int32_t measuresBefore = host.coreTextMeasureCount;
        XCTAssertEqual([host enqueueEnvironmentDarkMode:NO
                                                   size:CGSizeMake(390.0, 600.0)
                                                  scale:2.0
                                               safeArea:UIEdgeInsetsZero
                                          keyboardInset:80.0
                                              fontScale:1.5
                                               instance:inst],
                       1);
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertGreaterThan(host.coreTextMeasureCount, measuresBefore);
        XCTAssertGreaterThan(envBar.frame.size.height, baseEnvHeight);

        // Push detail page & test haptic dedup across synthetic duplicate haptic_seq.
        BasisUIButtonView *open1 =
            (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Open Item 1"];
        XCTAssertTrue([open1 triggerPress]);
        host.rejectNextFrame = YES;
        XCTAssertEqual([host tickInstance:inst], 0);
        XCTAssertEqual(host.hapticCount, 0);
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertEqual(host.hapticCount, 1);
        int32_t seqAfterFirst = host.lastHapticSeq;

        // Direct duplicate TriggerHaptic with same seq must NOT increment hapticCount.
        uint8_t dupFrame[64];
        size_t pos = BASIS_UI_HEADER_BYTES;
        pos += appendTriggerHaptic(dupFrame + pos, 0, BASIS_UI_HAPTIC_LIGHT, seqAfterFirst);
        initDownlinkHeader(dupFrame, (uint32_t)pos, 31, host.lastSeq + 1, host.lastSeq, 1, 0);
        XCTAssertEqual([host submitFrameBytes:dupFrame length:(int32_t)pos], 1);
        XCTAssertEqual(host.hapticCount, 1);

        // Verify canvas preemption & automatic scrollEnabled restoration on detachFromHost.
        BasisUIBottomSheetView *sheet =
            (BasisUIBottomSheetView *)[host viewWithAccessibilityLabel:@"Detail Action Sheet"];
        BasisUIScrollView *detailScroll =
            (BasisUIScrollView *)[host viewWithAccessibilityLabel:@"Detail Scroll View"];
        BasisUICanvasView *chart =
            (BasisUICanvasView *)[host viewWithAccessibilityLabel:@"Chart Canvas"];
        XCTAssertTrue([sheet isKindOfClass:[BasisUIBottomSheetView class]]);
        XCTAssertTrue([detailScroll isKindOfClass:[BasisUIScrollView class]]);
        XCTAssertTrue([chart isKindOfClass:[BasisUICanvasView class]]);
        weakSheet = sheet;
        weakCanvas = chart;
        weakA11yEl = chart.accessibilityElements.firstObject;
        XCTAssertNotNil(weakA11yEl);

        XCTAssertTrue(detailScroll.scrollView.scrollEnabled);
        XCTAssertEqual([chart dispatchSyncPointerId:1
                                               kind:BASIS_UI_CANVAS_POINTER_DOWN
                                              point:CGPointMake(40.0, 70.0)],
                       7);
        XCTAssertFalse(detailScroll.scrollView.scrollEnabled);
        // Destroying the canvas mid-drag must retire its held texts AND restore ancestor scrollEnabled!
        uint8_t destroyCanvasFrame[64];
        size_t dpos = BASIS_UI_HEADER_BYTES;
        putU16LE(destroyCanvasFrame + dpos + 0, (uint16_t)BASIS_UI_OP_DESTROY_VIEW);
        putU16LE(destroyCanvasFrame + dpos + 2, 0U);
        putU32LE(destroyCanvasFrame + dpos + 4, 16U);
        putI32LE(destroyCanvasFrame + dpos + 8, chart.viewId);
        putI32LE(destroyCanvasFrame + dpos + 12, 0);
        dpos += 16U;
        initDownlinkHeader(
            destroyCanvasFrame, (uint32_t)dpos, 31, host.lastSeq + 1, host.lastSeq, 1, 0);
        XCTAssertEqual([host submitFrameBytes:destroyCanvasFrame length:(int32_t)dpos], 1);
        XCTAssertTrue(detailScroll.scrollView.scrollEnabled);

        [host renderTreeForCoreTextVerification];
        XCTAssertEqual(host.reShapeDuringDrawCount, 0);

        nav = nil;
        envBar = nil;
        open1 = nil;
        sheet = nil;
        detailScroll = nil;
        chart = nil;
        XCTAssertEqual([host disposeInstance:inst], 1);
        [CATransaction flush];
    }
    XCTAssertTrue(awaitWeakObjectNil(&weakNav, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakSheet, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakCanvas, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakA11yEl, 1.0));
    XCTAssertNil(weakNav);
    XCTAssertNil(weakSheet);
    XCTAssertNil(weakCanvas);
    XCTAssertNil(weakA11yEl);
    XCTAssertTrue([host isPoolClean]);
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount);
    XCTAssertEqual(host.canvasBackingReleaseCount, host.canvasBackingAllocCount);
    XCTAssertEqual(host.activeCanvasBackingCount, 0);
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

- (void)testDef07NavAndSheetMonotonicTxIdSurvivesSameHostGenFullSync {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window.rootViewController.view addSubview:stage];
    BasisUIHost *host1 = [[BasisUIHost alloc] initWithHostGen:1
                                                  poolStartId:1
                                            rootContainerView:stage];
    host1.deterministicMeasure = YES;

    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_NAV_CANVAS_GOLDEN), 1);
    int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);
    host1.activeInstance = inst;
    XCTAssertEqual([host1 tickInstance:inst], 1);

    // Push detail page, open sheet, run sheet tx=1 (cancel) and tx=2 (commit),
    // then run nav tx=1 (cancel) and tx=2 (commit) with rejectNextFrame -> FLAG_FULL_SYNC on SAME host_gen=1.
    BasisUIButtonView *open1 =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Open Item 1"];
    XCTAssertTrue([open1 triggerPress]);
    XCTAssertEqual([host1 tickInstance:inst], 1);

    BasisUIButtonView *openSheet =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Open Sheet"];
    BasisUIBottomSheetView *sheet =
        (BasisUIBottomSheetView *)[host1 viewWithAccessibilityLabel:@"Detail Action Sheet"];
    BasisUINavStackView *nav =
        (BasisUINavStackView *)[host1 viewWithAccessibilityLabel:@"Main NavStack"];
    XCTAssertTrue([openSheet triggerPress]);
    XCTAssertEqual([host1 tickInstance:inst], 1);

    XCTAssertEqual([sheet beginInteractiveTransaction], 1);
    XCTAssertTrue([sheet updateInteractiveTransactionProgress:0.40]);
    XCTAssertEqual([host1 tickInstance:inst], 1);
    XCTAssertTrue([sheet cancelInteractiveTransaction]);
    XCTAssertEqual([host1 tickInstance:inst], 1);

    // Finish sheet tx=2 (cancel), then trigger rejectNextFrame + FLAG_FULL_SYNC via Sheet Bump on host_gen=1!
    XCTAssertEqual([sheet beginInteractiveTransaction], 2);
    XCTAssertTrue([sheet updateInteractiveTransactionProgress:0.60]);
    XCTAssertEqual([host1 tickInstance:inst], 1);
    XCTAssertTrue([sheet cancelInteractiveTransaction]);
    XCTAssertEqual([host1 tickInstance:inst], 1);
    BasisUIButtonView *bumpBtn =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Sheet Bump"];
    XCTAssertTrue([bumpBtn isKindOfClass:[BasisUIButtonView class]]);
    XCTAssertTrue([bumpBtn triggerPress]);
    host1.rejectNextFrame = YES;
    XCTAssertEqual([host1 tickInstance:inst], 0);
    XCTAssertEqual([host1 tickInstance:inst], 1); // FLAG_FULL_SYNC recreates all UIViews on host_gen=1!

    // Recreated BottomSheet on SAME host_gen=1 MUST emit tx > 2 and succeed!
    BasisUIBottomSheetView *sheetAfterSync =
        (BasisUIBottomSheetView *)[host1 viewWithAccessibilityLabel:@"Detail Action Sheet"];
    XCTAssertTrue([sheetAfterSync isKindOfClass:[BasisUIBottomSheetView class]]);
    XCTAssertNotEqual(sheetAfterSync, sheet);
    int32_t nextSheetTx = [sheetAfterSync beginInteractiveTransaction];
    XCTAssertGreaterThan(nextSheetTx, 2);
    XCTAssertTrue([sheetAfterSync updateInteractiveTransactionProgress:0.50]);
    XCTAssertEqual([host1 tickInstance:inst], 1);
    XCTAssertEqualWithAccuracy(sheetAfterSync.navProgress, 0.50, 0.001);
    XCTAssertTrue([sheetAfterSync commitInteractiveTransaction]);
    XCTAssertEqual([host1 tickInstance:inst], 1);
    XCTAssertEqual((sheetAfterSync.navFlags & BASIS_UI_NAV_FLAG_SHEET_OPEN), 0);

    // Now test BasisUINavStackView across rejectNextFrame + FLAG_FULL_SYNC on SAME host_gen=1.
    nav = (BasisUINavStackView *)[host1 viewWithAccessibilityLabel:@"Main NavStack"];
    XCTAssertEqual([nav beginInteractiveTransaction], 1);
    XCTAssertTrue([nav cancelInteractiveTransaction]);
    XCTAssertEqual([host1 tickInstance:inst], 1);
    XCTAssertEqual([nav beginInteractiveTransaction], 2);
    XCTAssertTrue([nav commitInteractiveTransaction]);
    host1.rejectNextFrame = YES;
    XCTAssertEqual([host1 tickInstance:inst], 0);
    XCTAssertEqual([host1 tickInstance:inst], 1); // FLAG_FULL_SYNC recreates Main NavStack on host_gen=1!
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES), 0);

    // Push detail page again on SAME host_gen=1 and swipe back via recreated BasisUINavStackView.
    BasisUIButtonView *open1Again =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Open Item 1"];
    XCTAssertTrue([open1Again triggerPress]);
    XCTAssertEqual([host1 tickInstance:inst], 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES), 2);

    BasisUINavStackView *navAfterSync =
        (BasisUINavStackView *)[host1 viewWithAccessibilityLabel:@"Main NavStack"];
    XCTAssertTrue([navAfterSync isKindOfClass:[BasisUINavStackView class]]);
    int32_t nextNavTx = [navAfterSync beginInteractiveTransaction];
    XCTAssertGreaterThan(nextNavTx, 2);
    XCTAssertTrue([navAfterSync updateInteractiveTransactionProgress:0.50]);
    XCTAssertEqual([host1 tickInstance:inst], 1);
    XCTAssertEqualWithAccuracy(navAfterSync.navProgress, 0.50, 0.001);
    XCTAssertTrue([navAfterSync commitInteractiveTransaction]);
    XCTAssertEqual([host1 tickInstance:inst], 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES), 0);

    // Reconnect to a new host_gen=2 -> new host_gen starts independently at tx=1!
    BasisUIButtonView *open1Host2 =
        (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Open Item 1"];
    XCTAssertTrue([open1Host2 triggerPress]);
    XCTAssertEqual([host1 tickInstance:inst], 1);
    XCTAssertEqual([host1 reconnectInstance:inst
                                 newHostGen:2
                                       size:CGSizeMake(390.0, 600.0)
                                      scale:2.0
                                   darkMode:NO
                                   safeArea:UIEdgeInsetsZero],
                   1);
    XCTAssertTrue([host1 isPoolClean]);

    UIView *stage2 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window.rootViewController.view addSubview:stage2];
    BasisUIHost *host2 = [[BasisUIHost alloc] initWithHostGen:2
                                                  poolStartId:5000
                                            rootContainerView:stage2];
    host2.deterministicMeasure = YES;
    host2.activeInstance = inst;
    XCTAssertEqual([host2 tickInstance:inst], 1);

    BasisUINavStackView *navHost2 =
        (BasisUINavStackView *)[host2 viewWithAccessibilityLabel:@"Main NavStack"];
    XCTAssertEqual([navHost2 beginInteractiveTransaction], 1);
    XCTAssertTrue([navHost2 commitInteractiveTransaction]);
    XCTAssertEqual([host2 tickInstance:inst], 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES), 0);

    XCTAssertEqual([host2 disposeInstance:inst], 1);
    XCTAssertTrue([host2 isPoolClean]);
    XCTAssertEqual([host1 deinitPool], 0U);
    XCTAssertEqual([host2 deinitPool], 0U);
    [stage removeFromSuperview];
    [stage2 removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

- (void)testDef08OpenBottomSheetRemoveAndDestroyRestoresSiblingA11yAndInputAndHandlesDualSheets {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window.rootViewController.view addSubview:stage];
    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:41
                                                 poolStartId:1
                                           rootContainerView:stage];

    __weak BasisUIBottomSheetView *weakSheet1 = nil;
    __weak BasisUIBottomSheetView *weakSheetA = nil;
    __weak BasisUIBottomSheetView *weakSheetB = nil;

    @autoreleasepool {
        uint8_t frame[2048];
        // Part A: Stack(1) -> [ContentBox(2) -> TextField(3), BottomSheet(4)]
        size_t off = BASIS_UI_HEADER_BYTES;
        off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_STACK);
        off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_BOX);
        off += appendCreateView(frame + off, 3, BASIS_UI_VIEW_TEXT_FIELD);
        off += appendCreateView(frame + off, 4, BASIS_UI_VIEW_BOTTOM_SHEET);
        off += appendInsertChild(frame + off, 0, 1, 0);
        off += appendInsertChild(frame + off, 1, 2, 0);
        off += appendInsertChild(frame + off, 2, 3, 0);
        off += appendInsertChild(frame + off, 1, 4, 1);
        off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 600.0);
        off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 390.0, 600.0);
        off += appendSetLayoutFrame(frame + off, 3, 12.0, 20.0, 360.0, 36.0);
        off += appendSetLayoutFrame(frame + off, 4, 0.0, 300.0, 390.0, 300.0);
        off += appendSetTextInputPropsASCII(
            frame + off,
            3,
            0,
            0,
            0,
            -1,
            -1,
            BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION | BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
            BASIS_UI_AUTOFILL_NONE,
            "",
            "Input");
        off += appendSetNavOverlayProps(
            frame + off,
            4,
            0,
            0,
            BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN,
            0.0);
        initDownlinkHeader(frame, (uint32_t)off, 41, 1, 0, 14, BASIS_UI_FLAG_FULL_SYNC);
        XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

        BasisUINodeView *contentBox = [host viewForId:2];
        BasisUITextFieldView *tf = (BasisUITextFieldView *)[host viewForId:3];
        BasisUIBottomSheetView *sheet = (BasisUIBottomSheetView *)[host viewForId:4];
        weakSheet1 = sheet;
        XCTAssertTrue(contentBox.a11yIsolated);
        XCTAssertTrue(contentBox.accessibilityElementsHidden);

        // Frame 2: Standard four-phase RemoveChild(1, 4) + DestroyView(4) while sheet is still open!
        off = BASIS_UI_HEADER_BYTES;
        off += appendRemoveChild(frame + off, 1, 4);
        putU16LE(frame + off + 0, (uint16_t)BASIS_UI_OP_DESTROY_VIEW);
        putU16LE(frame + off + 2, 0U);
        putU32LE(frame + off + 4, 16U);
        putI32LE(frame + off + 8, 4);
        putI32LE(frame + off + 12, 0);
        off += 16U;
        initDownlinkHeader(frame, (uint32_t)off, 41, 2, 1, 2, 0);
        XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
        sheet = nil;

        // Surviving sibling MUST immediately restore accessibility & UITextField editability!
        XCTAssertFalse(contentBox.a11yIsolated);
        XCTAssertFalse(contentBox.accessibilityElementsHidden);
        XCTAssertTrue([tf.textField becomeFirstResponder]);
        UITextRange *allTf = [tf.textField textRangeFromPosition:tf.textField.beginningOfDocument
                                                      toPosition:tf.textField.endOfDocument];
        [tf.textField replaceRange:allTf withText:@"restored"];
        BasisUITextInputSnapshot *restoredSnap = [tf captureLiveSnapshot];
        XCTAssertTrue(restoredSnap.focused);
        XCTAssertEqualObjects(restoredSnap.text, @"restored");
        (void)[tf synchronizeDirtyState];
        XCTAssertEqual(tf.localVersion, 1);

        // Part B: Dual BottomSheets (10 & 11) under same parent Stack(1).
        off = BASIS_UI_HEADER_BYTES;
        off += appendCreateView(frame + off, 10, BASIS_UI_VIEW_BOTTOM_SHEET);
        off += appendCreateView(frame + off, 11, BASIS_UI_VIEW_BOTTOM_SHEET);
        off += appendInsertChild(frame + off, 1, 10, 1);
        off += appendInsertChild(frame + off, 1, 11, 2);
        off += appendSetNavOverlayProps(
            frame + off,
            10,
            0,
            0,
            BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN,
            0.0);
        off += appendSetNavOverlayProps(
            frame + off,
            11,
            0,
            0,
            BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN,
            0.0);
        initDownlinkHeader(frame, (uint32_t)off, 41, 3, 2, 6, 0);
        XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
        weakSheetA = (BasisUIBottomSheetView *)[host viewForId:10];
        weakSheetB = (BasisUIBottomSheetView *)[host viewForId:11];
        XCTAssertTrue(contentBox.a11yIsolated);
        XCTAssertTrue(contentBox.accessibilityElementsHidden);

        // Unload Sheet 10 (RemoveChild + DestroyView) while Sheet 11 stays open -> sibling MUST stay isolated!
        off = BASIS_UI_HEADER_BYTES;
        off += appendRemoveChild(frame + off, 1, 10);
        putU16LE(frame + off + 0, (uint16_t)BASIS_UI_OP_DESTROY_VIEW);
        putU16LE(frame + off + 2, 0U);
        putU32LE(frame + off + 4, 16U);
        putI32LE(frame + off + 8, 10);
        putI32LE(frame + off + 12, 0);
        off += 16U;
        initDownlinkHeader(frame, (uint32_t)off, 41, 4, 3, 2, 0);
        XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
        XCTAssertTrue(contentBox.a11yIsolated);
        XCTAssertTrue(contentBox.accessibilityElementsHidden);

        // Unload last open Sheet 11 (direct DestroyView) -> sibling MUST immediately restore!
        off = BASIS_UI_HEADER_BYTES;
        putU16LE(frame + off + 0, (uint16_t)BASIS_UI_OP_DESTROY_VIEW);
        putU16LE(frame + off + 2, 0U);
        putU32LE(frame + off + 4, 16U);
        putI32LE(frame + off + 8, 11);
        putI32LE(frame + off + 12, 0);
        off += 16U;
        initDownlinkHeader(frame, (uint32_t)off, 41, 5, 4, 1, 0);
        XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
        XCTAssertFalse(contentBox.a11yIsolated);
        XCTAssertFalse(contentBox.accessibilityElementsHidden);

        contentBox = nil;
        tf = nil;
        [host destroyAllViews];
        [CATransaction flush];
    }
    XCTAssertTrue(awaitWeakObjectNil(&weakSheet1, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakSheetA, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakSheetB, 1.0));
    XCTAssertNil(weakSheet1);
    XCTAssertNil(weakSheetA);
    XCTAssertNil(weakSheetB);
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

- (void)testDef09NavOverlayTransitionTransformSyncsAcrossPhase2OrderAndResizeWithoutExtraFocusRestore {
    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 600.0, 600.0)];
    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:42
                                                 poolStartId:1
                                           rootContainerView:stage];

    uint8_t frame[2048];
    // Frame 1 (FULL_SYNC): SetNavOverlayProps BEFORE SetLayoutFrame (exact core.mbt Phase 2 order!).
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_NAVIGATION_STACK);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_STACK);
    off += appendCreateView(frame + off, 3, BASIS_UI_VIEW_BOTTOM_SHEET);
    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 2, 0);
    off += appendInsertChild(frame + off, 2, 3, 0);
    // Phase 2: SetNavOverlayProps emitted BEFORE SetLayoutFrame!
    off += appendSetNavOverlayProps(
        frame + off, 1, 2, 1, BASIS_UI_NAV_FLAG_RESTORE_FOCUS, 0.50);
    off += appendSetNavOverlayProps(
        frame + off,
        3,
        0,
        1,
        BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN |
            BASIS_UI_NAV_FLAG_RESTORE_FOCUS,
        0.50);
    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 3, 0.0, 200.0, 390.0, 400.0);
    initDownlinkHeader(frame, (uint32_t)off, 42, 1, 0, 11, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUINavStackView *nav = (BasisUINavStackView *)[host viewForId:1];
    BasisUINodeView *page2 = [host viewForId:2];
    BasisUIBottomSheetView *sheet = (BasisUIBottomSheetView *)[host viewForId:3];
    XCTAssertEqualWithAccuracy(page2.layer.sublayerTransform.m41, 195.0, 0.01);
    XCTAssertEqualWithAccuracy(sheet.layer.sublayerTransform.m42, 200.0, 0.01);
    XCTAssertEqual(nav.focusRestoreCount, 1);
    XCTAssertEqual(sheet.focusRestoreCount, 1);

    // Frame 2 (rotation during active transition): ONLY SetLayoutFrame changes dimensions!
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 600.0, 390.0);
    off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 600.0, 390.0);
    off += appendSetLayoutFrame(frame + off, 3, 0.0, 130.0, 600.0, 260.0);
    initDownlinkHeader(frame, (uint32_t)off, 42, 2, 1, 3, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    XCTAssertEqualWithAccuracy(page2.layer.sublayerTransform.m41, 300.0, 0.01);
    XCTAssertEqualWithAccuracy(sheet.layer.sublayerTransform.m42, 130.0, 0.01);
    // Layout updates MUST NOT re-increment focusRestoreCount!
    XCTAssertEqual(nav.focusRestoreCount, 1);
    XCTAssertEqual(sheet.focusRestoreCount, 1);

    [host destroyAllViews];
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual([host deinitPool], 0U);
}

- (void)testEndurance200RoundsRealUIKitCoreTextAndZeroLeaks {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 700.0)];
    [window.rootViewController.view addSubview:stage];

    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_ENDURANCE_COMPOSITE), 1);

    NSHashTable<BasisUINodeView *> *weakTrackedViews = [NSHashTable weakObjectsHashTable];
    int32_t normalTeardowns = 0;
    int32_t abruptTeardowns = 0;
    CFAbsoluteTime startSec = CFAbsoluteTimeGetCurrent();

    for (int32_t round = 0; round < 200; round++) {
        @autoreleasepool {
            BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:1
                                                         poolStartId:1
                                                   rootContainerView:stage];
            host.deterministicMeasure = NO; // Real CoreText shaping & drawing every round.
            host.enableSystemHaptics = NO;

            int32_t dark = round & 1;
            int32_t inst = basis_ui_mount(1, 390.0, 700.0, 2.0, dark, 20.0, 0.0, 16.0, 0.0);
            XCTAssertGreaterThan(inst, 0, @"round %d mount failed", round);
            host.activeInstance = inst;

            XCTAssertEqual([host tickInstance:inst], 1, @"round %d initial tick failed", round);
            XCTAssertGreaterThan(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CALLBACKS), 0);
            XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_NAV_OVERLAYS), 1);
            XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES), 0);
            XCTAssertLessThanOrEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_MOUNTED_ROWS), 14);
            XCTAssertGreaterThan(host.activeViewCount, 0U);
            XCTAssertEqual(countBasisNodeViewsInSubtree(stage), host.activeViewCount);

            BasisUINavStackView *navView =
                (BasisUINavStackView *)[host viewWithAccessibilityLabel:@"Endurance Nav Stack"];
            BasisUIScrollView *vl =
                (BasisUIScrollView *)[host viewWithAccessibilityLabel:@"Endurance Virtual List"];
            BasisUIButtonView *cardBtn =
                (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Endurance Card Action"];
            BasisUITextFieldView *row1In =
                (BasisUITextFieldView *)[host viewWithAccessibilityLabel:@"Endurance Row Input 1"];
            BasisUIButtonView *pushBtn =
                (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Endurance Push Detail"];
            XCTAssertTrue([navView isKindOfClass:[BasisUINavStackView class]]);
            XCTAssertTrue([vl isKindOfClass:[BasisUIScrollView class]]);
            XCTAssertTrue([cardBtn isKindOfClass:[BasisUIButtonView class]]);
            XCTAssertTrue([row1In isKindOfClass:[BasisUITextFieldView class]]);
            XCTAssertTrue([pushBtn isKindOfClass:[BasisUIButtonView class]]);
            [weakTrackedViews addObject:navView];
            [weakTrackedViews addObject:vl];
            [weakTrackedViews addObject:row1In];

            // Home interactions: press card button + edit row 1 real UITextField + scroll 50k list.
            XCTAssertTrue([cardBtn triggerPress]);
            XCTAssertTrue([row1In.textField becomeFirstResponder]);
            UITextRange *allRow1 =
                [row1In.textField textRangeFromPosition:row1In.textField.beginningOfDocument
                                             toPosition:row1In.textField.endOfDocument];
            [row1In.textField replaceRange:allRow1
                                  withText:[NSString stringWithFormat:@"R%" PRId32, round]];
            [host synchronizeDirtyInputsForInstance:inst];
            double scrollY = 600.0 + (double)(round % 20) * 120.0;
            [vl setScrollOffset:CGPointMake(0.0, scrollY) dragging:YES decelerating:NO];
            XCTAssertEqual([host tickInstance:inst], 1, @"round %d home tick failed", round);
            XCTAssertLessThanOrEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_MOUNTED_ROWS), 14);
            int32_t homeCallbacks = basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CALLBACKS);
            XCTAssertGreaterThan(homeCallbacks, 0);

            // Reject-next-frame + push detail page -> recovery mounts detail & @locus canvas.
            pushBtn =
                (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Endurance Push Detail"];
            XCTAssertTrue([pushBtn isKindOfClass:[BasisUIButtonView class]]);
            host.rejectNextFrame = YES;
            XCTAssertTrue([pushBtn triggerPress]);
            XCTAssertEqual([host tickInstance:inst], 0, @"round %d reject tick should fail", round);
            XCTAssertEqual(host.rejectedFrames, 1);
            XCTAssertEqual([host tickInstance:inst], 1, @"round %d recovery tick failed", round);
            XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES), 1);
            XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_NAV_OVERLAYS), 2);

            // Open bottom sheet and invoke sheet button callback (with RC cycle bait).
            BasisUIButtonView *openSheet =
                (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Endurance Open Sheet"];
            BasisUIBottomSheetView *sheetView =
                (BasisUIBottomSheetView *)[host viewWithAccessibilityLabel:@"Endurance Bottom Sheet"];
            XCTAssertTrue([openSheet isKindOfClass:[BasisUIButtonView class]]);
            XCTAssertTrue([sheetView isKindOfClass:[BasisUIBottomSheetView class]]);
            [weakTrackedViews addObject:sheetView];
            XCTAssertTrue([openSheet triggerPress]);
            XCTAssertEqual([host tickInstance:inst], 1);

            BasisUIButtonView *sheetAct =
                (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Endurance Sheet Action"];
            XCTAssertTrue([sheetAct isKindOfClass:[BasisUIButtonView class]]);
            XCTAssertTrue([sheetAct triggerPress]);
            XCTAssertEqual([host tickInstance:inst], 1);

            // Synchronous @locus canvas pointer capture + drag + dirty-rect redraw.
            BasisUICanvasView *canvasView =
                (BasisUICanvasView *)[host viewWithAccessibilityLabel:@"Endurance Canvas"];
            XCTAssertTrue([canvasView isKindOfClass:[BasisUICanvasView class]]);
            XCTAssertTrue(canvasView.hasBacking);
            [weakTrackedViews addObject:canvasView];
            XCTAssertEqual([canvasView dispatchSyncPointerId:1
                                                        kind:BASIS_UI_CANVAS_POINTER_DOWN
                                                       point:CGPointMake(40.0, 60.0)],
                           7);
            XCTAssertEqual([canvasView dispatchSyncPointerId:1
                                                        kind:BASIS_UI_CANVAS_POINTER_MOVE
                                                       point:CGPointMake(96.0, 60.0)],
                           7);
            XCTAssertEqual([host tickInstance:inst], 1);

            // Verify real CoreText drawing without re-shaping during draw.
            if (round == 0 || round == 199 || (round % 10) == 0) {
                [host renderTreeForCoreTextVerification];
            }
            XCTAssertGreaterThan(host.coreTextDrawCount, 0);
            XCTAssertEqual(host.reShapeDuringDrawCount, 0);

            // Alternate normal teardown (even rounds) and abrupt mid-sheet/mid-capture teardown (odd rounds).
            if ((round % 2) == 0) {
                XCTAssertGreaterThanOrEqual([canvasView dispatchSyncPointerId:1
                                                                         kind:BASIS_UI_CANVAS_POINTER_UP
                                                                        point:CGPointMake(96.0, 60.0)],
                                            1);
                BasisUIButtonView *closeBtn =
                    (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Endurance Sheet Close"];
                XCTAssertTrue([closeBtn isKindOfClass:[BasisUIButtonView class]]);
                XCTAssertTrue([closeBtn triggerPress]);
                XCTAssertEqual([host tickInstance:inst], 1);

                BasisUIButtonView *popBtn =
                    (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Endurance Pop Detail"];
                XCTAssertTrue([popBtn isKindOfClass:[BasisUIButtonView class]]);
                XCTAssertTrue([popBtn triggerPress]);
                XCTAssertEqual([host tickInstance:inst], 1);
                XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CANVASES), 0);
                XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_NAV_OVERLAYS), 1);
                XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CALLBACKS), homeCallbacks);
                closeBtn = nil;
                popBtn = nil;
                normalTeardowns += 1;
            } else {
                XCTAssertEqual([canvasView dispatchSyncPointerId:1
                                                            kind:BASIS_UI_CANVAS_POINTER_MOVE
                                                           point:CGPointMake(116.0, 60.0)],
                               7);
                abruptTeardowns += 1;
            }

            // Clear local strong view references before disposing host & instance.
            navView = nil;
            vl = nil;
            cardBtn = nil;
            row1In = nil;
            pushBtn = nil;
            openSheet = nil;
            sheetView = nil;
            sheetAct = nil;
            canvasView = nil;

            // Strict cleanliness check: basis_ui_dispose verifies is_clean() && is_strictly_clean()
            // && 0 active views / canvases / nav overlays / callback slots.
            XCTAssertEqual([host disposeInstance:inst], 1, @"round %d dispose not strictly clean", round);
            [CATransaction flush];

            XCTAssertTrue([host isPoolClean], @"round %d text pool not clean", round);
            XCTAssertEqual(host.activeViewCount, 0U, @"round %d active views leaked", round);
            XCTAssertEqual(countBasisNodeViewsInSubtree(stage), 0U, @"round %d subviews leaked", round);
            XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount, @"round %d CoreText CF leak", round);
            XCTAssertEqual(host.textPool->active_count, 0U);
            XCTAssertEqual(host.textPool->violation_count, 0);
            XCTAssertEqual(host.textPool->premature_release_count, 0);
            XCTAssertEqual(host.canvasBackingReleaseCount, host.canvasBackingAllocCount);
            XCTAssertEqual(host.activeCanvasBackingCount, 0);
            XCTAssertEqual(host.reShapeDuringDrawCount, 0);
            XCTAssertEqual([host deinitPool], 0U, @"round %d deinitPool leaked entries", round);
        }
    }

    XCTAssertEqual(normalTeardowns, 100);
    XCTAssertEqual(abruptTeardowns, 100);

    // Wait briefly for UIKit/CoreAnimation to drain weak view references across all 200 rounds.
    NSDate *weakDeadline = [NSDate dateWithTimeIntervalSinceNow:2.0];
    while (weakTrackedViews.allObjects.count > 0U && [weakDeadline timeIntervalSinceNow] > 0.0) {
        @autoreleasepool {
            [CATransaction flush];
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        }
    }
    NSUInteger weakRemaining = weakTrackedViews.allObjects.count;
    double elapsedMs = (CFAbsoluteTimeGetCurrent() - startSec) * 1000.0;
    fprintf(
        stdout,
        "BASIS_UI_IOS_ENDURANCE rounds=200 normal=%" PRId32 " abrupt=%" PRId32
        " weak_remaining=%lu elapsed_ms=%.1f clean=%d\n",
        normalTeardowns,
        abruptTeardowns,
        (unsigned long)weakRemaining,
        elapsedMs,
        (weakRemaining == 0U) ? 1 : 0);
    fflush(stdout);

    XCTAssertEqual(weakRemaining, 0U, @"ARC retain cycle left %lu UIViews alive after 200 rounds", (unsigned long)weakRemaining);
    [stage removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

- (void)testNonButtonBoxPointerEventsTouchAndContainerPassthrough {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window addSubview:stage];
    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:51
                                                 poolStartId:1
                                           rootContainerView:stage];

    uint8_t frame[2048];
    // Negative control: unknown SetBoxStyle flag bit (64) MUST be rejected.
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_BOX);
    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendSetBoxStyleWithFlags(frame + off, 1, 0x2563ebffU, BASIS_UI_A11Y_GROUP, "Bad", 64);
    initDownlinkHeader(frame, (uint32_t)off, 51, 1, 0, 3, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 0);
    XCTAssertEqual(host.activeViewCount, 0U);

    // Frame 1: Stack(1) -> [Box(2, pointer_events=1), Box(3, pointer_events=0 overlapping on top), Button(4, pointer_events=1)]
    off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_STACK);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 3, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 4, BASIS_UI_VIEW_BUTTON);
    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 2, 0);
    off += appendInsertChild(frame + off, 1, 3, 1);
    off += appendInsertChild(frame + off, 1, 4, 2);
    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 300.0, 200.0);
    off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 200.0, 100.0);
    off += appendSetLayoutFrame(frame + off, 3, 0.0, 0.0, 200.0, 100.0);
    off += appendSetLayoutFrame(frame + off, 4, 0.0, 110.0, 200.0, 50.0);
    off += appendSetBoxStyleWithFlags(frame + off, 1, 0U, BASIS_UI_A11Y_GROUP, "RootStack", 0);
    off += appendSetBoxStyleWithFlags(
        frame + off,
        2,
        0x2563ebffU,
        BASIS_UI_A11Y_GROUP,
        "PointerBox",
        BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS);
    off += appendSetBoxStyleWithFlags(frame + off, 3, 0U, BASIS_UI_A11Y_GROUP, "OverlayBox", 0);
    off += appendSetBoxStyleWithFlags(
        frame + off,
        4,
        0x16a34affU,
        BASIS_UI_A11Y_BUTTON,
        "PointerButton",
        BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS);
    initDownlinkHeader(frame, (uint32_t)off, 51, 1, 0, 16, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUINodeView *stack = [host viewForId:1];
    BasisUINodeView *box2 = [host viewForId:2];
    BasisUINodeView *box3 = [host viewForId:3];
    BasisUIButtonView *btn4 = (BasisUIButtonView *)[host viewForId:4];
    XCTAssertNotNil(stack);
    XCTAssertNotNil(box2);
    XCTAssertNotNil(box3);
    XCTAssertNotNil(btn4);
    XCTAssertFalse(stack.pointerEventsEnabled);
    XCTAssertTrue(box2.pointerEventsEnabled);
    XCTAssertFalse(box3.pointerEventsEnabled);
    XCTAssertTrue(btn4.pointerEventsEnabled);

    // Real UIKit hitTest: overlapping non-listening box3 passes through to box2 underneath!
    UIView *hitOverlay = [stack hitTest:CGPointMake(50.0, 40.0) withEvent:nil];
    XCTAssertEqual(hitOverlay, box2);
    UIView *hitBtn = [stack hitTest:CGPointMake(50.0, 130.0) withEvent:nil];
    XCTAssertEqual(hitBtn, btn4);

    // Spy sink to verify exact real UIResponder touchesBegan/Moved/Ended/Cancelled dispatch on non-button box2,
    // zero dispatch on non-listening box3, and single (non-duplicated) dispatch + press on button4.
    BasisUIRecordingHostSink *spy = [[BasisUIRecordingHostSink alloc] init];
    box2.hostSink = spy;
    box3.hostSink = spy;
    btn4.hostSink = spy;

    BasisUIFakeTouch *touchDown = [[BasisUIFakeTouch alloc] initWithPoint:CGPointMake(42.0, 28.0)];
    BasisUIFakeTouch *touchMove = [[BasisUIFakeTouch alloc] initWithPoint:CGPointMake(46.0, 30.0)];
    BasisUIFakeTouch *touchUp = [[BasisUIFakeTouch alloc] initWithPoint:CGPointMake(50.0, 32.0)];

    [box2 touchesBegan:[NSSet setWithObject:(id)touchDown] withEvent:nil];
    [box2 touchesMoved:[NSSet setWithObject:(id)touchMove] withEvent:nil];
    [box2 touchesEnded:[NSSet setWithObject:(id)touchUp] withEvent:nil];
    [box2 touchesBegan:[NSSet setWithObject:(id)touchDown] withEvent:nil];
    [box2 touchesCancelled:[NSSet setWithObject:(id)touchUp] withEvent:nil];

    XCTAssertEqual(spy.pointerEvents.count, 4U);
    XCTAssertEqualObjects(spy.pointerEvents[0], @"2:2:42.00:28.00"); // DOWN on view 2
    XCTAssertEqualObjects(spy.pointerEvents[1], @"2:3:50.00:32.00"); // UP on view 2
    XCTAssertEqualObjects(spy.pointerEvents[2], @"2:2:42.00:28.00"); // DOWN on view 2
    XCTAssertEqualObjects(spy.pointerEvents[3], @"2:4:50.00:32.00"); // CANCEL on view 2
    XCTAssertEqual(spy.pressViewIds.count, 0U);

    // Non-listening box3 must NOT dispatch pointer events on direct touch calls.
    [spy reset];
    [box3 touchesBegan:[NSSet set] withEvent:nil];
    [box3 touchesEnded:[NSSet set] withEvent:nil];
    XCTAssertEqual(spy.pointerEvents.count, 0U);

    // Button4 with pointerEventsEnabled=YES must emit pointer DOWN/UP once each + 1 press (no double dispatch).
    [spy reset];
    [btn4 touchesBegan:[NSSet setWithObject:(id)touchDown] withEvent:nil];
    [btn4 touchesEnded:[NSSet setWithObject:(id)touchUp] withEvent:nil];
    XCTAssertEqual(spy.pointerEvents.count, 2U);
    XCTAssertEqualObjects(spy.pointerEvents[0], @"4:2:42.00:28.00");
    XCTAssertEqualObjects(spy.pointerEvents[1], @"4:3:50.00:32.00");
    XCTAssertEqual(spy.pressViewIds.count, 1U);
    XCTAssertEqualObjects(spy.pressViewIds[0], @(4));

    // Restore host sink before frame 2 toggles pointer_events OFF on box2 -> full passthrough!
    box2.hostSink = host;
    box3.hostSink = host;
    btn4.hostSink = host;
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetBoxStyleWithFlags(frame + off, 2, 0x2563ebffU, BASIS_UI_A11Y_GROUP, "PointerBox", 0);
    initDownlinkHeader(frame, (uint32_t)off, 51, 2, 1, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(box2.pointerEventsEnabled);
    XCTAssertNil([stack hitTest:CGPointMake(50.0, 40.0) withEvent:nil]);

    [host destroyAllViews];
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

- (void)testScrollViewHorizontalAndDisabledAxisLockingAndBoundsClamping {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window addSubview:stage];
    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:52
                                                 poolStartId:1
                                           rootContainerView:stage];

    uint8_t frame[2048];
    // Frame 1: Horizontal-only ScrollView (viewport 300x200, content 1000x800, initial offset (150, 90)).
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_COLUMN);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_SCROLL_VIEW);
    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 2, 0);
    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 300.0, 200.0);
    off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 300.0, 200.0);
    off += appendSetScrollProps(
        frame + off,
        2,
        BASIS_UI_SCROLL_FLAG_APPLY_OFFSET_CORRECTION | BASIS_UI_SCROLL_FLAG_HORIZONTAL_ENABLED,
        1000.0,
        800.0,
        150.0,
        90.0);
    initDownlinkHeader(frame, (uint32_t)off, 52, 1, 0, 7, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUIScrollView *sv = (BasisUIScrollView *)[host viewForId:2];
    XCTAssertNotNil(sv);
    XCTAssertTrue(sv.scrollView.scrollEnabled);
    // Horizontal enabled -> x=150; vertical disabled -> y locked to 0!
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.x, 150.0, 0.01);
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.y, 0.0, 0.01);

    BasisUIRecordingHostSink *spy = [[BasisUIRecordingHostSink alloc] init];
    sv.hostSink = spy;

    // Interactive/programmatic scroll attempts on disabled Y axis must stay locked to 0.
    [sv setScrollOffset:CGPointMake(220.0, 140.0) dragging:YES decelerating:NO];
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.x, 220.0, 0.01);
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.y, 0.0, 0.01);
    XCTAssertEqualObjects(spy.scrollEvents.lastObject, @"2:220.00:0.00");

    // Direct UIScrollView contentOffset mutation beyond bounds clamps to maxX = 1000 - 300 = 700, y = 0.
    sv.scrollView.contentOffset = CGPointMake(9999.0, 333.0);
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.x, 700.0, 0.01);
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.y, 0.0, 0.01);
    XCTAssertEqualObjects(spy.scrollEvents.lastObject, @"2:700.00:0.00");

    // Frame 2: Out-of-bounds SetScrollProps correction clamps X to 700 and locks Y to 0.
    sv.hostSink = host;
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetScrollProps(
        frame + off,
        2,
        BASIS_UI_SCROLL_FLAG_APPLY_OFFSET_CORRECTION | BASIS_UI_SCROLL_FLAG_HORIZONTAL_ENABLED,
        1000.0,
        800.0,
        5000.0,
        400.0);
    initDownlinkHeader(frame, (uint32_t)off, 52, 2, 1, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.x, 700.0, 0.01);
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.y, 0.0, 0.01);

    // Frame 3: Switch to Vertical-only WITHOUT APPLY_OFFSET_CORRECTION -> disabled X locks back to 0!
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetScrollProps(
        frame + off, 2, BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED, 1000.0, 800.0, 0.0, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 52, 3, 2, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.x, 0.0, 0.01);
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.y, 0.0, 0.01);

    sv.hostSink = spy;
    [spy reset];
    [sv setScrollOffset:CGPointMake(250.0, 9999.0) dragging:NO decelerating:NO];
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.x, 0.0, 0.01);
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.y, 600.0, 0.01);
    XCTAssertEqualObjects(spy.scrollEvents.lastObject, @"2:0.00:600.00");

    // Frame 4: Both axes enabled -> both X and Y scroll freely within [0, max].
    sv.hostSink = host;
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetScrollProps(
        frame + off,
        2,
        BASIS_UI_SCROLL_FLAG_HORIZONTAL_ENABLED | BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED,
        1000.0,
        800.0,
        0.0,
        0.0);
    initDownlinkHeader(frame, (uint32_t)off, 52, 4, 3, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    [sv setScrollOffset:CGPointMake(250.0, 180.0) dragging:NO decelerating:NO];
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.x, 250.0, 0.01);
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.y, 180.0, 0.01);

    // Frame 5: Both axes disabled -> scrollEnabled == NO and both axes locked to 0.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetScrollProps(frame + off, 2, 0, 1000.0, 800.0, 0.0, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 52, 5, 4, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(sv.scrollView.scrollEnabled);
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.x, 0.0, 0.01);
    XCTAssertEqualWithAccuracy(sv.scrollView.bounds.origin.y, 0.0, 0.01);

    [host destroyAllViews];
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

- (void)testFocusFailureAndFullSyncCorrectionUnpinsVirtualListRow {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    // Part A: Real MoonBit list_editor_golden_root end-to-end:
    // Focus row 1 -> scroll offscreen (pinned=1) -> reconnectInstance (FLAG_FULL_SYNC on detached stage2
    // so becomeFirstResponder fails cleanly without host1 resign callbacks)
    // -> host2 emits TextInputFocus(false) correction -> next tick unpins row (pinned=0)!
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_LIST_EDITOR_GOLDEN), 1);
    UIView *stage1 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window addSubview:stage1];
    BasisUIHost *host1 = [[BasisUIHost alloc] initWithHostGen:1
                                                  poolStartId:1
                                            rootContainerView:stage1];
    host1.deterministicMeasure = YES;

    int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);
    host1.activeInstance = inst;
    XCTAssertEqual([host1 tickInstance:inst], 1);

    BasisUIScrollView *vl = (BasisUIScrollView *)[host1 viewWithAccessibilityLabel:@"Main Virtual List"];
    BasisUITextFieldView *inp1 = (BasisUITextFieldView *)[host1 viewWithAccessibilityLabel:@"Input 1"];
    XCTAssertNotNil(vl);
    XCTAssertNotNil(inp1);
    XCTAssertTrue([inp1.textField becomeFirstResponder]);
    [host1 synchronizeDirtyInputsForInstance:inst];
    XCTAssertEqual([host1 tickInstance:inst], 1);

    // Scroll far away -> Row 1 stays pinned while focused.
    [vl setScrollOffset:CGPointMake(0.0, 2000.0) dragging:YES decelerating:NO];
    XCTAssertEqual([host1 tickInstance:inst], 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS), 1);

    // Reconnect to hostGen=2 on a detached stage2 (stage2.window == nil):
    // host1.destroyAllViews detaches before removing so MoonBit keeps ti.focused=true & pinned=1.
    XCTAssertEqual([host1 reconnectInstance:inst
                                 newHostGen:2
                                       size:CGSizeMake(390.0, 600.0)
                                      scale:2.0
                                   darkMode:NO
                                   safeArea:UIEdgeInsetsZero],
                   1);
    XCTAssertTrue([host1 isPoolClean]);
    XCTAssertEqual([host1 deinitPool], 0U);
    [stage1 removeFromSuperview];
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS), 1);

    UIView *stage2 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    XCTAssertNil(stage2.window);
    BasisUIHost *host2 = [[BasisUIHost alloc] initWithHostGen:2
                                                  poolStartId:5000
                                            rootContainerView:stage2];
    host2.deterministicMeasure = YES;
    host2.activeInstance = inst;

    // Manual tick mode: FLAG_FULL_SYNC runs on detached stage2, becomeFirstResponder fails ->
    // focusCorrectionCount == 1 & TextInputFocus(false) enqueued.
    XCTAssertEqual([host2 tickInstance:inst], 1);
    BasisUITextFieldView *inp1After =
        (BasisUITextFieldView *)[host2 viewWithAccessibilityLabel:@"Input 1"];
    XCTAssertNotNil(inp1After);
    XCTAssertFalse(inp1After.textField.isFirstResponder);
    XCTAssertEqual(inp1After.focusCorrectionCount, 1U);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS), 1);

    // Next tick consumes the enqueued TextInputFocus(false) -> pinned rows drops to 0!
    XCTAssertEqual([host2 tickInstance:inst], 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS), 0);

    // Verify N-01 autoFlushInteractiveEvents live-host path: attach stage2, scroll back, focus Input 1,
    // scroll offscreen to pin, reconnect to detached stage3 with autoFlushInteractiveEvents=YES,
    // pump main runloop -> scheduledAutoFlush automatically unpins row!
    [window addSubview:stage2];
    BasisUIScrollView *vl2 = (BasisUIScrollView *)[host2 viewWithAccessibilityLabel:@"Main Virtual List"];
    XCTAssertNotNil(vl2);
    [vl2 setScrollOffset:CGPointMake(0.0, 0.0) dragging:NO decelerating:NO];
    XCTAssertEqual([host2 tickInstance:inst], 1);
    BasisUITextFieldView *inp1Again = (BasisUITextFieldView *)[host2 viewWithAccessibilityLabel:@"Input 1"];
    XCTAssertNotNil(inp1Again);
    XCTAssertTrue([inp1Again.textField becomeFirstResponder]);
    [host2 synchronizeDirtyInputsForInstance:inst];
    XCTAssertEqual([host2 tickInstance:inst], 1);
    [vl2 setScrollOffset:CGPointMake(0.0, 2000.0) dragging:YES decelerating:NO];
    XCTAssertEqual([host2 tickInstance:inst], 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS), 1);

    XCTAssertEqual([host2 reconnectInstance:inst
                                 newHostGen:3
                                       size:CGSizeMake(390.0, 600.0)
                                      scale:2.0
                                   darkMode:NO
                                   safeArea:UIEdgeInsetsZero],
                   1);
    XCTAssertTrue([host2 isPoolClean]);
    XCTAssertEqual([host2 deinitPool], 0U);
    [stage2 removeFromSuperview];

    UIView *stage3 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    BasisUIHost *host3 = [[BasisUIHost alloc] initWithHostGen:3
                                                  poolStartId:9000
                                            rootContainerView:stage3];
    host3.deterministicMeasure = YES;
    host3.activeInstance = inst;
    host3.autoFlushInteractiveEvents = YES;
    XCTAssertEqual([host3 tickInstance:inst], 1);

    // Pump main runloop briefly so scheduledAutoFlush runs tickInstance automatically!
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1.0];
    while (basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS) != 0 &&
           [[NSDate date] compare:deadline] == NSOrderedAscending) {
        [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode
                              beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    }
    host3.autoFlushInteractiveEvents = NO;
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS), 0);

    XCTAssertEqual([host3 disposeInstance:inst], 1);
    XCTAssertTrue([host3 isPoolClean]);
    XCTAssertEqual([host3 deinitPool], 0U);
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);

    // Part B: Non-editable wantFocused=YES emits correction; isolated subtree NEVER emits correction.
    UIView *stageB = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window addSubview:stageB];
    BasisUIHost *hostB = [[BasisUIHost alloc] initWithHostGen:53
                                                  poolStartId:1
                                            rootContainerView:stageB];
    uint8_t frame[2048];
    // Frame 1: Non-isolated, editable=NO, wantFocused=YES -> becomeFirstResponder fails -> focusCorrectionCount=1.
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_STACK);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 3, BASIS_UI_VIEW_TEXT_FIELD);
    off += appendCreateView(frame + off, 4, BASIS_UI_VIEW_BOTTOM_SHEET);
    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 2, 0);
    off += appendInsertChild(frame + off, 2, 3, 0);
    off += appendInsertChild(frame + off, 1, 4, 1);
    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 3, 12.0, 20.0, 360.0, 36.0);
    off += appendSetLayoutFrame(frame + off, 4, 0.0, 300.0, 390.0, 300.0);
    off += appendSetTextInputPropsASCII(
        frame + off,
        3,
        0,
        0,
        0,
        -1,
        -1,
        BASIS_UI_TEXT_INPUT_FLAG_FOCUSED | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION,
        BASIS_UI_AUTOFILL_NONE,
        "locked",
        "Disabled");
    off += appendSetNavOverlayProps(frame + off, 4, 0, 0, 0, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 53, 1, 0, 14, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([hostB submitFrameBytes:frame length:(int32_t)off], 1);
    BasisUITextFieldView *tfNonIso = (BasisUITextFieldView *)[hostB viewForId:3];
    XCTAssertNotNil(tfNonIso);
    XCTAssertFalse(tfNonIso.textField.isFirstResponder);
    XCTAssertEqual(tfNonIso.focusCorrectionCount, 1U);

    // Frame 2 (FULL_SYNC): Same non-editable TextField(3) with wantFocused=YES, BUT BottomSheet(4)
    // opens & isolates Box(2) in the SAME frame -> MUST NOT emit focus correction, preserves focused=YES!
    off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_STACK);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 3, BASIS_UI_VIEW_TEXT_FIELD);
    off += appendCreateView(frame + off, 4, BASIS_UI_VIEW_BOTTOM_SHEET);
    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 2, 0);
    off += appendInsertChild(frame + off, 2, 3, 0);
    off += appendInsertChild(frame + off, 1, 4, 1);
    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 3, 12.0, 20.0, 360.0, 36.0);
    off += appendSetLayoutFrame(frame + off, 4, 0.0, 300.0, 390.0, 300.0);
    off += appendSetTextInputPropsASCII(
        frame + off,
        3,
        0,
        0,
        0,
        -1,
        -1,
        BASIS_UI_TEXT_INPUT_FLAG_FOCUSED | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION,
        BASIS_UI_AUTOFILL_NONE,
        "locked",
        "Disabled");
    off += appendSetNavOverlayProps(
        frame + off,
        4,
        0,
        0,
        BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN,
        0.0);
    initDownlinkHeader(frame, (uint32_t)off, 53, 2, 0, 14, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([hostB submitFrameBytes:frame length:(int32_t)off], 1);
    BasisUITextFieldView *tfIso = (BasisUITextFieldView *)[hostB viewForId:3];
    XCTAssertNotNil(tfIso);
    XCTAssertEqual(tfIso.focusCorrectionCount, 0U);
    XCTAssertTrue([tfIso captureLiveSnapshot].focused);

    [hostB destroyAllViews];
    XCTAssertEqual([hostB deinitPool], 0U);
    [stageB removeFromSuperview];
}

- (void)testMultilineTextFieldVisiblePlaceholderLabel {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window addSubview:stage];
    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:54
                                                 poolStartId:1
                                           rootContainerView:stage];

    uint8_t frame[2048];
    // Frame 1: Empty multiline field with placeholder "Enter bio..." at fontSize=15.0.
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_COLUMN);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_MULTILINE_TEXT_FIELD);
    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 2, 0);
    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 2, 10.0, 20.0, 320.0, 120.0);
    off += appendSetTextInputPropsASCIIWithFontSize(
        frame + off,
        2,
        0,
        0,
        0,
        -1,
        -1,
        BASIS_UI_TEXT_INPUT_FLAG_MULTILINE | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
            BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
        BASIS_UI_AUTOFILL_NONE,
        15.0,
        "",
        "Enter bio...");
    initDownlinkHeader(frame, (uint32_t)off, 54, 1, 0, 7, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUIMultilineTextFieldView *ml = (BasisUIMultilineTextFieldView *)[host viewForId:2];
    XCTAssertNotNil(ml);
    XCTAssertNotNil(ml.placeholderLabel);
    XCTAssertEqual(ml.placeholderLabel.superview, ml);
    XCTAssertFalse(ml.placeholderLabel.hidden);
    XCTAssertEqualObjects(ml.placeholderLabel.text, @"Enter bio...");
    XCTAssertEqualWithAccuracy(ml.placeholderLabel.font.pointSize, 15.0, 0.01);
    XCTAssertEqualWithAccuracy(ml.placeholderLabel.font.pointSize, ml.textView.font.pointSize, 0.01);
    CGFloat expectedLeft = ml.textView.textContainerInset.left + ml.textView.textContainer.lineFragmentPadding;
    CGFloat expectedRight = ml.textView.textContainerInset.right + ml.textView.textContainer.lineFragmentPadding;
    XCTAssertEqualWithAccuracy(ml.placeholderLabel.frame.origin.x, expectedLeft, 0.01);
    XCTAssertEqualWithAccuracy(ml.placeholderLabel.frame.origin.y, ml.textView.textContainerInset.top, 0.01);
    XCTAssertEqualWithAccuracy(ml.placeholderLabel.frame.size.width, 320.0 - expectedLeft - expectedRight, 0.01);
    XCTAssertGreaterThan(ml.placeholderLabel.frame.size.height, 0.0);

    // User input hides placeholder; clearing text reveals it again.
    XCTAssertTrue([ml.textView becomeFirstResponder]);
    [ml.textView insertText:@"Hello"];
    XCTAssertTrue(ml.placeholderLabel.hidden);
    [ml.textView setText:@""];
    XCTAssertFalse(ml.placeholderLabel.hidden);

    // Programmatic downlink write with non-empty text hides placeholder.
    (void)[ml synchronizeDirtyState];
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetTextInputPropsASCIIWithFontSize(
        frame + off,
        2,
        ml.localVersion + 1,
        6,
        6,
        -1,
        -1,
        BASIS_UI_TEXT_INPUT_FLAG_MULTILINE | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
            BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
        BASIS_UI_AUTOFILL_NONE,
        15.0,
        "Server",
        "Enter bio...");
    initDownlinkHeader(frame, (uint32_t)off, 54, 2, 1, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertTrue(ml.placeholderLabel.hidden);

    // Programmatic clear + placeholder text update + scaled fontSize (e.g. fontScale=1.5 -> 22.5pt).
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetTextInputPropsASCIIWithFontSize(
        frame + off,
        2,
        ml.localVersion + 2,
        0,
        0,
        -1,
        -1,
        BASIS_UI_TEXT_INPUT_FLAG_MULTILINE | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
            BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
        BASIS_UI_AUTOFILL_NONE,
        22.5,
        "",
        "Updated bio...");
    initDownlinkHeader(frame, (uint32_t)off, 54, 3, 2, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(ml.placeholderLabel.hidden);
    XCTAssertEqualObjects(ml.placeholderLabel.text, @"Updated bio...");
    XCTAssertEqualWithAccuracy(ml.placeholderLabel.font.pointSize, 22.5, 0.01);
    XCTAssertEqualWithAccuracy(ml.textView.font.pointSize, 22.5, 0.01);

    // Empty placeholder text stays hidden even when text is empty.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetTextInputPropsASCIIWithFontSize(
        frame + off,
        2,
        ml.localVersion + 3,
        0,
        0,
        -1,
        -1,
        BASIS_UI_TEXT_INPUT_FLAG_MULTILINE | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
            BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
        BASIS_UI_AUTOFILL_NONE,
        22.5,
        "",
        "");
    initDownlinkHeader(frame, (uint32_t)off, 54, 4, 3, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertTrue(ml.placeholderLabel.hidden);

    [host destroyAllViews];
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

- (void)testA11yIsolationBlocksTouchAndReleasesActiveFirstResponderWithFocusRestore {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window.rootViewController.view addSubview:stage];
    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:61
                                                 poolStartId:1
                                           rootContainerView:stage];

    uint8_t frame[2048];
    // Part A: BottomSheet isolation blocks touch hits & resigns active UITextField firstResponder
    // while preserving logical saved focus + selection, then restores on close with RESTORE_FOCUS.
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_STACK);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 3, BASIS_UI_VIEW_TEXT_FIELD);
    off += appendCreateView(frame + off, 4, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 5, BASIS_UI_VIEW_BOTTOM_SHEET);
    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 2, 0);
    off += appendInsertChild(frame + off, 2, 3, 0);
    off += appendInsertChild(frame + off, 2, 4, 1);
    off += appendInsertChild(frame + off, 1, 5, 1);
    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 3, 12.0, 20.0, 360.0, 36.0);
    off += appendSetLayoutFrame(frame + off, 4, 12.0, 80.0, 200.0, 50.0);
    off += appendSetLayoutFrame(frame + off, 5, 0.0, 300.0, 390.0, 300.0);
    off += appendSetBoxStyleWithFlags(
        frame + off,
        4,
        0x3b82f6ffU,
        BASIS_UI_A11Y_GROUP,
        "BG Pointer Box",
        BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS);
    off += appendSetTextInputPropsASCII(
        frame + off,
        3,
        0,
        1,
        4,
        -1,
        -1,
        BASIS_UI_TEXT_INPUT_FLAG_FOCUSED | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
            BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
        BASIS_UI_AUTOFILL_NONE,
        "hello",
        "Type");
    off += appendSetNavOverlayProps(frame + off, 5, 0, 0, 0, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 61, 1, 0, 18, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUINodeView *bgBox = [host viewForId:2];
    BasisUITextFieldView *tf = (BasisUITextFieldView *)[host viewForId:3];
    BasisUINodeView *ptrBox = [host viewForId:4];
    BasisUIBottomSheetView *sheet = (BasisUIBottomSheetView *)[host viewForId:5];
    XCTAssertNotNil(bgBox);
    XCTAssertNotNil(tf);
    XCTAssertNotNil(ptrBox);
    XCTAssertNotNil(sheet);

    XCTAssertFalse(bgBox.a11yIsolated);
    XCTAssertTrue(bgBox.userInteractionEnabled);
    XCTAssertFalse(sheet.userInteractionEnabled);
    XCTAssertEqual([stage hitTest:CGPointMake(50.0, 100.0) withEvent:nil], ptrBox);
    XCTAssertTrue(tf.textField.isFirstResponder);
    BasisUITextInputSnapshot *preIsoSnap = [tf captureLiveSnapshot];
    XCTAssertTrue(preIsoSnap.focused);
    XCTAssertEqual(preIsoSnap.selStart, 1);
    XCTAssertEqual(preIsoSnap.selEnd, 4);

    // Frame 2: Open BottomSheet with MODAL_A11Y_ISOLATE -> background touch blocked & firstResponder resigned.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(
        frame + off,
        5,
        0,
        0,
        BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN,
        0.0);
    initDownlinkHeader(frame, (uint32_t)off, 61, 2, 1, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    XCTAssertTrue(bgBox.a11yIsolated);
    XCTAssertTrue(bgBox.accessibilityElementsHidden);
    XCTAssertFalse(bgBox.userInteractionEnabled);
    XCTAssertNil([bgBox hitTest:CGPointMake(50.0, 100.0) withEvent:nil]);
    XCTAssertEqual([stage hitTest:CGPointMake(50.0, 100.0) withEvent:nil], stage);
    XCTAssertTrue(sheet.userInteractionEnabled);
    XCTAssertEqual([stage hitTest:CGPointMake(50.0, 400.0) withEvent:nil], sheet);
    XCTAssertFalse(tf.textField.isFirstResponder);
    BasisUITextInputSnapshot *isoSnap = [tf captureLiveSnapshot];
    XCTAssertTrue(isoSnap.focused);
    XCTAssertEqual(isoSnap.selStart, 1);
    XCTAssertEqual(isoSnap.selEnd, 4);

    // Frame 3: Close BottomSheet with RESTORE_FOCUS -> touch & firstResponder + selection restored,
    // closed BottomSheet returns to userInteractionEnabled = NO.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(
        frame + off, 5, 0, 0, BASIS_UI_NAV_FLAG_RESTORE_FOCUS, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 61, 3, 2, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    XCTAssertFalse(bgBox.a11yIsolated);
    XCTAssertTrue(bgBox.userInteractionEnabled);
    XCTAssertFalse(sheet.userInteractionEnabled);
    XCTAssertEqual([stage hitTest:CGPointMake(50.0, 100.0) withEvent:nil], ptrBox);
    XCTAssertTrue(tf.textField.isFirstResponder);
    BasisUITextInputSnapshot *postSnap = [tf captureLiveSnapshot];
    XCTAssertTrue(postSnap.focused);
    XCTAssertEqual(postSnap.selStart, 1);
    XCTAssertEqual(postSnap.selEnd, 4);

    // Part B: NavigationStack pushing page 2 isolates page 1 (blocks touch & resigns firstResponder),
    // popping back with RESTORE_FOCUS restores page 1 touch & firstResponder.
    off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 20, BASIS_UI_VIEW_NAVIGATION_STACK);
    off += appendCreateView(frame + off, 21, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 22, BASIS_UI_VIEW_TEXT_FIELD);
    off += appendCreateView(frame + off, 23, BASIS_UI_VIEW_BOX);
    off += appendInsertChild(frame + off, 0, 20, 0);
    off += appendInsertChild(frame + off, 20, 21, 0);
    off += appendInsertChild(frame + off, 21, 22, 0);
    off += appendSetLayoutFrame(frame + off, 20, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 21, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 22, 12.0, 20.0, 360.0, 36.0);
    off += appendSetLayoutFrame(frame + off, 23, 0.0, 0.0, 390.0, 600.0);
    off += appendSetTextInputPropsASCII(
        frame + off,
        22,
        0,
        2,
        5,
        -1,
        -1,
        BASIS_UI_TEXT_INPUT_FLAG_FOCUSED | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
            BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
        BASIS_UI_AUTOFILL_NONE,
        "world",
        "Nav");
    off += appendSetNavOverlayProps(
        frame + off, 20, 21, 0, BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 61, 4, 0, 13, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUINodeView *page1 = [host viewForId:21];
    BasisUITextFieldView *navTf = (BasisUITextFieldView *)[host viewForId:22];
    XCTAssertFalse(page1.a11yIsolated);
    XCTAssertTrue(page1.userInteractionEnabled);
    XCTAssertTrue(navTf.textField.isFirstResponder);

    // Push page 2 (active = 23): page 1 isolated -> userInteractionEnabled = NO & firstResponder resigned.
    off = BASIS_UI_HEADER_BYTES;
    off += appendInsertChild(frame + off, 20, 23, 1);
    off += appendSetNavOverlayProps(
        frame + off, 20, 23, 0, BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 61, 5, 4, 2, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertTrue(page1.a11yIsolated);
    XCTAssertFalse(page1.userInteractionEnabled);
    XCTAssertFalse(navTf.textField.isFirstResponder);
    XCTAssertTrue([navTf captureLiveSnapshot].focused);

    // Pop page 2 (active = 21, RESTORE_FOCUS): page 1 restored & firstResponder regained.
    off = BASIS_UI_HEADER_BYTES;
    off += appendRemoveChild(frame + off, 20, 23);
    off += appendSetNavOverlayProps(
        frame + off,
        20,
        21,
        0,
        BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_RESTORE_FOCUS,
        0.0);
    initDownlinkHeader(frame, (uint32_t)off, 61, 6, 5, 2, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(page1.a11yIsolated);
    XCTAssertTrue(page1.userInteractionEnabled);
    XCTAssertTrue(navTf.textField.isFirstResponder);

    [host destroyAllViews];
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

- (void)testMultiBottomSheetAggregateIsolationDynamicInsertReorderAndAllSiblingsFocusRestore {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window.rootViewController.view addSubview:stage];
    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:62
                                                 poolStartId:1
                                           rootContainerView:stage];

    uint8_t frame[2048];
    // Stack(1) -> [BranchA(2, lower viewId, no input), BranchB(5, higher viewId -> TextField(6)),
    //              Sheet1(10), Sheet2(11)]
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_STACK);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 5, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 6, BASIS_UI_VIEW_TEXT_FIELD);
    off += appendCreateView(frame + off, 10, BASIS_UI_VIEW_BOTTOM_SHEET);
    off += appendCreateView(frame + off, 11, BASIS_UI_VIEW_BOTTOM_SHEET);
    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 2, 0);
    off += appendInsertChild(frame + off, 1, 5, 1);
    off += appendInsertChild(frame + off, 5, 6, 0);
    off += appendInsertChild(frame + off, 1, 10, 2);
    off += appendInsertChild(frame + off, 1, 11, 3);
    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 390.0, 100.0);
    off += appendSetLayoutFrame(frame + off, 5, 0.0, 100.0, 390.0, 100.0);
    off += appendSetLayoutFrame(frame + off, 6, 12.0, 12.0, 360.0, 36.0);
    off += appendSetLayoutFrame(frame + off, 10, 0.0, 300.0, 390.0, 300.0);
    off += appendSetLayoutFrame(frame + off, 11, 0.0, 360.0, 390.0, 240.0);
    off += appendSetTextInputPropsASCII(
        frame + off,
        6,
        0,
        0,
        3,
        -1,
        -1,
        BASIS_UI_TEXT_INPUT_FLAG_FOCUSED | BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
            BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
        BASIS_UI_AUTOFILL_NONE,
        "abc",
        "Sibling B");
    off += appendSetNavOverlayProps(frame + off, 10, 0, 0, 0, 0.0);
    off += appendSetNavOverlayProps(frame + off, 11, 0, 0, 0, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 62, 1, 0, 21, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUINodeView *branchA = [host viewForId:2];
    BasisUINodeView *branchB = [host viewForId:5];
    BasisUITextFieldView *tfB = (BasisUITextFieldView *)[host viewForId:6];
    BasisUIBottomSheetView *sheet1 = (BasisUIBottomSheetView *)[host viewForId:10];
    BasisUIBottomSheetView *sheet2 = (BasisUIBottomSheetView *)[host viewForId:11];
    XCTAssertTrue(tfB.textField.isFirstResponder);
    XCTAssertFalse(branchA.a11yIsolated);
    XCTAssertFalse(branchB.a11yIsolated);

    // Frame 2: Open Sheet1 -> isolates BranchA, BranchB, closed Sheet2; resigns tfB firstResponder.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(
        frame + off,
        10,
        0,
        0,
        BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN,
        0.0);
    initDownlinkHeader(frame, (uint32_t)off, 62, 2, 1, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    XCTAssertTrue(branchA.a11yIsolated);
    XCTAssertTrue(branchB.a11yIsolated);
    XCTAssertFalse(sheet1.a11yIsolated);
    XCTAssertTrue(sheet1.userInteractionEnabled);
    XCTAssertTrue(sheet2.a11yIsolated);
    XCTAssertFalse(sheet2.userInteractionEnabled);
    XCTAssertFalse(tfB.textField.isFirstResponder);
    XCTAssertTrue([tfB captureLiveSnapshot].focused);

    // Frame 3: Dynamic InsertChild BranchC(7) while Sheet1 is open -> immediately isolated!
    off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 7, BASIS_UI_VIEW_BOX);
    off += appendInsertChild(frame + off, 1, 7, 2);
    off += appendSetLayoutFrame(frame + off, 7, 0.0, 200.0, 390.0, 60.0);
    initDownlinkHeader(frame, (uint32_t)off, 62, 3, 2, 3, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUINodeView *branchC = [host viewForId:7];
    XCTAssertNotNil(branchC);
    XCTAssertTrue(branchC.a11yIsolated);
    XCTAssertFalse(branchC.userInteractionEnabled);

    // Frame 4: Dynamic ReorderChildren swaps in BranchD(8) and detaches BranchC(7) while Sheet1 open.
    off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 8, BASIS_UI_VIEW_BOX);
    const int32_t reorderedIds[5] = {2, 5, 8, 10, 11};
    off += appendReorderChildren(frame + off, 1, reorderedIds, 5);
    off += appendSetLayoutFrame(frame + off, 8, 0.0, 200.0, 390.0, 60.0);
    initDownlinkHeader(frame, (uint32_t)off, 62, 4, 3, 3, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUINodeView *branchD = [host viewForId:8];
    XCTAssertNotNil(branchD);
    XCTAssertTrue(branchD.a11yIsolated);
    XCTAssertFalse(branchD.userInteractionEnabled);
    XCTAssertFalse(branchC.a11yIsolated);

    // Frame 5: Open Sheet2 too -> both sheets interactive, all non-sheet siblings stay isolated.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(
        frame + off,
        11,
        0,
        0,
        BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN,
        0.0);
    initDownlinkHeader(frame, (uint32_t)off, 62, 5, 4, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    XCTAssertFalse(sheet1.a11yIsolated);
    XCTAssertFalse(sheet2.a11yIsolated);
    XCTAssertTrue(sheet1.userInteractionEnabled);
    XCTAssertTrue(sheet2.userInteractionEnabled);
    XCTAssertTrue(branchA.a11yIsolated);
    XCTAssertTrue(branchB.a11yIsolated);
    XCTAssertTrue(branchD.a11yIsolated);

    // Frame 6: Close Sheet1 with RESTORE_FOCUS while Sheet2 stays open -> siblings MUST stay isolated
    // and tfB MUST NOT prematurely regain focus.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(
        frame + off, 10, 0, 0, BASIS_UI_NAV_FLAG_RESTORE_FOCUS, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 62, 6, 5, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    XCTAssertTrue(sheet1.a11yIsolated);
    XCTAssertFalse(sheet1.userInteractionEnabled);
    XCTAssertFalse(sheet2.a11yIsolated);
    XCTAssertTrue(branchA.a11yIsolated);
    XCTAssertTrue(branchB.a11yIsolated);
    XCTAssertTrue(branchD.a11yIsolated);
    XCTAssertFalse(tfB.textField.isFirstResponder);

    // Frame 7: Close last open Sheet2 with RESTORE_FOCUS -> ALL siblings unisolated, closed sheets
    // keep userInteractionEnabled=NO, and HIGHER-viewId BranchB(5) restores tfB firstResponder!
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(
        frame + off, 11, 0, 0, BASIS_UI_NAV_FLAG_RESTORE_FOCUS, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 62, 7, 6, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    XCTAssertFalse(branchA.a11yIsolated);
    XCTAssertFalse(branchB.a11yIsolated);
    XCTAssertFalse(branchD.a11yIsolated);
    XCTAssertFalse(sheet1.a11yIsolated);
    XCTAssertFalse(sheet2.a11yIsolated);
    XCTAssertTrue(branchA.userInteractionEnabled);
    XCTAssertTrue(branchB.userInteractionEnabled);
    XCTAssertTrue(branchD.userInteractionEnabled);
    XCTAssertFalse(sheet1.userInteractionEnabled);
    XCTAssertFalse(sheet2.userInteractionEnabled);
    XCTAssertTrue(tfB.textField.isFirstResponder);

    // Frame 8 & 9: Open Sheet1 then DestroyView(10) directly -> siblings immediately unisolated.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(
        frame + off,
        10,
        0,
        0,
        BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN,
        0.0);
    initDownlinkHeader(frame, (uint32_t)off, 62, 8, 7, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertTrue(branchA.a11yIsolated);
    XCTAssertTrue(branchB.a11yIsolated);

    off = BASIS_UI_HEADER_BYTES;
    off += appendDestroyView(frame + off, 10);
    initDownlinkHeader(frame, (uint32_t)off, 62, 9, 8, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(branchA.a11yIsolated);
    XCTAssertFalse(branchB.a11yIsolated);
    XCTAssertFalse(branchD.a11yIsolated);

    [host destroyAllViews];
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

- (void)testReconnectExtPreservesKeyboardInsetAndFontScale {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage1 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window.rootViewController.view addSubview:stage1];
    BasisUIHost *host1 = [[BasisUIHost alloc] initWithHostGen:1
                                                  poolStartId:1
                                            rootContainerView:stage1];
    host1.deterministicMeasure = NO;

    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_NAV_CANVAS_GOLDEN), 1);
    int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);
    host1.activeInstance = inst;
    XCTAssertEqual([host1 tickInstance:inst], 1);
    BasisUITextView *header1 = (BasisUITextView *)[host1 viewWithAccessibilityLabel:@"Env Status Bar"];
    XCTAssertNotNil(header1);
    XCTAssertTrue([header1.renderedText containsString:@"FS:1.0"]);
    XCTAssertTrue([header1.renderedText containsString:@"KB:0"]);
    double font1 = header1.fontSize;
    double h1 = (double)header1.frame.size.height;

    // Reconnect via basis_ui_reconnect_ext with keyboardInset=140.0 and fontScale=1.5!
    XCTAssertEqual(
        [host1 reconnectInstanceExt:inst
                         newHostGen:2
                               size:CGSizeMake(390.0, 600.0)
                              scale:2.0
                           darkMode:YES
                           safeArea:UIEdgeInsetsMake(20.0, 0.0, 16.0, 0.0)
                      keyboardInset:140.0
                          fontScale:1.5],
        1);
    XCTAssertTrue([host1 isPoolClean]);
    XCTAssertEqual([host1 deinitPool], 0U);
    [stage1 removeFromSuperview];

    UIView *stage2 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window.rootViewController.view addSubview:stage2];
    BasisUIHost *host2 = [[BasisUIHost alloc] initWithHostGen:2
                                                  poolStartId:4000
                                            rootContainerView:stage2];
    host2.deterministicMeasure = NO;
    host2.activeInstance = inst;
    XCTAssertEqual([host2 tickInstance:inst], 1);

    BasisUITextView *header2 = (BasisUITextView *)[host2 viewWithAccessibilityLabel:@"Env Status Bar"];
    XCTAssertNotNil(header2);
    XCTAssertTrue([header2.renderedText containsString:@"Env:Dark"]);
    XCTAssertTrue([header2.renderedText containsString:@"FS:1.5"]);
    XCTAssertTrue([header2.renderedText containsString:@"KB:140"]);
    XCTAssertTrue([header2.renderedText containsString:@"SA:20/16"]);
    XCTAssertGreaterThan(header2.fontSize, font1);
    XCTAssertGreaterThan((double)header2.frame.size.height, h1);

    XCTAssertEqual([host2 disposeInstance:inst], 1);
    XCTAssertTrue([host2 isPoolClean]);
    XCTAssertEqual([host2 deinitPool], 0U);
    [stage2 removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

- (void)testCanvasTouchAutoFlushRedrawsWithoutManualTick {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 700.0)];
    [window.rootViewController.view addSubview:stage];

    __weak BasisUICanvasView *weakCanvas = nil;
    @autoreleasepool {
        BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:61
                                                     poolStartId:1
                                               rootContainerView:stage];
        host.deterministicMeasure = NO;
        host.enableSystemHaptics = NO;

        XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_ENDURANCE_COMPOSITE), 1);
        int32_t inst = basis_ui_mount(61, 390.0, 700.0, 2.0, 0, 20.0, 0.0, 16.0, 0.0);
        XCTAssertGreaterThan(inst, 0);
        host.activeInstance = inst;
        XCTAssertEqual([host tickInstance:inst], 1);

        BasisUIButtonView *pushBtn =
            (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Endurance Push Detail"];
        XCTAssertTrue([pushBtn isKindOfClass:[BasisUIButtonView class]]);
        XCTAssertTrue([pushBtn triggerPress]);
        XCTAssertEqual([host tickInstance:inst], 1);

        BasisUICanvasView *canvasView =
            (BasisUICanvasView *)[host viewWithAccessibilityLabel:@"Endurance Canvas"];
        BasisUITextView *detailHeader =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"Endurance Detail Header"];
        XCTAssertTrue([canvasView isKindOfClass:[BasisUICanvasView class]]);
        XCTAssertTrue([detailHeader isKindOfClass:[BasisUITextView class]]);
        XCTAssertTrue(canvasView.hasBacking);
        weakCanvas = canvasView;

        // Baseline before touch drag: bar1 occupies x=20..64, y=36..92 (blue 0x2563ebff), Drag:0.
        XCTAssertEqual([canvasView sampleLogicalRGBAWithX:40.0 y:60.0], 0x2563ebffU);
        XCTAssertEqual([canvasView sampleLogicalRGBAWithX:96.0 y:60.0], 0x00000000U);
        XCTAssertTrue([detailHeader.renderedText containsString:@"Drag:0"]);

        // Enable autoFlushInteractiveEvents and drive real UIKit UITouch callbacks WITHOUT manual tickInstance.
        host.autoFlushInteractiveEvents = YES;
        int32_t framesBefore = host.acceptedFrames;
        int32_t canvasFramesBefore = canvasView.canvasFrameCount;

        BasisUIRealTouch *touch = [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(40.0, 60.0)];
        XCTAssertTrue([touch isKindOfClass:[UITouch class]]);
        NSSet<UITouch *> *touchSet = [NSSet setWithObject:touch];
        [canvasView touchesBegan:touchSet withEvent:nil];
        touch.basisPoint = CGPointMake(72.0, 60.0);
        [canvasView touchesMoved:touchSet withEvent:nil];
        touch.basisPoint = CGPointMake(96.0, 60.0);
        [canvasView touchesMoved:touchSet withEvent:nil];
        [canvasView touchesEnded:touchSet withEvent:nil];

        // Drain main RunLoop only — NO manual [host tickInstance:inst] call!
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);

        XCTAssertEqual(host.acceptedFrames, framesBefore + 1);
        XCTAssertEqual(canvasView.canvasFrameCount, canvasFramesBefore + 1);
        XCTAssertEqual([canvasView sampleLogicalRGBAWithX:40.0 y:60.0], 0x00000000U);
        XCTAssertEqual([canvasView sampleLogicalRGBAWithX:96.0 y:60.0], 0x2563ebffU);
        XCTAssertTrue([detailHeader.renderedText containsString:@"Drag:2"]);

        // With autoFlushInteractiveEvents=NO (golden replay mode), touch drag must NOT auto-flush.
        host.autoFlushInteractiveEvents = NO;
        int32_t framesBeforeManual = host.acceptedFrames;
        BasisUIRealTouch *touchBack = [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(96.0, 60.0)];
        NSSet<UITouch *> *touchBackSet = [NSSet setWithObject:touchBack];
        [canvasView touchesBegan:touchBackSet withEvent:nil];
        touchBack.basisPoint = CGPointMake(40.0, 60.0);
        [canvasView touchesMoved:touchBackSet withEvent:nil];
        [canvasView touchesEnded:touchBackSet withEvent:nil];
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.03, false);
        XCTAssertEqual(host.acceptedFrames, framesBeforeManual);

        // DEF-05 regression: without calling manual tickInstance, an explicit async wake
        // MUST still flush both the pending canvas drag and any reactive updates cleanly!
        int32_t wakeFlushesBefore = host.wakeFlushCount;
        XCTAssertEqual(basis_ui_request_frame(inst), 1);
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
        XCTAssertEqual(host.wakeFlushCount, wakeFlushesBefore + 1);
        XCTAssertEqual(host.acceptedFrames, framesBeforeManual + 1);
        XCTAssertEqual([canvasView sampleLogicalRGBAWithX:40.0 y:60.0], 0x2563ebffU);

        // Re-enabling autoFlushInteractiveEvents after manual canvas touch continues auto-flushing.
        host.autoFlushInteractiveEvents = YES;
        int32_t framesBeforeResume = host.acceptedFrames;
        BasisUIRealTouch *touchAgain = [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(40.0, 60.0)];
        NSSet<UITouch *> *touchAgainSet = [NSSet setWithObject:touchAgain];
        [canvasView touchesBegan:touchAgainSet withEvent:nil];
        touchAgain.basisPoint = CGPointMake(96.0, 60.0);
        [canvasView touchesMoved:touchAgainSet withEvent:nil];
        [canvasView touchesEnded:touchAgainSet withEvent:nil];
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
        XCTAssertEqual(host.acceptedFrames, framesBeforeResume + 1);
        XCTAssertEqual([canvasView sampleLogicalRGBAWithX:96.0 y:60.0], 0x2563ebffU);

        pushBtn = nil;
        canvasView = nil;
        detailHeader = nil;
        XCTAssertEqual([host disposeInstance:inst], 1);
        XCTAssertTrue([host isPoolClean]);
        XCTAssertEqual(host.activeCanvasBackingCount, 0);
        XCTAssertEqual([host deinitPool], 0U);
        [CATransaction flush];
    }

    XCTAssertTrue(awaitWeakObjectNil(&weakCanvas, 1.0));
    XCTAssertNil(weakCanvas);
    [stage removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

- (void)testAsyncWakeCoalescesConcurrentThreadsAndSafeAfterDisposeAndReconnect {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage1 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    UIView *stage2 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window.rootViewController.view addSubview:stage1];
    [window.rootViewController.view addSubview:stage2];

    // Invalid instances must return 0 safely.
    XCTAssertEqual(basis_ui_request_frame(0), 0);
    XCTAssertEqual(basis_ui_request_frame(-1), 0);

    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
    int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);

    // Before any host registers wake for `inst`, request_frame returns 0 safely.
    XCTAssertEqual(basis_ui_request_frame(inst), 0);

    BasisUIHost *host1 = [[BasisUIHost alloc] initWithHostGen:1
                                                  poolStartId:1
                                            rootContainerView:stage1];
    host1.autoFlushInteractiveEvents = NO;
    host1.activeInstance = inst;
    XCTAssertEqual([host1 tickInstance:inst], 1);

    BasisUITextView *title1 = (BasisUITextView *)[host1 viewWithAccessibilityLabel:@"Counter Title"];
    BasisUIButtonView *inc1 = (BasisUIButtonView *)[host1 viewWithAccessibilityLabel:@"Increment"];
    XCTAssertNotNil(title1);
    XCTAssertNotNil(inc1);
    XCTAssertEqualObjects(title1.renderedText, @"Count: 0");

    // Enqueue one press without calling tickInstance, then blast 400 concurrent wakes from 4 threads.
    XCTAssertEqual([host1 enqueuePressForViewId:inc1.viewId instance:inst], 1);
    int32_t framesBefore = host1.acceptedFrames;
    int32_t wakeFlushesBefore = host1.wakeFlushCount;

    _Atomic int32_t dispatched = 0;
    pthread_t workers[4];
    BasisUIWakeWorkerArg arg = {
        .instance = inst,
        .iterations = 100,
        .dispatchedCount = &dispatched,
        .stopFlag = NULL,
    };
    for (int i = 0; i < 4; i++) {
        XCTAssertEqual(pthread_create(&workers[i], NULL, basisUIWakeWorkerThread, &arg), 0);
    }
    for (int i = 0; i < 4; i++) {
        XCTAssertEqual(pthread_join(workers[i], NULL), 0);
    }
    XCTAssertEqual(atomic_load_explicit(&dispatched, memory_order_acquire), 400);
    XCTAssertEqual(host1.wakeReceivedCount, 400);

    // Drain main RunLoop once — all 400 background wakes MUST coalesce into EXACTLY 1 flush.
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
    XCTAssertEqual(host1.wakeFlushCount, wakeFlushesBefore + 1);
    XCTAssertEqual(host1.acceptedFrames, framesBefore + 1);
    XCTAssertEqualObjects(title1.renderedText, @"Count: 1");

    // Idle wait > 3 frames at 60Hz: must NOT poll or emit extra frames.
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.06, false);
    XCTAssertEqual(host1.wakeFlushCount, wakeFlushesBefore + 1);
    XCTAssertEqual(host1.acceptedFrames, framesBefore + 1);

    // Reconnect handoff: host1 reconnects -> host1 unregisters wake, then host2 takes over.
    title1 = nil;
    inc1 = nil;
    XCTAssertEqual([host1 reconnectInstance:inst
                                 newHostGen:2
                                       size:CGSizeMake(390.0, 600.0)
                                      scale:2.0
                                   darkMode:NO
                                   safeArea:UIEdgeInsetsZero],
                   1);
    XCTAssertEqual(basis_ui_request_frame(inst), 0);
    XCTAssertTrue([host1 isPoolClean]);
    XCTAssertEqual([host1 deinitPool], 0U);

    __weak BasisUIHost *weakHost2 = nil;
    @autoreleasepool {
        // Overlapping takeover ownership check:
        // Bind `host2Stale` to `inst` FIRST, then let `host2` overtake `inst` BEFORE
        // `host2Stale` calls `activeInstance = 0` / `deinitPool`. The stale unregister with
        // mismatched `expected_context` MUST NOT erase `host2`'s wake!
        BasisUIHost *host2Stale = [[BasisUIHost alloc] initWithHostGen:2
                                                           poolStartId:7000
                                                     rootContainerView:stage1];
        host2Stale.activeInstance = inst;

        BasisUIHost *host2 = [[BasisUIHost alloc] initWithHostGen:2
                                                      poolStartId:5000
                                                rootContainerView:stage2];
        weakHost2 = host2;
        host2.autoFlushInteractiveEvents = NO;
        host2.activeInstance = inst;
        host2Stale.activeInstance = 0;
        XCTAssertEqual([host2Stale deinitPool], 0U);
        XCTAssertEqual(host2Stale.wakeReceivedCount, 0);
        host2Stale = nil;

        XCTAssertEqual([host2 tickInstance:inst], 1);

        BasisUITextView *title2 =
            (BasisUITextView *)[host2 viewWithAccessibilityLabel:@"Counter Title"];
        BasisUIButtonView *inc2 =
            (BasisUIButtonView *)[host2 viewWithAccessibilityLabel:@"Increment"];
        XCTAssertEqualObjects(title2.renderedText, @"Count: 1");

        XCTAssertEqual([host2 enqueuePressForViewId:inc2.viewId instance:inst], 1);
        int32_t h2FramesBefore = host2.acceptedFrames;
        int32_t h2WakeFlushesBefore = host2.wakeFlushCount;
        XCTAssertEqual(basis_ui_request_frame(inst), 1);
        XCTAssertEqual(host2.wakeReceivedCount, 1);
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
        XCTAssertEqual(host2.wakeFlushCount, h2WakeFlushesBefore + 1);
        XCTAssertEqual(host2.acceptedFrames, h2FramesBefore + 1);
        XCTAssertEqualObjects(title2.renderedText, @"Count: 2");

        // Queue a wake on main queue, then IMMEDIATELY dispose + dealloc host2 BEFORE draining RunLoop.
        XCTAssertEqual(basis_ui_request_frame(inst), 1);
        title2 = nil;
        inc2 = nil;
        XCTAssertEqual([host2 disposeInstance:inst], 1);
        XCTAssertTrue([host2 isPoolClean]);
        XCTAssertEqual([host2 deinitPool], 0U);
        host2 = nil;
    }

    // Queued main-queue wake block must NOT strongly retain disposed host2, and draining must not crash.
    XCTAssertTrue(awaitWeakObjectNil(&weakHost2, 1.0));
    XCTAssertNil(weakHost2);
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);

    // Late concurrent wakes after dispose must all return 0 cleanly.
    atomic_store_explicit(&dispatched, 0, memory_order_release);
    for (int i = 0; i < 4; i++) {
        XCTAssertEqual(pthread_create(&workers[i], NULL, basisUIWakeWorkerThread, &arg), 0);
    }
    for (int i = 0; i < 4; i++) {
        XCTAssertEqual(pthread_join(workers[i], NULL), 0);
    }
    XCTAssertEqual(atomic_load_explicit(&dispatched, memory_order_acquire), 0);

    // Abrupt host dealloc (without disposeInstance/deinitPool) under concurrent background wakes.
    int32_t inst2 = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst2, 0);
    __weak BasisUIHost *weakHost3 = nil;
    _Atomic int32_t stopHammer = 0;
    BasisUIWakeWorkerArg hammerArg = {
        .instance = inst2,
        .iterations = 2000,
        .dispatchedCount = NULL,
        .stopFlag = &stopHammer,
    };
    pthread_t hammer[2];
    @autoreleasepool {
        BasisUIHost *host3 = [[BasisUIHost alloc] initWithHostGen:1
                                                      poolStartId:1
                                                rootContainerView:stage1];
        weakHost3 = host3;
        host3.activeInstance = inst2;
        XCTAssertEqual([host3 tickInstance:inst2], 1);
        for (int i = 0; i < 2; i++) {
            XCTAssertEqual(pthread_create(&hammer[i], NULL, basisUIWakeWorkerThread, &hammerArg), 0);
        }
        // Drop host3 abruptly while background threads are hammering basis_ui_request_frame(inst2).
        host3 = nil;
    }
    atomic_store_explicit(&stopHammer, 1, memory_order_release);
    for (int i = 0; i < 2; i++) {
        XCTAssertEqual(pthread_join(hammer[i], NULL), 0);
    }
    XCTAssertTrue(awaitWeakObjectNil(&weakHost3, 1.0));
    XCTAssertNil(weakHost3);
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
    XCTAssertEqual(basis_ui_request_frame(inst2), 0);

    BasisUIHost *cleanupHost = [[BasisUIHost alloc] initWithHostGen:1
                                                        poolStartId:9000
                                                  rootContainerView:stage1];
    XCTAssertEqual([cleanupHost disposeInstance:inst2], 1);
    XCTAssertEqual([cleanupHost deinitPool], 0U);

    [stage1 removeFromSuperview];
    [stage2 removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

static BasisUICoreTextParagraph *createCoreTextParaStyledFromString(
    NSString *str,
    double fontSize,
    BOOL hasMaxWidth,
    double maxWidth,
    int32_t fontWeight,
    int32_t textAlign,
    int32_t maxLines,
    BOOL ellipsis) {
    NSUInteger len = str.length;
    uint16_t stackBuf[512];
    uint16_t *buf = stackBuf;
    uint16_t *heapBuf = NULL;
    if (len > 512U) {
        heapBuf = (uint16_t *)malloc(len * sizeof(uint16_t));
        buf = heapBuf;
    }
    if (len > 0U && buf != NULL) {
        [str getCharacters:buf range:NSMakeRange(0U, len)];
    }
    BasisUICoreTextParagraph *para = BasisUICoreTextParagraphCreateStyled(
        (len > 0U) ? buf : NULL,
        (int32_t)len,
        fontSize,
        hasMaxWidth,
        maxWidth,
        fontWeight,
        textAlign,
        maxLines,
        ellipsis);
    free(heapBuf);
    return para;
}

static BasisUICoreTextParagraph *createCoreTextParaFromString(
    NSString *str,
    double fontSize,
    BOOL hasMaxWidth,
    double maxWidth) {
    return createCoreTextParaStyledFromString(
        str, fontSize, hasMaxWidth, maxWidth, 400, 0, 0, NO);
}

static BOOL nsStringHasLoneSurrogate(NSString *s) {
    NSUInteger len = s.length;
    for (NSUInteger i = 0U; i < len; i++) {
        unichar ch = [s characterAtIndex:i];
        if (ch >= 0xD800 && ch <= 0xDBFF) {
            if (i + 1U >= len) {
                return YES;
            }
            unichar lo = [s characterAtIndex:(i + 1U)];
            if (lo < 0xDC00 || lo > 0xDFFF) {
                return YES;
            }
            i += 1U;
        } else if (ch >= 0xDC00 && ch <= 0xDFFF) {
            return YES;
        }
    }
    return NO;
}

static BOOL coreTextParagraphHasSplitSurrogate(BasisUICoreTextParagraph *para, NSString *source) {
    if (para == NULL || para->lines == NULL) {
        return YES;
    }
    CFIndex count = CFArrayGetCount(para->lines);
    if (para->lineStrings != NULL && CFArrayGetCount(para->lineStrings) == count) {
        for (CFIndex i = 0; i < count; i++) {
            NSString *ls = (__bridge NSString *)CFArrayGetValueAtIndex(para->lineStrings, i);
            if (nsStringHasLoneSurrogate(ls)) {
                return YES;
            }
        }
    }
    for (CFIndex i = 0; i < count; i++) {
        CTLineRef line = (CTLineRef)CFArrayGetValueAtIndex(para->lines, i);
        CFRange r = CTLineGetStringRange(line);
        if (r.location >= 0 && r.length > 0 &&
            (NSUInteger)(r.location + r.length) <= source.length) {
            unichar first = [source characterAtIndex:(NSUInteger)r.location];
            unichar last = [source characterAtIndex:(NSUInteger)(r.location + r.length - 1)];
            if ((first >= 0xDC00 && first <= 0xDFFF) || (last >= 0xD800 && last <= 0xDBFF)) {
                return YES;
            }
        }
    }
    return NO;
}

static NSData *renderLayerToRGBA1x(UIView *view, int32_t widthPx, int32_t heightPx) {
    if (view == nil || widthPx <= 0 || heightPx <= 0) {
        return [NSData data];
    }
    size_t rowBytes = (size_t)widthPx * 4U;
    size_t totalBytes = rowBytes * (size_t)heightPx;
    NSMutableData *buf = [NSMutableData dataWithLength:totalBytes];
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGBitmapInfo info = (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big;
    CGContextRef ctx = CGBitmapContextCreate(
        buf.mutableBytes, (size_t)widthPx, (size_t)heightPx, 8U, rowBytes, cs, info);
    CGColorSpaceRelease(cs);
    if (ctx == NULL) {
        return [NSData data];
    }
    // Flip to top-left origin so row 0 corresponds to y = 0.
    CGContextTranslateCTM(ctx, 0.0, (CGFloat)heightPx);
    CGContextScaleCTM(ctx, 1.0, -1.0);
    [view.layer renderInContext:ctx];
    CGContextRelease(ctx);
    return buf;
}

static uint32_t sampleStraightRGBAFromPremulBuffer(
    NSData *buf,
    int32_t widthPx,
    int32_t heightPx,
    int32_t x,
    int32_t y) {
    if (buf == nil || x < 0 || x >= widthPx || y < 0 || y >= heightPx) {
        return 0U;
    }
    size_t offset = ((size_t)y * (size_t)widthPx + (size_t)x) * 4U;
    if (offset + 4U > buf.length) {
        return 0U;
    }
    const uint8_t *p = (const uint8_t *)buf.bytes + offset;
    uint32_t r = (uint32_t)p[0];
    uint32_t g = (uint32_t)p[1];
    uint32_t b = (uint32_t)p[2];
    uint32_t a = (uint32_t)p[3];
    if (a == 0U) {
        return 0U;
    }
    if (a == 255U) {
        return (r << 24) | (g << 16) | (b << 8) | 255U;
    }
    uint32_t ur = (r * 255U + a / 2U) / a;
    uint32_t ug = (g * 255U + a / 2U) / a;
    uint32_t ub = (b * 255U + a / 2U) / a;
    if (ur > 255U) ur = 255U;
    if (ug > 255U) ug = 255U;
    if (ub > 255U) ub = 255U;
    return (ur << 24) | (ug << 16) | (ub << 8) | a;
}

static double horizontalAlphaCentroidX(NSData *buf, int32_t widthPx, int32_t heightPx) {
    if (buf == nil || widthPx <= 0 || heightPx <= 0) {
        return -1.0;
    }
    const uint8_t *bytes = (const uint8_t *)buf.bytes;
    double sumW = 0.0;
    double sumWX = 0.0;
    for (int32_t y = 0; y < heightPx; y++) {
        for (int32_t x = 0; x < widthPx; x++) {
            size_t off = ((size_t)y * (size_t)widthPx + (size_t)x) * 4U;
            if (off + 4U <= buf.length) {
                uint8_t a = bytes[off + 3U];
                if (a > 16U) {
                    double w = (double)a;
                    sumW += w;
                    sumWX += w * ((double)x + 0.5);
                }
            }
        }
    }
    return (sumW > 0.0) ? (sumWX / sumW) : -1.0;
}

static size_t appendSetImageASCII(
    uint8_t *p,
    int32_t viewId,
    int32_t requestId,
    uint32_t tintRGBA,
    const char *asciiSrc) {
    size_t ulen = strlen(asciiSrc);
    size_t rlen = (24U + ulen * 2U + 7U) & ~(size_t)7U;
    memset(p, 0, rlen);
    putU16LE(p + 0, BASIS_UI_OP_SET_IMAGE);
    putI32LE(p + 4, (int32_t)rlen);
    putI32LE(p + 8, viewId);
    putI32LE(p + 12, requestId);
    putU32LE(p + 16, tintRGBA);
    putI32LE(p + 20, (int32_t)ulen);
    for (size_t i = 0U; i < ulen; i++) {
        putU16LE(p + 24U + i * 2U, (uint16_t)(unsigned char)asciiSrc[i]);
    }
    return rlen;
}

static BOOL waitUntilCondition(NSTimeInterval timeoutSec, BOOL (^predicate)(void)) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeoutSec];
    while (!predicate() && [deadline timeIntervalSinceNow] > 0.0) {
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.01, false);
    }
    return predicate();
}

- (void)testCoreTextHardNewlinesAndNarrowEmojiSurrogateSafety {
    // 1. Single-line reference height for comparison.
    BasisUICoreTextParagraph *singleA = createCoreTextParaFromString(@"A", 16.0, NO, 0.0);
    XCTAssertTrue(singleA != NULL);
    XCTAssertEqual(singleA->lineCount, 1);
    double oneLineH = singleA->height;
    BasisUICoreTextParagraphDestroy(singleA);

    // 2. Hard newlines (\n, \r, \r\n, U+2028, U+2029) with trailing empty line in both hasMaxWidth=NO and YES.
    NSArray<NSString *> *threeLineInputs = @[
        @"A\nB\n",
        @"A\rB\r",
        @"A\r\nB\r\n",
        @"A\u2028B\u2028",
        @"A\u2029B\u2029",
    ];
    for (NSString *sample in threeLineInputs) {
        for (int mode = 0; mode < 2; mode++) {
            BOOL hasMax = (mode == 1);
            BasisUICoreTextParagraph *p =
                createCoreTextParaFromString(sample, 16.0, hasMax, hasMax ? 200.0 : 0.0);
            XCTAssertTrue(p != NULL);
            XCTAssertEqual(p->lineCount, 3,
                           @"Expected 3 lines for sample %@ (hasMaxWidth=%d), got %d",
                           sample,
                           hasMax ? 1 : 0,
                           p->lineCount);
            XCTAssertGreaterThan(p->height, oneLineH * 2.5,
                                 @"Expected 3-line cumulative height for %@", sample);
            if (p->lineCount == 3) {
                XCTAssertGreaterThan(p->lineBaselines[1], p->lineBaselines[0]);
                XCTAssertGreaterThan(p->lineBaselines[2], p->lineBaselines[1]);
                XCTAssertEqualWithAccuracy(p->firstBaseline, (double)p->lineBaselines[0], 0.001);
                XCTAssertEqualWithAccuracy(p->lastBaseline, (double)p->lineBaselines[2], 0.001);
            }
            BasisUICoreTextParagraphDestroy(p);
        }
    }

    // Bare "\n" and standalone "\r" must yield 2 empty lines in both hasMaxWidth=NO and YES.
    NSArray<NSString *> *bareNewlines = @[ @"\n", @"\r" ];
    for (NSString *bare in bareNewlines) {
        for (int mode = 0; mode < 2; mode++) {
            BOOL hasMax = (mode == 1);
            BasisUICoreTextParagraph *bareNL =
                createCoreTextParaFromString(bare, 16.0, hasMax, hasMax ? 200.0 : 0.0);
            XCTAssertTrue(bareNL != NULL);
            XCTAssertEqual(bareNL->lineCount, 2,
                           @"Expected 2 lines for bare newline (hasMaxWidth=%d), got %d",
                           hasMax ? 1 : 0,
                           bareNL->lineCount);
            XCTAssertGreaterThan(bareNL->height, oneLineH * 1.5);
            BasisUICoreTextParagraphDestroy(bareNL);
        }
    }

    // 3. Extremely narrow widths (1.0 and 0.0001) with Emoji surrogate pairs & ZWJ compound Emoji.
    NSString *twoEmoji = @"😀😀";
    double narrowWidths[2] = {1.0, 0.0001};
    for (int i = 0; i < 2; i++) {
        BasisUICoreTextParagraph *narrowEmoji =
            createCoreTextParaFromString(twoEmoji, 16.0, YES, narrowWidths[i]);
        XCTAssertTrue(narrowEmoji != NULL);
        XCTAssertEqual(narrowEmoji->lineCount, 2,
                       @"Narrow width %g on two Emoji must produce 2 lines (not 4 split surrogates)",
                       narrowWidths[i]);
        XCTAssertFalse(coreTextParagraphHasSplitSurrogate(narrowEmoji, twoEmoji),
                       @"Split UTF-16 surrogate pair detected in narrow Emoji paragraph");

        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.scale = 1.0;
        UIGraphicsImageRenderer *renderer =
            [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(64.0, 64.0) format:fmt];
        UIImage *drawnEmoji = [renderer imageWithActions:^(UIGraphicsImageRendererContext *rctx) {
            BasisUICoreTextParagraphDraw(
                narrowEmoji, rctx.CGContext, CGPointZero, UIColor.blackColor);
        }];
        XCTAssertNotNil(drawnEmoji);
        XCTAssertEqual(narrowEmoji->drawCount, 1);
        BasisUICoreTextParagraphDestroy(narrowEmoji);
    }

    NSString *familyEmoji = @"👨\u200D👩\u200D👧\u200D👦";
    BasisUICoreTextParagraph *narrowFamily =
        createCoreTextParaFromString(familyEmoji, 16.0, YES, 0.0001);
    XCTAssertTrue(narrowFamily != NULL);
    XCTAssertEqual(narrowFamily->lineCount, 1,
                   @"ZWJ compound Emoji must stay intact as 1 composed character sequence");
    XCTAssertFalse(coreTextParagraphHasSplitSurrogate(narrowFamily, familyEmoji));
    BasisUICoreTextParagraphDestroy(narrowFamily);
}

- (void)testCoreTextTypographyWeightAlignMaxLinesAndEllipsis {
    // 1. Bold width strictly > Regular width.
    NSString *sample = @"TypographySample";
    BasisUICoreTextParagraph *regPara =
        createCoreTextParaStyledFromString(sample, 16.0, NO, 0.0, 400, 0, 0, NO);
    BasisUICoreTextParagraph *boldPara =
        createCoreTextParaStyledFromString(sample, 16.0, NO, 0.0, 700, 0, 0, NO);
    XCTAssertTrue(regPara != NULL && boldPara != NULL);
    XCTAssertGreaterThan(boldPara->width, regPara->width,
                         @"Bold (700) CoreText width must strictly exceed Regular (400)");
    BasisUICoreTextParagraphDestroy(regPara);
    BasisUICoreTextParagraphDestroy(boldPara);

    // 2. maxLines=2 truncation height < unclamped height, and ellipsis=YES appends U+2026.
    NSString *longCopy =
        @"Long multi-line copy designed to exceed two lines inside a 120px box so max_lines truncation and ellipsis are observable.";
    BasisUICoreTextParagraph *unclamped =
        createCoreTextParaStyledFromString(longCopy, 16.0, YES, 120.0, 400, 0, 0, NO);
    BasisUICoreTextParagraph *clamped =
        createCoreTextParaStyledFromString(longCopy, 16.0, YES, 120.0, 400, 0, 2, YES);
    BasisUICoreTextParagraph *clampedNoEllipsis =
        createCoreTextParaStyledFromString(longCopy, 16.0, YES, 120.0, 400, 0, 2, NO);
    XCTAssertTrue(unclamped != NULL && clamped != NULL && clampedNoEllipsis != NULL);
    XCTAssertGreaterThan(unclamped->lineCount, 2);
    XCTAssertEqual(clamped->lineCount, 2);
    XCTAssertEqual(clampedNoEllipsis->lineCount, 2);
    XCTAssertTrue(clamped->truncated);
    XCTAssertLessThan(clamped->height, unclamped->height);
    XCTAssertLessThanOrEqual(clamped->width, 120.5);
    XCTAssertEqual(CFArrayGetCount(clamped->lineStrings), 2);
    NSString *lastLineStr =
        (__bridge NSString *)CFArrayGetValueAtIndex(clamped->lineStrings, 1);
    XCTAssertTrue([lastLineStr containsString:@"\u2026"],
                  @"Ellipsized last line should record ellipsis, got: %@", lastLineStr);

    // Pixel verification: ellipsized drawing differs visually from non-ellipsized 2-line drawing.
    {
        int32_t wPx = 128;
        int32_t hPx = 64;
        NSMutableData *bufYes = [NSMutableData dataWithLength:(size_t)wPx * (size_t)hPx * 4U];
        NSMutableData *bufNo = [NSMutableData dataWithLength:(size_t)wPx * (size_t)hPx * 4U];
        CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGBitmapInfo info = (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big;
        CGContextRef ctxYes = CGBitmapContextCreate(
            bufYes.mutableBytes, (size_t)wPx, (size_t)hPx, 8U, (size_t)wPx * 4U, cs, info);
        CGContextRef ctxNo = CGBitmapContextCreate(
            bufNo.mutableBytes, (size_t)wPx, (size_t)hPx, 8U, (size_t)wPx * 4U, cs, info);
        CGColorSpaceRelease(cs);
        XCTAssertTrue(ctxYes != NULL && ctxNo != NULL);
        CGContextTranslateCTM(ctxYes, 0.0, (CGFloat)hPx);
        CGContextScaleCTM(ctxYes, 1.0, -1.0);
        BasisUICoreTextParagraphDrawInWidth(
            clamped, ctxYes, CGPointZero, (CGFloat)wPx, UIColor.blackColor);
        CGContextRelease(ctxYes);
        CGContextTranslateCTM(ctxNo, 0.0, (CGFloat)hPx);
        CGContextScaleCTM(ctxNo, 1.0, -1.0);
        BasisUICoreTextParagraphDrawInWidth(
            clampedNoEllipsis, ctxNo, CGPointZero, (CGFloat)wPx, UIColor.blackColor);
        CGContextRelease(ctxNo);
        XCTAssertFalse([bufYes isEqualToData:bufNo],
                       @"Ellipsized CoreText render must visually differ from non-ellipsized clamp");
    }
    BasisUICoreTextParagraphDestroy(unclamped);
    BasisUICoreTextParagraphDestroy(clamped);
    BasisUICoreTextParagraphDestroy(clampedNoEllipsis);

    // Hard-newline truncation ("L1\nL2\nL3" with maxLines=2, ellipsis=YES) & ultra-narrow fallback (R-03).
    BasisUICoreTextParagraph *nlClamped =
        createCoreTextParaStyledFromString(@"L1\nL2\nL3", 16.0, YES, 200.0, 400, 0, 2, YES);
    XCTAssertTrue(nlClamped != NULL);
    XCTAssertEqual(nlClamped->lineCount, 2);
    XCTAssertTrue(nlClamped->truncated);
    NSString *nlLine1 = (__bridge NSString *)CFArrayGetValueAtIndex(nlClamped->lineStrings, 1);
    XCTAssertTrue([nlLine1 hasSuffix:@"\u2026"]);
    BasisUICoreTextParagraphDestroy(nlClamped);

    BasisUICoreTextParagraph *ultraNarrowEllipsis =
        createCoreTextParaStyledFromString(@"HelloWorld", 16.0, YES, 1.0, 400, 0, 1, YES);
    XCTAssertTrue(ultraNarrowEllipsis != NULL);
    XCTAssertEqual(ultraNarrowEllipsis->lineCount, 1);
    XCTAssertTrue(ultraNarrowEllipsis->truncated);
    BasisUICoreTextParagraphDestroy(ultraNarrowEllipsis);

    // 3. textAlign (Start=0, Center=1, End=2) horizontal ink centroid in a 200px container.
    double centroids[3] = {0.0, 0.0, 0.0};
    for (int align = 0; align < 3; align++) {
        BasisUICoreTextParagraph *p =
            createCoreTextParaStyledFromString(@"Align", 16.0, NO, 0.0, 400, align, 0, NO);
        XCTAssertTrue(p != NULL);
        int32_t wPx = 200;
        int32_t hPx = 32;
        NSMutableData *buf = [NSMutableData dataWithLength:(size_t)wPx * (size_t)hPx * 4U];
        CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGBitmapInfo info = (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big;
        CGContextRef ctx = CGBitmapContextCreate(
            buf.mutableBytes, (size_t)wPx, (size_t)hPx, 8U, (size_t)wPx * 4U, cs, info);
        CGColorSpaceRelease(cs);
        XCTAssertTrue(ctx != NULL);
        CGContextTranslateCTM(ctx, 0.0, (CGFloat)hPx);
        CGContextScaleCTM(ctx, 1.0, -1.0);
        BasisUICoreTextParagraphDrawInWidth(
            p, ctx, CGPointZero, (CGFloat)wPx, UIColor.blackColor);
        CGContextRelease(ctx);
        centroids[align] = horizontalAlphaCentroidX(buf, wPx, hPx);
        BasisUICoreTextParagraphDestroy(p);
    }
    XCTAssertGreaterThan(centroids[0], 0.0);
    XCTAssertLessThan(centroids[0], 50.0, @"Start-aligned ink centroid should be near left");
    XCTAssertGreaterThan(centroids[1], 75.0, @"Center-aligned ink centroid should be near 100");
    XCTAssertLessThan(centroids[1], 125.0, @"Center-aligned ink centroid should be near 100");
    XCTAssertGreaterThan(centroids[2], 150.0, @"End-aligned ink centroid should be near right");
}

- (void)testMediaFormsEndToEndImagesCanvasDrawImageFormsClippingAndKeyboardAvoidance {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    // Verify Article.png is bundled inside BasisUI.app.
    NSString *bundledArticle = [[NSBundle mainBundle] pathForResource:@"Article" ofType:@"png"];
    XCTAssertNotNil(bundledArticle, @"Article.png must be bundled into BasisUI.app");
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:bundledArticle]);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 800.0)];
    [window.rootViewController.view addSubview:stage];

    __weak BasisUINodeView *weakClippedCard = nil;
    __weak BasisUIImageView *weakAssetImage = nil;
    __weak BasisUICanvasView *weakCanvas = nil;
    __weak BasisUITextFieldView *weakPwField = nil;

    @autoreleasepool {
        BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:71
                                                     poolStartId:1
                                               rootContainerView:stage];
        host.deterministicMeasure = NO;
        host.autoFlushInteractiveEvents = YES;
        host.enableSystemHaptics = NO;
        XCTAssertTrue(host.autoLoadImages);

        XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_MEDIA_FORMS), 1);
        int32_t inst = basis_ui_mount(71, 390.0, 800.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
        XCTAssertGreaterThan(inst, 0);
        host.activeInstance = inst;

        // Initial mount frame; subsequent async image callbacks auto-flush WITHOUT manual tickInstance!
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertEqual(host.activeRegisteredImageCount, 3U);
        XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_REGISTERED_IMAGES), 3);

        // Wait on RunLoop ONLY (no manual tickInstance!) for async ImageIO/memory decodes & failures.
        BOOL imagesSettled = waitUntilCondition(3.0, ^BOOL {
            BasisUITextView *st =
                (BasisUITextView *)[host viewWithAccessibilityLabel:@"MediaFormsStatus"];
            return st != nil &&
                   [st.renderedText containsString:@"loaded=3"] &&
                   [st.renderedText containsString:@"failed=2"] &&
                   [st.renderedText containsString:@"asset=288x96"];
        });
        BasisUITextView *statusView =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"MediaFormsStatus"];
        XCTAssertTrue(imagesSettled, @"Async image callbacks did not auto-flush; status=%@",
                      statusView.renderedText);

        // 1. Verify intrinsic size backfill & loadedImage on memory RGBA8, memory PNG, asset://Article.png.
        BasisUIImageView *memRgba =
            (BasisUIImageView *)[host viewWithAccessibilityLabel:@"MemoryRgbaImage"];
        BasisUIImageView *memPng =
            (BasisUIImageView *)[host viewWithAccessibilityLabel:@"MemoryPngImage"];
        BasisUIImageView *assetImg =
            (BasisUIImageView *)[host viewWithAccessibilityLabel:@"AssetImage"];
        BasisUIImageView *tintedImg =
            (BasisUIImageView *)[host viewWithAccessibilityLabel:@"TintedMemoryImage"];
        BasisUIImageView *invalidImg =
            (BasisUIImageView *)[host viewWithAccessibilityLabel:@"InvalidAssetImage"];
        BasisUIImageView *blockedHttp =
            (BasisUIImageView *)[host viewWithAccessibilityLabel:@"BlockedHttpImage"];
        XCTAssertTrue([memRgba isKindOfClass:[BasisUIImageView class]]);
        XCTAssertTrue([memPng isKindOfClass:[BasisUIImageView class]]);
        XCTAssertTrue([assetImg isKindOfClass:[BasisUIImageView class]]);
        XCTAssertTrue([tintedImg isKindOfClass:[BasisUIImageView class]]);
        XCTAssertTrue([invalidImg isKindOfClass:[BasisUIImageView class]]);
        XCTAssertTrue([blockedHttp isKindOfClass:[BasisUIImageView class]]);
        weakAssetImage = assetImg;

        XCTAssertNotNil(memRgba.loadedImage);
        XCTAssertNotNil(memPng.loadedImage);
        XCTAssertNotNil(assetImg.loadedImage);
        XCTAssertNotNil(tintedImg.loadedImage);
        XCTAssertNil(invalidImg.loadedImage);
        XCTAssertNil(blockedHttp.loadedImage);

        XCTAssertEqualWithAccuracy(assetImg.frame.size.width, 288.0, 0.5);
        XCTAssertEqualWithAccuracy(assetImg.frame.size.height, 96.0, 0.5);
        XCTAssertEqualWithAccuracy(memRgba.frame.size.width, 2.0, 0.5);
        XCTAssertEqualWithAccuracy(memRgba.frame.size.height, 2.0, 0.5);
        XCTAssertEqualWithAccuracy(memPng.frame.size.width, 2.0, 0.5);
        XCTAssertEqualWithAccuracy(memPng.frame.size.height, 2.0, 0.5);

        // Unified unloaded & tint drawing verification via offscreen bitmap readback:
        // - TintedMemoryImage (loaded, tint=0x0080ffff) must render blue tint across all 4 quadrants.
        NSData *tintedBuf = renderLayerToRGBA1x(tintedImg, 32, 32);
        uint32_t tintedPx = sampleStraightRGBAFromPremulBuffer(tintedBuf, 32, 32, 16, 16);
        XCTAssertEqual((tintedPx >> 24) & 0xffU, 0U, @"Tinted image R should be 0, got 0x%08x", tintedPx);
        XCTAssertLessThan(abs((int)((tintedPx >> 16) & 0xffU) - 128), 3,
                          @"Tinted image G should be ~128, got 0x%08x", tintedPx);
        XCTAssertEqual((tintedPx >> 8) & 0xffU, 255U, @"Tinted image B should be 255, got 0x%08x", tintedPx);
        XCTAssertEqual(tintedPx & 0xffU, 255U, @"Tinted image A should be 255, got 0x%08x", tintedPx);

        // - InvalidAssetImage (unloaded, tint=Red 0xff0000ff) MUST NOT draw a solid red box!
        NSData *invalidBuf = renderLayerToRGBA1x(invalidImg, 24, 24);
        uint32_t invalidPx = sampleStraightRGBAFromPremulBuffer(invalidBuf, 24, 24, 12, 12);
        XCTAssertEqual(invalidPx, 0x00000000U,
                       @"Unloaded image with tint must stay transparent (not solid tint), got 0x%08x",
                       invalidPx);

        // 2. Verify @locus.RenderOp::DrawImage CoreGraphics pixel readback on DrawImageCanvas.
        BasisUICanvasView *canvas =
            (BasisUICanvasView *)[host viewWithAccessibilityLabel:@"DrawImageCanvas"];
        XCTAssertTrue([canvas isKindOfClass:[BasisUICanvasView class]]);
        XCTAssertTrue(canvas.hasBacking);
        weakCanvas = canvas;
        XCTAssertEqual([canvas sampleLogicalRGBAWithX:10.0 y:10.0], 0xff0000ffU);
        XCTAssertEqual([canvas sampleLogicalRGBAWithX:30.0 y:10.0], 0x00ff00ffU);
        XCTAssertEqual([canvas sampleLogicalRGBAWithX:10.0 y:30.0], 0x0000ffffU);
        XCTAssertEqual([canvas sampleLogicalRGBAWithX:30.0 y:30.0], 0xffff00ffU);
        XCTAssertEqual([canvas sampleLogicalRGBAWithX:50.0 y:10.0], 0xff0000ffU);
        XCTAssertEqual([canvas sampleLogicalRGBAWithX:70.0 y:10.0], 0x00ff00ffU);
        XCTAssertEqual([canvas sampleLogicalRGBAWithX:50.0 y:30.0], 0x0000ffffU);
        XCTAssertEqual([canvas sampleLogicalRGBAWithX:70.0 y:30.0], 0xffff00ffU);
        XCTAssertEqual([canvas sampleLogicalRGBAWithX:40.5 y:0.5], 0x00000000U);
        XCTAssertEqual([canvas sampleLogicalRGBAWithX:100.0 y:20.0], 0xffff00ffU);

        // 3. Verify live CoreText typography in view tree.
        BasisUITextView *regText =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"RegularText"];
        BasisUITextView *boldText =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"BoldText"];
        BasisUITextView *reactText =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"ReactiveWeightText"];
        BasisUITextView *centeredText =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"CenteredText"];
        BasisUITextView *rightText =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"RightAlignedText"];
        BasisUITextView *unclampedText =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"UnclampedText"];
        BasisUITextView *clampedText =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"ClampedText"];
        BasisUITextView *hardNewlineText =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"HardNewlineText"];
        BasisUIButtonView *toggleWeightBtn =
            (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"ToggleWeightBtn"];
        XCTAssertNotNil(regText);
        XCTAssertNotNil(boldText);
        XCTAssertNotNil(reactText);
        XCTAssertNotNil(centeredText);
        XCTAssertNotNil(rightText);
        XCTAssertNotNil(unclampedText);
        XCTAssertNotNil(clampedText);
        XCTAssertNotNil(hardNewlineText);
        XCTAssertNotNil(toggleWeightBtn);

        XCTAssertGreaterThan(boldText.frame.size.width, regText.frame.size.width);
        XCTAssertLessThan(clampedText.frame.size.height, unclampedText.frame.size.height);
        XCTAssertGreaterThan(hardNewlineText.frame.size.height, regText.frame.size.height * 2.2);

        CGFloat reactWBefore = reactText.frame.size.width;
        XCTAssertTrue([toggleWeightBtn triggerPress]);
        XCTAssertGreaterThan(reactText.frame.size.width, reactWBefore);

        NSData *centerTxtBuf = renderLayerToRGBA1x(centeredText, 200, 32);
        NSData *rightTxtBuf = renderLayerToRGBA1x(rightText, 200, 32);
        double centerCx = horizontalAlphaCentroidX(centerTxtBuf, 200, 32);
        double rightCx = horizontalAlphaCentroidX(rightTxtBuf, 200, 32);
        XCTAssertGreaterThan(centerCx, 70.0);
        XCTAssertLessThan(centerCx, 130.0);
        XCTAssertGreaterThan(rightCx, 150.0);

        // 4. Verify ContainerBuilder::clips_to_bounds(true) pixel clipping & rounded corners.
        BasisUINodeView *clippedCard = [host viewWithAccessibilityLabel:@"ClippedCard"];
        XCTAssertNotNil(clippedCard);
        weakClippedCard = clippedCard;
        XCTAssertTrue(clippedCard.clipsToBounds);
        XCTAssertTrue(clippedCard.layer.masksToBounds);

        UIView *cardParent = clippedCard.superview;
        XCTAssertNotNil(cardParent);
        int32_t parentW = (int32_t)ceil(cardParent.bounds.size.width);
        int32_t parentH = (int32_t)ceil(cardParent.bounds.size.height);
        XCTAssertGreaterThanOrEqual(parentW, 389);
        XCTAssertLessThanOrEqual(parentW, 391);
        XCTAssertGreaterThan(parentH, 0);
        XCTAssertLessThanOrEqual(parentH, 4000);
        NSData *parentBuf = renderLayerToRGBA1x(cardParent, parentW, parentH);
        int32_t cx = (int32_t)floor(clippedCard.frame.origin.x);
        int32_t cy = (int32_t)floor(clippedCard.frame.origin.y);
        // Inside ClippedCard (center): bright green overflowing child is visible.
        uint32_t insidePx = sampleStraightRGBAFromPremulBuffer(parentBuf, parentW, parentH, cx + 40, cy + 20);
        XCTAssertGreaterThan((insidePx >> 16) & 0xffU, 240U, @"Inside clipped card must be green, got 0x%08x", insidePx);
        XCTAssertLessThan((insidePx >> 24) & 0xffU, 20U);
        // Outside ClippedCard right (where 120px child overflows 80px card): MUST be clipped (not green)!
        uint32_t rightOverflowPx = sampleStraightRGBAFromPremulBuffer(parentBuf, parentW, parentH, cx + 95, cy + 20);
        XCTAssertEqual(rightOverflowPx, 0x00000000U,
                       @"Right overflow outside ClippedCard must be clipped, got 0x%08x", rightOverflowPx);
        // Top-left corner (cx+1, cy+1) outside cornerRadius=16 arc: MUST be clipped (not green)!
        uint32_t cornerPx = sampleStraightRGBAFromPremulBuffer(parentBuf, parentW, parentH, cx + 1, cy + 1);
        XCTAssertEqual(cornerPx, 0x00000000U,
                       @"Rounded corner outside r=16 arc must be clipped, got 0x%08x", cornerPx);

        // 5. Verify Form inputs, native UITextField attributes, on_submit & dynamic unmount cleanup.
        BasisUITextFieldView *emailField =
            (BasisUITextFieldView *)[host viewWithAccessibilityLabel:@"EmailField"];
        BasisUITextFieldView *pwField =
            (BasisUITextFieldView *)[host viewWithAccessibilityLabel:@"PasswordField"];
        BasisUITextFieldView *dynField =
            (BasisUITextFieldView *)[host viewWithAccessibilityLabel:@"DynamicSubmitField"];
        BasisUIButtonView *toggleDynBtn =
            (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"ToggleDynamicBtn"];
        XCTAssertTrue([emailField isKindOfClass:[BasisUITextFieldView class]]);
        XCTAssertTrue([pwField isKindOfClass:[BasisUITextFieldView class]]);
        XCTAssertTrue([dynField isKindOfClass:[BasisUITextFieldView class]]);
        XCTAssertTrue([toggleDynBtn isKindOfClass:[BasisUIButtonView class]]);
        weakPwField = pwField;

        XCTAssertEqualObjects(emailField.textField.textContentType, UITextContentTypeEmailAddress);
        XCTAssertEqual(emailField.textField.keyboardType, UIKeyboardTypeEmailAddress);
        XCTAssertEqual(emailField.textField.returnKeyType, UIReturnKeyNext);
        XCTAssertEqual(emailField.textField.autocorrectionType, UITextAutocorrectionTypeYes);
        XCTAssertFalse(emailField.textField.secureTextEntry);

        XCTAssertEqualObjects(pwField.textField.textContentType, UITextContentTypePassword);
        XCTAssertEqual(pwField.textField.returnKeyType, UIReturnKeyDone);
        XCTAssertEqual(pwField.textField.autocorrectionType, UITextAutocorrectionTypeNo);
        XCTAssertTrue(pwField.textField.secureTextEntry);

        XCTAssertEqualObjects(dynField.textField.textContentType, UITextContentTypeUsername);
        XCTAssertEqual(dynField.textField.returnKeyType, UIReturnKeyGo);

        // Real UITextFieldDelegate submit fires on_submit callback & updates status text.
        XCTAssertTrue([pwField.textField becomeFirstResponder]);
        [pwField.textField insertText:@"s3cr3t"];
        XCTAssertTrue([pwField textFieldShouldReturn:pwField.textField]);
        XCTAssertTrue([statusView.renderedText containsString:@"submits=1"],
                      @"on_submit should increment submits=1, got: %@", statusView.renderedText);

        // 6. Verify plain scroll_view keyboard avoidance when PasswordField is focused & keyboard rises.
        BasisUIScrollView *scrollView =
            (BasisUIScrollView *)[host viewWithAccessibilityLabel:@"MediaFormsScroll"];
        XCTAssertTrue([scrollView isKindOfClass:[BasisUIScrollView class]]);
        CGFloat baseContentH = scrollView.scrollView.contentSize.height;
        XCTAssertEqual([host enqueueEnvironmentDarkMode:NO
                                                   size:CGSizeMake(390.0, 800.0)
                                                  scale:2.0
                                               safeArea:UIEdgeInsetsZero
                                          keyboardInset:300.0
                                              fontScale:1.0
                                               instance:inst],
                       1);
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertGreaterThanOrEqual((double)scrollView.scrollView.contentSize.height,
                                    (double)baseContentH + 299.0);
        XCTAssertGreaterThan(scrollView.scrollView.bounds.origin.y, 0.0);

        // Dismiss keyboard -> contentHeight restores cleanly.
        XCTAssertEqual([host enqueueEnvironmentDarkMode:NO
                                                   size:CGSizeMake(390.0, 800.0)
                                                  scale:2.0
                                               safeArea:UIEdgeInsetsZero
                                          keyboardInset:0.0
                                              fontScale:1.0
                                               instance:inst],
                       1);
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertEqualWithAccuracy(scrollView.scrollView.contentSize.height, baseContentH, 0.5);

        // 7. Unmount dynamic subtree -> registered image & on_submit callback cleaned up to zero.
        int32_t cbsBefore = basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CALLBACKS);
        dynField = nil;
        XCTAssertTrue([toggleDynBtn triggerPress]);
        XCTAssertEqual(host.activeRegisteredImageCount, 2U);
        XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_REGISTERED_IMAGES), 2);
        XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_ACTIVE_CALLBACKS), cbsBefore - 1);

        // Teardown & strict cleanliness.
        statusView = nil;
        memRgba = nil;
        memPng = nil;
        assetImg = nil;
        tintedImg = nil;
        invalidImg = nil;
        blockedHttp = nil;
        canvas = nil;
        regText = nil;
        boldText = nil;
        reactText = nil;
        centeredText = nil;
        rightText = nil;
        unclampedText = nil;
        clampedText = nil;
        hardNewlineText = nil;
        toggleWeightBtn = nil;
        clippedCard = nil;
        cardParent = nil;
        emailField = nil;
        pwField = nil;
        toggleDynBtn = nil;
        scrollView = nil;

        XCTAssertEqual([host disposeInstance:inst], 1);
        [CATransaction flush];
        XCTAssertTrue([host isPoolClean]);
        XCTAssertEqual(host.activeViewCount, 0U);
        XCTAssertEqual(host.activeRegisteredImageCount, 0U);
        XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount);
        XCTAssertEqual(host.activeCanvasBackingCount, 0);
        XCTAssertEqual([host deinitPool], 0U);
    }

    XCTAssertTrue(awaitWeakObjectNil(&weakClippedCard, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakAssetImage, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakCanvas, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakPwField, 1.0));
    [stage removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

- (void)testMediaFormsFileUriTraversalUnregisterAnd200RoundImageIOZeroLeaks {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 800.0)];
    [window.rootViewController.view addSubview:stage];

    // 1. Write a real 2x2 PNG file to temporary storage and verify file:///, traversal rejection,
    //    and source switch from valid -> missing clears loadedImage.
    static const uint8_t kPng2x2[77] = {
        0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48,
        0x44, 0x52, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00, 0x00, 0x02, 0x08, 0x06, 0x00, 0x00,
        0x00, 0x72, 0xb6, 0x0d, 0x24, 0x00, 0x00, 0x00, 0x14, 0x49, 0x44, 0x41, 0x54, 0x78,
        0x9c, 0x63, 0xf8, 0xcf, 0xc0, 0xf0, 0x1f, 0x0c, 0x81, 0x34, 0x10, 0x30, 0xfc, 0x07,
        0x00, 0x47, 0xca, 0x08, 0xf8, 0x8b, 0x4e, 0x43, 0x85, 0x00, 0x00, 0x00, 0x00, 0x49,
        0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82
    };
    NSString *tmpPngPath = [NSTemporaryDirectory()
        stringByAppendingPathComponent:
            [NSString stringWithFormat:@"basis_ios_file_test_%u.png", arc4random()]];
    XCTAssertTrue([[NSData dataWithBytes:kPng2x2 length:sizeof(kPng2x2)] writeToFile:tmpPngPath
                                                                          atomically:YES]);
    NSString *fileUri = [@"file://" stringByAppendingString:tmpPngPath];

    @autoreleasepool {
        BasisUIHost *fhost = [[BasisUIHost alloc] initWithHostGen:88
                                                      poolStartId:1
                                                rootContainerView:stage];
        fhost.deterministicMeasure = NO;
        XCTAssertTrue(fhost.autoLoadImages);

        uint8_t frame[2048];
        size_t off = BASIS_UI_HEADER_BYTES;
        off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_IMAGE);
        off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_IMAGE);
        off += appendInsertChild(frame + off, 0, 1, 0);
        off += appendInsertChild(frame + off, 0, 2, 1);
        off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 20.0, 20.0);
        off += appendSetLayoutFrame(frame + off, 2, 24.0, 0.0, 20.0, 20.0);
        off += appendSetImageASCII(frame + off, 1, 1, 0U, fileUri.UTF8String);
        off += appendSetImageASCII(frame + off, 2, 2, 0U, "asset://../Article.png");
        initDownlinkHeader(frame, (uint32_t)off, 88, 1, 0, 8, BASIS_UI_FLAG_FULL_SYNC);
        XCTAssertEqual([fhost submitFrameBytes:frame length:(int32_t)off], 1);

        BasisUIImageView *img1 = (BasisUIImageView *)[fhost viewForId:1];
        BasisUIImageView *img2 = (BasisUIImageView *)[fhost viewForId:2];
        XCTAssertTrue([img1 isKindOfClass:[BasisUIImageView class]]);
        XCTAssertTrue([img2 isKindOfClass:[BasisUIImageView class]]);

        XCTAssertTrue(waitUntilCondition(2.0, ^BOOL {
            return img1.loadedImage != nil;
        }), @"file:/// PNG did not decode asynchronously");
        XCTAssertEqual(CGImageGetWidth(img1.loadedImage.CGImage), 2U);
        XCTAssertEqual(CGImageGetHeight(img1.loadedImage.CGImage), 2U);

        // Give traversal task a turn; img2 MUST remain unloaded.
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
        XCTAssertNil(img2.loadedImage);

        // Switch img1 to non-existent file -> clears old loadedImage immediately and stays nil.
        off = BASIS_UI_HEADER_BYTES;
        off += appendSetImageASCII(frame + off, 1, 3, 0U, "file:///nonexistent_basis_image_xyz.png");
        initDownlinkHeader(frame, (uint32_t)off, 88, 2, 1, 1, 0);
        XCTAssertEqual([fhost submitFrameBytes:frame length:(int32_t)off], 1);
        XCTAssertNil(img1.loadedImage);
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
        XCTAssertNil(img1.loadedImage);

        // Register memory://99 -> loads cleanly; then Unregister(99) -> subsequent load fails cleanly.
        off = BASIS_UI_HEADER_BYTES;
        memset(frame + off, 0, 48U);
        putU16LE(frame + off + 0, BASIS_UI_OP_REGISTER_IMAGE);
        putI32LE(frame + off + 4, 48);
        putI32LE(frame + off + 8, 99);
        putI32LE(frame + off + 12, BASIS_UI_IMAGE_FORMAT_RGBA8);
        putI32LE(frame + off + 16, 2);
        putI32LE(frame + off + 20, 2);
        putI32LE(frame + off + 24, 16);
        putI32LE(frame + off + 28, 0);
        for (size_t k = 0U; k < 16U; k++) {
            frame[off + 32U + k] = 0xffU;
        }
        off += 48U;
        off += appendSetImageASCII(frame + off, 1, 4, 0U, "memory://99");
        initDownlinkHeader(frame, (uint32_t)off, 88, 3, 2, 2, 0);
        XCTAssertEqual([fhost submitFrameBytes:frame length:(int32_t)off], 1);
        XCTAssertEqual(fhost.activeRegisteredImageCount, 1U);
        XCTAssertTrue(waitUntilCondition(2.0, ^BOOL {
            return img1.loadedImage != nil;
        }), @"memory://99 did not load asynchronously");

        // Unregister memory://99 first, then re-request -> registry drops to 0 and reload stays nil.
        off = BASIS_UI_HEADER_BYTES;
        memset(frame + off, 0, 16U);
        putU16LE(frame + off + 0, BASIS_UI_OP_UNREGISTER_IMAGE);
        putI32LE(frame + off + 4, 16);
        putI32LE(frame + off + 8, 99);
        putI32LE(frame + off + 12, 0);
        off += 16U;
        initDownlinkHeader(frame, (uint32_t)off, 88, 4, 3, 1, 0);
        XCTAssertEqual([fhost submitFrameBytes:frame length:(int32_t)off], 1);
        XCTAssertEqual(fhost.activeRegisteredImageCount, 0U);

        off = BASIS_UI_HEADER_BYTES;
        off += appendSetImageASCII(frame + off, 1, 5, 0U, "memory://99");
        initDownlinkHeader(frame, (uint32_t)off, 88, 5, 4, 1, 0);
        XCTAssertEqual([fhost submitFrameBytes:frame length:(int32_t)off], 1);
        XCTAssertNil(img1.loadedImage);
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, false);
        XCTAssertNil(img1.loadedImage);

        img1 = nil;
        img2 = nil;
        XCTAssertEqual([fhost deinitPool], 0U);
    }
    [[NSFileManager defaultManager] removeItemAtPath:tmpPngPath error:nil];

    // 2. 200-round high-frequency mount/async-ImageIO/dispose stress -> 0 weak host/view leaks!
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_MEDIA_FORMS), 1);
    NSHashTable *weakTracked = [NSHashTable weakObjectsHashTable];
    for (int32_t round = 0; round < 200; round++) {
        @autoreleasepool {
            BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:(round + 1)
                                                         poolStartId:1
                                                   rootContainerView:stage];
            host.deterministicMeasure = NO;
            host.autoFlushInteractiveEvents = YES;
            host.enableSystemHaptics = NO;
            [weakTracked addObject:host];

            int32_t inst = basis_ui_mount(round + 1, 390.0, 800.0, 2.0, round & 1, 0.0, 0.0, 0.0, 0.0);
            XCTAssertGreaterThan(inst, 0);
            host.activeInstance = inst;
            XCTAssertEqual([host tickInstance:inst], 1);

            BasisUIImageView *assetImg =
                (BasisUIImageView *)[host viewWithAccessibilityLabel:@"AssetImage"];
            BasisUICanvasView *canvas =
                (BasisUICanvasView *)[host viewWithAccessibilityLabel:@"DrawImageCanvas"];
            if (assetImg != nil) {
                [weakTracked addObject:assetImg];
            }
            if (canvas != nil) {
                [weakTracked addObject:canvas];
            }

            // Even rounds let RunLoop process async ImageIO callbacks; odd rounds tear down immediately mid-flight!
            if ((round % 2) == 0) {
                CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.005, false);
            }

            assetImg = nil;
            canvas = nil;
            XCTAssertEqual([host disposeInstance:inst], 1, @"round %d dispose not clean", round);
            XCTAssertTrue([host isPoolClean]);
            XCTAssertEqual(host.activeViewCount, 0U);
            XCTAssertEqual(host.activeRegisteredImageCount, 0U);
            XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount);
            XCTAssertEqual(host.activeCanvasBackingCount, 0);
            XCTAssertEqual([host deinitPool], 0U);
        }
    }

    // Drain any in-flight background decodes & main-queue blocks; verify zero retained hosts/views!
    BOOL drained = waitUntilCondition(3.0, ^BOOL {
        @autoreleasepool {
            [CATransaction flush];
            return weakTracked.allObjects.count == 0U;
        }
    });
    XCTAssertTrue(drained,
                  @"Async ImageIO 200-round stress retained %lu hosts/views",
                  (unsigned long)weakTracked.allObjects.count);
    [stage removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

- (void)testEventSeqSaturationAtInt32Max {
    BasisUIEnsureMoonBitInit();

    int32_t seq = INT32_MAX - 1;
    XCTAssertEqual(basis_ui_next_event_seq(&seq), INT32_MAX - 1);
    XCTAssertEqual(seq, INT32_MAX);
    XCTAssertEqual(basis_ui_next_event_seq(&seq), INT32_MAX);
    XCTAssertEqual(seq, INT32_MAX);
    XCTAssertEqual(basis_ui_next_event_seq(&seq), INT32_MAX);
    XCTAssertEqual(seq, INT32_MAX);

    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:1
                                                 poolStartId:1
                                           rootContainerView:stage];
    host.autoFlushInteractiveEvents = NO;
    int32_t inst = basis_ui_mount(1, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);
    host.activeInstance = inst;
    XCTAssertEqual([host tickInstance:inst], 1);

    BasisUINodeView *incBtn = [host viewWithAccessibilityLabel:@"Increment"];
    XCTAssertNotNil(incBtn);
    host.nextEventSeq = INT32_MAX - 1;
    XCTAssertEqual([host enqueuePressForViewId:incBtn.viewId instance:inst], 1);
    XCTAssertEqual(host.nextEventSeq, INT32_MAX);
    XCTAssertEqual([host enqueuePressForViewId:incBtn.viewId instance:inst], 1);
    XCTAssertEqual(host.nextEventSeq, INT32_MAX);
    XCTAssertEqual([host enqueuePressForViewId:incBtn.viewId instance:inst], 1);
    XCTAssertEqual(host.nextEventSeq, INT32_MAX);
    XCTAssertEqual([host tickInstance:inst], 1);

    [host destroyAllViews];
    XCTAssertEqual([host disposeInstance:inst], 1);
    XCTAssertTrue([host isPoolClean]);
    XCTAssertEqual([host deinitPool], (size_t)0U);
}

static NSData * _Nullable createSolidGrayscalePng(size_t width, size_t height) {
    size_t rowBytes = (width + 7U) / 8U;
    size_t totalBytes = rowBytes * height;
    void *zeros = calloc(1U, totalBytes);
    if (zeros == NULL) {
        return nil;
    }
    CFDataRef raw = CFDataCreateWithBytesNoCopy(
        kCFAllocatorDefault, (const UInt8 *)zeros, (CFIndex)totalBytes, kCFAllocatorMalloc);
    if (raw == NULL) {
        free(zeros);
        return nil;
    }
    CGDataProviderRef provider = CGDataProviderCreateWithCFData(raw);
    CFRelease(raw);
    if (provider == NULL) {
        return nil;
    }
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
    CGImageRef img = CGImageCreate(
        width,
        height,
        1U,
        1U,
        rowBytes,
        cs,
        (CGBitmapInfo)kCGImageAlphaNone,
        provider,
        NULL,
        false,
        kCGRenderingIntentDefault);
    CGColorSpaceRelease(cs);
    CGDataProviderRelease(provider);
    if (img == NULL) {
        return nil;
    }
    NSMutableData *pngData = [NSMutableData data];
    CGImageDestinationRef dest =
        CGImageDestinationCreateWithData((__bridge CFMutableDataRef)pngData, CFSTR("public.png"), 1U, NULL);
    BOOL ok = NO;
    if (dest != NULL) {
        CGImageDestinationAddImage(dest, img, NULL);
        ok = CGImageDestinationFinalize(dest);
        CFRelease(dest);
    }
    CGImageRelease(img);
    return ok ? pngData : nil;
}

static void sampleUIImageCenterRGBA(UIImage *image, uint8_t outRGBA[4]) {
    memset(outRGBA, 0, 4U);
    CGImageRef cg = image.CGImage;
    if (cg == NULL) {
        return;
    }
    size_t w = CGImageGetWidth(cg);
    size_t h = CGImageGetHeight(cg);
    if (w == 0U || h == 0U) {
        return;
    }
    uint8_t *pixels = (uint8_t *)calloc(w * h, 4U);
    if (pixels == NULL) {
        return;
    }
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(
        pixels,
        w,
        h,
        8U,
        w * 4U,
        cs,
        (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (ctx != NULL) {
        CGContextDrawImage(ctx, CGRectMake(0.0, 0.0, (CGFloat)w, (CGFloat)h), cg);
        CGContextRelease(ctx);
        size_t cx = w / 2U;
        size_t cy = h / 2U;
        memcpy(outRGBA, pixels + (cy * w + cx) * 4U, 4U);
    }
    free(pixels);
}

- (void)testImageDecodePrecheckRejectsOversizedPngAndAlphaZeroTintUntinted {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 200.0, 200.0)];
    [window.rootViewController.view addSubview:stage];

    // Part A [Q02-P1-3]: PNGs exceeding 64 MiB decoded budget (5000x5000 = 100 MiB) or
    // BASIS_UI_MAX_IMAGE_DIM (16385x1) must be rejected by CGImageSourceCopyPropertiesAtIndex
    // pre-check in both OP_REGISTER_IMAGE (PNG bytes) and file:/// async decode.
    NSData *overBudgetPng = createSolidGrayscalePng(5000U, 5000U);
    XCTAssertNotNil(overBudgetPng);
    XCTAssertGreaterThan(overBudgetPng.length, 0U);

    NSData *overDimPng = createSolidGrayscalePng((size_t)BASIS_UI_MAX_IMAGE_DIM + 1U, 1U);
    XCTAssertNotNil(overDimPng);
    XCTAssertGreaterThan(overDimPng.length, 0U);

    NSString *tmpOversizedPath = [NSTemporaryDirectory()
        stringByAppendingPathComponent:
            [NSString stringWithFormat:@"basis_ios_oversized_%u.png", arc4random()]];
    XCTAssertTrue([overBudgetPng writeToFile:tmpOversizedPath atomically:YES]);
    NSString *oversizedUri = [@"file://" stringByAppendingString:tmpOversizedPath];

    @autoreleasepool {
        BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:89
                                                     poolStartId:1
                                               rootContainerView:stage];
        host.deterministicMeasure = NO;
        XCTAssertTrue(host.autoLoadImages);

        // 1. OP_REGISTER_IMAGE with 5000x5000 PNG (> 64 MiB) and 16385x1 PNG (> MAX_IMAGE_DIM).
        size_t rec1Len = (32U + overBudgetPng.length + 7U) & ~(size_t)7U;
        size_t rec2Len = (32U + overDimPng.length + 7U) & ~(size_t)7U;
        size_t totalReg = BASIS_UI_HEADER_BYTES + rec1Len + rec2Len;
        NSMutableData *regBuf = [NSMutableData dataWithLength:totalReg];
        uint8_t *rp = (uint8_t *)regBuf.mutableBytes;
        size_t roff = BASIS_UI_HEADER_BYTES;

        putU16LE(rp + roff + 0, (uint16_t)BASIS_UI_OP_REGISTER_IMAGE);
        putI32LE(rp + roff + 4, (int32_t)rec1Len);
        putI32LE(rp + roff + 8, 501);
        putI32LE(rp + roff + 12, BASIS_UI_IMAGE_FORMAT_PNG);
        putI32LE(rp + roff + 16, 0);
        putI32LE(rp + roff + 20, 0);
        putI32LE(rp + roff + 24, (int32_t)overBudgetPng.length);
        putI32LE(rp + roff + 28, 0);
        memcpy(rp + roff + 32, overBudgetPng.bytes, overBudgetPng.length);
        roff += rec1Len;

        putU16LE(rp + roff + 0, (uint16_t)BASIS_UI_OP_REGISTER_IMAGE);
        putI32LE(rp + roff + 4, (int32_t)rec2Len);
        putI32LE(rp + roff + 8, 502);
        putI32LE(rp + roff + 12, BASIS_UI_IMAGE_FORMAT_PNG);
        putI32LE(rp + roff + 16, 0);
        putI32LE(rp + roff + 20, 0);
        putI32LE(rp + roff + 24, (int32_t)overDimPng.length);
        putI32LE(rp + roff + 28, 0);
        memcpy(rp + roff + 32, overDimPng.bytes, overDimPng.length);
        roff += rec2Len;

        initDownlinkHeader(rp, (uint32_t)roff, 89, 1, 0, 2, BASIS_UI_FLAG_FULL_SYNC);
        XCTAssertEqual([host submitFrameBytes:rp length:(int32_t)roff], 1);
        XCTAssertEqual(host.activeRegisteredImageCount, 0U,
                       @"Oversized PNGs exceeding 64 MiB or MAX_IMAGE_DIM must be rejected");

        // 2. file:/// async decode of 5000x5000 PNG (> 64 MiB) must be rejected.
        uint8_t frame[2048];
        size_t off = BASIS_UI_HEADER_BYTES;
        off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_IMAGE);
        off += appendInsertChild(frame + off, 0, 1, 0);
        off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 20.0, 20.0);
        off += appendSetImageASCII(frame + off, 1, 1, 0U, oversizedUri.UTF8String);
        initDownlinkHeader(frame, (uint32_t)off, 89, 2, 1, 4, 0);
        XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

        BasisUIImageView *imgView = (BasisUIImageView *)[host viewForId:1];
        XCTAssertTrue([imgView isKindOfClass:[BasisUIImageView class]]);
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.25, false);
        XCTAssertNil(imgView.loadedImage,
                     @"Oversized 5000x5000 file:/// PNG (> 64 MiB) must not decode");

        // Part B [Q02-P2-1]: imageTintRGBA with alpha == 0 (e.g. 0xff000000) must NOT tint,
        // matching Android `(tintArgb >>> 24) != 0`; opaque tint (0xff0000ff) must tint red.
        uint8_t greenPixels[16];
        for (size_t i = 0U; i < 4U; i++) {
            greenPixels[i * 4U + 0U] = 0x00U;
            greenPixels[i * 4U + 1U] = 0xffU;
            greenPixels[i * 4U + 2U] = 0x00U;
            greenPixels[i * 4U + 3U] = 0xffU;
        }
        off = BASIS_UI_HEADER_BYTES;
        memset(frame + off, 0, 48U);
        putU16LE(frame + off + 0, (uint16_t)BASIS_UI_OP_REGISTER_IMAGE);
        putI32LE(frame + off + 4, 48);
        putI32LE(frame + off + 8, 77);
        putI32LE(frame + off + 12, BASIS_UI_IMAGE_FORMAT_RGBA8);
        putI32LE(frame + off + 16, 2);
        putI32LE(frame + off + 20, 2);
        putI32LE(frame + off + 24, 16);
        putI32LE(frame + off + 28, 0);
        memcpy(frame + off + 32, greenPixels, 16U);
        off += 48U;
        off += appendSetImageASCII(frame + off, 1, 2, 0xff000000U, "memory://77");
        initDownlinkHeader(frame, (uint32_t)off, 89, 3, 2, 2, 0);
        XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
        XCTAssertTrue(waitUntilCondition(2.0, ^BOOL {
            return imgView.loadedImage != nil;
        }), @"memory://77 green 2x2 image did not load");

        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
        fmt.scale = 1.0;
        fmt.opaque = NO;
        UIGraphicsImageRenderer *renderer =
            [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(20.0, 20.0) format:fmt];
        UIImage *alphaZeroRendered = [renderer imageWithActions:^(UIGraphicsImageRendererContext *rctx) {
            (void)rctx;
            [imgView drawRect:imgView.bounds];
        }];
        uint8_t pxZero[4] = {0, 0, 0, 0};
        sampleUIImageCenterRGBA(alphaZeroRendered, pxZero);
        XCTAssertGreaterThanOrEqual(pxZero[3], 250U,
                                    @"alpha==0 tint (0xff000000) must leave image opaque untinted");
        XCTAssertGreaterThanOrEqual(pxZero[1], 250U,
                                    @"alpha==0 tint (0xff000000) must preserve green source channel");
        XCTAssertLessThanOrEqual(pxZero[0], 5U,
                                 @"alpha==0 tint (0xff000000) must not apply red tint");

        // Now apply opaque red tint (0xff0000ff) with same request/source -> must tint solid red.
        off = BASIS_UI_HEADER_BYTES;
        off += appendSetImageASCII(frame + off, 1, 2, 0xff0000ffU, "memory://77");
        initDownlinkHeader(frame, (uint32_t)off, 89, 4, 3, 1, 0);
        XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
        XCTAssertNotNil(imgView.loadedImage);

        UIImage *opaqueTintRendered = [renderer imageWithActions:^(UIGraphicsImageRendererContext *rctx) {
            (void)rctx;
            [imgView drawRect:imgView.bounds];
        }];
        uint8_t pxRed[4] = {0, 0, 0, 0};
        sampleUIImageCenterRGBA(opaqueTintRendered, pxRed);
        XCTAssertGreaterThanOrEqual(pxRed[3], 250U);
        XCTAssertGreaterThanOrEqual(pxRed[0], 250U);
        XCTAssertLessThanOrEqual(pxRed[1], 5U);

        imgView = nil;
        XCTAssertEqual([host deinitPool], 0U);
    }
    [[NSFileManager defaultManager] removeItemAtPath:tmpOversizedPath error:nil];
    [stage removeFromSuperview];
}

- (void)testModalDialogRolesTwoLevelIsolationFocusRestoreAndMultiPageBottomSheet {
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    UIView *stage = [[UIView alloc] initWithFrame:window.bounds];
    [window addSubview:stage];
    [window makeKeyAndVisible];

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:95
                                                 poolStartId:1
                                           rootContainerView:stage];
    uint8_t frame[8192];

    // Frame 1: Stack(1) -> [
    //   BaseBox(2) -> BaseField(3),
    //   BottomSheet(4) -> [SheetPage1(41), SheetPage2(42) -> SheetField(43)],
    //   ModalDialog(5) -> ModalWrapper(50) -> [Backdrop(51, pointerEvents), DialogCard(52, A11Y_DIALOG)],
    //   ModalDialog(6) -> AlertCard(61, A11Y_ALERT)
    // ]
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_STACK);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 3, BASIS_UI_VIEW_TEXT_FIELD);
    off += appendCreateView(frame + off, 4, BASIS_UI_VIEW_BOTTOM_SHEET);
    off += appendCreateView(frame + off, 41, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 42, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 43, BASIS_UI_VIEW_TEXT_FIELD);
    off += appendCreateView(frame + off, 5, BASIS_UI_VIEW_MODAL_DIALOG);
    off += appendCreateView(frame + off, 50, BASIS_UI_VIEW_STACK);
    off += appendCreateView(frame + off, 51, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 52, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 6, BASIS_UI_VIEW_MODAL_DIALOG);
    off += appendCreateView(frame + off, 61, BASIS_UI_VIEW_BOX);

    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 2, 0);
    off += appendInsertChild(frame + off, 2, 3, 0);
    off += appendInsertChild(frame + off, 1, 4, 1);
    off += appendInsertChild(frame + off, 4, 41, 0);
    off += appendInsertChild(frame + off, 4, 42, 1);
    off += appendInsertChild(frame + off, 42, 43, 0);
    off += appendInsertChild(frame + off, 1, 5, 2);
    off += appendInsertChild(frame + off, 5, 50, 0);
    off += appendInsertChild(frame + off, 50, 51, 0);
    off += appendInsertChild(frame + off, 50, 52, 1);
    off += appendInsertChild(frame + off, 1, 6, 3);
    off += appendInsertChild(frame + off, 6, 61, 0);

    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 3, 12.0, 20.0, 360.0, 36.0);
    off += appendSetLayoutFrame(frame + off, 4, 0.0, 200.0, 390.0, 400.0);
    off += appendSetLayoutFrame(frame + off, 41, 0.0, 0.0, 390.0, 400.0);
    off += appendSetLayoutFrame(frame + off, 42, 0.0, 0.0, 390.0, 400.0);
    off += appendSetLayoutFrame(frame + off, 43, 12.0, 24.0, 360.0, 36.0);
    off += appendSetLayoutFrame(frame + off, 5, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 50, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 51, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 52, 40.0, 180.0, 310.0, 240.0);
    off += appendSetLayoutFrame(frame + off, 6, 0.0, 0.0, 390.0, 600.0);
    off += appendSetLayoutFrame(frame + off, 61, 60.0, 200.0, 270.0, 200.0);

    off += appendSetBoxStyleWithFlags(
        frame + off, 51, 0x00000080U, BASIS_UI_A11Y_GROUP, "Modal Overlay Backdrop",
        BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS);
    off += appendSetBoxStyle(frame + off, 52, 0xffffffffU, BASIS_UI_A11Y_DIALOG, "Confirm Dialog");
    off += appendSetBoxStyle(frame + off, 61, 0xffffffffU, BASIS_UI_A11Y_ALERT, "Danger Alert");
    off += appendSetTextInputPropsASCII(
        frame + off, 3, 0, 0, 0, -1, -1,
        BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION | BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
        BASIS_UI_AUTOFILL_NONE, "base", "Base");
    off += appendSetTextInputPropsASCII(
        frame + off, 43, 0, 0, 0, -1, -1,
        BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION | BASIS_UI_TEXT_INPUT_FLAG_EDITABLE,
        BASIS_UI_AUTOFILL_NONE, "sheet", "Sheet");
    off += appendSetNavOverlayProps(frame + off, 4, 0, 0, 0, 0.0);
    off += appendSetNavOverlayProps(frame + off, 5, 0, 0, 0, 0.0);
    off += appendSetNavOverlayProps(frame + off, 6, 0, 0, 0, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 95, 1, 0, 47, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    [stage layoutIfNeeded];

    BasisUINodeView *baseBox = [host viewForId:2];
    BasisUITextFieldView *baseField = (BasisUITextFieldView *)[host viewForId:3];
    BasisUIBottomSheetView *sheet = (BasisUIBottomSheetView *)[host viewForId:4];
    BasisUINodeView *sheetPage1 = [host viewForId:41];
    BasisUINodeView *sheetPage2 = [host viewForId:42];
    BasisUITextFieldView *sheetField = (BasisUITextFieldView *)[host viewForId:43];
    BasisUIModalDialogView *modal5 = (BasisUIModalDialogView *)[host viewForId:5];
    BasisUINodeView *backdrop5 = [host viewForId:51];
    BasisUINodeView *dialogCard5 = [host viewForId:52];
    BasisUIModalDialogView *modal6 = (BasisUIModalDialogView *)[host viewForId:6];
    BasisUINodeView *alertCard6 = [host viewForId:61];

    XCTAssertTrue([modal5 isKindOfClass:[BasisUIModalDialogView class]]);
    XCTAssertTrue([modal6 isKindOfClass:[BasisUIModalDialogView class]]);
    XCTAssertEqual(modal5.gestureRecognizers.count, 0U);
    XCTAssertEqual(modal6.gestureRecognizers.count, 0U);
    XCTAssertFalse(modal5.isModalOpen);
    XCTAssertFalse(modal5.userInteractionEnabled);
    XCTAssertEqual(dialogCard5.a11yRole, BASIS_UI_A11Y_DIALOG);
    XCTAssertFalse(dialogCard5.isAccessibilityElement);
    XCTAssertEqual(alertCard6.a11yRole, BASIS_UI_A11Y_ALERT);
    XCTAssertFalse(alertCard6.isAccessibilityElement);
    XCTAssertTrue([baseField.textField becomeFirstResponder]);
    XCTAssertNil([modal5 hitTest:CGPointMake(20.0, 20.0) withEvent:nil]);

    // Frame 2: Open BottomSheet with 2 pages (active = 42) -> only page 42 visible & interactive.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(
        frame + off, 4, 42, 0,
        BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 95, 2, 1, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertTrue(baseBox.a11yIsolated);
    XCTAssertFalse(baseField.textField.isFirstResponder);
    XCTAssertFalse(sheet.a11yIsolated);
    XCTAssertTrue(sheet.accessibilityViewIsModal);
    XCTAssertTrue(sheetPage1.a11yIsolated);
    XCTAssertTrue(sheetPage1.hidden);
    XCTAssertFalse(sheetPage2.a11yIsolated);
    XCTAssertFalse(sheetPage2.hidden);
    XCTAssertTrue([sheetField.textField becomeFirstResponder]);

    // Frame 3: Open ModalDialog(5) with progress=0.75 -> beats Sheet(4), zero vertical translation.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(
        frame + off, 5, 50, 1,
        BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE, 0.75);
    initDownlinkHeader(frame, (uint32_t)off, 95, 3, 2, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertTrue(modal5.isModalOpen);
    XCTAssertTrue(modal5.userInteractionEnabled);
    XCTAssertFalse(modal5.a11yIsolated);
    XCTAssertTrue(modal5.accessibilityViewIsModal);
    XCTAssertTrue(CATransform3DEqualToTransform(modal5.layer.sublayerTransform, CATransform3DIdentity));
    XCTAssertTrue(sheet.a11yIsolated);
    XCTAssertFalse(sheet.accessibilityViewIsModal);
    XCTAssertFalse(sheetField.textField.isFirstResponder);
    XCTAssertTrue(baseBox.a11yIsolated);
    XCTAssertEqual([modal5 hitTest:CGPointMake(10.0, 10.0) withEvent:nil], backdrop5);

    // Frame 4: Open ModalDialog(6) -> topmost modal isolates lower ModalDialog(5), Sheet(4), BaseBox(2).
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(
        frame + off, 6, 61, 1,
        BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 95, 4, 3, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(modal6.a11yIsolated);
    XCTAssertTrue(modal6.accessibilityViewIsModal);
    XCTAssertTrue(modal5.a11yIsolated);
    XCTAssertFalse(modal5.accessibilityViewIsModal);
    XCTAssertTrue(sheet.a11yIsolated);
    XCTAssertTrue(baseBox.a11yIsolated);

    // Frame 5: Close ModalDialog(6) with RESTORE_FOCUS -> restores ModalDialog(5), Sheet(4) stays isolated.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(
        frame + off, 6, 0, 0,
        BASIS_UI_NAV_FLAG_RESTORE_FOCUS, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 95, 5, 4, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertEqual(modal6.focusRestoreCount, 1);
    XCTAssertFalse(modal5.a11yIsolated);
    XCTAssertTrue(modal5.accessibilityViewIsModal);
    XCTAssertTrue(sheet.a11yIsolated);
    XCTAssertTrue(baseBox.a11yIsolated);

    // Frame 6: Close ModalDialog(5) with RESTORE_FOCUS -> restores Sheet(4) & SheetField(43), BaseBox stays isolated.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(
        frame + off, 5, 0, 0,
        BASIS_UI_NAV_FLAG_RESTORE_FOCUS, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 95, 6, 5, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(modal5.isModalOpen);
    XCTAssertFalse(modal5.userInteractionEnabled);
    XCTAssertFalse(modal5.accessibilityViewIsModal);
    XCTAssertFalse(sheet.a11yIsolated);
    XCTAssertTrue(sheet.accessibilityViewIsModal);
    XCTAssertTrue(sheetField.textField.isFirstResponder);
    XCTAssertTrue(baseBox.a11yIsolated);

    // Frame 7: Dismiss BottomSheet(4) removing both pages (full-stack commit) -> restores BaseBox(2) & un-hides pages.
    off = BASIS_UI_HEADER_BYTES;
    off += appendRemoveChild(frame + off, 4, 41);
    off += appendRemoveChild(frame + off, 4, 42);
    off += appendSetNavOverlayProps(
        frame + off, 4, 0, 0,
        BASIS_UI_NAV_FLAG_RESTORE_FOCUS, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 95, 7, 6, 3, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(sheetPage1.hidden);
    XCTAssertFalse(sheetPage2.hidden);
    XCTAssertFalse(baseBox.a11yIsolated);
    XCTAssertTrue(baseField.textField.isFirstResponder);
    XCTAssertFalse(modal5.userInteractionEnabled);
    XCTAssertFalse(modal6.userInteractionEnabled);

    // Frame 8: Modal(5) opened BEFORE Sheet(4) (lower child index) still beats Sheet(4).
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetNavOverlayProps(frame + off, 5, 50, 1, BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE, 0.0);
    off += appendSetNavOverlayProps(
        frame + off, 4, 0, 0,
        BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE | BASIS_UI_NAV_FLAG_SHEET_OPEN, 0.0);
    initDownlinkHeader(frame, (uint32_t)off, 95, 8, 7, 2, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(modal5.a11yIsolated);
    XCTAssertTrue(modal5.accessibilityViewIsModal);
    XCTAssertTrue(sheet.a11yIsolated);
    XCTAssertFalse(sheet.accessibilityViewIsModal);
    XCTAssertTrue(baseBox.a11yIsolated);

    // Cleanup: destroy modal(5) while open -> Sheet(4) immediately becomes unisolated.
    off = BASIS_UI_HEADER_BYTES;
    off += appendRemoveChild(frame + off, 1, 5);
    putU16LE(frame + off + 0, (uint16_t)BASIS_UI_OP_DESTROY_VIEW);
    putU16LE(frame + off + 2, 0U);
    putU32LE(frame + off + 4, 16U);
    putI32LE(frame + off + 8, 5);
    putI32LE(frame + off + 12, 0);
    off += 16U;
    initDownlinkHeader(frame, (uint32_t)off, 95, 9, 8, 2, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(sheet.a11yIsolated);
    XCTAssertTrue(sheet.accessibilityViewIsModal);
    XCTAssertTrue(baseBox.a11yIsolated);

    [host destroyAllViews];
    XCTAssertTrue([host isPoolClean]);
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

- (void)testModalDialogRealTouchBackdropAndMultiPageBottomSheetGestureDismissEndToEnd {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 700.0)];
    [window.rootViewController.view addSubview:stage];

    __weak BasisUIModalDialogView *weakModal = nil;
    __weak BasisUIBottomSheetView *weakSheet = nil;
    @autoreleasepool {
        BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:97
                                                     poolStartId:1
                                               rootContainerView:stage];
        host.deterministicMeasure = NO;
        host.enableSystemHaptics = NO;
        host.autoFlushInteractiveEvents = NO;

        XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_MODAL_SHEET_INTERACTIVE), 1);
        int32_t inst = basis_ui_mount(97, 390.0, 700.0, 2.0, 0, 20.0, 0.0, 16.0, 0.0);
        XCTAssertGreaterThan(inst, 0);
        host.activeInstance = inst;
        XCTAssertEqual([host tickInstance:inst], 1);
        [stage layoutIfNeeded];

        BasisUINodeView *baseContent = [host viewWithAccessibilityLabel:@"Base Content"];
        BasisUITextView *statusText =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"Interactive Status"];
        BasisUIBottomSheetView *sheet =
            (BasisUIBottomSheetView *)[host viewWithAccessibilityLabel:@"Interactive BottomSheet"];
        BasisUIModalDialogView *modal =
            (BasisUIModalDialogView *)[host viewWithAccessibilityLabel:@"Interactive ModalDialog"];
        BasisUIButtonView *openSheetBtn =
            (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Open Two-Page Sheet"];

        XCTAssertTrue([baseContent isKindOfClass:[BasisUINodeView class]]);
        XCTAssertTrue([statusText isKindOfClass:[BasisUITextView class]]);
        XCTAssertTrue([sheet isKindOfClass:[BasisUIBottomSheetView class]]);
        XCTAssertTrue([modal isKindOfClass:[BasisUIModalDialogView class]]);
        XCTAssertTrue([openSheetBtn isKindOfClass:[BasisUIButtonView class]]);
        XCTAssertNotNil(sheet.dismissPanGesture);
        XCTAssertEqual(modal.gestureRecognizers.count, 0U);
        weakModal = modal;
        weakSheet = sheet;

        // 1. Open 2-page BottomSheet -> only page 2 visible & unisolated, page 1 hidden & isolated.
        XCTAssertTrue([openSheetBtn triggerPress]);
        XCTAssertEqual([host tickInstance:inst], 1);
        [stage layoutIfNeeded];

        XCTAssertEqual(sheet.contentContainerView.subviews.count, 2U);
        BasisUINodeView *sheetPage1 = (BasisUINodeView *)sheet.contentContainerView.subviews[0];
        BasisUINodeView *sheetPage2 = (BasisUINodeView *)sheet.contentContainerView.subviews[1];
        XCTAssertTrue(baseContent.a11yIsolated);
        XCTAssertFalse(sheet.a11yIsolated);
        XCTAssertTrue(sheetPage1.hidden);
        XCTAssertTrue(sheetPage1.a11yIsolated);
        XCTAssertFalse(sheetPage2.hidden);
        XCTAssertFalse(sheetPage2.a11yIsolated);
        XCTAssertTrue([statusText.renderedText containsString:@"SD:2 SDM:0 P1D:0 P2D:0"]);

        // 2. Present non-dismissible Alert ModalDialog over the open 2-page BottomSheet.
        BasisUIButtonView *sheetLockedBtn =
            (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Sheet Present Locked Alert"];
        XCTAssertTrue([sheetLockedBtn isKindOfClass:[BasisUIButtonView class]]);
        XCTAssertTrue([sheetLockedBtn triggerPress]);
        XCTAssertEqual([host tickInstance:inst], 1);
        [stage layoutIfNeeded];

        XCTAssertTrue(modal.isModalOpen);
        XCTAssertFalse(modal.a11yIsolated);
        XCTAssertTrue(modal.accessibilityViewIsModal);
        XCTAssertTrue(sheet.a11yIsolated);
        XCTAssertTrue(baseContent.a11yIsolated);

        BasisUINodeView *alertCard = [host viewWithAccessibilityLabel:@"Locked Alert Card"];
        BasisUINodeView *lockedBackdrop =
            [host viewWithAccessibilityLabel:@"Modal Overlay Backdrop"];
        XCTAssertNotNil(alertCard);
        XCTAssertNotNil(lockedBackdrop);
        XCTAssertEqual(alertCard.a11yRole, BASIS_UI_A11Y_ALERT);
        XCTAssertTrue(lockedBackdrop.pointerEventsEnabled);
        XCTAssertEqual([modal hitTest:CGPointMake(12.0, 12.0) withEvent:nil], lockedBackdrop);

        // 3. Real UIKit touch (touchesBegan + touchesEnded) on non-dismissible backdrop MUST NOT dismiss!
        BasisUIRealTouch *lockedTouch =
            [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(12.0, 12.0)];
        NSSet<UITouch *> *lockedTouchSet = [NSSet setWithObject:lockedTouch];
        [lockedBackdrop touchesBegan:lockedTouchSet withEvent:nil];
        [lockedBackdrop touchesEnded:lockedTouchSet withEvent:nil];
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertTrue(modal.isModalOpen);
        XCTAssertTrue([statusText.renderedText containsString:@"MO:1 MK:locked_alert MDM:0 MC:0 MD:0 BT:0"]);

        // VoiceOver escape on non-dismissible modal MUST also be blocked!
        (void)[modal accessibilityPerformEscape];
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertTrue(modal.isModalOpen);
        XCTAssertTrue([statusText.renderedText containsString:@"MO:1 MK:locked_alert MDM:0 MC:0 MD:0"]);

        // 4. Replace with dismissible Dialog modal -> real UIKit touch on backdrop MUST dismiss!
        BasisUIButtonView *replaceBtn =
            (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Replace With Dismissible"];
        XCTAssertTrue([replaceBtn isKindOfClass:[BasisUIButtonView class]]);
        XCTAssertTrue([replaceBtn triggerPress]);
        XCTAssertEqual([host tickInstance:inst], 1);
        // Departing modal entry disposes in on_frame_accepted() after host confirms DestroyView;
        // tick once more to flush the cleanup's reactive MD:1 counter update.
        XCTAssertEqual([host tickInstance:inst], 1);
        [stage layoutIfNeeded];

        BasisUINodeView *dialogCard = [host viewWithAccessibilityLabel:@"Dismissible Dialog Card"];
        BasisUINodeView *openBackdrop =
            [host viewWithAccessibilityLabel:@"Modal Overlay Backdrop"];
        XCTAssertNotNil(dialogCard);
        XCTAssertNotNil(openBackdrop);
        XCTAssertEqual(dialogCard.a11yRole, BASIS_UI_A11Y_DIALOG);
        XCTAssertEqual([modal hitTest:CGPointMake(12.0, 12.0) withEvent:nil], openBackdrop);
        XCTAssertTrue([statusText.renderedText containsString:@"MO:1 MK:dismissible_dialog MDM:0 MC:0 MD:1"]);

        // Cancelled touch must NOT dismiss.
        BasisUIRealTouch *cancelTouch =
            [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(12.0, 12.0)];
        NSSet<UITouch *> *cancelTouchSet = [NSSet setWithObject:cancelTouch];
        [openBackdrop touchesBegan:cancelTouchSet withEvent:nil];
        [openBackdrop touchesCancelled:cancelTouchSet withEvent:nil];
        [openBackdrop touchesEnded:cancelTouchSet withEvent:nil];
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertTrue(modal.isModalOpen);

        // Real completed touch (touchesBegan + touchesEnded) MUST dismiss modal & restore BottomSheet!
        BasisUIRealTouch *dismissTouch =
            [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(12.0, 12.0)];
        NSSet<UITouch *> *dismissTouchSet = [NSSet setWithObject:dismissTouch];
        [openBackdrop touchesBegan:dismissTouchSet withEvent:nil];
        [openBackdrop touchesEnded:dismissTouchSet withEvent:nil];
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertEqual([host tickInstance:inst], 1);
        [stage layoutIfNeeded];

        XCTAssertFalse(modal.isModalOpen);
        XCTAssertFalse(modal.userInteractionEnabled);
        XCTAssertFalse(sheet.a11yIsolated);
        XCTAssertTrue(sheet.accessibilityViewIsModal);
        XCTAssertTrue(baseContent.a11yIsolated);
        XCTAssertTrue([statusText.renderedText containsString:@"MO:0 MK: MDM:1 MC:0 MD:2"]);

        // 5. Re-open dismissible modal from BottomSheet and dismiss via VoiceOver accessibilityPerformEscape.
        BasisUIButtonView *sheetDismissibleBtn =
            (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Sheet Present Dismissible"];
        XCTAssertTrue([sheetDismissibleBtn isKindOfClass:[BasisUIButtonView class]]);
        XCTAssertTrue([sheetDismissibleBtn triggerPress]);
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertTrue(modal.isModalOpen);

        XCTAssertTrue([modal accessibilityPerformEscape]);
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertEqual([host tickInstance:inst], 1);
        [stage layoutIfNeeded];
        XCTAssertFalse(modal.isModalOpen);
        XCTAssertFalse(sheet.a11yIsolated);
        XCTAssertTrue([statusText.renderedText containsString:@"MO:0 MK: MDM:2 MC:1 MD:3"]);

        // 6. Real interactive gesture transaction on 2-page BottomSheet -> full-stack disposal!
        int32_t sheetTxId = [sheet beginInteractiveTransaction];
        XCTAssertGreaterThan(sheetTxId, 0);
        XCTAssertTrue([sheet updateInteractiveTransactionProgress:0.65]);
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertTrue([sheet commitInteractiveTransaction]);
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertEqual([host tickInstance:inst], 1);
        [stage layoutIfNeeded];

        XCTAssertEqual(sheet.contentContainerView.subviews.count, 0U);
        XCTAssertFalse(baseContent.a11yIsolated);
        XCTAssertTrue([statusText.renderedText containsString:@"SD:0 SDM:1 P1D:1 P2D:1"]);

        baseContent = nil;
        statusText = nil;
        sheet = nil;
        modal = nil;
        openSheetBtn = nil;
        sheetPage1 = nil;
        sheetPage2 = nil;
        sheetLockedBtn = nil;
        alertCard = nil;
        lockedBackdrop = nil;
        replaceBtn = nil;
        dialogCard = nil;
        openBackdrop = nil;
        sheetDismissibleBtn = nil;

        XCTAssertEqual([host disposeInstance:inst], 1);
        XCTAssertTrue([host isPoolClean]);
        XCTAssertEqual(host.activeViewCount, 0U);
        XCTAssertEqual([host deinitPool], 0U);
        [CATransaction flush];
    }

    XCTAssertTrue(awaitWeakObjectNil(&weakModal, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakSheet, 1.0));
    XCTAssertNil(weakModal);
    XCTAssertNil(weakSheet);
    [stage removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

- (void)testKeyboardDismissOnTapOutsideScrollDragButtonPreservationAndInputSwitching {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 600.0)];
    [window.rootViewController.view addSubview:stage];

    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_LIST_EDITOR_GOLDEN), 1);

    __weak BasisUIHost *weakHost = nil;
    __weak UITapGestureRecognizer *weakTap = nil;
    @autoreleasepool {
        BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:88
                                                     poolStartId:1
                                               rootContainerView:stage];
        host.deterministicMeasure = YES;
        host.enableSystemHaptics = NO;
        host.autoFlushInteractiveEvents = NO;
        weakHost = host;

        UITapGestureRecognizer *tap = host.keyboardDismissTapGesture;
        XCTAssertNotNil(tap);
        weakTap = tap;
        XCTAssertEqual(tap.delegate, host);
        XCTAssertFalse(tap.cancelsTouchesInView);
        XCTAssertFalse(tap.delaysTouchesBegan);
        XCTAssertFalse(tap.delaysTouchesEnded);
        XCTAssertTrue([stage.gestureRecognizers containsObject:tap]);

        int32_t inst = basis_ui_mount(88, 390.0, 600.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
        XCTAssertGreaterThan(inst, 0);
        host.activeInstance = inst;
        XCTAssertEqual([host tickInstance:inst], 1);
        [stage layoutIfNeeded];

        BasisUIScrollView *vl =
            (BasisUIScrollView *)[host viewWithAccessibilityLabel:@"Main Virtual List"];
        BasisUITextView *header =
            (BasisUITextView *)[host viewWithAccessibilityLabel:@"List Header Title"];
        BasisUIButtonView *sendLikeBtn =
            (BasisUIButtonView *)[host viewWithAccessibilityLabel:@"Btn Head Insert"];
        BasisUITextFieldView *inp1 =
            (BasisUITextFieldView *)[host viewWithAccessibilityLabel:@"Input 1"];
        BasisUITextFieldView *inp2 =
            (BasisUITextFieldView *)[host viewWithAccessibilityLabel:@"Input 2"];
        BasisUIMultilineTextFieldView *inp3 =
            (BasisUIMultilineTextFieldView *)[host viewWithAccessibilityLabel:@"Input 3"];

        XCTAssertTrue([vl isKindOfClass:[BasisUIScrollView class]]);
        XCTAssertTrue([header isKindOfClass:[BasisUITextView class]]);
        XCTAssertTrue([sendLikeBtn isKindOfClass:[BasisUIButtonView class]]);
        XCTAssertTrue([inp1 isKindOfClass:[BasisUITextFieldView class]]);
        XCTAssertTrue([inp2 isKindOfClass:[BasisUITextFieldView class]]);
        XCTAssertTrue([inp3 isKindOfClass:[BasisUIMultilineTextFieldView class]]);

        // 1. ScrollView enables native drag-to-dismiss keyboard mode.
        XCTAssertEqual(vl.scrollView.keyboardDismissMode, UIScrollViewKeyboardDismissModeOnDrag);

        // Helper block to verify delegate decision & trigger real UITapGestureRecognizer handler.
        BOOL (^simulateTapOnView)(UIView *) = ^BOOL(UIView *targetView) {
            BasisUIRealTouch *touch =
                [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(8.0, 8.0)
                                                        view:targetView];
            BOOL shouldReceive = [host gestureRecognizer:tap shouldReceiveTouch:touch];
            if (shouldReceive) {
                tap.state = UIGestureRecognizerStateEnded;
                XCTAssertEqual(tap.state, UIGestureRecognizerStateEnded);
                [host handleKeyboardDismissTap:tap];
                tap.state = UIGestureRecognizerStatePossible;
            }
            return shouldReceive;
        };

        // 2. Single-line BasisUITextFieldView becomes firstResponder -> scroll offscreen pins row
        //    in MoonBit -> tapping outside (static text / root / scrollView) resigns firstResponder
        //    and syncs focused == false back to MoonBit (unpinning the row).
        XCTAssertTrue([inp1.textField becomeFirstResponder]);
        XCTAssertTrue(inp1.textField.isFirstResponder);
        [host synchronizeDirtyInputsForInstance:inst];
        XCTAssertEqual([host tickInstance:inst], 1);
        [vl setScrollOffset:CGPointMake(0.0, 2000.0) dragging:YES decelerating:NO];
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS), 1);

        XCTAssertTrue(simulateTapOnView(header));
        XCTAssertFalse(inp1.textField.isFirstResponder);
        [host synchronizeDirtyInputsForInstance:inst];
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS), 0);

        // Scroll back to top and verify tapping rootContainerView & BasisUIScrollView also dismisses
        // a focused BasisUIMultilineTextFieldView and syncs focused == false to MoonBit.
        [vl setScrollOffset:CGPointMake(0.0, 0.0) dragging:NO decelerating:NO];
        XCTAssertEqual([host tickInstance:inst], 1);
        inp1 = (BasisUITextFieldView *)[host viewWithAccessibilityLabel:@"Input 1"];
        inp2 = (BasisUITextFieldView *)[host viewWithAccessibilityLabel:@"Input 2"];
        inp3 = (BasisUIMultilineTextFieldView *)[host viewWithAccessibilityLabel:@"Input 3"];
        XCTAssertNotNil(inp1);
        XCTAssertNotNil(inp2);
        XCTAssertNotNil(inp3);

        XCTAssertTrue([inp3.textView becomeFirstResponder]);
        XCTAssertTrue(inp3.textView.isFirstResponder);
        [host synchronizeDirtyInputsForInstance:inst];
        XCTAssertEqual([host tickInstance:inst], 1);
        [vl setScrollOffset:CGPointMake(0.0, 2000.0) dragging:YES decelerating:NO];
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS), 1);

        XCTAssertTrue(simulateTapOnView(vl.scrollView));
        XCTAssertFalse(inp3.textView.isFirstResponder);
        [host synchronizeDirtyInputsForInstance:inst];
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_VL_PINNED_ROWS), 0);

        // Scroll back to top for button preservation & A -> B input switching.
        [vl setScrollOffset:CGPointMake(0.0, 0.0) dragging:NO decelerating:NO];
        XCTAssertEqual([host tickInstance:inst], 1);
        inp1 = (BasisUITextFieldView *)[host viewWithAccessibilityLabel:@"Input 1"];
        inp2 = (BasisUITextFieldView *)[host viewWithAccessibilityLabel:@"Input 2"];
        inp3 = (BasisUIMultilineTextFieldView *)[host viewWithAccessibilityLabel:@"Input 3"];
        XCTAssertNotNil(inp1);
        XCTAssertNotNil(inp2);
        XCTAssertNotNil(inp3);

        // 3. While input is firstResponder, tapping BasisUIButtonView (e.g. chat Send button)
        //    must be rejected by keyboardDismissTapGesture, deliver Press normally, and NOT blur input.
        XCTAssertTrue([inp1.textField becomeFirstResponder]);
        XCTAssertTrue(inp1.textField.isFirstResponder);
        [host synchronizeDirtyInputsForInstance:inst];
        XCTAssertEqual([host tickInstance:inst], 1);
        NSString *headerBeforeBtn = [header.renderedText copy];

        XCTAssertFalse(simulateTapOnView(sendLikeBtn));
        UIButton *rawControl = [UIButton buttonWithType:UIButtonTypeSystem];
        [stage addSubview:rawControl];
        XCTAssertFalse(simulateTapOnView(rawControl));
        [rawControl removeFromSuperview];

        BasisUIRealTouch *btnTouch =
            [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(10.0, 10.0) view:sendLikeBtn];
        NSSet<UITouch *> *btnTouchSet = [NSSet setWithObject:btnTouch];
        [sendLikeBtn touchesBegan:btnTouchSet withEvent:nil];
        [sendLikeBtn touchesEnded:btnTouchSet withEvent:nil];
        XCTAssertEqual([host tickInstance:inst], 1);
        XCTAssertNotEqualObjects(header.renderedText, headerBeforeBtn);
        XCTAssertTrue(inp1.textField.isFirstResponder);

        // 4. Direct switching from Input A (inp1) to Input B (inp2, then inp3):
        //    gesture delegate rejects touches on text inputs and their inner UITextField/UITextView,
        //    and focus transfers smoothly to B.
        XCTAssertFalse(simulateTapOnView(inp1));
        XCTAssertFalse(simulateTapOnView(inp1.textField));
        XCTAssertFalse(simulateTapOnView(inp2));
        XCTAssertFalse(simulateTapOnView(inp2.textField));
        XCTAssertTrue([inp2.textField becomeFirstResponder]);
        XCTAssertFalse(inp1.textField.isFirstResponder);
        XCTAssertTrue(inp2.textField.isFirstResponder);

        XCTAssertFalse(simulateTapOnView(inp3));
        XCTAssertFalse(simulateTapOnView(inp3.textView));
        XCTAssertTrue([inp3.textView becomeFirstResponder]);
        XCTAssertFalse(inp2.textField.isFirstResponder);
        XCTAssertTrue(inp3.textView.isFirstResponder);

        // Tapping stage (rootContainerView) dismisses inp3 cleanly.
        XCTAssertTrue(simulateTapOnView(stage));
        XCTAssertFalse(inp3.textView.isFirstResponder);

        vl = nil;
        header = nil;
        sendLikeBtn = nil;
        inp1 = nil;
        inp2 = nil;
        inp3 = nil;
        tap = nil;

        XCTAssertEqual([host disposeInstance:inst], 1);
        XCTAssertTrue([host isPoolClean]);
        XCTAssertEqual(host.activeViewCount, 0U);
        XCTAssertEqual([host deinitPool], 0U);
        XCTAssertNil(host.keyboardDismissTapGesture);
        XCTAssertEqual(stage.gestureRecognizers.count, 0U);
        [CATransaction flush];
    }

    XCTAssertTrue(awaitWeakObjectNil(&weakHost, 1.0));
    XCTAssertTrue(awaitWeakObjectNil(&weakTap, 1.0));
    XCTAssertNil(weakHost);
    XCTAssertNil(weakTap);
    [stage removeFromSuperview];
    XCTAssertEqual(basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
}

static UIImage *createSolidTestImageRGBA(CGSize size, UIColor *color) {
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0;
    fmt.opaque = YES;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:fmt];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [color setFill];
        [ctx fillRect:CGRectMake(0.0, 0.0, size.width, size.height)];
    }];
}

static NSData *renderViewInWrapperToRGBA1x(UIView *view, int32_t widthPx, int32_t heightPx) {
    UIView *wrapper = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, (CGFloat)widthPx, (CGFloat)heightPx)];
    wrapper.opaque = NO;
    wrapper.backgroundColor = UIColor.clearColor;
    [wrapper addSubview:view];
    [wrapper setNeedsLayout];
    [wrapper layoutIfNeeded];
    [view setNeedsDisplay];
    [view.layer displayIfNeeded];
    [CATransaction flush];
    NSData *buf = renderLayerToRGBA1x(wrapper, widthPx, heightPx);
    [view removeFromSuperview];
    return buf;
}

static BOOL rgbaApproximatelyMatches(uint32_t actual, uint32_t expected, int tolerance) {
    int ar = (int)((actual >> 24) & 0xffU);
    int ag = (int)((actual >> 16) & 0xffU);
    int ab = (int)((actual >> 8) & 0xffU);
    int aa = (int)(actual & 0xffU);
    int er = (int)((expected >> 24) & 0xffU);
    int eg = (int)((expected >> 16) & 0xffU);
    int eb = (int)((expected >> 8) & 0xffU);
    int ea = (int)(expected & 0xffU);
    return abs(ar - er) <= tolerance && abs(ag - eg) <= tolerance &&
           abs(ab - eb) <= tolerance && abs(aa - ea) <= tolerance;
}

- (void)assertCornersClippedForView:(UIView *)view
                              width:(int32_t)w
                             height:(int32_t)h
                       expectedRGBA:(uint32_t)expectedRGBA
                               name:(NSString *)name {
    NSData *buf = renderViewInWrapperToRGBA1x(view, w, h);
    int32_t corners[4][2] = {
        { 0, 0 },
        { w - 1, 0 },
        { 0, h - 1 },
        { w - 1, h - 1 },
    };
    for (int i = 0; i < 4; i++) {
        uint32_t px = sampleStraightRGBAFromPremulBuffer(buf, w, h, corners[i][0], corners[i][1]);
        XCTAssertEqual(px & 0xffU, 0U,
                       @"%@ corner (%d,%d) must be clipped transparent, got 0x%08x",
                       name, corners[i][0], corners[i][1], px);
    }
    uint32_t center = sampleStraightRGBAFromPremulBuffer(buf, w, h, w / 2, h / 2);
    XCTAssertTrue(rgbaApproximatelyMatches(center, expectedRGBA, 4),
                  @"%@ center must match 0x%08x, got 0x%08x",
                  name, expectedRGBA, center);
}

- (void)assertCornersFilledForView:(UIView *)view
                             width:(int32_t)w
                            height:(int32_t)h
                      expectedRGBA:(uint32_t)expectedRGBA
                              name:(NSString *)name {
    NSData *buf = renderViewInWrapperToRGBA1x(view, w, h);
    int32_t corners[4][2] = {
        { 0, 0 },
        { w - 1, 0 },
        { 0, h - 1 },
        { w - 1, h - 1 },
    };
    for (int i = 0; i < 4; i++) {
        uint32_t px = sampleStraightRGBAFromPremulBuffer(buf, w, h, corners[i][0], corners[i][1]);
        XCTAssertTrue(rgbaApproximatelyMatches(px, expectedRGBA, 4),
                      @"%@ corner (%d,%d) must be square-filled 0x%08x, got 0x%08x",
                      name, corners[i][0], corners[i][1], expectedRGBA, px);
    }
    uint32_t center = sampleStraightRGBAFromPremulBuffer(buf, w, h, w / 2, h / 2);
    XCTAssertTrue(rgbaApproximatelyMatches(center, expectedRGBA, 4),
                  @"%@ center must match 0x%08x, got 0x%08x",
                  name, expectedRGBA, center);
}

- (void)testCornerRadiusClippingAcrossViewKinds {
    const uint32_t kRed = 0xdc2626ffU;
    const uint32_t kBlue = 0x2563ebffU;
    const uint32_t kGreen = 0x16a34affU;
    const uint32_t kOrange = 0xea580cffU;
    const uint32_t kPurple = 0x7c3aedffU;
    const uint32_t kTeal = 0x0d9488ffU;

    // 1. BasisUIButtonView (pill r=22 on 120x44, then revert to 0, border+r=16, invalid r).
    BasisUIButtonView *btn =
        (BasisUIButtonView *)BasisUICreateViewForKind(1, BASIS_UI_VIEW_BUTTON, nil);
    [btn applyLayoutFrame:CGRectMake(0.0, 0.0, 120.0, 44.0)];
    [btn applyBoxStyleWithBgRGBA:kRed
                      borderRGBA:0U
                     borderWidth:0.0
                    cornerRadius:22.0
                         opacity:1.0
                        a11yRole:BASIS_UI_A11Y_BUTTON
                       a11yLabel:@"CornerButton"
                   boxStyleFlags:0];
    XCTAssertTrue(btn.clipsToBounds);
    XCTAssertTrue(btn.layer.masksToBounds);
    [self assertCornersClippedForView:btn width:120 height:44 expectedRGBA:kRed name:@"Button(r=22)"];

    [btn applyBoxStyleWithBgRGBA:kRed
                      borderRGBA:0U
                     borderWidth:0.0
                    cornerRadius:0.0
                         opacity:1.0
                        a11yRole:BASIS_UI_A11Y_BUTTON
                       a11yLabel:@"CornerButton"
                   boxStyleFlags:0];
    XCTAssertFalse(btn.clipsToBounds);
    XCTAssertFalse(btn.layer.masksToBounds);
    [self assertCornersFilledForView:btn width:120 height:44 expectedRGBA:kRed name:@"Button(r=0)"];

    // Border + rounded corners on drawRect: view must clip corners while preserving border.
    [btn applyLayoutFrame:CGRectMake(0.0, 0.0, 64.0, 64.0)];
    [btn applyBoxStyleWithBgRGBA:kRed
                      borderRGBA:kGreen
                     borderWidth:4.0
                    cornerRadius:16.0
                         opacity:1.0
                        a11yRole:BASIS_UI_A11Y_BUTTON
                       a11yLabel:@"CornerButton"
                   boxStyleFlags:0];
    XCTAssertTrue(btn.clipsToBounds);
    NSData *btnBorderBuf = renderViewInWrapperToRGBA1x(btn, 64, 64);
    XCTAssertEqual(sampleStraightRGBAFromPremulBuffer(btnBorderBuf, 64, 64, 0, 0) & 0xffU, 0U);
    XCTAssertEqual(sampleStraightRGBAFromPremulBuffer(btnBorderBuf, 64, 64, 63, 0) & 0xffU, 0U);
    XCTAssertEqual(sampleStraightRGBAFromPremulBuffer(btnBorderBuf, 64, 64, 0, 63) & 0xffU, 0U);
    XCTAssertEqual(sampleStraightRGBAFromPremulBuffer(btnBorderBuf, 64, 64, 63, 63) & 0xffU, 0U);
    uint32_t btnBorderEdge = sampleStraightRGBAFromPremulBuffer(btnBorderBuf, 64, 64, 32, 1);
    XCTAssertTrue(rgbaApproximatelyMatches(btnBorderEdge, kGreen, 4),
                  @"Button border at top edge must remain visible, got 0x%08x", btnBorderEdge);
    uint32_t btnBorderCenter = sampleStraightRGBAFromPremulBuffer(btnBorderBuf, 64, 64, 32, 32);
    XCTAssertTrue(rgbaApproximatelyMatches(btnBorderCenter, kRed, 4),
                  @"Button center must match fill, got 0x%08x", btnBorderCenter);

    // Negative / NaN cornerRadius sanitizes to 0 and disables clipping.
    [btn applyBoxStyleWithBgRGBA:kRed
                      borderRGBA:0U
                     borderWidth:0.0
                    cornerRadius:-10.0
                         opacity:1.0
                        a11yRole:BASIS_UI_A11Y_BUTTON
                       a11yLabel:@"CornerButton"
                   boxStyleFlags:0];
    XCTAssertEqualWithAccuracy(btn.layer.cornerRadius, 0.0, 0.001);
    XCTAssertFalse(btn.clipsToBounds);
    [btn applyBoxStyleWithBgRGBA:kRed
                      borderRGBA:0U
                     borderWidth:0.0
                    cornerRadius:NAN
                         opacity:1.0
                        a11yRole:BASIS_UI_A11Y_BUTTON
                       a11yLabel:@"CornerButton"
                   boxStyleFlags:0];
    XCTAssertEqualWithAccuracy(btn.layer.cornerRadius, 0.0, 0.001);
    XCTAssertFalse(btn.clipsToBounds);
    [btn detachFromHost];

    // 2. BasisUITextView (drawRect: view with opaque bg).
    BasisUITextView *textView =
        (BasisUITextView *)BasisUICreateViewForKind(2, BASIS_UI_VIEW_TEXT, nil);
    [textView applyLayoutFrame:CGRectMake(0.0, 0.0, 64.0, 64.0)];
    [textView applyBoxStyleWithBgRGBA:kBlue
                           borderRGBA:0U
                          borderWidth:0.0
                         cornerRadius:16.0
                              opacity:1.0
                             a11yRole:BASIS_UI_A11Y_TEXT
                            a11yLabel:@"CornerText"
                        boxStyleFlags:0];
    XCTAssertTrue(textView.clipsToBounds);
    XCTAssertTrue(textView.layer.masksToBounds);
    [self assertCornersClippedForView:textView width:64 height:64 expectedRGBA:kBlue name:@"Text(r=16)"];
    [textView applyBoxStyleWithBgRGBA:kBlue
                           borderRGBA:0U
                          borderWidth:0.0
                         cornerRadius:0.0
                              opacity:1.0
                             a11yRole:BASIS_UI_A11Y_TEXT
                            a11yLabel:@"CornerText"
                        boxStyleFlags:0];
    XCTAssertFalse(textView.clipsToBounds);
    XCTAssertFalse(textView.layer.masksToBounds);
    [self assertCornersFilledForView:textView width:64 height:64 expectedRGBA:kBlue name:@"Text(r=0)"];
    [textView detachFromHost];

    // 3. BasisUIImageView: (a) opaque bg, (b) clear bg with opaque bitmap drawn in drawRect:.
    BasisUIImageView *imgBg =
        (BasisUIImageView *)BasisUICreateViewForKind(3, BASIS_UI_VIEW_IMAGE, nil);
    [imgBg applyLayoutFrame:CGRectMake(0.0, 0.0, 64.0, 64.0)];
    [imgBg applyBoxStyleWithBgRGBA:kTeal
                        borderRGBA:0U
                       borderWidth:0.0
                      cornerRadius:16.0
                           opacity:1.0
                          a11yRole:BASIS_UI_A11Y_IMAGE
                         a11yLabel:@"CornerImageBg"
                     boxStyleFlags:0];
    XCTAssertTrue(imgBg.clipsToBounds);
    [self assertCornersClippedForView:imgBg width:64 height:64 expectedRGBA:kTeal name:@"ImageBg(r=16)"];
    [imgBg applyBoxStyleWithBgRGBA:kTeal
                        borderRGBA:0U
                       borderWidth:0.0
                      cornerRadius:0.0
                           opacity:1.0
                          a11yRole:BASIS_UI_A11Y_IMAGE
                         a11yLabel:@"CornerImageBg"
                     boxStyleFlags:0];
    XCTAssertFalse(imgBg.clipsToBounds);
    [self assertCornersFilledForView:imgBg width:64 height:64 expectedRGBA:kTeal name:@"ImageBg(r=0)"];
    [imgBg detachFromHost];

    BasisUIImageView *imgBmp =
        (BasisUIImageView *)BasisUICreateViewForKind(4, BASIS_UI_VIEW_IMAGE, nil);
    [imgBmp applyLayoutFrame:CGRectMake(0.0, 0.0, 64.0, 64.0)];
    imgBmp.loadedImage = createSolidTestImageRGBA(CGSizeMake(64.0, 64.0), BasisUIColorFromRGBA(kOrange));
    [imgBmp applyBoxStyleWithBgRGBA:0U
                         borderRGBA:0U
                        borderWidth:0.0
                       cornerRadius:16.0
                            opacity:1.0
                           a11yRole:BASIS_UI_A11Y_IMAGE
                          a11yLabel:@"CornerImageBmp"
                      boxStyleFlags:0];
    XCTAssertTrue(imgBmp.clipsToBounds);
    [self assertCornersClippedForView:imgBmp width:64 height:64 expectedRGBA:kOrange name:@"ImageBmp(r=16)"];
    [imgBmp applyBoxStyleWithBgRGBA:0U
                         borderRGBA:0U
                        borderWidth:0.0
                       cornerRadius:0.0
                            opacity:1.0
                           a11yRole:BASIS_UI_A11Y_IMAGE
                          a11yLabel:@"CornerImageBmp"
                      boxStyleFlags:0];
    XCTAssertFalse(imgBmp.clipsToBounds);
    [self assertCornersFilledForView:imgBmp width:64 height:64 expectedRGBA:kOrange name:@"ImageBmp(r=0)"];
    [imgBmp detachFromHost];

    // 4. BasisUICanvasView (layer.contents backing image; clipsToBounds must stay YES even at r=0).
    BasisUICanvasView *canvas =
        (BasisUICanvasView *)BasisUICreateViewForKind(5, BASIS_UI_VIEW_CANVAS_VIEW, nil);
    [canvas applyLayoutFrame:CGRectMake(0.0, 0.0, 64.0, 64.0)];
    uint8_t locusBuf[256];
    size_t locusOff = 24U + writeLocusRect(locusBuf + 24U, 0.0, 0.0, 64.0, 64.0);
    locusOff += writeLocusDrawRectFill(
        locusBuf + locusOff,
        0.0,
        0.0,
        64.0,
        64.0,
        (double)0xea / 255.0,
        (double)0x58 / 255.0,
        (double)0x0c / 255.0,
        1.0);
    (void)writeLocusHeader(locusBuf, 1, 1, (int32_t)locusOff, 0);
    XCTAssertTrue([canvas applyCanvasFrameWithFlags:BASIS_UI_CANVAS_FLAG_FULL_REDRAW
                                       logicalWidth:64.0
                                      logicalHeight:64.0
                                              scale:1.0
                                          wireBytes:locusBuf
                                            wireLen:locusOff]);
    [canvas applyBoxStyleWithBgRGBA:0U
                         borderRGBA:0U
                        borderWidth:0.0
                       cornerRadius:16.0
                            opacity:1.0
                           a11yRole:BASIS_UI_A11Y_CANVAS
                          a11yLabel:@"CornerCanvas"
                      boxStyleFlags:0];
    XCTAssertTrue(canvas.clipsToBounds);
    [self assertCornersClippedForView:canvas width:64 height:64 expectedRGBA:kOrange name:@"Canvas(r=16)"];
    [canvas applyBoxStyleWithBgRGBA:0U
                         borderRGBA:0U
                        borderWidth:0.0
                       cornerRadius:0.0
                            opacity:1.0
                           a11yRole:BASIS_UI_A11Y_CANVAS
                          a11yLabel:@"CornerCanvas"
                      boxStyleFlags:0];
    XCTAssertTrue(canvas.clipsToBounds, @"Canvas must keep clipsToBounds=YES at cornerRadius=0");
    [self assertCornersFilledForView:canvas width:64 height:64 expectedRGBA:kOrange name:@"Canvas(r=0)"];
    [canvas detachFromHost];

    // 5. BasisUIBoxView container with cornerRadius>0 and clips_to_bounds=false:
    //    rounded background corners, clipsToBounds stays NO, overflowing child remains visible.
    BasisUIBoxView *box =
        (BasisUIBoxView *)BasisUICreateViewForKind(6, BASIS_UI_VIEW_BOX, nil);
    [box applyLayoutFrame:CGRectMake(0.0, 0.0, 64.0, 64.0)];
    [box applyBoxStyleWithBgRGBA:kPurple
                      borderRGBA:0U
                     borderWidth:0.0
                    cornerRadius:16.0
                         opacity:1.0
                        a11yRole:BASIS_UI_A11Y_GROUP
                       a11yLabel:@"CornerBox"
                   boxStyleFlags:0];
    XCTAssertFalse(box.clipsToBounds);
    XCTAssertFalse(box.layer.masksToBounds);
    [self assertCornersClippedForView:box width:64 height:64 expectedRGBA:kPurple name:@"Box(r=16)"];
    UIView *overflowChild = [[UIView alloc] initWithFrame:CGRectMake(56.0, 22.0, 20.0, 20.0)];
    overflowChild.backgroundColor = BasisUIColorFromRGBA(kGreen);
    [box addSubview:overflowChild];
    UIView *boxWrap = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 96.0, 64.0)];
    boxWrap.opaque = NO;
    boxWrap.backgroundColor = UIColor.clearColor;
    [boxWrap addSubview:box];
    [CATransaction flush];
    NSData *boxWrapBuf = renderLayerToRGBA1x(boxWrap, 96, 64);
    uint32_t overflowPx = sampleStraightRGBAFromPremulBuffer(boxWrapBuf, 96, 64, 70, 32);
    XCTAssertTrue(rgbaApproximatelyMatches(overflowPx, kGreen, 4),
                  @"Unclipped Box child overflow must stay visible, got 0x%08x", overflowPx);
    [box removeFromSuperview];
    [overflowChild removeFromSuperview];
    [box applyBoxStyleWithBgRGBA:kPurple
                      borderRGBA:0U
                     borderWidth:0.0
                    cornerRadius:0.0
                         opacity:1.0
                        a11yRole:BASIS_UI_A11Y_GROUP
                       a11yLabel:@"CornerBox"
                   boxStyleFlags:0];
    [self assertCornersFilledForView:box width:64 height:64 expectedRGBA:kPurple name:@"Box(r=0)"];
    [box detachFromHost];

    // 6. BasisUITextFieldView & BasisUIMultilineTextFieldView.
    BasisUITextFieldView *tf =
        (BasisUITextFieldView *)BasisUICreateViewForKind(7, BASIS_UI_VIEW_TEXT_FIELD, nil);
    [tf applyLayoutFrame:CGRectMake(0.0, 0.0, 120.0, 44.0)];
    [tf applyBoxStyleWithBgRGBA:kBlue
                     borderRGBA:0U
                    borderWidth:0.0
                   cornerRadius:12.0
                        opacity:1.0
                       a11yRole:BASIS_UI_A11Y_TEXT_FIELD
                      a11yLabel:@"CornerTF"
                  boxStyleFlags:0];
    XCTAssertTrue(tf.clipsToBounds);
    [self assertCornersClippedForView:tf width:120 height:44 expectedRGBA:kBlue name:@"TextField(r=12)"];
    [tf applyBoxStyleWithBgRGBA:kBlue
                     borderRGBA:0U
                    borderWidth:0.0
                   cornerRadius:0.0
                        opacity:1.0
                       a11yRole:BASIS_UI_A11Y_TEXT_FIELD
                      a11yLabel:@"CornerTF"
                  boxStyleFlags:0];
    XCTAssertFalse(tf.clipsToBounds);
    [self assertCornersFilledForView:tf width:120 height:44 expectedRGBA:kBlue name:@"TextField(r=0)"];
    [tf detachFromHost];

    BasisUIMultilineTextFieldView *mtf =
        (BasisUIMultilineTextFieldView *)BasisUICreateViewForKind(8, BASIS_UI_VIEW_MULTILINE_TEXT_FIELD, nil);
    [mtf applyLayoutFrame:CGRectMake(0.0, 0.0, 120.0, 64.0)];
    [mtf applyBoxStyleWithBgRGBA:kBlue
                      borderRGBA:0U
                     borderWidth:0.0
                    cornerRadius:12.0
                         opacity:1.0
                        a11yRole:BASIS_UI_A11Y_TEXT_FIELD
                       a11yLabel:@"CornerMTF"
                   boxStyleFlags:0];
    XCTAssertTrue(mtf.clipsToBounds);
    [self assertCornersClippedForView:mtf width:120 height:64 expectedRGBA:kBlue name:@"MultilineTF(r=12)"];
    [mtf applyBoxStyleWithBgRGBA:kBlue
                      borderRGBA:0U
                     borderWidth:0.0
                    cornerRadius:0.0
                         opacity:1.0
                        a11yRole:BASIS_UI_A11Y_TEXT_FIELD
                       a11yLabel:@"CornerMTF"
                   boxStyleFlags:0];
    XCTAssertFalse(mtf.clipsToBounds);
    [self assertCornersFilledForView:mtf width:120 height:64 expectedRGBA:kBlue name:@"MultilineTF(r=0)"];
    [mtf detachFromHost];

    // 7. BasisUIScrollView (clipsToBounds stays YES both at r=16 and r=0).
    BasisUIScrollView *sv =
        (BasisUIScrollView *)BasisUICreateViewForKind(9, BASIS_UI_VIEW_SCROLL_VIEW, nil);
    [sv applyLayoutFrame:CGRectMake(0.0, 0.0, 64.0, 64.0)];
    [sv applyScrollPropsWithFlags:BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED
                     contentWidth:64.0
                    contentHeight:128.0
                          offsetX:0.0
                          offsetY:0.0];
    UIView *svFill = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 64.0, 128.0)];
    svFill.backgroundColor = BasisUIColorFromRGBA(kTeal);
    [sv.contentContainerView addSubview:svFill];
    [sv applyBoxStyleWithBgRGBA:0U
                     borderRGBA:0U
                    borderWidth:0.0
                   cornerRadius:16.0
                        opacity:1.0
                       a11yRole:BASIS_UI_A11Y_SCROLL_AREA
                      a11yLabel:@"CornerScroll"
                  boxStyleFlags:0];
    XCTAssertTrue(sv.clipsToBounds);
    [self assertCornersClippedForView:sv width:64 height:64 expectedRGBA:kTeal name:@"ScrollView(r=16)"];
    [sv applyBoxStyleWithBgRGBA:0U
                     borderRGBA:0U
                    borderWidth:0.0
                   cornerRadius:0.0
                        opacity:1.0
                       a11yRole:BASIS_UI_A11Y_SCROLL_AREA
                      a11yLabel:@"CornerScroll"
                  boxStyleFlags:0];
    XCTAssertTrue(sv.clipsToBounds, @"ScrollView must keep clipsToBounds=YES at cornerRadius=0");
    [self assertCornersFilledForView:sv width:64 height:64 expectedRGBA:kTeal name:@"ScrollView(r=0)"];
    [sv detachFromHost];

    // 8. Overlay views (NavStack, BottomSheet, ModalDialog) keep clipsToBounds=YES.
    basis_ui_view_kind_t overlayKinds[3] = {
        BASIS_UI_VIEW_NAVIGATION_STACK,
        BASIS_UI_VIEW_BOTTOM_SHEET,
        BASIS_UI_VIEW_MODAL_DIALOG,
    };
    for (int i = 0; i < 3; i++) {
        BasisUINodeView *overlay = BasisUICreateViewForKind(10 + i, overlayKinds[i], nil);
        NSString *name = [NSString stringWithFormat:@"Overlay(%d)", (int)overlayKinds[i]];
        [overlay applyLayoutFrame:CGRectMake(0.0, 0.0, 64.0, 64.0)];
        [overlay applyBoxStyleWithBgRGBA:kPurple
                              borderRGBA:0U
                             borderWidth:0.0
                            cornerRadius:16.0
                                 opacity:1.0
                                a11yRole:BASIS_UI_A11Y_GROUP
                               a11yLabel:name
                           boxStyleFlags:0];
        XCTAssertTrue(overlay.clipsToBounds, @"%@ must keep clipsToBounds=YES at r=16", name);
        [self assertCornersClippedForView:overlay width:64 height:64 expectedRGBA:kPurple name:name];
        [overlay applyBoxStyleWithBgRGBA:kPurple
                              borderRGBA:0U
                             borderWidth:0.0
                            cornerRadius:0.0
                                 opacity:1.0
                                a11yRole:BASIS_UI_A11Y_GROUP
                               a11yLabel:name
                           boxStyleFlags:0];
        XCTAssertTrue(overlay.clipsToBounds, @"%@ must keep clipsToBounds=YES at r=0", name);
        [self assertCornersFilledForView:overlay width:64 height:64 expectedRGBA:kPurple name:name];
        [overlay detachFromHost];
    }
}

#if TARGET_OS_SIMULATOR
static NSData *createSolidPNGData(CGSize size, UIColor *color) {
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0;
    fmt.opaque = YES;
    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:size format:fmt];
    UIImage *img = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [color setFill];
        [ctx fillRect:CGRectMake(0.0, 0.0, size.width, size.height)];
    }];
    return UIImagePNGRepresentation(img);
}

static BOOL waitForCondition(NSTimeInterval timeoutSec, BOOL (^predicate)(void)) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeoutSec];
    while ([deadline timeIntervalSinceNow] > 0.0) {
        if (predicate()) {
            return YES;
        }
        [[NSRunLoop currentRunLoop]
            runMode:NSDefaultRunLoopMode
         beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    return predicate();
}

- (void)testBasisUIBackendStaticAndDynamicValidation {
    BasisUIBackend *staticBackend = [BasisUIBackend staticBackend];
    XCTAssertNotNil(staticBackend);
    XCTAssertFalse(staticBackend.isDynamic);
    XCTAssertTrue(staticBackend.isOpen);
    XCTAssertNil(staticBackend.dylibPath);
    [staticBackend ensureMoonBitInitialized];
    XCTAssertTrue(staticBackend.moonbitInitialized);
    XCTAssertTrue(staticBackend->fn_moonbit_init != NULL);
    XCTAssertTrue(staticBackend->fn_moonbit_make_bytes_raw != NULL);
    XCTAssertTrue(staticBackend->fn_moonbit_decref != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_install != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_register_wake != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_unregister_wake != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_unregister_wake_all != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_select_root != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_mount != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_enqueue_event != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_canvas_pointer != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_flush != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_reconnect != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_reconnect_ext != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_dispose != NULL);
    XCTAssertTrue(staticBackend->fn_basis_ui_stat != NULL);
    XCTAssertTrue([staticBackend closeDynamicLibrary]);
    XCTAssertTrue(staticBackend.isOpen);

    // Reject empty, embedded-NUL, missing, directory, and corrupt non-Mach-O paths cleanly.
    NSError *err = nil;
    XCTAssertNil([BasisUIBackend loadDylibAtPath:@"" error:&err]);
    XCTAssertEqual(err.code, BasisUIBackendErrorInvalidPath);

    err = nil;
    NSString *nulPath = [NSString stringWithFormat:@"/tmp/bad%cpath.dylib", '\0'];
    XCTAssertNil([BasisUIBackend loadDylibAtPath:nulPath error:&err]);
    XCTAssertEqual(err.code, BasisUIBackendErrorInvalidPath);

    err = nil;
    XCTAssertNil([BasisUIBackend loadDylibAtPath:@"/tmp/basis_nonexistent_hot_reload_xyz.dylib"
                                           error:&err]);
    XCTAssertEqual(err.code, BasisUIBackendErrorInvalidPath);

    NSString *tmpDir = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"basis-backend-test-%@",
                                                                  [[NSUUID UUID] UUIDString]]];
    XCTAssertTrue([[NSFileManager defaultManager] createDirectoryAtPath:tmpDir
                                            withIntermediateDirectories:YES
                                                             attributes:nil
                                                                  error:nil]);
    err = nil;
    XCTAssertNil([BasisUIBackend loadDylibAtPath:tmpDir error:&err]);
    XCTAssertEqual(err.code, BasisUIBackendErrorInvalidPath);

    NSString *fakeDylib = [tmpDir stringByAppendingPathComponent:@"fake.dylib"];
    XCTAssertTrue([@"not a mach-o dylib" writeToFile:fakeDylib
                                          atomically:YES
                                            encoding:NSUTF8StringEncoding
                                               error:nil]);
    err = nil;
    XCTAssertNil([BasisUIBackend loadDylibAtPath:fakeDylib error:&err]);
    XCTAssertEqual(err.code, BasisUIBackendErrorOpenFailed);
    [[NSFileManager defaultManager] removeItemAtPath:tmpDir error:nil];

    // Verify prepareWakeDrainForInstance drains wake and supports strict teardown order.
    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:1
                                                 poolStartId:1
                                           rootContainerView:stage];
    XCTAssertEqual(host.backend, staticBackend);
    XCTAssertEqual(staticBackend->fn_basis_ui_select_root(BASIS_UI_ROOT_SHOWCASE), 1);
    int32_t inst = staticBackend->fn_basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);
    host.activeInstance = inst;
    XCTAssertEqual([host tickInstance:inst], 1);
    XCTAssertGreaterThan(host.activeViewCount, 0U);

    [host prepareWakeDrainForInstance:inst];
    XCTAssertEqual(host.activeInstance, 0);
    [host destroyAllViews];
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual([host disposeInstance:inst], 1);
    XCTAssertTrue([host isPoolClean]);
    XCTAssertEqual([host deinitPool], 0U);
}

- (void)testDevAssetsDirOverrideTraversalGuardAndLiveReload {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *baseDir = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"basis-dev-assets-%@",
                                                                  [[NSUUID UUID] UUIDString]]];
    NSString *assetsDir = [baseDir stringByAppendingPathComponent:@"assets"];
    NSString *outsideFile = [baseDir stringByAppendingPathComponent:@"secret.png"];
    XCTAssertTrue([fm createDirectoryAtPath:assetsDir
                withIntermediateDirectories:YES
                                 attributes:nil
                                      error:nil]);
    NSData *png12x8 = createSolidPNGData(CGSizeMake(12.0, 8.0), UIColor.redColor);
    NSData *png32x24 = createSolidPNGData(CGSizeMake(32.0, 24.0), UIColor.blueColor);
    XCTAssertNotNil(png12x8);
    XCTAssertNotNil(png32x24);
    XCTAssertTrue([png12x8 writeToFile:outsideFile atomically:YES]);

    NSString *badgePath = [assetsDir stringByAppendingPathComponent:@"badge.png"];
    XCTAssertTrue([png12x8 writeToFile:badgePath atomically:YES]);
    NSString *symlinkEscape = [assetsDir stringByAppendingPathComponent:@"escape_link.png"];
    XCTAssertTrue([fm createSymbolicLinkAtPath:symlinkEscape
                           withDestinationPath:outsideFile
                                         error:nil]);

    UIView *stage = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:1
                                                 poolStartId:1
                                           rootContainerView:stage];
    host.deterministicMeasure = NO;
    host.autoLoadImages = YES;
    host.devAssetsDir = assetsDir;

    // Unsafe asset:// paths must all be strictly rejected.
    XCTAssertNil([host resolvedAssetPathForURI:@"asset://../secret.png"]);
    XCTAssertNil([host resolvedAssetPathForURI:@"asset://sub/../../secret.png"]);
    XCTAssertNil([host resolvedAssetPathForURI:@"asset:///secret.png"]);
    XCTAssertNil([host resolvedAssetPathForURI:@"asset://sub\\badge.png"]);
    XCTAssertNil([host resolvedAssetPathForURI:@"asset://sub//badge.png"]);
    XCTAssertNil([host resolvedAssetPathForURI:@"asset://./badge.png"]);
    XCTAssertNil([host resolvedAssetPathForURI:@"asset://badge.png/"]);
    XCTAssertNil([host resolvedAssetPathForURI:@"asset://"]);
    XCTAssertNil([host resolvedAssetPathForURI:@"asset://escape_link.png"]);

    // Safe asset:// resolves inside devAssetsDir.
    NSString *resolved = [host resolvedAssetPathForURI:@"asset://badge.png"];
    XCTAssertEqualObjects(resolved, [badgePath stringByResolvingSymlinksInPath]);

    // Mount an image view via downlink frame and verify initial 12x8 decode.
    uint8_t frame[512];
    size_t off = 32U;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_IMAGE);
    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 80.0, 80.0);
    off += appendSetImageASCII(frame + off, 1, 10, 0U, "asset://badge.png");
    initDownlinkHeader(frame, (uint32_t)off, 1, 1, 0, 4, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUIImageView *imgView = (BasisUIImageView *)[host viewForId:1];
    XCTAssertTrue([imgView isKindOfClass:[BasisUIImageView class]]);
    XCTAssertTrue(waitForCondition(2.0, ^BOOL {
        return imgView.loadedImage != nil &&
               imgView.loadedImage.CGImage != NULL &&
               CGImageGetWidth(imgView.loadedImage.CGImage) == 12U &&
               CGImageGetHeight(imgView.loadedImage.CGImage) == 8U;
    }));

    // Replace badge.png in place with 32x24 and trigger reloadActiveAssets.
    XCTAssertTrue([png32x24 writeToFile:badgePath atomically:YES]);
    XCTAssertEqual([host reloadActiveAssets], 1U);
    XCTAssertTrue(waitForCondition(2.0, ^BOOL {
        return imgView.loadedImage != nil &&
               imgView.loadedImage.CGImage != NULL &&
               CGImageGetWidth(imgView.loadedImage.CGImage) == 32U &&
               CGImageGetHeight(imgView.loadedImage.CGImage) == 24U;
    }));

    XCTAssertTrue([host isPoolClean]);
    XCTAssertEqual([host deinitPool], 0U);
    [fm removeItemAtPath:baseDir error:nil];
}

- (void)testDevModeMailboxErrorBannerAssetsAndInvalidDylibPreservesLiveApp {
    // 1. Default non-dev controller must have zero dev container or error banner.
    UIWindow *nonDevWindow = [[UIWindow alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    BasisUIHostViewController *nonDevVC = [[BasisUIHostViewController alloc] init];
    nonDevWindow.rootViewController = nonDevVC;
    [nonDevWindow makeKeyAndVisible];
    [nonDevVC.view setNeedsLayout];
    [nonDevVC.view layoutIfNeeded];
    XCTAssertFalse(nonDevVC.devModeEnabled);
    XCTAssertNil(nonDevVC.businessContainerView);
    XCTAssertFalse(nonDevVC.isErrorBannerVisible);
    XCTAssertTrue(nonDevVC.mounted);
    XCTAssertEqual(nonDevVC.uiHost.rootContainerView, nonDevVC.view);
    XCTAssertTrue([nonDevVC closeHost]);

    // 2. Dev-mode controller isolates businessContainerView, writes ack.json, shows error banner
    // without tearing down the live app, rejects traversal, updates devAssetsDir, and preserves
    // live app on bad dylib.
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *previewDir = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"basis-vc-dev-%@",
                                                                  [[NSUUID UUID] UUIDString]]];
    NSString *assetsV1 = [previewDir stringByAppendingPathComponent:@"assets_v1"];
    XCTAssertTrue([fm createDirectoryAtPath:assetsV1
                withIntermediateDirectories:YES
                                 attributes:nil
                                      error:nil]);
    NSString *manifestPath = [previewDir stringByAppendingPathComponent:@"manifest.txt"];
    NSString *ackPath = [previewDir stringByAppendingPathComponent:@"ack.json"];

    UIWindow *devWindow = [[UIWindow alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    BasisUIHostViewController *vc = [[BasisUIHostViewController alloc] init];
    [vc enableDevModeWithPreviewDir:previewDir];
    devWindow.rootViewController = vc;
    [devWindow makeKeyAndVisible];
    [vc.view setNeedsLayout];
    [vc.view layoutIfNeeded];

    XCTAssertTrue(vc.devModeEnabled);
    XCTAssertNotNil(vc.businessContainerView);
    XCTAssertEqual(vc.uiHost.rootContainerView, vc.businessContainerView);
    XCTAssertTrue(vc.mounted);
    NSUInteger initialViews = [vc.uiHost activeViewCount];
    XCTAssertGreaterThan(initialViews, 0U);
    BasisUIHost *initialHost = vc.uiHost;

    NSData *ackData0 = [NSData dataWithContentsOfFile:ackPath];
    XCTAssertNotNil(ackData0);
    NSDictionary *ack0 = [NSJSONSerialization JSONObjectWithData:ackData0 options:0 error:nil];
    XCTAssertEqual([ack0[@"pid"] intValue], (int)getpid());
    XCTAssertEqualObjects(ack0[@"ok"], @YES);
    XCTAssertEqualObjects(ack0[@"is_dynamic"], @0);

    // Inject compile error via base64 diagnostic.
    NSString *diag = @"syntax error line 42\nexpected }";
    NSString *diagB64 =
        [[diag dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
    NSString *m1 = [NSString stringWithFormat:@"seq=1\ndylib=\nbuild_error_b64=%@\n", diagB64];
    XCTAssertTrue([m1 writeToFile:manifestPath atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    XCTAssertFalse([vc processDevManifestAtPath:manifestPath]);
    XCTAssertTrue(vc.isErrorBannerVisible);
    XCTAssertEqualObjects(vc.lastBuildErrorMessage, diag);
    XCTAssertTrue(vc.mounted);
    XCTAssertEqual(vc.uiHost, initialHost);
    XCTAssertEqual([vc.uiHost activeViewCount], initialViews);

    NSDictionary *ack1 =
        [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:ackPath]
                                        options:0
                                          error:nil];
    XCTAssertEqualObjects(ack1[@"ok"], @NO);
    XCTAssertEqual([ack1[@"seq"] longLongValue], 1LL);
    XCTAssertTrue([ack1[@"error"] containsString:@"syntax error line 42"]);

    // Reject path traversal in dylib field.
    NSString *m2 = @"seq=2\ndylib=../escape.dylib\nbuild_error=\n";
    XCTAssertTrue([m2 writeToFile:manifestPath atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    XCTAssertFalse([vc processDevManifestAtPath:manifestPath]);
    XCTAssertTrue(vc.isErrorBannerVisible);
    XCTAssertTrue(vc.mounted);
    XCTAssertEqual(vc.uiHost, initialHost);

    // Update assets_dir via manifest without tearing down app.
    NSString *mAssets = @"seq=2\nassets_seq=1\nassets_dir=assets_v1\nbuild_error=\n";
    XCTAssertTrue(
        [mAssets writeToFile:manifestPath atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    XCTAssertTrue([vc processDevManifestAtPath:manifestPath]);
    XCTAssertEqual(vc.lastAppliedAssetsSeq, 1LL);
    XCTAssertEqualObjects(vc.uiHost.devAssetsDir, [assetsV1 stringByResolvingSymlinksInPath]);
    NSDictionary *ackAssets =
        [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:ackPath]
                                        options:0
                                          error:nil];
    XCTAssertEqualObjects(ackAssets[@"ok"], @YES);
    XCTAssertEqual([ackAssets[@"assets_seq"] longLongValue], 1LL);

    // Missing dylib leaves old app intact, shows error banner, and advances lastAppliedSeq so
    // a subsequent assets_seq-only manifest triggers reloadActiveAssets instead of retrying dylib.
    NSString *assetsV2 = [previewDir stringByAppendingPathComponent:@"assets_v2"];
    XCTAssertTrue([fm createDirectoryAtPath:assetsV2
                withIntermediateDirectories:YES
                                 attributes:nil
                                      error:nil]);
    NSString *m3 = @"seq=3\ndylib=missing_v3.dylib\nbuild_error=\n";
    XCTAssertTrue([m3 writeToFile:manifestPath atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    XCTAssertFalse([vc processDevManifestAtPath:manifestPath]);
    XCTAssertTrue(vc.mounted);
    XCTAssertEqual(vc.uiHost, initialHost);
    XCTAssertEqual(vc.lastAppliedSeq, 3LL);
    XCTAssertTrue(vc.isErrorBannerVisible);

    NSString *mAssetsAfterErr = @"seq=3\nassets_seq=2\nassets_dir=assets_v2\ndylib=missing_v3.dylib\nbuild_error=\n";
    XCTAssertTrue([mAssetsAfterErr writeToFile:manifestPath
                                    atomically:YES
                                      encoding:NSUTF8StringEncoding
                                         error:nil]);
    XCTAssertTrue([vc processDevManifestAtPath:manifestPath]);
    XCTAssertEqual(vc.lastAppliedAssetsSeq, 2LL);
    XCTAssertEqualObjects(vc.uiHost.devAssetsDir, [assetsV2 stringByResolvingSymlinksInPath]);
    NSDictionary *ackAssets2 =
        [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:ackPath]
                                        options:0
                                          error:nil];
    XCTAssertEqualObjects(ackAssets2[@"ok"], @YES);
    XCTAssertEqual([ackAssets2[@"seq"] longLongValue], 3LL);
    XCTAssertEqual([ackAssets2[@"assets_seq"] longLongValue], 2LL);
    XCTAssertTrue([ackAssets2[@"ui_nodes"] isKindOfClass:[NSArray class]]);

    [vc hideBuildErrorBanner];
    XCTAssertFalse(vc.isErrorBannerVisible);
    XCTAssertTrue([vc closeHost]);
    [fm removeItemAtPath:previewDir error:nil];
}

- (void)testDevReplayCoalescingCapCancellationAndNonDevZeroOverhead {
    // Verify exhaustive classification of all 14 basis_ui_uplink_kind_t members.
    XCTAssertTrue([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_PRESS]);
    XCTAssertTrue([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_POINTER_DOWN]);
    XCTAssertTrue([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_POINTER_UP]);
    XCTAssertTrue([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_POINTER_CANCEL]);
    XCTAssertTrue([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_SCROLL_CHANGED]);
    XCTAssertTrue([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT]);
    XCTAssertTrue([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_TEXT_INPUT_FOCUS]);
    XCTAssertTrue([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_TEXT_INPUT_SUBMIT]);
    XCTAssertTrue([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_NAV_TRANSACTION]);
    XCTAssertTrue([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_CANVAS_A11Y_ACTION]);

    XCTAssertFalse([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_IMAGE_LOADED]);
    XCTAssertFalse([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_IMAGE_FAILED]);
    XCTAssertFalse([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_ENVIRONMENT_CHANGED]);
    XCTAssertFalse([BasisUIDevReplay isRecordableUplinkKind:BASIS_UI_UPLINK_CANVAS_BACKING_LOST]);

    BasisUIDevReplay *replay = [[BasisUIDevReplay alloc] init];
    XCTAssertEqual(replay.maxEvents, BasisUIDevReplayMaxEvents);
    XCTAssertEqual(replay.maxEvents, 512U);

    // Non-recordable events are ignored.
    basis_ui_uplink_event_t imgEv;
    memset(&imgEv, 0, sizeof(imgEv));
    imgEv.kind = BASIS_UI_UPLINK_IMAGE_LOADED;
    imgEv.view_id = 5;
    XCTAssertEqual([replay recordUplinkEvent:&imgEv viewKind:BASIS_UI_VIEW_IMAGE a11yLabel:@"img"],
                   BasisUIDevReplayRecordIgnored);
    XCTAssertEqual(replay.recordedCount, 0U);

    // Consecutive TEXT_INPUT_SNAPSHOT coalesces in place & owns text copy (no dangling pointer).
    uint16_t u1[] = {'a', 'b'};
    uint16_t u2[] = {'a', 'b', 'c', 'd'};
    basis_ui_uplink_event_t txtEv;
    memset(&txtEv, 0, sizeof(txtEv));
    txtEv.kind = BASIS_UI_UPLINK_TEXT_INPUT_SNAPSHOT;
    txtEv.view_id = 10;
    txtEv.text_utf16 = u1;
    txtEv.text_utf16_units = 2;
    txtEv.sel_start = 2;
    txtEv.sel_end = 2;
    XCTAssertEqual([replay recordUplinkEvent:&txtEv viewKind:BASIS_UI_VIEW_TEXT_FIELD a11yLabel:@"input"],
                   BasisUIDevReplayRecordAppended);
    txtEv.text_utf16 = u2;
    txtEv.text_utf16_units = 4;
    txtEv.sel_start = 4;
    txtEv.sel_end = 4;
    XCTAssertEqual([replay recordUplinkEvent:&txtEv viewKind:BASIS_UI_VIEW_TEXT_FIELD a11yLabel:@"input"],
                   BasisUIDevReplayRecordCoalesced);
    // Clobber stack buffer to verify owned NSString copy.
    u2[0] = 'Z';
    XCTAssertEqual(replay.recordedCount, 1U);
    XCTAssertEqualObjects(replay.entries.firstObject.textValue, @"abcd");
    XCTAssertTrue(replay.entries.firstObject.event.text_utf16 == NULL);

    // Consecutive SCROLL_CHANGED coalesces in place.
    basis_ui_uplink_event_t scEv;
    memset(&scEv, 0, sizeof(scEv));
    scEv.kind = BASIS_UI_UPLINK_SCROLL_CHANGED;
    scEv.view_id = 11;
    scEv.offset_y = 40.0;
    XCTAssertEqual([replay recordUplinkEvent:&scEv viewKind:BASIS_UI_VIEW_SCROLL_VIEW a11yLabel:@"sv"],
                   BasisUIDevReplayRecordAppended);
    scEv.offset_y = 220.0;
    XCTAssertEqual([replay recordUplinkEvent:&scEv viewKind:BASIS_UI_VIEW_SCROLL_VIEW a11yLabel:@"sv"],
                   BasisUIDevReplayRecordCoalesced);
    XCTAssertEqual(replay.recordedCount, 2U);
    XCTAssertEqualWithAccuracy(replay.entries.lastObject.event.offset_y, 220.0, 0.001);

    // Consecutive canvas POINTER_MOVE coalesces in place.
    XCTAssertEqual([replay recordCanvasPointerForViewId:20
                                               viewKind:BASIS_UI_VIEW_CANVAS_VIEW
                                              a11yLabel:@"cv"
                                              pointerId:1
                                                   kind:BASIS_UI_CANVAS_POINTER_MOVE
                                                      x:10.0
                                                      y:20.0],
                   BasisUIDevReplayRecordAppended);
    XCTAssertEqual([replay recordCanvasPointerForViewId:20
                                               viewKind:BASIS_UI_VIEW_CANVAS_VIEW
                                              a11yLabel:@"cv"
                                              pointerId:1
                                                   kind:BASIS_UI_CANVAS_POINTER_MOVE
                                                      x:55.0
                                                      y:66.0],
                   BasisUIDevReplayRecordCoalesced);
    XCTAssertEqual(replay.recordedCount, 3U);
    XCTAssertEqualWithAccuracy(replay.entries.lastObject.canvasX, 55.0, 0.001);

    // NAV_TRANSACTION START -> PROGRESS -> PROGRESS -> (interleaved PRESS) -> CANCEL removes tx cleanly.
    basis_ui_uplink_event_t navEv;
    memset(&navEv, 0, sizeof(navEv));
    navEv.kind = BASIS_UI_UPLINK_NAV_TRANSACTION;
    navEv.view_id = 30;
    navEv.nav_tx_id = 7;
    navEv.nav_tx_phase = BASIS_UI_NAV_TX_START;
    XCTAssertEqual([replay recordUplinkEvent:&navEv viewKind:BASIS_UI_VIEW_NAVIGATION_STACK a11yLabel:@"nav"],
                   BasisUIDevReplayRecordAppended);
    navEv.nav_tx_phase = BASIS_UI_NAV_TX_PROGRESS;
    navEv.nav_tx_progress = 0.25;
    XCTAssertEqual([replay recordUplinkEvent:&navEv viewKind:BASIS_UI_VIEW_NAVIGATION_STACK a11yLabel:@"nav"],
                   BasisUIDevReplayRecordAppended);
    navEv.nav_tx_progress = 0.60;
    XCTAssertEqual([replay recordUplinkEvent:&navEv viewKind:BASIS_UI_VIEW_NAVIGATION_STACK a11yLabel:@"nav"],
                   BasisUIDevReplayRecordCoalesced);
    basis_ui_uplink_event_t pressEv;
    memset(&pressEv, 0, sizeof(pressEv));
    pressEv.kind = BASIS_UI_UPLINK_PRESS;
    pressEv.view_id = 40;
    XCTAssertEqual([replay recordUplinkEvent:&pressEv viewKind:BASIS_UI_VIEW_BUTTON a11yLabel:@"btn"],
                   BasisUIDevReplayRecordAppended);
    navEv.nav_tx_phase = BASIS_UI_NAV_TX_CANCEL;
    XCTAssertEqual([replay recordUplinkEvent:&navEv viewKind:BASIS_UI_VIEW_NAVIGATION_STACK a11yLabel:@"nav"],
                   BasisUIDevReplayRecordCancelled);
    XCTAssertEqual(replay.recordedCount, 4U);
    XCTAssertEqual(replay.entries.lastObject.eventKind, BASIS_UI_UPLINK_PRESS);
    XCTAssertEqual(replay.entries.lastObject.viewId, 40);

    // Orphan CANCEL is safely ignored.
    navEv.nav_tx_id = 99;
    XCTAssertEqual([replay recordUplinkEvent:&navEv viewKind:BASIS_UI_VIEW_NAVIGATION_STACK a11yLabel:@"nav"],
                   BasisUIDevReplayRecordCancelled);
    XCTAssertEqual(replay.recordedCount, 4U);

    // Verify 512 bounded cap drops oldest entries.
    [replay clear];
    for (int32_t i = 0; i < 600; i++) {
        basis_ui_uplink_event_t p;
        memset(&p, 0, sizeof(p));
        p.kind = BASIS_UI_UPLINK_PRESS;
        p.view_id = 100 + i;
        XCTAssertEqual([replay recordUplinkEvent:&p viewKind:BASIS_UI_VIEW_BUTTON a11yLabel:@"b"],
                       BasisUIDevReplayRecordAppended);
    }
    XCTAssertEqual(replay.recordedCount, 512U);
    XCTAssertEqual(replay.droppedCount, 88U);
    XCTAssertEqual(replay.entries.firstObject.viewId, 188);
    XCTAssertEqual(replay.entries.lastObject.viewId, 699);

    // Non-dev host has nil devReplayRecorder (zero recording overhead).
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    BasisUIHost *prodHost = [[BasisUIHost alloc] initWithHostGen:1
                                                     poolStartId:1
                                               rootContainerView:container];
    XCTAssertNil(prodHost.devReplayRecorder);
    XCTAssertFalse(prodHost.replaying);
    XCTAssertEqual([prodHost deinitPool], 0U);
}

- (void)testDevReplayFallbackDeletedNodeToleranceAndCommandMailbox {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *previewDir =
        [NSTemporaryDirectory() stringByAppendingPathComponent:
                                    [NSString stringWithFormat:@"basis-replay-test-%@",
                                                               [NSUUID UUID].UUIDString]];
    XCTAssertTrue([fm createDirectoryAtPath:previewDir
                withIntermediateDirectories:YES
                                 attributes:nil
                                      error:nil]);

    BasisUIHostViewController *vc = [[BasisUIHostViewController alloc] init];
    [vc enableDevModeWithPreviewDir:previewDir];
    vc.view.frame = CGRectMake(0.0, 0.0, 390.0, 844.0);
    [vc viewDidLayoutSubviews];
    XCTAssertTrue(vc.mounted);
    XCTAssertNotNil(vc.devReplayRecorder);
    XCTAssertEqual(vc.uiHost.devReplayRecorder, vc.devReplayRecorder);

    // Find a real button in the default root so we can test fallback viewId drift + deleted node skip.
    BasisUIButtonView *anyBtn = nil;
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:vc.businessContainerView];
    while (queue.count > 0U && anyBtn == nil) {
        UIView *cur = queue.firstObject;
        [queue removeObjectAtIndex:0U];
        if ([cur isKindOfClass:[BasisUIButtonView class]] && cur.accessibilityLabel.length > 0U) {
            anyBtn = (BasisUIButtonView *)cur;
            break;
        }
        [queue addObjectsFromArray:cur.subviews];
    }
    XCTAssertNotNil(anyBtn);

    BasisUIDevReplay *rec = vc.devReplayRecorder;
    [rec clear];

    // 1) Deleted node -> skipped cleanly without crash.
    basis_ui_uplink_event_t goneEv;
    memset(&goneEv, 0, sizeof(goneEv));
    goneEv.kind = BASIS_UI_UPLINK_PRESS;
    goneEv.view_id = 99999;
    [rec recordUplinkEvent:&goneEv viewKind:BASIS_UI_VIEW_BUTTON a11yLabel:@"deleted_nonexistent_btn"];

    // 2) Drifted viewId with matching (a11yLabel, viewKind) -> fallback match succeeds.
    basis_ui_uplink_event_t driftEv;
    memset(&driftEv, 0, sizeof(driftEv));
    driftEv.kind = BASIS_UI_UPLINK_PRESS;
    driftEv.view_id = anyBtn.viewId + 777;
    [rec recordUplinkEvent:&driftEv
                  viewKind:anyBtn.viewKind
                 a11yLabel:anyBtn.accessibilityLabel];

    NSUInteger replayed = [rec replayIntoHost:vc.uiHost instance:vc.instanceId];
    XCTAssertEqual(replayed, 1U);
    XCTAssertEqual(rec.lastFallbackMatchCount, 1U);
    XCTAssertEqual(rec.lastSkippedCount, 1U);
    XCTAssertFalse(vc.uiHost.replaying);

    // Test command mailbox: snapshot, unknown action, and reset_state.
    NSString *cmdPath = [previewDir stringByAppendingPathComponent:@"cmd.txt"];
    NSString *respPath = [previewDir stringByAppendingPathComponent:@"cmd_resp.json"];
    NSString *snapCmd = @"cmd_seq=1\naction=snapshot\n";
    XCTAssertTrue([snapCmd writeToFile:cmdPath atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    XCTAssertTrue([vc processDevCommandAtPath:cmdPath]);
    NSDictionary *snapResp =
        [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:respPath]
                                        options:0
                                          error:nil];
    XCTAssertEqualObjects(snapResp[@"ok"], @YES);
    XCTAssertEqual([snapResp[@"cmd_seq"] longLongValue], 1LL);
    XCTAssertTrue([snapResp[@"ui_nodes"] isKindOfClass:[NSArray class]]);

    NSString *badCmd = @"cmd_seq=2\naction=unknown_op\n";
    XCTAssertTrue([badCmd writeToFile:cmdPath atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    XCTAssertFalse([vc processDevCommandAtPath:cmdPath]);
    NSDictionary *badResp =
        [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:respPath]
                                        options:0
                                          error:nil];
    XCTAssertEqualObjects(badResp[@"ok"], @NO);

    NSString *resetCmd = @"cmd_seq=3\naction=reset_state\n";
    XCTAssertTrue([resetCmd writeToFile:cmdPath atomically:YES encoding:NSUTF8StringEncoding error:nil]);
    XCTAssertTrue([vc processDevCommandAtPath:cmdPath]);
    XCTAssertEqual(vc.devReplayRecorder.recordedCount, 0U);
    XCTAssertEqual(vc.devReplayRecorder.lastReplayedCount, 0U);
    XCTAssertEqual(vc.devReplayRecorder.lastSkippedCount, 0U);
    NSDictionary *resetResp =
        [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:respPath]
                                        options:0
                                          error:nil];
    XCTAssertEqualObjects(resetResp[@"ok"], @YES);
    XCTAssertEqual([resetResp[@"recorded_events"] unsignedIntegerValue], 0U);

    XCTAssertTrue([vc closeHost]);
    [fm removeItemAtPath:previewDir error:nil];
}

static BOOL containsDevHUDViewRecursive(UIView *view) {
    if ([view isKindOfClass:[BasisUIDevHUDView class]] ||
        [view.accessibilityIdentifier isEqualToString:@"BasisUIDevHUD"]) {
        return YES;
    }
    for (UIView *sub in view.subviews) {
        if (containsDevHUDViewRecursive(sub)) {
            return YES;
        }
    }
    return NO;
}

static NSSet<NSString *> *auditViolationLabels(NSArray<BasisUIDevHUDAuditViolation *> *items) {
    NSMutableSet<NSString *> *set = [NSMutableSet set];
    for (BasisUIDevHUDAuditViolation *v in items) {
        if (v.a11yLabel.length > 0U) {
            [set addObject:v.a11yLabel];
        }
    }
    return set;
}

- (void)testDevHUDNonDevZeroMountAndContainerHitIsolation {
    // 1. Default non-dev host mounts ZERO Dev HUD views and ZERO businessContainerView wrapper.
    BasisUIHostViewController *prodVC = [[BasisUIHostViewController alloc] init];
    prodVC.view.frame = CGRectMake(0.0, 0.0, 390.0, 844.0);
    [prodVC.view setNeedsLayout];
    [prodVC.view layoutIfNeeded];
    XCTAssertFalse(prodVC.devModeEnabled);
    XCTAssertNil(prodVC.devHUDView);
    XCTAssertNil(prodVC.businessContainerView);
    XCTAssertFalse(containsDevHUDViewRecursive(prodVC.view));
    XCTAssertTrue([prodVC closeHost]);

    // 2. Exhaustive view kind names for all 15 basis_ui_view_kind_t enum values.
    const basis_ui_view_kind_t allKinds[15] = {
        BASIS_UI_VIEW_COLUMN,
        BASIS_UI_VIEW_ROW,
        BASIS_UI_VIEW_STACK,
        BASIS_UI_VIEW_BOX,
        BASIS_UI_VIEW_TEXT,
        BASIS_UI_VIEW_BUTTON,
        BASIS_UI_VIEW_IMAGE,
        BASIS_UI_VIEW_SCROLL_VIEW,
        BASIS_UI_VIEW_TEXT_FIELD,
        BASIS_UI_VIEW_MULTILINE_TEXT_FIELD,
        BASIS_UI_VIEW_NAVIGATION_STACK,
        BASIS_UI_VIEW_BOTTOM_SHEET,
        BASIS_UI_VIEW_CANVAS_VIEW,
        BASIS_UI_VIEW_MODAL_DIALOG,
        BASIS_UI_VIEW_PRESSABLE,
    };
    for (int i = 0; i < 15; i++) {
        NSString *name = BasisUIDevViewKindName(allKinds[i]);
        XCTAssertGreaterThan(name.length, 0U);
        XCTAssertNotEqualObjects(name, @"unknown");
    }

    // 3. Dev-mode host isolates HUD as sibling of businessContainerView without polluting counts.
    NSString *previewDir = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"basis-hud-unit-%@",
                                                                  NSUUID.UUID.UUIDString]];
    BasisUIHostViewController *devVC = [[BasisUIHostViewController alloc] init];
    [devVC enableDevModeWithPreviewDir:previewDir];
    devVC.view.frame = CGRectMake(0.0, 0.0, 390.0, 844.0);
    [devVC.view setNeedsLayout];
    [devVC.view layoutIfNeeded];
    XCTAssertTrue(devVC.mounted);
    XCTAssertNotNil(devVC.businessContainerView);
    XCTAssertNotNil(devVC.devHUDView);
    XCTAssertEqual(devVC.devHUDView.superview, devVC.view);
    XCTAssertNotEqual(devVC.devHUDView.superview, devVC.businessContainerView);
    XCTAssertFalse(containsDevHUDViewRecursive(devVC.businessContainerView));
    XCTAssertEqual(devVC.uiHost.rootContainerView, devVC.businessContainerView);

    NSUInteger baseViewCount = [devVC.uiHost activeViewCount];
    NSUInteger baseRootChildren = devVC.businessContainerView.subviews.count;
    XCTAssertGreaterThan(baseViewCount, 0U);

    BasisUIDevHUDView *hud = devVC.devHUDView;
    [hud layoutIfNeeded];
    XCTAssertEqual(hud.mode, BasisUIDevHUDModeCollapsed);

    // Collapsed hit-test: capsule catches taps, everything outside passes through (returns nil).
    CGPoint capsuleCenter = [hud convertPoint:hud.capsuleButton.center
                                     fromView:hud.capsuleButton.superview];
    XCTAssertNotNil([hud hitTest:capsuleCenter withEvent:nil]);
    XCTAssertNil([hud hitTest:CGPointMake(12.0, 12.0) withEvent:nil]);
    XCTAssertNil([hud hitTest:CGPointMake(195.0, 422.0) withEvent:nil]);
    XCTAssertNil([hud hitTest:CGPointMake(195.0, 760.0) withEvent:nil]);

    // Toggling expanded/wireframes/inspect/audit never changes activeViewCount or root_children.
    hud.mode = BasisUIDevHUDModeExpanded;
    hud.wireframesEnabled = YES;
    (void)[hud runTouchTargetAudit];
    hud.mode = BasisUIDevHUDModeInspect;
    (void)[hud inspectAtPointInContainer:CGPointMake(60.0, 80.0)];
    hud.mode = BasisUIDevHUDModeCollapsed;
    XCTAssertEqual([devVC.uiHost activeViewCount], baseViewCount);
    XCTAssertEqual(devVC.businessContainerView.subviews.count, baseRootChildren);

    XCTAssertTrue([devVC closeHost]);
    [[NSFileManager defaultManager] removeItemAtPath:previewDir error:nil];
}

- (void)testDevHUDInspectionSingleAuthorityAndCoreTextReadout {
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:1
                                                 poolStartId:1
                                           rootContainerView:container];
    host.deterministicMeasure = NO;

    BasisUINodeView *col = BasisUICreateViewForKind(1, BASIS_UI_VIEW_COLUMN, host);
    [col applyLayoutFrame:CGRectMake(10.0, 20.0, 300.0, 240.0)];
    [col applyBoxStyleWithBgRGBA:0x112233ffU
                      borderRGBA:0x445566ffU
                     borderWidth:2.0
                    cornerRadius:12.0
                         opacity:0.9
                        a11yRole:BASIS_UI_A11Y_GROUP
                       a11yLabel:@"insp_col"
                   boxStyleFlags:0];
    [container addSubview:col];

    // Shape a real multiline CoreText paragraph in host.textPool and attach to a BasisUITextView.
    NSString *sampleText = @"Hello CoreText Inspector\nSecond line sample";
    unichar buf[128];
    NSUInteger ulen = MIN((NSUInteger)sampleText.length, 128U);
    [sampleText getCharacters:buf range:NSMakeRange(0U, ulen)];
    BasisUiCallbacks cb = [host callbacks];
    BasisUiMeasureResult mr = cb.measure(
        cb.context,
        (const uint16_t *)buf,
        (int32_t)ulen,
        18.0,
        1,
        240.0,
        700,
        0,
        0,
        0);
    XCTAssertGreaterThan(mr.id, 0);
    BasisUICoreTextParagraph *para =
        (BasisUICoreTextParagraph *)basis_text_pool_get([host textPool], mr.id);
    XCTAssertTrue(para != NULL);

    BasisUITextView *tv =
        (BasisUITextView *)BasisUICreateViewForKind(2, BASIS_UI_VIEW_TEXT, host);
    [tv applyLayoutFrame:CGRectMake(16.0, 24.0, 240.0, 56.0)];
    [tv applyBoxStyleWithBgRGBA:0x059669ffU
                     borderRGBA:0x10b981ffU
                    borderWidth:1.5
                   cornerRadius:6.0
                        opacity:0.85
                       a11yRole:BASIS_UI_A11Y_TEXT
                      a11yLabel:@"insp_text"
                  boxStyleFlags:0];
    [tv applyShapedTextId:mr.id
                 textRGBA:0xffffffffU
                 fontSize:18.0
                     text:sampleText];
    [col.contentContainerView addSubview:tv];

    BasisUIDevHUDNodeInspection *info =
        [BasisUIDevHUDView inspectNode:tv host:host container:container];
    XCTAssertNotNil(info);
    XCTAssertEqual(info.viewId, 2);
    XCTAssertEqual(info.viewKind, BASIS_UI_VIEW_TEXT);
    XCTAssertEqualObjects(info.viewKindName, @"text");
    XCTAssertEqualObjects(info.a11yLabel, @"insp_text");
    XCTAssertTrue(CGRectEqualToRect(info.frame, tv.frame));
    XCTAssertTrue(CGRectEqualToRect(info.frameInContainer, CGRectMake(26.0, 44.0, 240.0, 56.0)));
    XCTAssertEqualWithAccuracy(info.parentInsets.top, 24.0, 0.01);
    XCTAssertEqualWithAccuracy(info.parentInsets.left, 16.0, 0.01);
    XCTAssertEqualWithAccuracy(info.parentInsets.bottom, 160.0, 0.01);
    XCTAssertEqualWithAccuracy(info.parentInsets.right, 44.0, 0.01);
    XCTAssertEqual(info.bgRGBA, 0x059669ffU);
    XCTAssertEqual(info.borderRGBA, 0x10b981ffU);
    XCTAssertEqualWithAccuracy(info.borderWidth, 1.5, 0.01);
    XCTAssertEqualWithAccuracy(info.cornerRadius, 6.0, 0.01);
    XCTAssertEqualWithAccuracy(info.opacity, 0.85, 0.01);
    XCTAssertTrue(info.hasTextMetrics);
    XCTAssertEqualWithAccuracy(info.fontSize, para->fontSize, 0.01);
    XCTAssertEqual(info.lineCount, para->lineCount);
    XCTAssertGreaterThanOrEqual(info.lineCount, 2);
    XCTAssertEqualWithAccuracy(info.textWidth, para->width, 0.01);
    XCTAssertEqualWithAccuracy(info.textHeight, para->height, 0.01);
    XCTAssertEqual(info.fontWeight, para->fontWeight);
    XCTAssertEqual(info.textTruncated, para->truncated);

    // Point hit-test returns deepest visible non-interactive node (BasisUITextView inside Column).
    BasisUINodeView *hit =
        [BasisUIDevHUDView deepestVisibleNodeAtPoint:CGPointMake(40.0, 60.0)
                                         inContainer:container];
    XCTAssertEqual(hit, tv);

    // Hidden node is skipped by point hit-test.
    tv.hidden = YES;
    BasisUINodeView *hitAfterHide =
        [BasisUIDevHUDView deepestVisibleNodeAtPoint:CGPointMake(40.0, 60.0)
                                         inContainer:container];
    XCTAssertEqual(hitAfterHide, col);

    [tv detachFromHost];
    [tv removeFromSuperview];
    [col detachFromHost];
    [col removeFromSuperview];
    cb.release(cb.context, mr.id);
    (void)[host deinitPool];
}

- (void)testDevHUDAuditTouchTargetsModalIsolationAndEnvPersistence {
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    BasisUINodeView *rootStack = BasisUICreateViewForKind(1, BASIS_UI_VIEW_STACK, nil);
    [rootStack applyLayoutFrame:container.bounds];
    [container addSubview:rootStack];

    // Background page container with mixed controls.
    BasisUINodeView *bgCol = BasisUICreateViewForKind(2, BASIS_UI_VIEW_COLUMN, nil);
    [bgCol applyLayoutFrame:container.bounds];
    bgCol.accessibilityLabel = @"bg_col";
    [rootStack.contentContainerView addSubview:bgCol];

    BasisUINodeView *bgSmallBtn = BasisUICreateViewForKind(3, BASIS_UI_VIEW_BUTTON, nil);
    [bgSmallBtn applyLayoutFrame:CGRectMake(10.0, 10.0, 32.0, 32.0)];
    bgSmallBtn.accessibilityLabel = @"bg_small_btn";
    [bgCol.contentContainerView addSubview:bgSmallBtn];

    BasisUINodeView *bgOkBtn = BasisUICreateViewForKind(4, BASIS_UI_VIEW_BUTTON, nil);
    [bgOkBtn applyLayoutFrame:CGRectMake(10.0, 50.0, 48.0, 48.0)];
    bgOkBtn.accessibilityLabel = @"bg_ok_btn";
    [bgCol.contentContainerView addSubview:bgOkBtn];

    BasisUINodeView *bgSmallTF = BasisUICreateViewForKind(5, BASIS_UI_VIEW_TEXT_FIELD, nil);
    [bgSmallTF applyLayoutFrame:CGRectMake(10.0, 110.0, 120.0, 30.0)];
    bgSmallTF.accessibilityLabel = @"bg_small_tf";
    [bgCol.contentContainerView addSubview:bgSmallTF];

    BasisUINodeView *bgSmallCanvas = BasisUICreateViewForKind(6, BASIS_UI_VIEW_CANVAS_VIEW, nil);
    [bgSmallCanvas applyLayoutFrame:CGRectMake(10.0, 150.0, 36.0, 36.0)];
    bgSmallCanvas.accessibilityLabel = @"bg_small_canvas";
    [bgCol.contentContainerView addSubview:bgSmallCanvas];

    BasisUINodeView *bgNonInteractiveBox = BasisUICreateViewForKind(7, BASIS_UI_VIEW_BOX, nil);
    [bgNonInteractiveBox applyLayoutFrame:CGRectMake(10.0, 200.0, 24.0, 24.0)];
    bgNonInteractiveBox.pointerEventsEnabled = NO;
    bgNonInteractiveBox.accessibilityLabel = @"bg_non_interactive_box";
    [bgCol.contentContainerView addSubview:bgNonInteractiveBox];

    BasisUINodeView *bgInteractiveBox = BasisUICreateViewForKind(8, BASIS_UI_VIEW_BOX, nil);
    [bgInteractiveBox applyLayoutFrame:CGRectMake(50.0, 200.0, 24.0, 24.0)];
    bgInteractiveBox.pointerEventsEnabled = YES;
    bgInteractiveBox.accessibilityLabel = @"bg_interactive_box";
    [bgCol.contentContainerView addSubview:bgInteractiveBox];

    BasisUINodeView *bgHiddenBtn = BasisUICreateViewForKind(9, BASIS_UI_VIEW_BUTTON, nil);
    [bgHiddenBtn applyLayoutFrame:CGRectMake(10.0, 240.0, 20.0, 20.0)];
    bgHiddenBtn.hidden = YES;
    bgHiddenBtn.accessibilityLabel = @"bg_hidden_btn";
    [bgCol.contentContainerView addSubview:bgHiddenBtn];

    // Deeply nested button inside an isolated ancestor (child itself has a11yIsolated == NO).
    BasisUINodeView *isolatedWrap = BasisUICreateViewForKind(10, BASIS_UI_VIEW_BOX, nil);
    [isolatedWrap applyLayoutFrame:CGRectMake(10.0, 270.0, 60.0, 60.0)];
    isolatedWrap.a11yIsolated = YES;
    [bgCol.contentContainerView addSubview:isolatedWrap];
    BasisUINodeView *nestedInIsolatedBtn = BasisUICreateViewForKind(11, BASIS_UI_VIEW_BUTTON, nil);
    [nestedInIsolatedBtn applyLayoutFrame:CGRectMake(0.0, 0.0, 20.0, 20.0)];
    nestedInIsolatedBtn.accessibilityLabel = @"nested_isolated_btn";
    [isolatedWrap.contentContainerView addSubview:nestedInIsolatedBtn];

    // NavStack with active page & inactive page.
    BasisUINavStackView *nav =
        (BasisUINavStackView *)BasisUICreateViewForKind(12, BASIS_UI_VIEW_NAVIGATION_STACK, nil);
    [nav applyLayoutFrame:CGRectMake(10.0, 340.0, 300.0, 100.0)];
    BasisUINodeView *navPage1 = BasisUICreateViewForKind(13, BASIS_UI_VIEW_BUTTON, nil);
    [navPage1 applyLayoutFrame:CGRectMake(0.0, 0.0, 28.0, 28.0)];
    navPage1.accessibilityLabel = @"nav_inactive_btn";
    [nav.contentContainerView addSubview:navPage1];
    BasisUINodeView *navPage2 = BasisUICreateViewForKind(14, BASIS_UI_VIEW_BUTTON, nil);
    [navPage2 applyLayoutFrame:CGRectMake(0.0, 0.0, 28.0, 28.0)];
    navPage2.accessibilityLabel = @"nav_active_btn";
    [nav.contentContainerView addSubview:navPage2];
    [nav applyNavOverlayPropsWithActivePageViewId:14
                                    transactionId:1
                                            flags:BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE
                                         progress:0.0];
    [bgCol.contentContainerView addSubview:nav];

    // BottomSheet (initially closed).
    BasisUIBottomSheetView *sheet =
        (BasisUIBottomSheetView *)BasisUICreateViewForKind(20, BASIS_UI_VIEW_BOTTOM_SHEET, nil);
    [sheet applyLayoutFrame:CGRectMake(0.0, 500.0, 390.0, 344.0)];
    sheet.pointerEventsEnabled = YES; // pure modal container must NOT be audited itself
    sheet.accessibilityLabel = @"sheet_overlay";
    BasisUINodeView *sheetSmallBtn = BasisUICreateViewForKind(21, BASIS_UI_VIEW_BUTTON, nil);
    [sheetSmallBtn applyLayoutFrame:CGRectMake(20.0, 20.0, 30.0, 30.0)];
    sheetSmallBtn.accessibilityLabel = @"sheet_small_btn";
    [sheet.contentContainerView addSubview:sheetSmallBtn];
    [sheet applyNavOverlayPropsWithActivePageViewId:21 transactionId:1 flags:0 progress:0.0];
    [rootStack.contentContainerView addSubview:sheet];

    // ModalDialog (initially closed).
    BasisUIModalDialogView *modal =
        (BasisUIModalDialogView *)BasisUICreateViewForKind(30, BASIS_UI_VIEW_MODAL_DIALOG, nil);
    [modal applyLayoutFrame:CGRectMake(40.0, 200.0, 310.0, 220.0)];
    modal.pointerEventsEnabled = YES; // pure modal container must NOT be audited itself
    modal.accessibilityLabel = @"modal_overlay";
    BasisUINodeView *modalSmallBtn = BasisUICreateViewForKind(31, BASIS_UI_VIEW_BUTTON, nil);
    [modalSmallBtn applyLayoutFrame:CGRectMake(20.0, 20.0, 26.0, 26.0)];
    modalSmallBtn.accessibilityLabel = @"modal_small_btn";
    [modal.contentContainerView addSubview:modalSmallBtn];
    [modal applyNavOverlayPropsWithActivePageViewId:0 transactionId:1 flags:0 progress:0.0];
    [rootStack.contentContainerView addSubview:modal];

    // Phase 1: No overlay open.
    NSSet<NSString *> *labels1 =
        auditViolationLabels([BasisUIDevHUDView auditTouchTargetsInContainer:container]);
    XCTAssertTrue([labels1 containsObject:@"bg_small_btn"]);
    XCTAssertTrue([labels1 containsObject:@"bg_small_tf"]);
    XCTAssertTrue([labels1 containsObject:@"bg_small_canvas"]);
    XCTAssertTrue([labels1 containsObject:@"bg_interactive_box"]);
    XCTAssertTrue([labels1 containsObject:@"nav_active_btn"]);
    XCTAssertFalse([labels1 containsObject:@"bg_ok_btn"]);
    XCTAssertFalse([labels1 containsObject:@"bg_non_interactive_box"]);
    XCTAssertFalse([labels1 containsObject:@"bg_hidden_btn"]);
    XCTAssertFalse([labels1 containsObject:@"nested_isolated_btn"]);
    XCTAssertFalse([labels1 containsObject:@"nav_inactive_btn"]);
    XCTAssertFalse([labels1 containsObject:@"sheet_small_btn"]);
    XCTAssertFalse([labels1 containsObject:@"modal_small_btn"]);
    XCTAssertFalse([labels1 containsObject:@"sheet_overlay"]);
    XCTAssertFalse([labels1 containsObject:@"modal_overlay"]);

    // Phase 2: Open BottomSheet with MODAL_A11Y_ISOLATE -> excludes background, flags sheet button.
    [sheet applyNavOverlayPropsWithActivePageViewId:21
                                      transactionId:2
                                              flags:(BASIS_UI_NAV_FLAG_SHEET_OPEN |
                                                     BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE)
                                           progress:0.0];
    NSSet<NSString *> *labels2 =
        auditViolationLabels([BasisUIDevHUDView auditTouchTargetsInContainer:container]);
    XCTAssertEqualObjects(labels2, ([NSSet setWithObject:@"sheet_small_btn"]));

    // Phase 3: Open ModalDialog with MODAL_A11Y_ISOLATE -> excludes background & sheet, flags modal button.
    [modal applyNavOverlayPropsWithActivePageViewId:31
                                      transactionId:2
                                              flags:BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE
                                           progress:0.0];
    NSSet<NSString *> *labels3 =
        auditViolationLabels([BasisUIDevHUDView auditTouchTargetsInContainer:container]);
    XCTAssertEqualObjects(labels3, ([NSSet setWithObject:@"modal_small_btn"]));

    // Phase 4: Persistent environment overrides across hud_reset via BasisUIHostViewController.
    NSString *previewDir = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[NSString stringWithFormat:@"basis-hud-env-%@",
                                                                  NSUUID.UUID.UUIDString]];
    [[NSFileManager defaultManager] createDirectoryAtPath:previewDir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    BasisUIHostViewController *devVC = [[BasisUIHostViewController alloc] init];
    [devVC enableDevModeWithPreviewDir:previewDir];
    devVC.view.frame = CGRectMake(0.0, 0.0, 390.0, 844.0);
    [devVC.view setNeedsLayout];
    [devVC.view layoutIfNeeded];

    NSString *cmdPath = [previewDir stringByAppendingPathComponent:@"cmd.txt"];
    NSString *respPath = [previewDir stringByAppendingPathComponent:@"cmd_resp.json"];
    [@"cmd_seq=1\naction=hud_dark\nmode=dark\n"
        writeToFile:cmdPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    XCTAssertTrue([devVC processDevCommandAtPath:cmdPath]);
    XCTAssertEqual(devVC.devDarkModeOverride, BasisUIDevDarkModeOverrideDark);
    XCTAssertTrue(devVC.effectiveDarkMode);

    [@"cmd_seq=2\naction=hud_font_scale\nscale=1.5\n"
        writeToFile:cmdPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    XCTAssertTrue([devVC processDevCommandAtPath:cmdPath]);
    XCTAssertEqualWithAccuracy(devVC.devFontScaleOverride, 1.5, 0.001);
    XCTAssertEqualWithAccuracy(devVC.effectiveFontScale, 1.5, 0.001);

    [@"cmd_seq=3\naction=hud_reset\n"
        writeToFile:cmdPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    XCTAssertTrue([devVC processDevCommandAtPath:cmdPath]);
    XCTAssertEqual(devVC.devDarkModeOverride, BasisUIDevDarkModeOverrideDark);
    XCTAssertEqualWithAccuracy(devVC.devFontScaleOverride, 1.5, 0.001);
    NSDictionary *resp =
        [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:respPath]
                                        options:0
                                          error:nil];
    NSDictionary *hudJson = resp[@"hud"];
    XCTAssertEqualObjects(hudJson[@"mounted"], @YES);
    XCTAssertEqualObjects(hudJson[@"dark_override"], @"dark");
    XCTAssertEqualWithAccuracy([hudJson[@"font_scale_override"] doubleValue], 1.5, 0.01);
    XCTAssertEqualObjects(hudJson[@"effective_dark"], @YES);
    XCTAssertEqualWithAccuracy([hudJson[@"effective_font_scale"] doubleValue], 1.5, 0.01);

    XCTAssertTrue([devVC closeHost]);
    [[NSFileManager defaultManager] removeItemAtPath:previewDir error:nil];
}
#endif

- (void)testCorePrimitivesPressableScrollHitSlopDevHUDAndButtonAlign {
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    UIView *stage = [[UIView alloc] initWithFrame:window.bounds];
    [window addSubview:stage];
    [window makeKeyAndVisible];

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:71
                                                 poolStartId:1
                                           rootContainerView:stage];
    host.deterministicMeasure = NO;

    BasisUiCallbacks cb = [host callbacks];
    uint16_t hiUnits[2] = {'H', 'i'};
    BasisUiMeasureResult mStart = cb.measure(cb.context, hiUnits, 2, 16.0, 0, 0.0, 400, 0, 0, 0);
    BasisUiMeasureResult mCenter = cb.measure(cb.context, hiUnits, 2, 16.0, 0, 0.0, 400, 1, 0, 0);
    BasisUiMeasureResult mEnd = cb.measure(cb.context, hiUnits, 2, 16.0, 0, 0.0, 400, 2, 0, 0);
    XCTAssertGreaterThan(mStart.id, 0);
    XCTAssertGreaterThan(mCenter.id, 0);
    XCTAssertGreaterThan(mEnd.id, 0);

    // Frame 1:
    //   1: Root column (390x844)
    //   2: ScrollView (0,0,390,260)
    //   3: Pressable inside ScrollView (20,20,120,44), opacity=0.8, pressed_opacity=0.4
    //   4: Nested Text child inside Pressable (8,8,100,20)
    //   5: Tight non-clipping parent container (20,300,24,24)
    //   6: Small Pressable (0,0,24,24) with hit_slop=10 all around -> effective 44x44
    //   7: Small Pressable (80,300,24,24) WITHOUT hit_slop -> HUD <44pt violation
    //   8: Small disabled Pressable (140,300,24,24) -> skipped by HUD
    //   9: Pure blocks_pointer_events container (200,300,20,20) -> NOT audited
    //  10: Small Button (250,300,30,30) with hit_slop=8 -> effective 46x46
    //  11,12,13: Wide Buttons (200x44) testing text_align Start / Center / End
    uint8_t frame[4096];
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_COLUMN);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_SCROLL_VIEW);
    off += appendCreateView(frame + off, 3, BASIS_UI_VIEW_PRESSABLE);
    off += appendCreateView(frame + off, 4, BASIS_UI_VIEW_TEXT);
    off += appendCreateView(frame + off, 5, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 6, BASIS_UI_VIEW_PRESSABLE);
    off += appendCreateView(frame + off, 7, BASIS_UI_VIEW_PRESSABLE);
    off += appendCreateView(frame + off, 8, BASIS_UI_VIEW_PRESSABLE);
    off += appendCreateView(frame + off, 9, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 10, BASIS_UI_VIEW_BUTTON);
    off += appendCreateView(frame + off, 11, BASIS_UI_VIEW_BUTTON);
    off += appendCreateView(frame + off, 12, BASIS_UI_VIEW_BUTTON);
    off += appendCreateView(frame + off, 13, BASIS_UI_VIEW_BUTTON);

    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 2, 0);
    off += appendInsertChild(frame + off, 2, 3, 0);
    off += appendInsertChild(frame + off, 3, 4, 0);
    off += appendInsertChild(frame + off, 1, 5, 1);
    off += appendInsertChild(frame + off, 5, 6, 0);
    off += appendInsertChild(frame + off, 1, 7, 2);
    off += appendInsertChild(frame + off, 1, 8, 3);
    off += appendInsertChild(frame + off, 1, 9, 4);
    off += appendInsertChild(frame + off, 1, 10, 5);
    off += appendInsertChild(frame + off, 1, 11, 6);
    off += appendInsertChild(frame + off, 1, 12, 7);
    off += appendInsertChild(frame + off, 1, 13, 8);

    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 844.0);
    off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 390.0, 260.0);
    off += appendSetLayoutFrame(frame + off, 3, 20.0, 20.0, 120.0, 44.0);
    off += appendSetLayoutFrame(frame + off, 4, 8.0, 8.0, 100.0, 20.0);
    off += appendSetLayoutFrame(frame + off, 5, 20.0, 300.0, 24.0, 24.0);
    off += appendSetLayoutFrame(frame + off, 6, 0.0, 0.0, 24.0, 24.0);
    off += appendSetLayoutFrame(frame + off, 7, 80.0, 300.0, 24.0, 24.0);
    off += appendSetLayoutFrame(frame + off, 8, 140.0, 300.0, 24.0, 24.0);
    off += appendSetLayoutFrame(frame + off, 9, 200.0, 300.0, 20.0, 20.0);
    off += appendSetLayoutFrame(frame + off, 10, 250.0, 300.0, 30.0, 30.0);
    off += appendSetLayoutFrame(frame + off, 11, 20.0, 400.0, 200.0, 44.0);
    off += appendSetLayoutFrame(frame + off, 12, 20.0, 460.0, 200.0, 44.0);
    off += appendSetLayoutFrame(frame + off, 13, 20.0, 520.0, 200.0, 44.0);

    off += appendSetBoxStyleExt(frame + off, 3, 0x2563ebffU, 0.8, BASIS_UI_A11Y_BUTTON,
                                "Card Action", 0, 0.0, 0.0, 0.0, 0.0, 0.4, "card-press");
    off += appendSetBoxStyleExt(frame + off, 5, 0x00000000U, 1.0, BASIS_UI_A11Y_GROUP,
                                "Tight Parent", 0, 0.0, 0.0, 0.0, 0.0, 1.0, "");
    off += appendSetBoxStyleExt(frame + off, 6, 0x10b981ffU, 1.0, BASIS_UI_A11Y_BUTTON,
                                "Slop OK", 0, 10.0, 10.0, 10.0, 10.0, 0.5, "slop-ok");
    off += appendSetBoxStyleExt(frame + off, 7, 0xef4444ffU, 1.0, BASIS_UI_A11Y_BUTTON,
                                "Small Warn", 0, 0.0, 0.0, 0.0, 0.0, 1.0, "small-warn");
    off += appendSetBoxStyleExt(frame + off, 8, 0x94a3b8ffU, 1.0, BASIS_UI_A11Y_BUTTON,
                                "Disabled Small", BASIS_UI_BOX_STYLE_FLAG_DISABLED,
                                0.0, 0.0, 0.0, 0.0, 0.5, "small-disabled");
    off += appendSetBoxStyleExt(frame + off, 9, 0x0f172a80U, 1.0, BASIS_UI_A11Y_GROUP,
                                "Blocker", BASIS_UI_BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS,
                                0.0, 0.0, 0.0, 0.0, 1.0, "blocker-chip");
    off += appendSetBoxStyleExt(frame + off, 10, 0x6366f1ffU, 1.0, BASIS_UI_A11Y_BUTTON,
                                "Btn Slop OK", 0, 8.0, 8.0, 8.0, 8.0, 0.5, "btn-slop-ok");
    off += appendSetScrollProps(frame + off, 2, BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED,
                                390.0, 600.0, 0.0, 0.0);
    off += appendSetShapedText(frame + off, 11, mStart.id, 0x0f172affU, 16.0, "Hi");
    off += appendSetShapedText(frame + off, 12, mCenter.id, 0x0f172affU, 16.0, "Hi");
    off += appendSetShapedText(frame + off, 13, mEnd.id, 0x0f172affU, 16.0, "Hi");
    initDownlinkHeader(frame, (uint32_t)off, 71, 1, 0, 50, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUIScrollView *sv = (BasisUIScrollView *)[host viewForId:2];
    BasisUIPressableView *card = (BasisUIPressableView *)[host viewWithTestId:@"card-press"];
    BasisUINodeView *nestedText = [host viewForId:4];
    BasisUINodeView *tightParent = [host viewForId:5];
    BasisUIPressableView *slopOk = (BasisUIPressableView *)[host viewWithTestId:@"slop-ok"];
    BasisUIPressableView *smallDisabled =
        (BasisUIPressableView *)[host viewWithTestId:@"small-disabled"];
    BasisUIButtonView *btnStart = (BasisUIButtonView *)[host viewForId:11];
    BasisUIButtonView *btnCenter = (BasisUIButtonView *)[host viewForId:12];
    BasisUIButtonView *btnEnd = (BasisUIButtonView *)[host viewForId:13];

    XCTAssertTrue([card isKindOfClass:[BasisUIPressableView class]]);
    XCTAssertEqualObjects(card.accessibilityIdentifier, @"card-press");
    XCTAssertEqualObjects(card.accessibilityLabel, @"Card Action");
    XCTAssertEqual(nestedText.superview, card);
    XCTAssertEqualWithAccuracy(card.alpha, 0.8, 0.001);

    // UIScrollView must allow cancelling touches in BasisUIPressableView & BasisUIButtonView.
    XCTAssertTrue([sv.scrollView touchesShouldCancelInContentView:card]);
    XCTAssertTrue([sv.scrollView touchesShouldCancelInContentView:btnStart]);

    // _keyboardDismissTapGesture must exempt BasisUIPressableView and its children.
    BasisUIRealTouch *pressTouch = [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(10.0, 10.0)
                                                                           view:nestedText];
    XCTAssertFalse([host gestureRecognizer:host.keyboardDismissTapGesture
                        shouldReceiveTouch:pressTouch]);

    // Spy sink verifies pressed_opacity, cancel-on-scroll, move-out/in, hit_slop, and disabled.
    BasisUIRecordingHostSink *spy = [[BasisUIRecordingHostSink alloc] init];
    card.hostSink = spy;
    slopOk.hostSink = spy;
    smallDisabled.hostSink = spy;

    BasisUIRealTouch *inCard = [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(20.0, 20.0)];
    [card touchesBegan:[NSSet setWithObject:inCard] withEvent:nil];
    XCTAssertTrue(card.isPressed);
    XCTAssertEqualWithAccuracy(card.alpha, 0.8 * 0.4, 0.001);

    // ScrollView drag cancels press without dispatching Press.
    [card touchesCancelled:[NSSet setWithObject:inCard] withEvent:nil];
    XCTAssertFalse(card.isPressed);
    XCTAssertEqualWithAccuracy(card.alpha, 0.8, 0.001);
    XCTAssertEqual(spy.pressViewIds.count, 0U);

    // Move out -> unpressed; move back in -> pressed; end inside -> 1 Press.
    BasisUIRealTouch *outCard = [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(250.0, 20.0)];
    [card touchesBegan:[NSSet setWithObject:inCard] withEvent:nil];
    XCTAssertTrue(card.isPressed);
    [card touchesMoved:[NSSet setWithObject:outCard] withEvent:nil];
    XCTAssertFalse(card.isPressed);
    XCTAssertEqualWithAccuracy(card.alpha, 0.8, 0.001);
    [card touchesMoved:[NSSet setWithObject:inCard] withEvent:nil];
    XCTAssertTrue(card.isPressed);
    [card touchesEnded:[NSSet setWithObject:inCard] withEvent:nil];
    XCTAssertFalse(card.isPressed);
    XCTAssertEqual(spy.pressViewIds.count, 1U);
    XCTAssertEqualObjects(spy.pressViewIds[0], @(3));

    // hit_slop expands hit test outside tight non-clipping parent without altering layout frame.
    XCTAssertTrue(CGRectEqualToRect(slopOk.bounds, CGRectMake(0.0, 0.0, 24.0, 24.0)));
    UIView *overflowHit = [tightParent hitTest:CGPointMake(-8.0, 12.0) withEvent:nil];
    XCTAssertEqual(overflowHit, slopOk);
    XCTAssertNil([tightParent hitTest:CGPointMake(-12.0, 12.0) withEvent:nil]);
    [spy reset];
    BasisUIRealTouch *slopTouch = [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(-8.0, 12.0)];
    [slopOk touchesBegan:[NSSet setWithObject:slopTouch] withEvent:nil];
    [slopOk touchesEnded:[NSSet setWithObject:slopTouch] withEvent:nil];
    XCTAssertEqual(spy.pressViewIds.count, 1U);
    XCTAssertEqualObjects(spy.pressViewIds[0], @(6));

    // Disabled Pressable has UIAccessibilityTraitNotEnabled and blocks all trigger paths.
    XCTAssertTrue((smallDisabled.accessibilityTraits & UIAccessibilityTraitNotEnabled) != 0);
    [spy reset];
    XCTAssertFalse([smallDisabled triggerPress]);
    XCTAssertFalse([smallDisabled accessibilityActivate]);
    BasisUIRealTouch *disTouch = [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(12.0, 12.0)];
    [smallDisabled touchesBegan:[NSSet setWithObject:disTouch] withEvent:nil];
    XCTAssertFalse(smallDisabled.isPressed);
    XCTAssertEqualWithAccuracy(smallDisabled.alpha, 1.0, 0.001);
    [smallDisabled touchesEnded:[NSSet setWithObject:disTouch] withEvent:nil];
    XCTAssertEqual(spy.pressViewIds.count, 0U);
    XCTAssertEqual(spy.pointerEvents.count, 0U);

    card.hostSink = host;
    slopOk.hostSink = host;
    smallDisabled.hostSink = host;

    // Frame 2 disables card mid-flight and checks trait + no press.
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetBoxStyleExt(frame + off, 3, 0x2563ebffU, 0.8, BASIS_UI_A11Y_BUTTON,
                                "Card Action", BASIS_UI_BOX_STYLE_FLAG_DISABLED,
                                0.0, 0.0, 0.0, 0.0, 0.4, "card-press");
    initDownlinkHeader(frame, (uint32_t)off, 71, 2, 1, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertTrue(card.isDisabled);
    XCTAssertTrue((card.accessibilityTraits & UIAccessibilityTraitNotEnabled) != 0);
    XCTAssertFalse([card triggerPress]);

#if TARGET_OS_SIMULATOR
    // DevHUD <44pt audit: ONLY view 7 (small-warn) should be flagged!
    NSArray<BasisUIDevHUDAuditViolation *> *violations =
        [BasisUIDevHUDView auditTouchTargetsInContainer:stage];
    XCTAssertEqual(violations.count, 1U);
    if (violations.count == 1U) {
        XCTAssertEqual(violations[0].viewId, 7);
        XCTAssertEqualObjects(violations[0].viewKindName, @"pressable");
    }
#endif

    // Button horizontal text_align verification (Start / Center / End) with vertical centering.
    CGPoint (^measureInkCentroid)(BasisUIButtonView *) = ^CGPoint(BasisUIButtonView *btn) {
        enum { kBtnW = 200, kBtnH = 44 };
        uint8_t px[kBtnW * kBtnH * 4];
        memset(px, 0, sizeof(px));
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(
            px, (size_t)kBtnW, (size_t)kBtnH, 8U, (size_t)kBtnW * 4U, cs,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(cs);
        CGContextTranslateCTM(ctx, 0.0, (CGFloat)kBtnH);
        CGContextScaleCTM(ctx, 1.0, -1.0);
        BOOL drew = [host drawShapedTextId:btn.shapedTextId
                                 inContext:ctx
                                    bounds:CGRectMake(0.0, 0.0, (CGFloat)kBtnW, (CGFloat)kBtnH)
                                     color:UIColor.blackColor
                                  centered:YES];
        CGContextRelease(ctx);
        XCTAssertTrue(drew);
        double sumX = 0.0, sumY = 0.0, count = 0.0;
        for (int y = 0; y < kBtnH; y++) {
            for (int x = 0; x < kBtnW; x++) {
                uint8_t a = px[(y * kBtnW + x) * 4 + 3];
                if (a > 16U) {
                    sumX += (double)x;
                    sumY += (double)y;
                    count += 1.0;
                }
            }
        }
        XCTAssertGreaterThan(count, 0.0);
        return CGPointMake((CGFloat)(sumX / count), (CGFloat)(sumY / count));
    };
    CGPoint cStart = measureInkCentroid(btnStart);
    CGPoint cCenter = measureInkCentroid(btnCenter);
    CGPoint cEnd = measureInkCentroid(btnEnd);
    XCTAssertLessThan(cStart.x, 70.0);
    XCTAssertLessThan(fabs((double)cCenter.x - 100.0), 15.0);
    XCTAssertGreaterThan(cEnd.x, 130.0);
    XCTAssertLessThan(fabs((double)cStart.y - 22.0), 10.0);
    XCTAssertLessThan(fabs((double)cCenter.y - 22.0), 10.0);
    XCTAssertLessThan(fabs((double)cEnd.y - 22.0), 10.0);

    // Release layout holds before teardown.
    cb.release(cb.context, mStart.id);
    cb.release(cb.context, mCenter.id);
    cb.release(cb.context, mEnd.id);
    [host destroyAllViews];
    XCTAssertTrue([host isPoolClean]);
    XCTAssertEqual(host.textPool->violation_count, 0);
    XCTAssertEqual(host.textPool->premature_release_count, 0);
    XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount);
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

- (void)testCorePrimitivesBlocksPointerForEachKeepAliveHiddenAndTestId {
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    UIView *stage = [[UIView alloc] initWithFrame:window.bounds];
    [window addSubview:stage];
    [window makeKeyAndVisible];

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:72
                                                 poolStartId:1
                                           rootContainerView:stage];
    host.deterministicMeasure = NO;

    BasisUiCallbacks cb = [host callbacks];
    uint16_t txtUnits[5] = {'H', 'e', 'l', 'l', 'o'};
    BasisUiMeasureResult m1 = cb.measure(cb.context, txtUnits, 5, 15.0, 0, 0.0, 400, 0, 0, 0);
    XCTAssertGreaterThan(m1.id, 0);

    // Frame 1:
    //   1: Root stack
    //   2: Background pointer box (pointer_events=1)
    //   3: Foreground blocker box (blocks_pointer_events=1, pointer_events=0)
    //   4: Keyed column for for_each reconciliation [10, 11, 12]
    //   5: Keep-alive hidden container with:
    //        6: ScrollView (content 390x900, scrolled to y=180)
    //        7: TextView (shaped_text_id = m1.id)
    //        8: TextField ("keep-me", sel 1..4)
    //        9: MultilineTextField ("multi")
    //  10,11,12: keyed item boxes
    uint8_t frame[4096];
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_STACK);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 3, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 4, BASIS_UI_VIEW_COLUMN);
    off += appendCreateView(frame + off, 5, BASIS_UI_VIEW_COLUMN);
    off += appendCreateView(frame + off, 6, BASIS_UI_VIEW_SCROLL_VIEW);
    off += appendCreateView(frame + off, 7, BASIS_UI_VIEW_TEXT);
    off += appendCreateView(frame + off, 8, BASIS_UI_VIEW_TEXT_FIELD);
    off += appendCreateView(frame + off, 9, BASIS_UI_VIEW_MULTILINE_TEXT_FIELD);
    off += appendCreateView(frame + off, 10, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 11, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 12, BASIS_UI_VIEW_BOX);

    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 2, 0);
    off += appendInsertChild(frame + off, 1, 3, 1);
    off += appendInsertChild(frame + off, 1, 4, 2);
    off += appendInsertChild(frame + off, 4, 10, 0);
    off += appendInsertChild(frame + off, 4, 11, 1);
    off += appendInsertChild(frame + off, 4, 12, 2);
    off += appendInsertChild(frame + off, 1, 5, 3);
    off += appendInsertChild(frame + off, 5, 6, 0);
    off += appendInsertChild(frame + off, 5, 7, 1);
    off += appendInsertChild(frame + off, 5, 8, 2);
    off += appendInsertChild(frame + off, 5, 9, 3);

    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 844.0);
    off += appendSetLayoutFrame(frame + off, 2, 0.0, 0.0, 200.0, 100.0);
    off += appendSetLayoutFrame(frame + off, 3, 0.0, 0.0, 200.0, 100.0);
    off += appendSetLayoutFrame(frame + off, 4, 0.0, 120.0, 390.0, 150.0);
    off += appendSetLayoutFrame(frame + off, 5, 0.0, 300.0, 390.0, 400.0);
    off += appendSetLayoutFrame(frame + off, 6, 0.0, 0.0, 390.0, 200.0);
    off += appendSetLayoutFrame(frame + off, 7, 0.0, 210.0, 200.0, 30.0);
    off += appendSetLayoutFrame(frame + off, 8, 0.0, 250.0, 200.0, 44.0);
    off += appendSetLayoutFrame(frame + off, 9, 0.0, 300.0, 200.0, 60.0);

    off += appendSetBoxStyleExt(frame + off, 2, 0x2563ebffU, 1.0, BASIS_UI_A11Y_GROUP,
                                "BgPointer", BASIS_UI_BOX_STYLE_FLAG_POINTER_EVENTS,
                                0.0, 0.0, 0.0, 0.0, 1.0, "bg-ptr");
    off += appendSetBoxStyleExt(frame + off, 3, 0x00000080U, 1.0, BASIS_UI_A11Y_GROUP,
                                "FgBlocker", BASIS_UI_BOX_STYLE_FLAG_BLOCKS_POINTER_EVENTS,
                                0.0, 0.0, 0.0, 0.0, 1.0, "fg-block");
    off += appendSetBoxStyleExt(frame + off, 7, 0x00000000U, 1.0, BASIS_UI_A11Y_TEXT,
                                "Label Text", 0, 0.0, 0.0, 0.0, 0.0, 1.0, "tid-text");
    off += appendSetBoxStyleExt(frame + off, 8, 0xffffffffU, 1.0, BASIS_UI_A11Y_TEXT_FIELD,
                                "Input Label", 0, 0.0, 0.0, 0.0, 0.0, 1.0, "tid-input");
    off += appendSetBoxStyleExt(frame + off, 9, 0xffffffffU, 1.0, BASIS_UI_A11Y_TEXT_FIELD,
                                "Multi Label", 0, 0.0, 0.0, 0.0, 0.0, 1.0, "tid-multi");

    off += appendSetScrollProps(frame + off, 6,
                                BASIS_UI_SCROLL_FLAG_VERTICAL_ENABLED |
                                    BASIS_UI_SCROLL_FLAG_APPLY_OFFSET_CORRECTION,
                                390.0, 900.0, 0.0, 180.0);
    off += appendSetShapedText(frame + off, 7, m1.id, 0x0f172affU, 15.0, "Hello");
    off += appendSetTextInputPropsASCIIWithFontSize(
        frame + off, 8, 1, 1, 4, -1, -1,
        BASIS_UI_TEXT_INPUT_FLAG_EDITABLE |
            BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION |
            BASIS_UI_TEXT_INPUT_FLAG_FOCUSED,
        BASIS_UI_AUTOFILL_NONE, 14.0, "keep-me", "ph");
    off += appendSetTextInputPropsASCIIWithFontSize(
        frame + off, 9, 1, 0, 5, -1, -1,
        BASIS_UI_TEXT_INPUT_FLAG_MULTILINE |
            BASIS_UI_TEXT_INPUT_FLAG_EDITABLE |
            BASIS_UI_TEXT_INPUT_FLAG_APPLY_TEXT_SELECTION,
        BASIS_UI_AUTOFILL_NONE, 14.0, "multi", "mph");
    initDownlinkHeader(frame, (uint32_t)off, 72, 1, 0, 42, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUINodeView *stack = [host viewForId:1];
    BasisUINodeView *bgPtr = [host viewWithTestId:@"bg-ptr"];
    BasisUINodeView *fgBlock = [host viewWithTestId:@"fg-block"];
    BasisUINodeView *forEachCol = [host viewForId:4];
    BasisUINodeView *item10 = [host viewForId:10];
    BasisUINodeView *item12 = [host viewForId:12];
    BasisUINodeView *keepContainer = [host viewForId:5];
    BasisUIScrollView *scroll = (BasisUIScrollView *)[host viewForId:6];
    BasisUITextView *tv = (BasisUITextView *)[host viewWithTestId:@"tid-text"];
    BasisUITextFieldView *tf = (BasisUITextFieldView *)[host viewWithTestId:@"tid-input"];
    BasisUIMultilineTextFieldView *mtf =
        (BasisUIMultilineTextFieldView *)[host viewWithTestId:@"tid-multi"];

    // 1. blocks_pointer_events: blocks hitTest & zero uplink pointer dispatch.
    XCTAssertTrue(fgBlock.blocksPointerEvents);
    XCTAssertFalse(fgBlock.pointerEventsEnabled);
    XCTAssertTrue([fgBlock wantsDirectTouchHits]);
    XCTAssertEqual([stack hitTest:CGPointMake(50.0, 50.0) withEvent:nil], fgBlock);
    BasisUIRecordingHostSink *spy = [[BasisUIRecordingHostSink alloc] init];
    bgPtr.hostSink = spy;
    fgBlock.hostSink = spy;
    BasisUIRealTouch *t = [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(50.0, 50.0)];
    [fgBlock touchesBegan:[NSSet setWithObject:t] withEvent:nil];
    [fgBlock touchesMoved:[NSSet setWithObject:t] withEvent:nil];
    [fgBlock touchesEnded:[NSSet setWithObject:t] withEvent:nil];
    [fgBlock touchesCancelled:[NSSet setWithObject:t] withEvent:nil];
    XCTAssertEqual(spy.pointerEvents.count, 0U);
    XCTAssertEqual(spy.pressViewIds.count, 0U);
    bgPtr.hostSink = host;
    fgBlock.hostSink = host;

    // 2. Independent test_id vs accessibilityLabel on container/text/input/multiline.
    XCTAssertEqualObjects(tv.accessibilityIdentifier, @"tid-text");
    XCTAssertEqualObjects(tv.accessibilityLabel, @"Label Text");
    XCTAssertEqualObjects(tf.accessibilityIdentifier, @"tid-input");
    XCTAssertEqualObjects(tf.accessibilityLabel, @"Input Label");
    XCTAssertEqualObjects(tf.textField.accessibilityIdentifier, @"tid-input");
    XCTAssertEqualObjects(tf.textField.accessibilityLabel, @"Input Label");
    XCTAssertEqualObjects(mtf.accessibilityIdentifier, @"tid-multi");
    XCTAssertEqualObjects(mtf.accessibilityLabel, @"Multi Label");
    XCTAssertEqualObjects(mtf.textView.accessibilityIdentifier, @"tid-multi");
    XCTAssertEqualObjects(mtf.textView.accessibilityLabel, @"Multi Label");

    XCTAssertEqualWithAccuracy(scroll.scrollView.contentOffset.y, 180.0, 0.5);
    XCTAssertTrue(tf.textField.isFirstResponder);

    // 3. Frame 2: for_each remove 11, insert 13, reorder [12, 10, 13] + hide container + shaped_text_id=0 + clear test_id on text.
    int32_t newOrder[3] = {12, 10, 13};
    off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 13, BASIS_UI_VIEW_BOX);
    off += appendRemoveChild(frame + off, 4, 11);
    off += appendInsertChild(frame + off, 4, 13, 2);
    off += appendReorderChildren(frame + off, 4, newOrder, 3);
    off += appendSetBoxStyleExt(frame + off, 5, 0x00000000U, 1.0, BASIS_UI_A11Y_GROUP,
                                "", BASIS_UI_BOX_STYLE_FLAG_HIDDEN,
                                0.0, 0.0, 0.0, 0.0, 1.0, "");
    off += appendSetShapedText(frame + off, 7, 0, 0x0f172affU, 15.0, "Hello");
    off += appendSetBoxStyleExt(frame + off, 7, 0x00000000U, 1.0, BASIS_UI_A11Y_TEXT,
                                "Label Text", 0, 0.0, 0.0, 0.0, 0.0, 1.0, "");
    off += appendDestroyView(frame + off, 11);
    initDownlinkHeader(frame, (uint32_t)off, 72, 2, 1, 8, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    // Check keyed view identity & order.
    BasisUINodeView *item13 = [host viewForId:13];
    XCTAssertEqual(forEachCol.subviews.count, 3U);
    XCTAssertEqual(forEachCol.subviews[0], item12);
    XCTAssertEqual(forEachCol.subviews[1], item10);
    XCTAssertEqual(forEachCol.subviews[2], item13);

    // Check cleared test_id keeps accessibilityLabel intact.
    XCTAssertNil(tv.accessibilityIdentifier);
    XCTAssertEqualObjects(tv.accessibilityLabel, @"Label Text");
    XCTAssertNil([host viewWithTestId:@"tid-text"]);

    // Check hidden container compositing with overlayHidden and a11yIsolated.
    XCTAssertTrue(keepContainer.styleHidden);
    XCTAssertTrue(keepContainer.hidden);
    XCTAssertTrue(keepContainer.accessibilityElementsHidden);
    keepContainer.overlayHidden = YES;
    keepContainer.overlayHidden = NO;
    XCTAssertTrue(keepContainer.hidden);
    keepContainer.a11yIsolated = YES;
    keepContainer.a11yIsolated = NO;
    XCTAssertTrue(keepContainer.accessibilityElementsHidden);

    // Text retired shaped_text_id=0 cleanly; draw tree safely with zero violations.
    XCTAssertEqual(tv.shapedTextId, 0);
    [host renderTreeForCoreTextVerification];
    XCTAssertEqual(host.textPool->violation_count, 0);

    // Input resigned focus gently without losing text or selection; scroll offset preserved.
    XCTAssertFalse(tf.textField.isFirstResponder);
    BasisUITextInputSnapshot *snap = [tf captureLiveSnapshot];
    XCTAssertEqualObjects(snap.text, @"keep-me");
    XCTAssertEqual(snap.selStart, 1);
    XCTAssertEqual(snap.selEnd, 4);
    XCTAssertEqualObjects(mtf.textView.text, @"multi");
    [scroll layoutSubviews];
    XCTAssertEqualWithAccuracy(scroll.scrollView.contentOffset.y, 180.0, 0.5);

    // 4. Frame 3: unhide container and re-issue shaped_text_id.
    BasisUiMeasureResult m2 = cb.measure(cb.context, txtUnits, 5, 15.0, 0, 0.0, 400, 0, 0, 0);
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetBoxStyleExt(frame + off, 5, 0x00000000U, 1.0, BASIS_UI_A11Y_GROUP,
                                "", 0, 0.0, 0.0, 0.0, 0.0, 1.0, "");
    off += appendSetShapedText(frame + off, 7, m2.id, 0x0f172affU, 15.0, "Hello");
    initDownlinkHeader(frame, (uint32_t)off, 72, 3, 2, 2, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    XCTAssertFalse(keepContainer.styleHidden);
    XCTAssertFalse(keepContainer.hidden);
    XCTAssertFalse(keepContainer.accessibilityElementsHidden);
    XCTAssertEqualWithAccuracy(scroll.scrollView.contentOffset.y, 180.0, 0.5);
    XCTAssertEqualObjects(tf.textField.text, @"keep-me");
    XCTAssertEqualObjects(mtf.textView.text, @"multi");
    [host renderTreeForCoreTextVerification];

    // Release layout holds and verify clean teardown.
    cb.release(cb.context, m1.id);
    cb.release(cb.context, m2.id);
    [host destroyAllViews];
    XCTAssertTrue([host isPoolClean]);
    XCTAssertEqual(host.textPool->violation_count, 0);
    XCTAssertEqual(host.textPool->premature_release_count, 0);
    XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount);
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

- (void)testDef01OverlayHiddenAndStyleHiddenSurviveDetachReorderAndReparent {
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    UIView *stage = [[UIView alloc] initWithFrame:window.bounds];
    [window addSubview:stage];
    [window makeKeyAndVisible];

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:73
                                                 poolStartId:1
                                           rootContainerView:stage];

    void (^assertHiddenInvariants)(BasisUINodeView *, NSString *) =
        ^(BasisUINodeView *node, NSString *ctx) {
            XCTAssertNotNil(node, @"%@", ctx);
            XCTAssertEqual(node.hidden, (node.styleHidden || node.overlayHidden),
                           @"hidden mismatch (%@): hidden=%d style=%d overlay=%d",
                           ctx, node.hidden, node.styleHidden, node.overlayHidden);
            XCTAssertEqual(node.accessibilityElementsHidden,
                           (node.styleHidden || node.a11yIsolated),
                           @"a11y mismatch (%@): a11yHidden=%d style=%d isolated=%d",
                           ctx, node.accessibilityElementsHidden, node.styleHidden, node.a11yIsolated);
        };

    uint8_t frame[4096];
    // Frame 1:
    //   1: RootStack
    //  12: SheetHost -> 2: BottomSheet -> 3 (active), 4 (inactive), 8 (inactive)
    //  14: ModalHost -> 5: ModalDialog -> 6 (active), 7 (inactive)
    //  13: FreeContainer (no open overlay sibling, target for detached/reparented nodes)
    //  10: Col -> 9 (styleHidden=true), 11 (styleHidden=true)
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_STACK);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_BOTTOM_SHEET);
    off += appendCreateView(frame + off, 3, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 4, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 5, BASIS_UI_VIEW_MODAL_DIALOG);
    off += appendCreateView(frame + off, 6, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 7, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 8, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 9, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 10, BASIS_UI_VIEW_COLUMN);
    off += appendCreateView(frame + off, 11, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 12, BASIS_UI_VIEW_STACK);
    off += appendCreateView(frame + off, 13, BASIS_UI_VIEW_COLUMN);
    off += appendCreateView(frame + off, 14, BASIS_UI_VIEW_STACK);

    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 12, 0);
    off += appendInsertChild(frame + off, 12, 2, 0);
    off += appendInsertChild(frame + off, 2, 3, 0);
    off += appendInsertChild(frame + off, 2, 4, 1);
    off += appendInsertChild(frame + off, 2, 8, 2);
    off += appendInsertChild(frame + off, 1, 14, 1);
    off += appendInsertChild(frame + off, 14, 5, 0);
    off += appendInsertChild(frame + off, 5, 6, 0);
    off += appendInsertChild(frame + off, 5, 7, 1);
    off += appendInsertChild(frame + off, 1, 13, 2);
    off += appendInsertChild(frame + off, 1, 10, 3);
    off += appendInsertChild(frame + off, 10, 9, 0);
    off += appendInsertChild(frame + off, 10, 11, 1);

    off += appendSetNavOverlayProps(
        frame + off, 2, 3, 1,
        BASIS_UI_NAV_FLAG_SHEET_OPEN | BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE, 0.0);
    off += appendSetNavOverlayProps(
        frame + off, 5, 6, 1,
        BASIS_UI_NAV_FLAG_MODAL_A11Y_ISOLATE, 0.0);
    off += appendSetBoxStyleExt(frame + off, 9, 0U, 1.0, BASIS_UI_A11Y_GROUP,
                                "H1", BASIS_UI_BOX_STYLE_FLAG_HIDDEN,
                                0.0, 0.0, 0.0, 0.0, 1.0, "");
    off += appendSetBoxStyleExt(frame + off, 11, 0U, 1.0, BASIS_UI_A11Y_GROUP,
                                "H2", BASIS_UI_BOX_STYLE_FLAG_HIDDEN,
                                0.0, 0.0, 0.0, 0.0, 1.0, "");
    initDownlinkHeader(frame, (uint32_t)off, 73, 1, 0, 32, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUINodeView *pageB = [host viewForId:4];
    BasisUINodeView *pageD = [host viewForId:7];
    BasisUINodeView *pageE = [host viewForId:8];
    BasisUINodeView *h1 = [host viewForId:9];
    BasisUINodeView *h2 = [host viewForId:11];

    XCTAssertTrue(pageB.overlayHidden);
    XCTAssertTrue(pageB.a11yIsolated);
    XCTAssertTrue(pageD.overlayHidden);
    XCTAssertTrue(pageD.a11yIsolated);
    XCTAssertTrue(pageE.overlayHidden);
    XCTAssertTrue(pageE.a11yIsolated);
    XCTAssertTrue(h1.styleHidden);
    XCTAssertTrue(h2.styleHidden);
    assertHiddenInvariants(pageB, @"frame1-pageB");
    assertHiddenInvariants(pageD, @"frame1-pageD");
    assertHiddenInvariants(pageE, @"frame1-pageE");
    assertHiddenInvariants(h1, @"frame1-h1");
    assertHiddenInvariants(h2, @"frame1-h2");

    // Frame 2 (Path A1): REMOVE_CHILD inactive BottomSheet page 4, move to FreeContainer(13), SetBoxStyle(hidden=false).
    off = BASIS_UI_HEADER_BYTES;
    off += appendRemoveChild(frame + off, 2, 4);
    off += appendInsertChild(frame + off, 13, 4, 0);
    off += appendSetBoxStyleExt(frame + off, 4, 0xffffffffU, 1.0, BASIS_UI_A11Y_GROUP,
                                "PageB", 0, 0.0, 0.0, 0.0, 0.0, 1.0, "");
    initDownlinkHeader(frame, (uint32_t)off, 73, 2, 1, 3, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(pageB.overlayHidden);
    XCTAssertFalse(pageB.a11yIsolated);
    XCTAssertFalse(pageB.hidden);
    XCTAssertFalse(pageB.accessibilityElementsHidden);
    assertHiddenInvariants(pageB, @"frame2-pageB");

    // Frame 3 (Path A2): REORDER_CHILDREN drops inactive ModalDialog page 7, move to FreeContainer(13), SetBoxStyle(hidden=false).
    int32_t modalKeep[1] = {6};
    off = BASIS_UI_HEADER_BYTES;
    off += appendReorderChildren(frame + off, 5, modalKeep, 1);
    off += appendInsertChild(frame + off, 13, 7, 1);
    off += appendSetBoxStyleExt(frame + off, 7, 0xffffffffU, 1.0, BASIS_UI_A11Y_GROUP,
                                "PageD", 0, 0.0, 0.0, 0.0, 0.0, 1.0, "");
    initDownlinkHeader(frame, (uint32_t)off, 73, 3, 2, 3, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(pageD.overlayHidden);
    XCTAssertFalse(pageD.a11yIsolated);
    XCTAssertFalse(pageD.hidden);
    XCTAssertFalse(pageD.accessibilityElementsHidden);
    assertHiddenInvariants(pageD, @"frame3-pageD");

    // Frame 4 (Path A3): Direct cross-parent INSERT_CHILD moves inactive page 8 from BottomSheet(2) to FreeContainer(13).
    off = BASIS_UI_HEADER_BYTES;
    off += appendInsertChild(frame + off, 13, 8, 2);
    initDownlinkHeader(frame, (uint32_t)off, 73, 4, 3, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertFalse(pageE.overlayHidden);
    XCTAssertFalse(pageE.a11yIsolated);
    XCTAssertFalse(pageE.hidden);
    XCTAssertFalse(pageE.accessibilityElementsHidden);
    assertHiddenInvariants(pageE, @"frame4-pageE");

    // Frame 5 (Path B1 & B2 detach): REMOVE_CHILD H1(9), REORDER_CHILDREN drop H2(11).
    off = BASIS_UI_HEADER_BYTES;
    off += appendRemoveChild(frame + off, 10, 9);
    off += appendReorderChildren(frame + off, 10, NULL, 0);
    initDownlinkHeader(frame, (uint32_t)off, 73, 5, 4, 2, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertTrue(h1.styleHidden);
    XCTAssertTrue(h1.hidden);
    XCTAssertTrue(h1.accessibilityElementsHidden);
    XCTAssertTrue(h2.styleHidden);
    XCTAssertTrue(h2.hidden);
    XCTAssertTrue(h2.accessibilityElementsHidden);
    assertHiddenInvariants(h1, @"frame5-h1");
    assertHiddenInvariants(h2, @"frame5-h2");

    // Frame 6 (Path B1 & B2 re-insert without SetBoxStyle): must stay hidden & a11y-hidden!
    off = BASIS_UI_HEADER_BYTES;
    off += appendInsertChild(frame + off, 13, 9, 3);
    off += appendInsertChild(frame + off, 13, 11, 4);
    initDownlinkHeader(frame, (uint32_t)off, 73, 6, 5, 2, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertTrue(h1.styleHidden);
    XCTAssertTrue(h1.hidden);
    XCTAssertTrue(h1.accessibilityElementsHidden);
    XCTAssertTrue(h2.styleHidden);
    XCTAssertTrue(h2.hidden);
    XCTAssertTrue(h2.accessibilityElementsHidden);
    assertHiddenInvariants(h1, @"frame6-h1");
    assertHiddenInvariants(h2, @"frame6-h2");

    [host destroyAllViews];
    XCTAssertTrue([host isPoolClean]);
    XCTAssertEqual(host.textPool->violation_count, 0);
    XCTAssertEqual(host.textPool->premature_release_count, 0);
    XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount);
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

- (void)testButtonDisabledPressedOpacityAndHitSlopDirectTouch {
    UIWindow *window = [[UIWindow alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    UIView *stage = [[UIView alloc] initWithFrame:window.bounds];
    [window addSubview:stage];
    [window makeKeyAndVisible];

    BasisUIHost *host = [[BasisUIHost alloc] initWithHostGen:74
                                                 poolStartId:1
                                           rootContainerView:stage];

    // Frame 1:
    //   1: RootColumn
    //   2: Tight non-clipping parent box (20,20,30,30)
    //   3: Enabled Button (0,0,30,30), opacity=0.8, pressed_opacity=0.4, hit_slop=10 all around
    //   4: Disabled Button (20,100,120,44), opacity=0.9, pressed_opacity=0.3
    uint8_t frame[2048];
    size_t off = BASIS_UI_HEADER_BYTES;
    off += appendCreateView(frame + off, 1, BASIS_UI_VIEW_COLUMN);
    off += appendCreateView(frame + off, 2, BASIS_UI_VIEW_BOX);
    off += appendCreateView(frame + off, 3, BASIS_UI_VIEW_BUTTON);
    off += appendCreateView(frame + off, 4, BASIS_UI_VIEW_BUTTON);

    off += appendInsertChild(frame + off, 0, 1, 0);
    off += appendInsertChild(frame + off, 1, 2, 0);
    off += appendInsertChild(frame + off, 2, 3, 0);
    off += appendInsertChild(frame + off, 1, 4, 1);

    off += appendSetLayoutFrame(frame + off, 1, 0.0, 0.0, 390.0, 844.0);
    off += appendSetLayoutFrame(frame + off, 2, 20.0, 20.0, 30.0, 30.0);
    off += appendSetLayoutFrame(frame + off, 3, 0.0, 0.0, 30.0, 30.0);
    off += appendSetLayoutFrame(frame + off, 4, 20.0, 100.0, 120.0, 44.0);

    off += appendSetBoxStyleExt(frame + off, 2, 0U, 1.0, BASIS_UI_A11Y_GROUP,
                                "TightParent", 0, 0.0, 0.0, 0.0, 0.0, 1.0, "");
    off += appendSetBoxStyleExt(frame + off, 3, 0x2563ebffU, 0.8, BASIS_UI_A11Y_BUTTON,
                                "ActiveBtn", 0, 10.0, 10.0, 10.0, 10.0, 0.4, "btn-active");
    off += appendSetBoxStyleExt(frame + off, 4, 0x94a3b8ffU, 0.9, BASIS_UI_A11Y_BUTTON,
                                "DisabledBtn", BASIS_UI_BOX_STYLE_FLAG_DISABLED,
                                0.0, 0.0, 0.0, 0.0, 0.3, "btn-disabled");
    initDownlinkHeader(frame, (uint32_t)off, 74, 1, 0, 15, BASIS_UI_FLAG_FULL_SYNC);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);

    BasisUINodeView *tightParent = [host viewForId:2];
    BasisUIButtonView *activeBtn = (BasisUIButtonView *)[host viewWithTestId:@"btn-active"];
    BasisUIButtonView *disabledBtn = (BasisUIButtonView *)[host viewWithTestId:@"btn-disabled"];
    XCTAssertTrue([activeBtn isKindOfClass:[BasisUIButtonView class]]);
    XCTAssertTrue([disabledBtn isKindOfClass:[BasisUIButtonView class]]);
    XCTAssertEqualWithAccuracy(activeBtn.alpha, 0.8, 0.001);
    XCTAssertEqualWithAccuracy(disabledBtn.alpha, 0.9, 0.001);
    XCTAssertTrue(CGRectEqualToRect(activeBtn.bounds, CGRectMake(0.0, 0.0, 30.0, 30.0)));

    BasisUIRecordingHostSink *spy = [[BasisUIRecordingHostSink alloc] init];
    activeBtn.hostSink = spy;
    disabledBtn.hostSink = spy;

    // 1. pressed_opacity: press -> dim; move outside -> restore; move into hit_slop -> dim; cancel -> restore & 0 Press.
    BasisUIRealTouch *inBtn = [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(15.0, 15.0)];
    BasisUIRealTouch *outBtn = [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(80.0, 15.0)];
    BasisUIRealTouch *inSlop = [[BasisUIRealTouch alloc] initWithBasisPoint:CGPointMake(-8.0, 15.0)];
    [activeBtn touchesBegan:[NSSet setWithObject:inBtn] withEvent:nil];
    XCTAssertTrue(activeBtn.isPressed);
    XCTAssertEqualWithAccuracy(activeBtn.alpha, 0.8 * 0.4, 0.001);
    XCTAssertEqual(spy.pointerEvents.count, 1U);

    [activeBtn touchesMoved:[NSSet setWithObject:outBtn] withEvent:nil];
    XCTAssertFalse(activeBtn.isPressed);
    XCTAssertEqualWithAccuracy(activeBtn.alpha, 0.8, 0.001);

    [activeBtn touchesMoved:[NSSet setWithObject:inSlop] withEvent:nil];
    XCTAssertTrue(activeBtn.isPressed);
    XCTAssertEqualWithAccuracy(activeBtn.alpha, 0.8 * 0.4, 0.001);

    [activeBtn touchesCancelled:[NSSet setWithObject:inSlop] withEvent:nil];
    XCTAssertFalse(activeBtn.isPressed);
    XCTAssertEqualWithAccuracy(activeBtn.alpha, 0.8, 0.001);
    XCTAssertEqual(spy.pressViewIds.count, 0U);
    XCTAssertEqual(spy.pointerEvents.count, 2U);

    // 2. hit_slop overflow hit outside tight non-clipping parent & touch end triggers 1 Press.
    XCTAssertEqual([tightParent hitTest:CGPointMake(-8.0, 15.0) withEvent:nil], activeBtn);
    XCTAssertNil([tightParent hitTest:CGPointMake(-12.0, 15.0) withEvent:nil]);
    [spy reset];
    [activeBtn touchesBegan:[NSSet setWithObject:inSlop] withEvent:nil];
    [activeBtn touchesEnded:[NSSet setWithObject:inSlop] withEvent:nil];
    XCTAssertFalse(activeBtn.isPressed);
    XCTAssertEqualWithAccuracy(activeBtn.alpha, 0.8, 0.001);
    XCTAssertEqual(spy.pressViewIds.count, 1U);
    XCTAssertEqualObjects(spy.pressViewIds[0], @(3));

    // 3. Disabled Button: UIAccessibilityTraitNotEnabled & blocks triggerPress/accessibilityActivate/touches with 0 uplink.
    XCTAssertTrue((disabledBtn.accessibilityTraits & UIAccessibilityTraitNotEnabled) != 0);
    [spy reset];
    XCTAssertFalse([disabledBtn triggerPress]);
    XCTAssertFalse([disabledBtn accessibilityActivate]);
    [disabledBtn touchesBegan:[NSSet setWithObject:inBtn] withEvent:nil];
    XCTAssertFalse(disabledBtn.isPressed);
    XCTAssertEqualWithAccuracy(disabledBtn.alpha, 0.9, 0.001);
    [disabledBtn touchesEnded:[NSSet setWithObject:inBtn] withEvent:nil];
    XCTAssertEqual(spy.pressViewIds.count, 0U);
    XCTAssertEqual(spy.pointerEvents.count, 0U);

    // 4. Mid-press disable via SetBoxStyle clears pressed state and restores baseOpacity.
    [activeBtn touchesBegan:[NSSet setWithObject:inBtn] withEvent:nil];
    XCTAssertTrue(activeBtn.isPressed);
    XCTAssertEqualWithAccuracy(activeBtn.alpha, 0.8 * 0.4, 0.001);
    activeBtn.hostSink = host;
    disabledBtn.hostSink = host;
    off = BASIS_UI_HEADER_BYTES;
    off += appendSetBoxStyleExt(frame + off, 3, 0x2563ebffU, 0.8, BASIS_UI_A11Y_BUTTON,
                                "ActiveBtn", BASIS_UI_BOX_STYLE_FLAG_DISABLED,
                                10.0, 10.0, 10.0, 10.0, 0.4, "btn-active");
    initDownlinkHeader(frame, (uint32_t)off, 74, 2, 1, 1, 0);
    XCTAssertEqual([host submitFrameBytes:frame length:(int32_t)off], 1);
    XCTAssertTrue(activeBtn.isDisabled);
    XCTAssertFalse(activeBtn.isPressed);
    XCTAssertEqualWithAccuracy(activeBtn.alpha, 0.8, 0.001);
    XCTAssertTrue((activeBtn.accessibilityTraits & UIAccessibilityTraitNotEnabled) != 0);
    XCTAssertFalse([activeBtn triggerPress]);

    [host destroyAllViews];
    XCTAssertTrue([host isPoolClean]);
    XCTAssertEqual(host.textPool->violation_count, 0);
    XCTAssertEqual(host.textPool->premature_release_count, 0);
    XCTAssertEqual(host.cfReleaseCount, host.cfAllocCount);
    XCTAssertEqual(host.activeViewCount, 0U);
    XCTAssertEqual([host deinitPool], 0U);
    [stage removeFromSuperview];
}

@end

typedef struct BasisUICustomTreeScan {
    NSInteger maxDepth;
    NSUInteger nodeCount;
    NSUInteger textCount;
    NSUInteger buttonCount;
} BasisUICustomTreeScan;

static void scanBasisUICustomSubtree(
    UIView *container,
    NSInteger depth,
    BasisUICustomTreeScan *outScan,
    NSMutableArray<BasisUIButtonView *> *buttons) {
    if (depth > 64) {
        return;
    }
    for (UIView *sub in container.subviews) {
        if ([sub isKindOfClass:[BasisUINodeView class]]) {
            BasisUINodeView *node = (BasisUINodeView *)sub;
            outScan->nodeCount += 1U;
            if (depth > outScan->maxDepth) {
                outScan->maxDepth = depth;
            }
            if ([node isKindOfClass:[BasisUIButtonView class]]) {
                outScan->buttonCount += 1U;
                [buttons addObject:(BasisUIButtonView *)node];
            } else if ([node isKindOfClass:[BasisUITextView class]]) {
                outScan->textCount += 1U;
            }
            scanBasisUICustomSubtree(node.contentContainerView, depth + 1, outScan, buttons);
        } else {
            scanBasisUICustomSubtree(sub, depth, outScan, buttons);
        }
    }
}

static NSString * _Nullable readCustomExpectEnv(NSString *name) {
    NSDictionary<NSString *, NSString *> *env = NSProcessInfo.processInfo.environment;
    NSString *val = env[name];
    if (val.length == 0U) {
        val = env[[@"TEST_RUNNER_" stringByAppendingString:name]];
    }
    return (val.length > 0U) ? val : nil;
}

@interface BasisUICustomRootTests : XCTestCase
@end

@implementation BasisUICustomRootTests

- (void)testDefaultCustomRootMountAndInteractiveUIKit {
    UIWindow *window = awaitLiveAppWindow(self);
    XCTAssertNotNil(window);

    // Confirm live host view controller mounted whatever default root is linked.
    BasisUIHostViewController *vc = (BasisUIHostViewController *)window.rootViewController;
    XCTAssertTrue([vc isKindOfClass:[BasisUIHostViewController class]]);
    XCTAssertTrue(vc.mounted);
    XCTAssertNotNil(vc.uiHost);
    XCTAssertGreaterThan(vc.uiHost.activeViewCount, 0U);

    // Mount an isolated instance directly against the linked default active_root (no basis_ui_select_root).
    UIView *stage1 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 390.0, 844.0)];
    [window addSubview:stage1];
    BasisUIHost *host1 = [[BasisUIHost alloc] initWithHostGen:1
                                                  poolStartId:1
                                            rootContainerView:stage1];
    host1.deterministicMeasure = NO;

    int32_t inst = basis_ui_mount(1, 390.0, 844.0, 2.0, 0, 0.0, 0.0, 0.0, 0.0);
    XCTAssertGreaterThan(inst, 0);
    host1.activeInstance = inst;
    XCTAssertEqual([host1 tickInstance:inst], 1);

    BasisUICustomTreeScan scan = {0, 0U, 0U, 0U};
    NSMutableArray<BasisUIButtonView *> *buttons = [NSMutableArray array];
    scanBasisUICustomSubtree(stage1, 1, &scan, buttons);
    [buttons sortUsingComparator:^NSComparisonResult(BasisUIButtonView *a, BasisUIButtonView *b) {
        if (a.viewId < b.viewId) {
            return NSOrderedAscending;
        }
        if (a.viewId > b.viewId) {
            return NSOrderedDescending;
        }
        return NSOrderedSame;
    }];

    XCTAssertGreaterThanOrEqual(scan.maxDepth, 2);
    XCTAssertGreaterThanOrEqual(scan.nodeCount, 3U);
    XCTAssertGreaterThanOrEqual(scan.textCount, 1U);
    XCTAssertGreaterThanOrEqual(scan.buttonCount, 1U);

    // Idle frame: 0 ops, 0 layout solves, 0 text measures.
    XCTAssertEqual([host1 tickInstance:inst], 1);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_LAYOUT_SOLVES), 0);
    XCTAssertEqual(basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_TEXT_MEASURES), 0);

    // Real CoreText drawing pass without re-shaping during draw.
    [host1 renderTreeForCoreTextVerification];
    XCTAssertGreaterThan(host1.coreTextDrawCount, 0);
    XCTAssertEqual(host1.reShapeDuringDrawCount, 0);

    NSString *expectButton = readCustomExpectEnv(@"BASIS_CUSTOM_EXPECT_BUTTON");
    NSString *expectLabel = readCustomExpectEnv(@"BASIS_CUSTOM_EXPECT_LABEL");
    NSString *expectBefore = readCustomExpectEnv(@"BASIS_CUSTOM_EXPECT_BEFORE");
    NSString *expectAfter = readCustomExpectEnv(@"BASIS_CUSTOM_EXPECT_AFTER");

    BasisUIButtonView *targetBtn = buttons.firstObject;
    if (expectButton != nil) {
        BasisUINodeView *found = [host1 viewWithAccessibilityLabel:expectButton];
        XCTAssertTrue([found isKindOfClass:[BasisUIButtonView class]],
                      @"Expected button '%@' not found in default root", expectButton);
        targetBtn = (BasisUIButtonView *)found;
    }
    XCTAssertNotNil(targetBtn);

    BasisUITextView *targetLabel = nil;
    if (expectLabel != nil) {
        BasisUINodeView *found = [host1 viewWithAccessibilityLabel:expectLabel];
        XCTAssertTrue([found isKindOfClass:[BasisUITextView class]],
                      @"Expected label '%@' not found in default root", expectLabel);
        targetLabel = (BasisUITextView *)found;
        if (expectBefore != nil) {
            XCTAssertEqualObjects(targetLabel.renderedText, expectBefore);
        }
    }

    // Trigger real button press and verify frame mutation + CoreText draw.
    int32_t drawsBefore = host1.coreTextDrawCount;
    XCTAssertTrue([targetBtn triggerPress]);
    XCTAssertEqual([host1 tickInstance:inst], 1);
    int32_t pressOps = basis_ui_stat(inst, BASIS_UI_STAT_LAST_FRAME_OPS);
    XCTAssertGreaterThan(pressOps, 0);

    [host1 renderTreeForCoreTextVerification];
    XCTAssertGreaterThan(host1.coreTextDrawCount, drawsBefore);
    XCTAssertEqual(host1.reShapeDuringDrawCount, 0);

    int labelMatched = 0;
    if (expectLabel != nil && expectAfter != nil) {
        BasisUINodeView *foundAfter = [host1 viewWithAccessibilityLabel:expectLabel];
        XCTAssertTrue([foundAfter isKindOfClass:[BasisUITextView class]]);
        XCTAssertEqualObjects(((BasisUITextView *)foundAfter).renderedText, expectAfter);
        labelMatched = 1;
    }

    // Reconnect to hostGen=2 with fresh pool >= 5000 and verify old host drains to 0.
    targetBtn = nil;
    targetLabel = nil;
    [buttons removeAllObjects];
    XCTAssertEqual([host1 reconnectInstance:inst
                                 newHostGen:2
                                       size:CGSizeMake(430.0, 932.0)
                                      scale:3.0
                                   darkMode:YES
                                   safeArea:UIEdgeInsetsMake(47.0, 0.0, 34.0, 0.0)],
                   1);
    XCTAssertTrue([host1 isPoolClean]);
    XCTAssertEqual(host1.activeViewCount, 0U);
    XCTAssertEqual(countBasisNodeViewsInSubtree(stage1), 0U);
    XCTAssertEqual(host1.cfReleaseCount, host1.cfAllocCount);
    XCTAssertEqual([host1 deinitPool], 0U);
    [stage1 removeFromSuperview];

    UIView *stage2 = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, 430.0, 932.0)];
    [window addSubview:stage2];
    BasisUIHost *host2 = [[BasisUIHost alloc] initWithHostGen:2
                                                  poolStartId:5000
                                            rootContainerView:stage2];
    host2.deterministicMeasure = NO;
    host2.activeInstance = inst;
    XCTAssertEqual([host2 tickInstance:inst], 1);
    XCTAssertGreaterThan(host2.activeViewCount, 0U);
    [host2 renderTreeForCoreTextVerification];
    XCTAssertGreaterThan(host2.coreTextDrawCount, 0);
    XCTAssertEqual(host2.reShapeDuringDrawCount, 0);

    if (expectLabel != nil && expectAfter != nil) {
        BasisUINodeView *foundReconnect = [host2 viewWithAccessibilityLabel:expectLabel];
        XCTAssertTrue([foundReconnect isKindOfClass:[BasisUITextView class]]);
        XCTAssertEqualObjects(((BasisUITextView *)foundReconnect).renderedText, expectAfter);
    }

    // Strict teardown verification.
    XCTAssertEqual([host2 disposeInstance:inst], 1);
    [CATransaction flush];
    XCTAssertTrue([host2 isPoolClean]);
    XCTAssertEqual(host2.activeViewCount, 0U);
    XCTAssertEqual(countBasisNodeViewsInSubtree(stage2), 0U);
    XCTAssertEqual(host2.cfReleaseCount, host2.cfAllocCount);
    XCTAssertEqual(host2.textPool->active_count, 0U);
    XCTAssertEqual(host2.textPool->violation_count, 0);
    XCTAssertEqual(host2.textPool->premature_release_count, 0);
    XCTAssertEqual(host2.activeCanvasBackingCount, 0);
    XCTAssertEqual(host2.reShapeDuringDrawCount, 0);
    XCTAssertEqual([host2 deinitPool], 0U);
    [stage2 removeFromSuperview];

    fprintf(
        stdout,
        "BASIS_UI_IOS_CUSTOM_ROOT depth=%ld views=%lu texts=%lu buttons=%lu "
        "press_ops=%" PRId32 " reconnect=1 label_matched=%d clean=1\n",
        (long)scan.maxDepth,
        (unsigned long)scan.nodeCount,
        (unsigned long)scan.textCount,
        (unsigned long)scan.buttonCount,
        pressOps,
        labelMatched);
    fflush(stdout);
}

@end
